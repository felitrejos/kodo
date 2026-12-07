import AudioToolbox
import CoreAudio
import Observation

/// The Mac's outputs as Core Audio reports them, which one the Mac plays to, and each one's
/// own volume and mute.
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
    var showsHiddenOutputs = false

    private let store: SettingsStore
    /// Fixed sample outputs, whose IDs mean nothing to Core Audio.
    private let isPreview: Bool
    /// Told when hiding or showing a speaker changes what the engines play.
    @ObservationIgnored var changed: (AudioChange) -> Void = { _ in }
    @ObservationIgnored private var reportedLatencies: [AudioObjectID: Double] = [:]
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
    @ObservationIgnored private var outputLevelChanged: () -> Void = {}

    init(store: SettingsStore) {
        self.store = store
        isPreview = false
        outputs = AudioDevice.all().filter(\.isOutput)
        kodoOutput = KodoOutput.device()
        levelListeners.changed = { [weak self] in self?.levelChanged(on: $0) }
    }

    /// Fixed outputs for previews and tests, at 60% except displays, which have no volume.
    init(preview outputs: [AudioDevice], defaultOutputID: AudioObjectID?, store: SettingsStore) {
        self.store = store
        isPreview = true
        self.outputs = outputs
        self.defaultOutputID = defaultOutputID
        let withVolume = outputs.filter { $0.transport != .display }
        hardwareVolumes = Dictionary(uniqueKeysWithValues: withVolume.map { ($0.id, Float(0.6)) })
        hardwareMutes = Dictionary(uniqueKeysWithValues: withVolume.map { ($0.id, false) })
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

    /// Outputs to list: everything connected, minus the ones you hid.
    var listedOutputs: [AudioDevice] {
        outputs.filter { showsHiddenOutputs || !isHidden($0) }
    }

    /// Outputs an app can be sent to.
    var routableOutputs: [AudioDevice] {
        outputs.filter { !isHidden($0) }
    }

    var hiddenOutputCount: Int {
        outputs.filter(isHidden).count
    }

    func isHidden(_ output: AudioDevice) -> Bool {
        store.settings.hiddenOutputs.contains(output.uid)
    }

    func setHidden(_ hidden: Bool, for output: AudioDevice) {
        if hidden {
            store.settings.hiddenOutputs.insert(output.uid)
        } else {
            store.settings.hiddenOutputs.remove(output.uid)
        }
        if hiddenOutputCount == 0 {
            showsHiddenOutputs = false
        }
        changed(.engines)
    }

    /// Reads the outputs and Kodo's own output again. Returns whether the outputs changed.
    func refreshOutputs() -> Bool {
        let current = AudioDevice.all().filter(\.isOutput)
        let kodo = KodoOutput.device()
        let kodoOutputChanged = kodo != kodoOutput
        let outputsChanged = current != outputs
        if kodoOutputChanged {
            kodoOutput = kodo
        }
        if outputsChanged {
            outputs = current
            reportedLatencies = [:]
        }
        if kodoOutputChanged || outputsChanged {
            listenToLevels()
        }
        return outputsChanged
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

    /// Reads which output the Mac plays to. Returns whether it moved.
    func refreshDefaultOutput() -> Bool {
        let id = AudioDevice.defaultOutputID
        guard id != defaultOutputID else {
            return false
        }
        defaultOutputID = id
        listenToLevels()
        return true
    }

    func makeDefault(_ output: AudioDevice) throws {
        try output.makeDefaultOutput()
        defaultOutputID = output.id
        listenToLevels()
    }

    /// Switches the Mac to `output` the way the Sound menu would, so the switch reaches Kodo
    /// like any other.
    func choose(_ output: AudioDevice) throws {
        guard !isPreview else {
            defaultOutputID = output.id
            return
        }
        try output.makeDefaultOutput()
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

    func writeVolume(_ volume: Float, to output: AudioDevice) {
        hardwareVolumes[output.id] = volume
        guard !isPreview else {
            return
        }
        output.setHardwareVolume(volume)
        volumeWrites[output.id] = .now
    }

    func writeMute(_ muted: Bool, to output: AudioDevice) {
        hardwareMutes[output.id] = muted
        if !isPreview {
            output.setHardwareMute(muted)
        }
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
