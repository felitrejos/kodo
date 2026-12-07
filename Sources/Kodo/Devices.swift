import AudioToolbox
import CoreAudio
import Observation

/// The Mac's outputs and inputs as Core Audio reports them, which ones the Mac plays to and
/// listens with, and each one's own volume and mute.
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
    private(set) var inputs: [AudioDevice]
    private(set) var defaultInputID: AudioObjectID?
    /// Each input's own mute switch, for the inputs that have one.
    private(set) var inputMutes: [AudioObjectID: Bool] = [:]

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
    /// The Mac input's mute switch, which Control Center and other apps can flip too.
    @ObservationIgnored private let inputMuteListener = AudioListeners(
        [AudioObjectID.address(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeInput)])
    @ObservationIgnored private var inputMuteChanged: () -> Void = {}

    init(store: SettingsStore) {
        self.store = store
        isPreview = false
        let devices = AudioDevice.all()
        outputs = devices.filter(\.isOutput)
        inputs = devices.filter(\.isInput)
        inputMutes = Self.mutes(of: inputs)
        kodoOutput = KodoOutput.device()
        levelListeners.changed = { [weak self] in self?.levelChanged(on: $0) }
        inputMuteListener.changed = { [weak self] in self?.inputMuteMoved(on: $0) }
    }

    /// Fixed outputs for previews and tests, at 60% except displays, which have no volume,
    /// and fixed inputs, each unmuted if it has a mute switch.
    init(
        preview outputs: [AudioDevice], defaultOutputID: AudioObjectID?,
        inputs: [AudioDevice] = [], mutableInputs: Set<AudioObjectID> = [], defaultInputID: AudioObjectID? = nil,
        store: SettingsStore
    ) {
        self.store = store
        isPreview = true
        self.outputs = outputs
        self.defaultOutputID = defaultOutputID
        self.inputs = inputs
        self.defaultInputID = defaultInputID
        inputMutes = Dictionary(uniqueKeysWithValues: mutableInputs.map { ($0, false) })
        let withVolume = outputs.filter { $0.transport != .display }
        hardwareVolumes = Dictionary(uniqueKeysWithValues: withVolume.map { ($0.id, Float(0.6)) })
        hardwareMutes = Dictionary(uniqueKeysWithValues: withVolume.map { ($0.id, false) })
    }

    /// Calls `devicesChanged` when devices come and go or the Mac's output moves,
    /// `outputLevelChanged` when the Mac output's volume or mute changes, `inputChanged` when
    /// the Mac's input moves, and `inputMuteChanged` when the Mac input's mute switch flips.
    func listen(
        devicesChanged: @escaping () -> Void,
        outputLevelChanged: @escaping () -> Void,
        inputChanged: @escaping () -> Void,
        inputMuteChanged: @escaping () -> Void
    ) {
        self.outputLevelChanged = outputLevelChanged
        self.inputMuteChanged = inputMuteChanged
        let handlers = [
            kAudioHardwarePropertyDevices: devicesChanged,
            kAudioHardwarePropertyDefaultOutputDevice: devicesChanged,
            kAudioHardwarePropertyDefaultInputDevice: inputChanged,
        ]
        for (selector, handler) in handlers {
            var address = AudioObjectID.address(selector)
            AudioObjectAddPropertyListenerBlock(.system, &address, .main) { _, _ in
                MainActor.assumeIsolated(handler)
            }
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

    /// Takes a speaker out of the menu, its group and app routes.
    func hide(_ output: AudioDevice) {
        store.settings.hiddenOutputs.insert(output.uid)
        changed(.engines)
    }

    /// Lists a hidden speaker again, back in its group and app routes.
    func show(_ output: AudioDevice) {
        store.settings.hiddenOutputs.remove(output.uid)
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

    // MARK: - The Mac's input

    var defaultInput: AudioDevice? {
        inputs.first { $0.id == defaultInputID }
    }

    /// Reads the inputs again. Returns whether they changed.
    func refreshInputs() -> Bool {
        let current = AudioDevice.all().filter(\.isInput)
        guard current != inputs else {
            return false
        }
        inputs = current
        inputMutes = Self.mutes(of: current)
        return true
    }

    /// Reads which input the Mac listens with. Returns whether it moved.
    func refreshDefaultInput() -> Bool {
        let id = AudioDevice.defaultInputID
        guard id != defaultInputID else {
            return false
        }
        moveInput(to: id)
        return true
    }

    /// Makes `input` the Mac's input, as the Sound settings would.
    func chooseInput(_ input: AudioDevice) throws {
        if !isPreview {
            try input.makeDefaultInput()
        }
        moveInput(to: input.id)
    }

    /// Follows the mute switch of the Mac's input, read fresh, since an input that wasn't the
    /// Mac's could flip unheard.
    private func moveInput(to id: AudioObjectID?) {
        defaultInputID = id
        guard !isPreview else {
            return
        }
        inputMuteListener.listen(to: Set([id].compactMap(\.self)))
        if let input = defaultInput {
            note(inputMuted: input.inputMute, of: input.id)
        }
    }

    func writeInputMute(_ muted: Bool, to input: AudioDevice) throws {
        if !isPreview {
            try input.setInputMute(muted)
        }
        inputMutes[input.id] = muted
    }

    /// Takes a reading of an input's mute switch.
    func note(inputMuted muted: Bool?, of input: AudioObjectID) {
        if inputMutes[input] != muted {
            inputMutes[input] = muted
        }
    }

    private func inputMuteMoved(on input: AudioObjectID) {
        note(inputMuted: inputs.first { $0.id == input }?.inputMute, of: input)
        inputMuteChanged()
    }

    private static func mutes(of inputs: [AudioDevice]) -> [AudioObjectID: Bool] {
        Dictionary(uniqueKeysWithValues: inputs.compactMap { input in input.inputMute.map { (input.id, $0) } })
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
