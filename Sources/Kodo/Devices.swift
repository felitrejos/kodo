import AudioToolbox
import CoreAudio
import Observation

/// The Mac's output moving without Kodo moving it: macOS moving on from a speaker that left,
/// or someone picking an output in the Sound menu.
struct OutputMove {
    /// The output the Mac plays to now, Kodo's own included.
    var to: AudioDevice
    /// Whether the output it played to before is gone: unplugged, switched off or out of range.
    var departed = false
    /// Whether the output it plays to now just connected, as AirPods that take over do.
    var arrived = false
}

extension OutputMove {
    /// How long after a speaker connects a move to it counts as macOS switching to it by
    /// itself rather than your pick.
    static let arrivalWindow: Duration = .seconds(10)

    /// The Mac's output moving from `oldID` to `output`. The old output departed if it isn't
    /// among the `connected` IDs any more; the new one arrived if it connected at
    /// `connectedAt`, less than ``arrivalWindow`` before `now`.
    init(from oldID: AudioObjectID?, to output: AudioDevice, connected: Set<AudioObjectID>, connectedAt: ContinuousClock.Instant?, now: ContinuousClock.Instant = .now) {
        to = output
        departed = oldID.map { !connected.contains($0) } ?? false
        arrived = connectedAt.map { now - $0 < Self.arrivalWindow } ?? false
    }
}

/// The Mac's outputs as Core Audio reports them, which one the Mac plays to, and each one's
/// volume and mute: its own, or Kodo's for a speaker that has none.
@MainActor
@Observable
final class Devices {
    private(set) var outputs: [AudioDevice]
    private(set) var defaultOutputID: AudioObjectID?
    /// Kodo's own entry in the Sound output list, while its driver is installed.
    private(set) var kodoOutput: AudioDevice?
    /// Each output's own volume and mute, where it has them, so the sliders follow the volume
    /// keys and Control Center. Kept current by listeners: always for the Mac's output, and
    /// for every output while the menu shows them.
    private(set) var hardwareVolumes: [AudioObjectID: Float] = [:]
    private(set) var hardwareMutes: [AudioObjectID: Bool] = [:]

    private let store: SettingsStore
    /// Fixed sample outputs, whose IDs mean nothing to Core Audio.
    private let isPreview: Bool
    /// Told when hiding or showing a speaker, or Kodo's volume for one, changes what the
    /// engines play.
    @ObservationIgnored var changed: (AudioChange) -> Void = { _ in }
    @ObservationIgnored private var reportedLatencies: [AudioObjectID: Double] = [:]
    /// When each output Kodo saw connect while running did so.
    @ObservationIgnored private var connectedAt: [AudioObjectID: ContinuousClock.Instant] = [:]
    /// When Kodo last set each speaker's volume. A Bluetooth speaker reports a fast drag back
    /// late, as much as 0.6 s behind and in its own steps, so for a while after a write its
    /// readings are echoes, not news.
    @ObservationIgnored private var volumeWrites: [AudioObjectID: ContinuousClock.Instant] = [:]
    static let volumeSettleTime: Duration = .milliseconds(1500)
    /// Each output whose volume and mute Kodo follows.
    @ObservationIgnored private let levelListeners = AudioListeners(
        [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute].map {
            AudioObjectID.address($0, scope: kAudioObjectPropertyScopeOutput)
        })
    /// Whether to follow every output's level, not only the Mac output's.
    @ObservationIgnored private var watchesEveryLevel = false
    /// A speaker's level to read again once it stops echoing Kodo's last change.
    @ObservationIgnored private var settledReads: [AudioObjectID: Task<Void, Never>] = [:]
    @ObservationIgnored private let releases = Releases()
    @ObservationIgnored private var outputLevelChanged: () -> Void = {}

    init(store: SettingsStore) {
        self.store = store
        isPreview = false
        outputs = AudioDevice.all().filter(\.isOutput)
        kodoOutput = KodoOutput.device()
        defaultOutputID = AudioDevice.defaultOutputID
        levelListeners.changed = { [weak self] in self?.levelChanged(on: $0) }
        listenToLevels()
    }

    /// Fixed outputs for previews and tests, at 60% where they have a volume of their own.
    init(preview outputs: [AudioDevice], kodoOutput: AudioDevice?, defaultOutputID: AudioObjectID?, store: SettingsStore) {
        self.store = store
        isPreview = true
        self.outputs = outputs
        self.kodoOutput = kodoOutput
        self.defaultOutputID = defaultOutputID
        hardwareVolumes = Dictionary(uniqueKeysWithValues: outputs.filter(\.hasOwnVolume).map { ($0.id, Float(0.6)) })
        hardwareMutes = Dictionary(uniqueKeysWithValues: outputs.filter(\.hasOwnMute).map { ($0.id, false) })
    }

    /// Calls `devicesChanged` when outputs come and go or the Mac's output moves, and
    /// `outputLevelChanged` when the Mac output's volume or mute changes.
    func listen(devicesChanged: @escaping () -> Void, outputLevelChanged: @escaping () -> Void) {
        self.outputLevelChanged = outputLevelChanged
        let block: AudioObjectPropertyListenerBlock = { _, _ in
            MainActor.assumeIsolated {
                devicesChanged()
            }
        }
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice] {
            var address = AudioObjectID.address(selector)
            AudioObjectAddPropertyListenerBlock(.system, &address, .main, block)
        }
    }

    // MARK: - The list

    /// Outputs Kodo lists and can send apps to: everything connected, minus the ones you hid.
    var listedOutputs: [AudioDevice] {
        outputs.filter { !isHidden($0) }
    }

    /// Connected outputs you hid, for Settings to bring back.
    var hiddenOutputs: [AudioDevice] {
        outputs.filter(isHidden)
    }

    private func isHidden(_ output: AudioDevice) -> Bool {
        store.settings.hiddenOutputs.contains(output.uid)
    }

    /// Takes a speaker out of the menu and app routes, and back to full volume
    /// where Kodo sets it, since there's no slider left to set it with.
    func hide(_ output: AudioDevice) {
        var settings = store.settings
        settings.hiddenOutputs.insert(output.uid)
        settings.kodoVolumes[output.uid] = nil
        settings.kodoMutes.remove(output.uid)
        store.settings = settings
        changed(.engines)
    }

    /// Lists a hidden speaker again, back in its app routes.
    func show(_ output: AudioDevice) {
        store.settings.hiddenOutputs.remove(output.uid)
        changed(.engines)
    }

    /// Reads the outputs, Kodo's own output and the Mac's output again. Returns the outputs
    /// that connected if the outputs changed at all, and how the Mac's output moved if Kodo
    /// didn't move it.
    func refresh() -> (arrivals: [AudioDevice]?, move: OutputMove?) {
        let arrivals = refreshOutputs()
        guard let id = AudioDevice.defaultOutputID, id != defaultOutputID else {
            return (arrivals, nil)
        }
        let oldID = defaultOutputID
        defaultOutputID = id
        listenToLevels()
        guard let current = defaultOutput else {
            return (arrivals, nil)
        }
        return (arrivals, OutputMove(from: oldID, to: current, connected: Set(everyOutput.map(\.id)), connectedAt: connectedAt[id]))
    }

    /// Reads the outputs that are there to play to, leaving out any that Core Audio still lists
    /// after they stopped being alive.
    private func refreshOutputs() -> [AudioDevice]? {
        let current = AudioDevice.all().filter { $0.isOutput && $0.isAlive }
        let kodo = KodoOutput.device()
        let kodoOutputChanged = kodo != kodoOutput
        var arrivals: [AudioDevice]?
        if kodoOutputChanged {
            kodoOutput = kodo
        }
        if current != outputs {
            let now = ContinuousClock.now
            let ids = Set(current.map(\.id))
            connectedAt = connectedAt.filter { ids.contains($0.key) }
            let connected = current.filter { output in !outputs.contains { $0.id == output.id } }
            for output in connected {
                connectedAt[output.id] = now
            }
            arrivals = connected
            outputs = current
            reportedLatencies = [:]
        }
        if kodoOutputChanged || arrivals != nil {
            listenToLevels()
        }
        return arrivals
    }

    /// The latency an output reports for itself, read once per connection.
    func reportedLatency(of output: AudioDevice) -> Double {
        guard !isPreview else {
            return 0
        }
        if let latency = reportedLatencies[output.id] {
            return latency
        }
        let latency = DeviceDetails(device: output).reportedLatency ?? 0
        reportedLatencies[output.id] = latency
        return latency
    }

    // MARK: - The Mac's output

    /// The device the Mac plays to, Kodo's own output included.
    var defaultOutput: AudioDevice? {
        guard let defaultOutputID else {
            return nil
        }
        return kodoOutput?.id == defaultOutputID ? kodoOutput : outputs.first { $0.id == defaultOutputID }
    }

    /// Switches the Mac to `output` on Kodo's own account, noting it so the switch doesn't
    /// come back as someone else's pick.
    func makeDefault(_ output: AudioDevice) throws {
        guard !isPreview else {
            defaultOutputID = output.id
            return
        }
        try output.makeDefaultOutput()
        defaultOutputID = output.id
        listenToLevels()
    }

    /// Follows every output's level while `watchesAll` is true, as while the menu shows
    /// them, and only the Mac output's otherwise.
    func setWatchesEveryLevel(_ watchesAll: Bool) {
        watchesEveryLevel = watchesAll
        listenToLevels()
    }

    /// Moves the level listeners to the outputs Kodo follows now: the Mac output, which the
    /// volume keys move, and every other output while ``setWatchesEveryLevel(_:)`` asks.
    private func listenToLevels() {
        var watched = Set([defaultOutputID].compactMap(\.self))
        if watchesEveryLevel {
            watched.formUnion(everyOutput.map(\.id))
        }
        levelListeners.listen(to: watched)
    }

    /// The outputs listed, plus Kodo's own.
    private var everyOutput: [AudioDevice] {
        outputs + [kodoOutput].compactMap(\.self)
    }

    private func levelChanged(on device: AudioObjectID) {
        guard device != defaultOutputID else {
            outputLevelChanged()
            return
        }
        guard let output = everyOutput.first(where: { $0.id == device }) else {
            return
        }
        guard let written = volumeWrites[device], isSettling(device) else {
            note(volume: output.hardwareVolume, muted: output.hardwareMute, of: device)
            return
        }
        note(volume: nil, muted: output.hardwareMute, of: device)
        settledReads[device]?.cancel()
        settledReads[device] = Task { [weak self] in
            try? await Task.sleep(until: written + Self.volumeSettleTime, clock: .continuous)
            guard let self, !Task.isCancelled else {
                return
            }
            settledReads[device] = nil
            levelChanged(on: device)
        }
    }

    // MARK: - Volume and mute

    /// The output's own volume, or Kodo's for one without. Nil while its own isn't read yet.
    func volume(of output: AudioDevice) -> Float? {
        output.hasOwnVolume ? hardwareVolumes[output.id] : store.settings.kodoVolumes[output.uid] ?? 1
    }

    func isMuted(_ output: AudioDevice) -> Bool {
        output.hasOwnMute ? hardwareMutes[output.id] == true : store.settings.kodoMutes.contains(output.uid)
    }

    /// The gain Kodo plays each speaker it turns up or down itself at, by UID. The others
    /// play at full level and their own volume does the rest.
    var kodoGains: [String: Float] {
        store.settings.kodoVolumes.reduce(into: [:]) { gains, entry in
            gains[entry.key] = store.settings.kodoMutes.contains(entry.key) ? 0 : entry.value
        }
    }

    func writeVolume(_ volume: Float, to output: AudioDevice) {
        guard output.hasOwnVolume else {
            if volume != self.volume(of: output) {
                setKodoLevel(of: output) { $0.kodoVolumes[output.uid] = volume }
            }
            return
        }
        hardwareVolumes[output.id] = volume
        guard !isPreview else {
            return
        }
        output.setHardwareVolume(volume)
        volumeWrites[output.id] = .now
    }

    func writeMute(_ muted: Bool, to output: AudioDevice) {
        guard output.hasOwnMute else {
            guard muted != isMuted(output) else {
                return
            }
            setKodoLevel(of: output) { settings in
                if muted {
                    settings.kodoMutes.insert(output.uid)
                } else {
                    settings.kodoMutes.remove(output.uid)
                }
            }
            return
        }
        hardwareMutes[output.id] = muted
        if !isPreview {
            output.setHardwareMute(muted)
        }
    }

    /// Changes Kodo's own level for a speaker. The first change starts Kodo capturing for it.
    private func setKodoLevel(of output: AudioDevice, _ change: (inout KodoSettings) -> Void) {
        let uid = output.uid
        var settings = store.settings
        let isNew = settings.kodoVolumes[uid] == nil
        settings.kodoVolumes[uid] = settings.kodoVolumes[uid] ?? 1
        change(&settings)
        store.settings = settings
        changed(isNew ? .engines : .mix)
        releases.schedule(uid) { [weak self] in
            self?.needsNothing(uid) ?? false
        } release: { [weak self] in
            self?.store.settings.kodoVolumes[uid] = nil
            self?.changed(.engines)
        }
    }

    private func needsNothing(_ uid: String) -> Bool {
        KodoSettings.isFullVolume(store.settings.kodoVolumes[uid] ?? 1) && !store.settings.kodoMutes.contains(uid)
    }

    /// An output's own volume and mute as Core Audio has them now, or as last set in previews.
    func readLevel(of output: AudioDevice) -> (volume: Float?, muted: Bool?) {
        isPreview ? (hardwareVolumes[output.id], hardwareMutes[output.id]) : (output.hardwareVolume, output.hardwareMute)
    }

    /// Takes a reading of an output's level without writing anything back.
    func note(volume: Float?, muted: Bool?, of output: AudioObjectID) {
        if let muted, hardwareMutes[output] != muted {
            hardwareMutes[output] = muted
        }
        if let volume, hardwareVolumes[output] != volume {
            hardwareVolumes[output] = volume
        }
    }

    /// Whether a speaker may still be echoing Kodo's last volume change back.
    func isSettling(_ id: AudioObjectID) -> Bool {
        volumeWrites[id].map { ContinuousClock.now - $0 < Self.volumeSettleTime } ?? false
    }

    func refreshHardwareLevels() {
        var volumes: [AudioObjectID: Float] = [:]
        var mutes: [AudioObjectID: Bool] = [:]
        for output in everyOutput {
            // Mid-drag a speaker still reports where the slider was a moment ago.
            volumes[output.id] = isSettling(output.id) ? hardwareVolumes[output.id] : output.hardwareVolume
            mutes[output.id] = output.hardwareMute
        }
        if volumes != hardwareVolumes {
            hardwareVolumes = volumes
        }
        if mutes != hardwareMutes {
            hardwareMutes = mutes
        }
    }
}
