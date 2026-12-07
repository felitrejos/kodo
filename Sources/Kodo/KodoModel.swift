import AppKit
import CoreAudio
import Observation
import ServiceManagement
import WidgetKit

/// Kodo as a whole: its parts, and what ties them together. The menu reads each part
/// directly; this carries changes from one part to the engines and Control Center.
@MainActor
@Observable
final class KodoModel {
    private let store: SettingsStore
    let problems: Problems
    let devices: Devices
    let rooms: Rooms
    let mixer: Mixer
    let engines: Engines
    let alignment: Alignment
    let soundMenu: SoundMenuDriver
    let microphone: Microphone
    let priority: Priority
    let scenes: Scenes

    /// Whether the menu is showing. While it's open Kodo follows every speaker's level.
    @ObservationIgnored private var isMenuOpen = false
    private(set) var launchesAtLogin = SMAppService.mainApp.status == .enabled

    @ObservationIgnored private var publishedControlState: SyncControlState?
    private init(store: SettingsStore, devices: Devices, apps: [AudioApp], kodoOutputStatus: KodoOutput.Status) {
        self.store = store
        self.devices = devices
        problems = Problems()
        rooms = Rooms(store: store, devices: devices, problems: problems)
        mixer = Mixer(store: store, devices: devices, apps: apps)
        engines = Engines(devices: devices, rooms: rooms, mixer: mixer, problems: problems)
        alignment = Alignment(rooms: rooms, mixer: mixer, engines: engines, problems: problems)
        soundMenu = SoundMenuDriver(store: store, rooms: rooms, problems: problems, status: kodoOutputStatus)
        microphone = Microphone(devices: devices, problems: problems)
        priority = Priority(store: store, devices: devices, rooms: rooms, soundMenu: soundMenu, microphone: microphone)
        scenes = Scenes(store: store, rooms: rooms, mixer: mixer, devices: devices, microphone: microphone)
    }

    /// Kodo on this Mac's audio, with the settings saved last time.
    convenience init() {
        let store = SettingsStore(defaults: .standard)
        self.init(store: store, devices: Devices(store: store), apps: [], kodoOutputStatus: KodoOutput.status)
        startUp()
    }

    /// Fixed sample data for designing the menu without touching any audio.
    convenience init(
        previewOutputs: [AudioDevice], inputs: [AudioDevice] = [], mutableInputs: Set<AudioObjectID> = [],
        apps: [AudioApp], settings: KodoSettings, isSyncOn: Bool, defaultOutputID: AudioObjectID?,
        defaultInputID: AudioObjectID? = nil, kodoOutputStatus: KodoOutput.Status = .unavailable
    ) {
        var settings = settings
        settings.syncEnabled = isSyncOn
        let store = SettingsStore(preview: settings)
        let devices = Devices(
            preview: previewOutputs, defaultOutputID: defaultOutputID,
            inputs: inputs, mutableInputs: mutableInputs, defaultInputID: defaultInputID, store: store)
        self.init(store: store, devices: devices, apps: apps, kodoOutputStatus: kodoOutputStatus)
    }

    private func startUp() {
        rooms.startUp(selectsKodoOutput: SoundMenuDriver.takeSelectsAtLaunch())
        let handle: (AudioChange) -> Void = { [weak self] in self?.handle($0) }
        devices.changed = handle
        rooms.changed = handle
        mixer.changed = handle
        engines.kodoEngineStopping = { [weak alignment] in alignment?.cancelCalibration() }
        engines.reconciled = { [weak alignment] in alignment?.followSyncEngine() }
        devices.listen(
            devicesChanged: { [weak self] in self?.devicesChanged() },
            outputLevelChanged: { [weak rooms] in rooms?.followOutputLevel() },
            inputChanged: { [weak self] in self?.refreshDefaultInput() },
            inputMuteChanged: { [weak microphone] in microphone?.followInputMute() })
        refreshDefaultOutput()
        _ = devices.refreshDefaultInput()
        microphone.followInputMute()
        priority.learnDevices()
        mixer.listenForProcessChanges()
        mixer.refresh()
        _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.rooms.leaveKodoOutput()
                // Nothing plays once Kodo quits; Sync picks up again at the next launch.
                self?.publishControlState(isOn: false)
                self?.store.saveNow()
            }
        }
        engines.reconcile()
        rooms.rememberBalance()
        publishControlState()
    }

    func setLaunchesAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            problems.clear()
        } catch {
            problems.show("Couldn't change Open at Login: \(error.localizedDescription)")
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    var muteShortcut: Shortcut? {
        store.settings.muteShortcut
    }

    func setMuteShortcut(_ shortcut: Shortcut?) {
        store.settings.muteShortcut = shortcut
    }

    /// While Settings records a new mute shortcut, the old one lets go of its keys.
    var isRecordingShortcut = false

    func setMenuOpen(_ open: Bool) {
        guard open != isMenuOpen else {
            return
        }
        isMenuOpen = open
        devices.setWatchesEveryLevel(open)
        if open {
            mixer.refreshActivity()
            refreshHardwareLevels()
            engines.checkForDropouts()
        }
    }

    private func handle(_ change: AudioChange) {
        switch change {
        case .engines: engines.reconcile()
        case .mix: engines.applyMix()
        case .syncState: publishControlState()
        }
    }

    /// Tells the Speaker Sync control in Control Center whether Sync is on, and for which group.
    private func publishControlState(isOn: Bool? = nil) {
        let state = SyncControlState(isOn: isOn ?? rooms.isSyncEnabled, groupName: rooms.group.name)
        guard state != publishedControlState else {
            return
        }
        publishedControlState = state
        state.write()
        ControlCenter.shared.reloadControls(ofKind: SyncControlState.kind)
    }

    // MARK: - Watching

    /// A speaker that reconnects gets a new object ID, which changes the needed setups, so
    /// the group picks it up again with its saved volume and delay.
    private func devicesChanged() {
        let wasPlaying = rooms.isSyncPlaying ? Set(rooms.activeOutputs.map(\.uid)) : []
        let outputUIDs = Set(devices.outputs.map(\.uid))
        let inputUIDs = Set(devices.inputs.map(\.uid))
        if devices.refreshOutputs() {
            engines.recordDepartures(from: wasPlaying)
        }
        // The Mac can switch to a mic before announcing it as connected, so a new list may
        // complete a switch already heard.
        if devices.refreshInputs() {
            _ = devices.refreshDefaultInput()
            microphone.inputMoved()
        }
        // Before the Mac's output is read again, which may turn Sync off.
        priority.devicesConnectedOrLeft(
            outputs: Set(devices.outputs.map(\.uid)) != outputUIDs,
            inputs: Set(devices.inputs.map(\.uid)) != inputUIDs)
        refreshDefaultOutput()
        engines.reconcile()
        rooms.rememberBalance()
    }

    private func refreshDefaultInput() {
        if devices.refreshDefaultInput() {
            microphone.inputMoved()
        }
    }

    private func refreshDefaultOutput() {
        // Restarting Core Audio for the driver moves the Mac's output by itself.
        if devices.refreshDefaultOutput(), !soundMenu.isInstalling {
            rooms.defaultOutputMoved()
        }
        refreshHardwareLevels()
    }

    private func refreshHardwareLevels() {
        // In case the listener missed a key press.
        rooms.followOutputLevel()
        devices.refreshHardwareLevels()
    }
}
