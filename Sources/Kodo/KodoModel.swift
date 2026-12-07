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

    /// Whether the menu is showing. While it's closed nothing animates and Kodo looks in on
    /// apps less often, since there's nothing to show.
    private(set) var isMenuOpen = false
    private(set) var launchesAtLogin = SMAppService.mainApp.status == .enabled

    @ObservationIgnored private var appWatchTask: Task<Void, Never>?
    @ObservationIgnored private var publishedControlState: SyncControlState?
    private let isPreview: Bool

    private init(store: SettingsStore, devices: Devices, apps: [AudioApp], kodoOutputStatus: KodoOutput.Status, isPreview: Bool) {
        self.isPreview = isPreview
        self.store = store
        self.devices = devices
        problems = Problems()
        rooms = Rooms(store: store, devices: devices, problems: problems)
        mixer = Mixer(store: store, devices: devices, apps: apps)
        engines = Engines(devices: devices, rooms: rooms, mixer: mixer, problems: problems)
        alignment = Alignment(store: store, rooms: rooms, mixer: mixer, engines: engines, problems: problems)
        soundMenu = SoundMenuDriver(store: store, rooms: rooms, problems: problems, status: kodoOutputStatus)
    }

    /// Kodo on this Mac's audio, with the settings saved last time.
    convenience init() {
        let store = SettingsStore(defaults: .standard)
        self.init(store: store, devices: Devices(store: store), apps: [], kodoOutputStatus: KodoOutput.status, isPreview: false)
        startUp()
    }

    /// Fixed sample data for designing the menu without touching any audio.
    convenience init(previewOutputs: [AudioDevice], apps: [AudioApp], settings: KodoSettings, isSyncOn: Bool, defaultOutputID: AudioObjectID?, kodoOutputStatus: KodoOutput.Status = .unavailable) {
        var settings = settings
        settings.syncEnabled = isSyncOn
        let store = SettingsStore(preview: settings)
        let devices = Devices(preview: previewOutputs, defaultOutputID: defaultOutputID, store: store)
        self.init(store: store, devices: devices, apps: apps, kodoOutputStatus: kodoOutputStatus, isPreview: true)
    }

    private func startUp() {
        rooms.startUp(selectsKodoOutput: SoundMenuDriver.takeSelectsAtLaunch())
        let handle: (AudioChange) -> Void = { [weak self] in self?.handle($0) }
        devices.changed = handle
        rooms.changed = handle
        mixer.changed = handle
        engines.kodoEngineStopping = { [weak alignment] in alignment?.cancelCalibration() }
        devices.listen(
            devicesChanged: { [weak self] in self?.devicesChanged() },
            outputLevelChanged: { [weak rooms] in rooms?.followOutputLevel() })
        refreshDefaultOutput()
        mixer.refresh()
        mixer.listenForProcessChanges()
        _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.rooms.leaveKodoOutput()
                // Nothing plays once Kodo quits; Sync picks up again at the next launch.
                self?.publishControlState(isOn: false)
                self?.store.saveNow()
            }
        }
        watchApps()
        engines.reconcile()
        rooms.rememberBalance()
        alignment.scheduleSyncChecks()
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

    func setMenuOpen(_ open: Bool) {
        guard open != isMenuOpen, !isPreview else {
            return
        }
        isMenuOpen = open
        if open {
            mixer.refresh()
            refreshHardwareLevels()
        }
        watchApps()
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

    /// Apps starting and stopping playback come without a notification worth trusting, so
    /// Kodo looks: every second while the menu shows them, every few seconds otherwise.
    /// Processes coming and going don't wait for that; the mixer's listener catches them.
    private func watchApps() {
        appWatchTask?.cancel()
        let interval: Duration = isMenuOpen ? .seconds(1) : .seconds(5)
        appWatchTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard let self, !Task.isCancelled else {
                    return
                }
                mixer.refresh()
                engines.checkForDropouts()
                if isMenuOpen {
                    // The sliders follow changes made in Control Center. With the menu
                    // closed nothing shows them, and opening it reads them fresh.
                    refreshHardwareLevels()
                }
            }
        }
    }

    /// A speaker that reconnects gets a new object ID, which changes the needed setups, so
    /// the group picks it up again with its saved volume and delay.
    private func devicesChanged() {
        let wasPlaying = rooms.isSyncPlaying ? Set(rooms.activeOutputs.map(\.uid)) : []
        if devices.refreshOutputs() {
            engines.recordDepartures(from: wasPlaying)
        }
        refreshDefaultOutput()
        engines.reconcile()
        rooms.rememberBalance()
    }

    private func refreshDefaultOutput() {
        // Restarting Core Audio for the driver moves the Mac's output by itself.
        if devices.refreshDefaultOutput(), !soundMenu.isInstalling {
            rooms.defaultOutputMoved()
        }
        refreshHardwareLevels()
        devices.listenToOutputLevel()
    }

    private func refreshHardwareLevels() {
        // In case the listener missed a key press.
        rooms.followOutputLevel()
        devices.refreshHardwareLevels()
    }
}
