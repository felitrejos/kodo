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
    /// keys and Control Center: read once a second while the menu is open, and kept current
    /// for the Mac's output by a listener.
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
    /// Listens to the Mac output's volume and mute, so the group follows the keys at once.
    @ObservationIgnored private var outputLevelListener: (device: AudioObjectID, block: AudioObjectPropertyListenerBlock)?
    @ObservationIgnored private var outputLevelChanged: () -> Void = {}

    init(store: SettingsStore) {
        self.store = store
        isPreview = false
        outputs = AudioDevice.all().filter(\.isOutput)
        kodoOutput = KodoOutput.device()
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
        if kodo != kodoOutput {
            kodoOutput = kodo
        }
        guard current != outputs else {
            return false
        }
        outputs = current
        reportedLatencies = [:]
        return true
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
        return true
    }

    func makeDefault(_ output: AudioDevice) throws {
        try output.makeDefaultOutput()
        defaultOutputID = output.id
        listenToOutputLevel()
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

    /// Watches the Mac output's own volume and mute, moving the watch when the output changes.
    func listenToOutputLevel() {
        guard outputLevelListener?.device != defaultOutputID else {
            return
        }
        let selectors = [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute]
        if let previous = outputLevelListener {
            for selector in selectors {
                var address = AudioObjectID.address(selector, scope: kAudioObjectPropertyScopeOutput)
                AudioObjectRemovePropertyListenerBlock(previous.device, &address, .main, previous.block)
            }
            outputLevelListener = nil
        }
        guard let device = defaultOutputID else {
            return
        }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.outputLevelChanged()
            }
        }
        for selector in selectors {
            var address = AudioObjectID.address(selector, scope: kAudioObjectPropertyScopeOutput)
            AudioObjectAddPropertyListenerBlock(device, &address, .main, block)
        }
        outputLevelListener = (device, block)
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
        for output in outputs + [kodoOutput].compactMap(\.self) {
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
