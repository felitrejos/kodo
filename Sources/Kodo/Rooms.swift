import CoreAudio
import KodoCore
import Observation

/// Speakers that couldn't start playing together, by the IDs they had, which a speaker that
/// reconnects doesn't keep.
private struct Hold {
    let outputs: Set<AudioObjectID>
    let reason: String
}

/// A speaker you ticked that isn't connected, by the name Kodo last saw it under.
struct AwaySpeaker: Identifiable, Equatable {
    let uid: String
    let name: String

    var id: String {
        uid
    }
}

/// The speakers you ticked, which play together in sync once there are two, and how they
/// line up and balance.
@MainActor
@Observable
final class Rooms {
    /// Told when a change needs the engines to catch up.
    @ObservationIgnored var changed: (AudioChange) -> Void = { _ in }
    /// Speakers that couldn't start playing together, and why. Their lead plays alone while
    /// those same connections are here, until you change the ticks.
    private var hold: Hold?
    private let store: SettingsStore
    private let devices: Devices
    private let problems: Problems
    private let volumeKeys: VolumeKeys

    init(store: SettingsStore, devices: Devices, problems: Problems) {
        self.store = store
        self.devices = devices
        self.problems = problems
        volumeKeys = VolumeKeys(devices: devices)
    }

    /// Picks up where Kodo left off, unless you picked another speaker while it was closed:
    /// then that one plays alone.
    func startUp() {
        if let current = devices.defaultOutput, devices.listedOutputs.contains(current), !isTicked(current), !aTickIsAway {
            store.settings.ticks = [current.uid]
        }
        if store.settings.ticks.isEmpty {
            store.settings.ticks = firstTicks
        }
        rememberNames()
        playWhereTicked()
    }

    /// The speakers you last played together, else the Mac's own.
    private var firstTicks: Set<String> {
        if !store.settings.lastTogether.isEmpty {
            return store.settings.lastTogether
        }
        return Set([fallbackOutput?.uid].compactMap(\.self))
    }

    /// A ticked speaker isn't connected, so an output you didn't tick may be where macOS went
    /// without it rather than your pick.
    private var aTickIsAway: Bool {
        !store.settings.ticks.isSubset(of: devices.outputs.map(\.uid))
    }

    /// Where the Mac plays when Kodo has nowhere better: its own speakers, else the first
    /// speaker listed.
    private var fallbackOutput: AudioDevice? {
        devices.listedOutputs.first { $0.transport == .builtIn } ?? devices.listedOutputs.first
    }

    private var playsToKodoOutput: Bool {
        devices.kodoOutput.map { $0.id == devices.defaultOutputID } ?? false
    }

    // MARK: - State for the menu

    /// Two or more ticks that count, which play together in sync unless they couldn't start.
    var playsTogether: Bool {
        countedTicks.count > 1 && !isHeld
    }

    /// The ticks that count now: on speakers that are here, or away under a name the menu can
    /// list. A hidden speaker's tick waits until you show it again, and one Kodo never saw
    /// waits until it connects.
    private var countedTicks: Set<String> {
        Set(activeOutputs.map(\.uid)).union(awaySpeakers.map(\.uid))
    }

    private var isHeld: Bool {
        hold.map { $0.outputs == Set(activeOutputs.map(\.id)) } ?? false
    }

    /// Why the speakers couldn't start playing together, for their lead's row while it plays
    /// alone.
    func holdReason(for output: AudioDevice) -> String? {
        isHeld && output == leadSpeaker ? hold?.reason : nil
    }

    /// Ticked, but silent while its speakers are held to their lead.
    func isWaiting(_ output: AudioDevice) -> Bool {
        isHeld && isTicked(output) && output != leadSpeaker
    }

    /// The ticked speakers that are connected right now, in the order Core Audio lists them.
    var activeOutputs: [AudioDevice] {
        devices.listedOutputs.filter(isTicked)
    }

    /// The speakers playing in sync, or nil while one speaker plays on its own.
    var outputsInSync: [AudioDevice]? {
        let active = activeOutputs
        return playsTogether && !active.isEmpty ? active : nil
    }

    /// The speakers you ticked that aren't connected, except those you hid.
    var awaySpeakers: [AwaySpeaker] {
        let settings = store.settings
        let away = settings.ticks.subtracting(devices.outputs.map(\.uid)).subtracting(settings.hiddenOutputs)
        return away.compactMap { uid in settings.speakerNames[uid].map { AwaySpeaker(uid: uid, name: $0) } }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func isTicked(_ output: AudioDevice) -> Bool {
        store.settings.ticks.contains(output.uid)
    }

    var needsCalibration: Bool {
        activeOutputs.count > 1 && activeOutputs.contains { measurements[$0.uid] == nil }
    }

    /// Everything you hear is muted: every speaker playing together, or the Mac's output.
    var isSoundMuted: Bool {
        if let outputsInSync {
            return outputsInSync.allSatisfy(isMuted)
        }
        let output = devices.outputs.first { $0.id == devices.defaultOutputID }
        return output.map(isMuted) == true
    }

    /// The speaker the others follow: its clock drives theirs. Kodo picks the wireless
    /// speaker with the most delay, usually the one the rest already wait for, because a
    /// Bluetooth link is the part most likely to crackle when its audio is resampled; wired
    /// speakers take resampling in stride. Align then lines the rest up with it.
    var leadSpeaker: AudioDevice? {
        let active = activeOutputs
        let wireless = active.filter(\.isWireless)
        if let slowest = wireless.max(by: { devices.reportedLatency(of: $0) < devices.reportedLatency(of: $1) }) {
            return slowest
        }
        return active.first { $0.transport == .builtIn } ?? active.first
    }

    /// The speakers playing together, whose alignment results apply now.
    var playingSet: Set<String> {
        Set(activeOutputs.map(\.uid))
    }

    /// The alignment results for the speakers playing together, if you aligned them.
    var alignment: SpeakerSet? {
        let speakers = playingSet
        return store.settings.alignments.first { $0.speakers == speakers }
    }

    /// The alignment's measurements, if they were taken with today's lead.
    private var measurements: [String: Measurement] {
        guard let alignment, alignment.measuredLeadUID == leadSpeaker?.uid else {
            return [:]
        }
        return alignment.measurements
    }

    /// How long each playing speaker waits so they sound as one.
    var delays: [String: Double] {
        let active = activeOutputs
        let latencies = Dictionary(uniqueKeysWithValues: active.compactMap { output in
            measurements[output.uid].map { (output.uid, $0.latency) }
        })
        let drifts = alignment?.drifts ?? [:]
        var delays = AlignmentPlan.delays(latencies: latencies, corrections: drifts)
        for output in active where delays[output.uid] == nil {
            delays[output.uid] = max(drifts[output.uid] ?? 0, 0)
        }
        return delays
    }

    func measurement(for output: AudioDevice) -> Measurement? {
        measurements[output.uid]
    }

    func delay(for output: AudioDevice) -> Double? {
        delays[output.uid]
    }

    /// The slider value for a speaker row: the speaker's own volume, like Control Center,
    /// so it's never a second volume stacked on one you can't see. Only a speaker without a
    /// volume of its own uses Kodo's. Nil when the row has no slider, as for a speaker that
    /// isn't ticked or is waiting. The output the Mac plays to while no ticked speaker is
    /// listed has one too, since that's what you hear. Zero while muted, the left end of the
    /// slider.
    func volume(for output: AudioDevice) -> Float? {
        let isHeard = isTicked(output) && !isWaiting(output) || activeOutputs.isEmpty && output.id == devices.defaultOutputID
        guard isHeard else {
            return nil
        }
        return devices.volume(of: output).map { isMuted(output) ? 0 : $0 }
    }

    /// Muted, or turned all the way down, as the volume keys can: the left end of the
    /// slider is mute.
    func isMuted(_ output: AudioDevice) -> Bool {
        devices.isMuted(output) || devices.volume(of: output) == 0
    }

    /// The level unmuting a speaker that was turned all the way down brings it back to.
    static let unmutedFromSilence: Float = 0.25

    // MARK: - Speakers

    /// Ticks a speaker or takes its tick off, as ``canUntick(_:)`` allows. While no ticked
    /// speaker is listed, the speaker you click plays alone.
    func toggle(_ output: AudioDevice) {
        if isTicked(output) {
            untick(output.uid)
        } else if activeOutputs.isEmpty {
            playOnly(output)
        } else {
            setTicks(store.settings.ticks.union([output.uid]))
        }
    }

    /// Takes the tick off the speaker with `uid`, as ``canUntick(_:)`` allows.
    func untick(_ uid: String) {
        if canUntick(uid) {
            setTicks(store.settings.ticks.subtracting([uid]))
        }
    }

    /// Whether the tick on the speaker with `uid` can come off: another tick that counts has to
    /// stay, on a speaker that's here unless none is, so something always plays.
    func canUntick(_ uid: String) -> Bool {
        let rest = countedTicks.subtracting([uid])
        return !rest.isEmpty && (activeOutputs.isEmpty || activeOutputs.contains { rest.contains($0.uid) })
    }

    /// Plays through this speaker alone.
    func playOnly(_ output: AudioDevice) {
        setTicks([output.uid])
    }

    /// The speakers playing couldn't start together: their lead plays alone and says why,
    /// keeping the ticks for another try.
    func holdToLead(because message: String) {
        hold = Hold(outputs: Set(activeOutputs.map(\.id)), reason: message)
        playWhereTicked()
        rememberBalance()
    }

    /// Takes a speaker out of the menu and app routes, keeping its tick for when you show it
    /// again. If the Mac played to it with no other ticked speaker listed, the Mac's own
    /// speakers take over.
    func hide(_ output: AudioDevice) {
        devices.hide(output)
        if output.id == devices.defaultOutputID, activeOutputs.isEmpty, let fallbackOutput {
            makeDefault(fallbackOutput)
        }
        followTicks()
    }

    /// Lists a hidden speaker again, playing again if it's ticked.
    func show(_ output: AudioDevice) {
        devices.show(output)
        followTicks()
    }

    private func setTicks(_ ticks: Set<String>) {
        if hold != nil {
            hold = nil
        }
        problems.clear()
        store.settings.ticks = ticks
        rememberNames()
        if countedTicks.count > 1 {
            store.settings.lastTogether = ticks
        }
        followTicks()
    }

    private func followTicks() {
        endLapsedHold()
        playWhereTicked()
        changed(.engines)
        rememberBalance()
    }

    /// Ends the hold once the speakers it held change, so those playing now try together
    /// again. Returns whether it ended.
    @discardableResult
    private func endLapsedHold() -> Bool {
        guard hold != nil, !isHeld else {
            return false
        }
        hold = nil
        return true
    }

    /// Outputs came or went, `arrivals` among them. A ticked speaker that connected plays
    /// again, speakers that couldn't start together try again once they change, and the Mac
    /// leaves Kodo's output once no ticked speaker is left to play.
    func followOutputs(arrivals: [AudioDevice]) {
        rememberNames()
        let holdEnded = endLapsedHold()
        if holdEnded || arrivals.contains(where: isTicked) || playsToKodoOutput {
            playWhereTicked()
        }
    }

    /// Keeps the names of the ticked speakers that are here, of those you last played together
    /// and of those apps are sent to, for when they're away.
    private func rememberNames() {
        let settings = store.settings
        let kept = settings.ticks.union(settings.lastTogether).union(settings.appRoutes.values)
        var names = settings.speakerNames.filter { kept.contains($0.key) }
        for output in devices.outputs where kept.contains(output.uid) {
            names[output.uid] = output.name
        }
        if names != settings.speakerNames {
            store.settings.speakerNames = names
        }
    }

    private func playWhereTicked() {
        if let wantedDefault, wantedDefault.id != devices.defaultOutputID {
            makeDefault(wantedDefault)
        }
    }

    /// Where the Mac should play: Kodo's output while speakers play together, or else their
    /// lead, so the volume keys reach them. One speaker is its own lead. While no ticked
    /// speaker is listed the Mac stays where macOS put it, unless that's Kodo's output, which
    /// would play nothing.
    private var wantedDefault: AudioDevice? {
        guard !activeOutputs.isEmpty else {
            return playsToKodoOutput ? fallbackOutput : nil
        }
        if playsTogether, let kodoOutput = devices.kodoOutput {
            return kodoOutput
        }
        return leadSpeaker
    }

    /// All the way down mutes the speaker, at the level a drag or swipe started from, so
    /// unmuting brings it back.
    func setVolume(_ volume: Float, for output: AudioDevice, gestureStart: Float? = nil) {
        guard volume > 0 else {
            if !devices.isMuted(output) {
                volumeKeys.setMute(true, for: output)
            }
            if let gestureStart, gestureStart > 0, devices.volume(of: output) != gestureStart {
                write(gestureStart, to: output)
            }
            return
        }
        // Reaching for the slider means you want to hear it.
        if devices.isMuted(output) {
            volumeKeys.setMute(false, for: output)
        } else if devices.volume(of: output) == volume {
            return
        }
        write(volume, to: output)
    }

    private func write(_ volume: Float, to output: AudioDevice) {
        devices.writeVolume(volume, to: output)
        volumeKeys.moved(output) { [weak self] in self?.activeOutputs ?? [] }
    }

    /// Moves a speaker's slider by a step, as the arrow keys and VoiceOver do.
    func changeVolume(of output: AudioDevice, by step: Float) {
        guard let volume = volume(for: output) else {
            return
        }
        setVolume(min(max(volume + step, 0), 1), for: output)
    }

    func toggleMute(_ output: AudioDevice) {
        if devices.volume(of: output) == 0 {
            setVolume(Self.unmutedFromSilence, for: output)
        } else {
            volumeKeys.setMute(!devices.isMuted(output), for: output)
        }
    }

    // MARK: - Alignment

    /// Keeps an alignment's results for the speakers playing together, measured with
    /// `leadUID` as the clock.
    func recordCalibration(_ outcome: CalibrationOutcome, leadUID: String) {
        updateAlignment { alignment in
            // Measurements under another lead don't mix with these; start over.
            if alignment.measuredLeadUID != leadUID {
                alignment.measurements = [:]
            }
            alignment.measurements.merge(outcome.measurements) { $1 }
            alignment.measuredLeadUID = leadUID
            // A speaker without a steady answer goes back to the approximate alignment rather
            // than keeping an old number that may be just as wrong.
            for uid in outcome.unsteady + outcome.unheard {
                alignment.measurements[uid] = nil
            }
            // Fresh measurements start clean; old automatic corrections no longer apply.
            alignment.drifts = [:]
            alignment.calibratedAt = .now
        }
        changed(.mix)
    }

    /// Adds the extra delay the sync check heard each speaker needs.
    func addDrifts(_ corrections: [String: Double]) {
        updateAlignment { $0.drifts.merge(corrections) { $0 + $1 } }
        changed(.mix)
    }

    private func updateAlignment(_ update: (inout SpeakerSet) -> Void) {
        let speakers = playingSet
        guard let index = store.settings.alignments.firstIndex(where: { $0.speakers == speakers }) else {
            var alignment = SpeakerSet(speakers: speakers)
            update(&alignment)
            store.settings.alignments.append(alignment)
            return
        }
        update(&store.settings.alignments[index])
    }

    // MARK: - Volume keys

    /// Notes the playing speakers' balance for the volume keys to keep.
    func rememberBalance() {
        volumeKeys.remember(activeOutputs)
    }

    /// Carries a change to the Mac output's level over to the speakers playing together.
    func followOutputLevel() {
        volumeKeys.follow(outputsInSync)
    }

    // MARK: - Kodo in the Sound list

    /// Follows a move of the Mac's output that Kodo didn't make. macOS moving on from a
    /// speaker that left, or to a ticked one that came back, keeps the ticks and the Mac
    /// playing where they say. Picking Kodo in the Sound menu brings back the speakers you
    /// last played together, and picking any other speaker plays it alone. The speaker the
    /// Mac moved to plays, so its problem is gone.
    func defaultOutputMoved(_ move: OutputMove) {
        problems.clear(about: .speaker(uid: move.to.uid))
        if move.departed || (move.arrived && isTicked(move.to)) {
            playWhereTicked()
        } else if move.to == devices.kodoOutput {
            if playsTogether {
                playWhereTicked()
            } else {
                setTicks(store.settings.lastTogether.count > 1 ? store.settings.lastTogether : store.settings.ticks)
            }
        } else if devices.listedOutputs.contains(move.to), store.settings.ticks != [move.to.uid] {
            setTicks([move.to.uid])
        }
    }

    /// Hands the Mac back to a real speaker if it's playing to Kodo, so it isn't left silent:
    /// the lead of the speakers playing, else the built-in speakers.
    func leaveKodoOutput() {
        guard playsToKodoOutput else {
            return
        }
        if let target = leadSpeaker ?? fallbackOutput {
            makeDefault(target)
        }
    }

    /// Switches the Mac on Kodo's own account. A failure belongs to the speaker's row, unless
    /// it has none: Kodo's own output, or a hidden speaker. Success clears the row's problem.
    private func makeDefault(_ output: AudioDevice) {
        do {
            try devices.makeDefault(output)
            problems.clear(about: .speaker(uid: output.uid))
        } catch where devices.listedOutputs.contains(output) {
            problems.show("Couldn't play here.", about: .speaker(uid: output.uid))
        } catch {
            problems.show("Couldn't switch to \(output.name).", about: .general)
        }
    }
}
