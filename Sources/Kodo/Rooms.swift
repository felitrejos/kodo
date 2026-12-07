import CoreAudio
import KodoCore

/// The saved groups of speakers, whether Speaker Sync plays the active one, and how its
/// speakers line up and balance.
@MainActor
final class Rooms {
    /// Told when a change needs the engines or Control Center to catch up.
    var changed: (AudioChange) -> Void = { _ in }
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

    /// Picks Sync up where Kodo left it.
    /// - Parameter selectsKodoOutput: Kodo was just added to the Sound list, which is a wish
    ///   to play through it.
    func startUp(selectsKodoOutput: Bool) {
        if selectsKodoOutput {
            store.settings.syncEnabled = store.settings.syncEnabled || devices.kodoOutput != nil
        }
        // Sync was on when Kodo last quit, and quitting handed the Mac back to a speaker.
        if store.settings.syncEnabled, let kodoOutput = devices.kodoOutput, AudioDevice.defaultOutputID != kodoOutput.id {
            if let current = devices.outputs.first(where: { $0.id == AudioDevice.defaultOutputID }) {
                store.settings.lastOutputUID = current.uid
            }
            try? kodoOutput.makeDefaultOutput()
        }
    }

    // MARK: - State for the menu

    var group: SpeakerGroup {
        store.settings.activeGroup
    }

    var groups: [SpeakerGroup] {
        store.settings.groups
    }

    /// Whether you turned Sync on, whether or not its speakers are here.
    var isSyncEnabled: Bool {
        store.settings.syncEnabled
    }

    /// On while you want it and the group has a speaker connected, or no speakers yet, so you
    /// can pick them. When a group's speakers all leave it pauses, and it picks up again as
    /// soon as one reconnects.
    var isSyncOn: Bool {
        store.settings.syncEnabled && (!activeOutputs.isEmpty || group.outputs.isEmpty)
    }

    /// Sync is wanted but every speaker in the group is away.
    var isSyncPaused: Bool {
        store.settings.syncEnabled && !isSyncOn
    }

    /// Sync with speakers to play through, which is when the engine plays the group.
    var isSyncPlaying: Bool {
        isSyncOn && !activeOutputs.isEmpty
    }

    /// The group's speakers that are connected right now, in the order Core Audio lists them.
    var activeOutputs: [AudioDevice] {
        devices.outputs.filter { group.outputs.contains($0.uid) && !devices.isHidden($0) }
    }

    var needsCalibration: Bool {
        activeOutputs.count > 1 && activeOutputs.contains { measurements[$0.uid] == nil }
    }

    /// The menu bar drum: solid while Sync plays, outlined otherwise, slashed when muted.
    var menuBarStyle: MenuBarIcon.Style {
        if isSyncPlaying {
            return activeOutputs.allSatisfy(isMuted) ? .muted : .filled
        }
        let output = devices.outputs.first { $0.id == devices.defaultOutputID }
        return output.map(isMuted) == true ? .muted : .outlined
    }

    /// The speaker the group follows: its clock drives the others. Kodo picks the wireless
    /// speaker with the most delay, usually the one the rest already wait for, because a
    /// Bluetooth link is the part most likely to crackle when its audio is resampled; wired
    /// speakers take resampling in stride. Fine-tune then lines the rest up with it.
    var leadSpeaker: AudioDevice? {
        let active = activeOutputs
        let wireless = active.filter(\.isWireless)
        if let slowest = wireless.max(by: { devices.reportedLatency(of: $0) < devices.reportedLatency(of: $1) }) {
            return slowest
        }
        return active.first { $0.transport == .builtIn } ?? active.first
    }

    /// The group's fine-tune results, if they were measured with today's lead.
    private var measurements: [String: Measurement] {
        group.measuredLeadUID == leadSpeaker?.uid ? group.measurements : [:]
    }

    /// Kodo's own level for each playing speaker that has no volume of its own. The others
    /// play at full level and their own volume does the rest.
    var gains: [String: Float] {
        var gains: [String: Float] = [:]
        for output in activeOutputs where devices.hardwareVolumes[output.id] == nil {
            gains[output.uid] = group.mutedOutputs.contains(output.uid) ? 0 : group.volumes[output.uid] ?? 1
        }
        return gains
    }

    /// How long each playing speaker waits so the group sounds as one.
    var delays: [String: Double] {
        let active = activeOutputs
        let latencies = Dictionary(uniqueKeysWithValues: active.compactMap { output in
            measurements[output.uid].map { (output.uid, $0.latency) }
        })
        let corrections = group.trims.merging(group.drifts) { $0 + $1 }
        var delays = AlignmentPlan.delays(latencies: latencies, trims: corrections)
        // Outputs nobody has measured yet still honour a manual nudge.
        for output in active where delays[output.uid] == nil {
            delays[output.uid] = max(corrections[output.uid] ?? 0, 0)
        }
        return delays
    }

    /// Whether a speaker is lit: part of the group with Sync on, the Mac's output with it off.
    func isActive(_ output: AudioDevice) -> Bool {
        isSyncOn ? isSelected(output) : output.id == devices.defaultOutputID
    }

    func isSelected(_ output: AudioDevice) -> Bool {
        group.outputs.contains(output.uid)
    }

    func measurement(for output: AudioDevice) -> Measurement? {
        measurements[output.uid]
    }

    func delay(for output: AudioDevice) -> Double? {
        delays[output.uid]
    }

    func trim(for output: AudioDevice) -> Double {
        group.trims[output.uid] ?? 0
    }

    /// The slider value for a speaker row: the speaker's own volume, like Control Center,
    /// so it's never a second volume stacked on one you can't see. Only a speaker without a
    /// volume of its own uses Kodo's level, and only in Sync. Nil when the row has no slider.
    func volume(for output: AudioDevice) -> Float? {
        guard isActive(output) else {
            return nil
        }
        if let volume = devices.hardwareVolumes[output.id] {
            return volume
        }
        return isSyncOn ? group.volumes[output.uid] ?? 1 : nil
    }

    func isMuted(_ output: AudioDevice) -> Bool {
        if let muted = devices.hardwareMutes[output.id] {
            return muted
        }
        return isSyncOn && group.mutedOutputs.contains(output.uid)
    }

    // MARK: - Groups

    func selectGroup(_ id: SpeakerGroup.ID) {
        guard store.settings.groups.contains(where: { $0.id == id }) else {
            return
        }
        problems.clear()
        store.settings.activeGroupID = id
        changed(.engines)
        rememberBalance()
        changed(.syncState)
    }

    /// Starts an empty group and switches to it, so you can pick its speakers right away. A
    /// blank name takes the next free "Group N".
    func addGroup(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let group = SpeakerGroup(name: trimmed.isEmpty ? nextFreeGroupName : trimmed)
        store.settings.groups.append(group)
        selectGroup(group.id)
    }

    private var nextFreeGroupName: String {
        let taken = Set(store.settings.groups.map(\.name))
        return (2...).lazy.map { "Group \($0)" }.first { !taken.contains($0) }!
    }

    func renameGroup(to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }
        store.settings.activeGroup.name = trimmed
        changed(.syncState)
    }

    func deleteGroup() {
        guard store.settings.groups.count > 1 else {
            return
        }
        let deleted = store.settings.activeGroupID
        store.settings.groups.removeAll { $0.id == deleted }
        selectGroup(store.settings.groups[0].id)
    }

    // MARK: - Speakers

    func setSyncOn(_ on: Bool) {
        problems.clear()
        store.settings.syncEnabled = on
        // With Kodo in the Sound list, Sync on means the Mac plays to Kodo.
        if on, let kodoOutput = devices.kodoOutput {
            if let current = devices.outputs.first(where: { $0.id == devices.defaultOutputID }) {
                store.settings.lastOutputUID = current.uid
            }
            makeDefault(kodoOutput)
        } else if !on {
            leaveKodoOutput()
        }
        changed(.engines)
        rememberBalance()
        changed(.syncState)
    }

    /// Sync couldn't start: turns it off and hands the Mac back to a speaker.
    func stopSync(because message: String) {
        store.settings.syncEnabled = false
        leaveKodoOutput()
        changed(.syncState)
        problems.show(message)
    }

    /// With Sync on, adds or removes the speaker from the group. With it off, plays through it.
    func choose(_ output: AudioDevice) {
        problems.clear()
        if isSyncOn {
            if store.settings.activeGroup.outputs.remove(output.uid) == nil {
                store.settings.activeGroup.outputs.insert(output.uid)
            }
            changed(.engines)
            rememberBalance()
            return
        }
        do {
            try devices.choose(output)
        } catch {
            problems.show("Couldn't switch to \(output.name).")
        }
    }

    func setVolume(_ volume: Float, for output: AudioDevice) {
        guard devices.hardwareVolumes[output.id] != nil else {
            store.settings.activeGroup.volumes[output.uid] = volume
            store.settings.activeGroup.mutedOutputs.remove(output.uid)
            changed(.mix)
            return
        }
        // Reaching for the slider means you want to hear it.
        if devices.hardwareMutes[output.id] == true {
            volumeKeys.setMute(false, for: output)
        } else if devices.hardwareVolumes[output.id] == volume {
            return
        }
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
        guard let muted = devices.hardwareMutes[output.id] else {
            if store.settings.activeGroup.mutedOutputs.remove(output.uid) == nil {
                store.settings.activeGroup.mutedOutputs.insert(output.uid)
            }
            changed(.mix)
            return
        }
        volumeKeys.setMute(!muted, for: output)
    }

    func nudge(_ output: AudioDevice, by seconds: Double) {
        let trim = (group.trims[output.uid] ?? 0) + seconds
        store.settings.activeGroup.trims[output.uid] = abs(trim) < 0.0005 ? nil : trim
        changed(.mix)
    }

    // MARK: - Alignment

    /// Keeps a fine-tune's results for the group, measured with `leadUID` as the clock.
    func recordCalibration(_ outcome: CalibrationOutcome, leadUID: String) {
        // Measurements under another lead don't mix with these; start over.
        if group.measuredLeadUID != leadUID {
            store.settings.activeGroup.measurements = [:]
        }
        store.settings.activeGroup.measurements.merge(outcome.measurements) { $1 }
        store.settings.activeGroup.measuredLeadUID = leadUID
        // A speaker without a steady answer goes back to the approximate alignment rather
        // than keeping an old number that may be just as wrong.
        for uid in outcome.unsteady + outcome.unheard {
            store.settings.activeGroup.measurements[uid] = nil
        }
        // Fresh measurements start clean; old automatic corrections no longer apply.
        store.settings.activeGroup.drifts = [:]
        store.settings.activeGroup.calibratedAt = .now
        changed(.mix)
    }

    /// Adds the extra delay Keep in Sync heard each speaker needs.
    func addDrifts(_ corrections: [String: Double]) {
        store.settings.activeGroup.drifts.merge(corrections) { $0 + $1 }
        changed(.mix)
    }

    // MARK: - Volume keys

    /// Notes the group's balance for the volume keys to keep.
    func rememberBalance() {
        volumeKeys.remember(group: activeOutputs)
    }

    /// Carries a change to the Mac output's level over to the group while Sync plays.
    func followOutputLevel() {
        volumeKeys.follow(group: isSyncPlaying ? activeOutputs : nil)
    }

    // MARK: - Kodo in the Sound list

    /// Picking Kodo in the Sound list turns Sync on; picking any other output turns it off.
    func defaultOutputMoved() {
        guard let kodoOutput = devices.kodoOutput, let defaultOutputID = devices.defaultOutputID else {
            return
        }
        if defaultOutputID == kodoOutput.id {
            if !store.settings.syncEnabled {
                problems.clear()
                store.settings.syncEnabled = true
            }
        } else if let output = devices.outputs.first(where: { $0.id == defaultOutputID }) {
            store.settings.lastOutputUID = output.uid
            store.settings.syncEnabled = false
        }
        changed(.syncState)
    }

    /// Hands the Mac back to a real speaker if it's playing to Kodo, so it isn't left silent:
    /// the one it played through before, else the group's lead, else the built-in speakers.
    func leaveKodoOutput() {
        guard let kodoOutput = devices.kodoOutput, AudioDevice.defaultOutputID == kodoOutput.id else {
            return
        }
        let target = devices.outputs.first { $0.uid == store.settings.lastOutputUID }
            ?? leadSpeaker
            ?? devices.outputs.first { $0.transport == .builtIn }
            ?? devices.outputs.first
        if let target {
            makeDefault(target)
        }
    }

    private func makeDefault(_ output: AudioDevice) {
        do {
            try devices.makeDefault(output)
        } catch {
            problems.show("Couldn't switch to \(output.name).")
        }
    }
}
