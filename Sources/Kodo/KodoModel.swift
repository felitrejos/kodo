import AppKit
import CoreAudio
import Observation
import ServiceManagement

/// Kodo as a whole: its parts, and what ties them together. The menu reads each part
/// directly; this carries changes from one part to the engines.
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

    /// Whether the menu is showing. While it's open Kodo follows every speaker's level.
    @ObservationIgnored private var isMenuOpen = false
    private(set) var launchesAtLogin = SMAppService.mainApp.status == .enabled
    private init(store: SettingsStore, devices: Devices, apps: [AudioApp], kodoOutputStatus: KodoOutput.Status) {
        self.store = store
        self.devices = devices
        problems = Problems()
        rooms = Rooms(store: store, devices: devices, problems: problems)
        mixer = Mixer(store: store, devices: devices, apps: apps)
        engines = Engines(devices: devices, rooms: rooms, mixer: mixer, problems: problems)
        alignment = Alignment(rooms: rooms, mixer: mixer, engines: engines, problems: problems)
        soundMenu = SoundMenuDriver(store: store, rooms: rooms, problems: problems, status: kodoOutputStatus)
    }

    /// Kodo on this Mac's audio, with the settings saved last time.
    convenience init() {
        let store = SettingsStore(defaults: .standard)
        self.init(store: store, devices: Devices(store: store), apps: [], kodoOutputStatus: KodoOutput.status)
        startUp()
    }

    /// Fixed sample data for designing the menu without touching any audio.
    /// Kodo's own output is there while its status says the driver is installed.
    convenience init(previewOutputs: [AudioDevice], apps: [AudioApp], settings: KodoSettings, defaultOutputID: AudioObjectID?, kodoOutputStatus: KodoOutput.Status = .unavailable) {
        self.init(previewOutputs: previewOutputs, apps: apps, store: SettingsStore(preview: settings), defaultOutputID: defaultOutputID, kodoOutputStatus: kodoOutputStatus)
    }

    /// Sample data sharing `store` with another model, as Kodo relaunched with other outputs
    /// connected.
    convenience init(previewOutputs: [AudioDevice], apps: [AudioApp], store: SettingsStore, defaultOutputID: AudioObjectID?, kodoOutputStatus: KodoOutput.Status = .unavailable) {
        let kodoOutput = [.installed, .outdated].contains(kodoOutputStatus) ? PreviewData.kodoOutput : nil
        let devices = Devices(preview: previewOutputs, kodoOutput: kodoOutput, defaultOutputID: defaultOutputID, store: store)
        self.init(store: store, devices: devices, apps: apps, kodoOutputStatus: kodoOutputStatus)
    }

    private func startUp() {
        rooms.startUp()
        let handle: (AudioChange) -> Void = { [weak self] in self?.handle($0) }
        devices.changed = handle
        rooms.changed = handle
        mixer.changed = handle
        engines.kodoEngineStopping = { [weak alignment] in alignment?.cancelCalibration() }
        engines.reconciled = { [weak alignment] in alignment?.followSyncEngine() }
        engines.couldNotPlayTogether = { [weak rooms] in rooms?.holdToLead(because: $0) }
        devices.listen(
            devicesChanged: { [weak self] in self?.devicesChanged() },
            outputLevelChanged: { [weak rooms] in rooms?.followOutputLevel() })
        refreshHardwareLevels()
        mixer.listenForProcessChanges()
        mixer.refresh()
        _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.rooms.leaveKodoOutput()
                self?.store.saveNow()
            }
        }
        engines.reconcile()
        rooms.rememberBalance()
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
            problems.show("Couldn't change Open at Login: \(error.localizedDescription)", about: .general)
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setMenuOpen(_ open: Bool) {
        guard open != isMenuOpen else {
            return
        }
        isMenuOpen = open
        devices.setWatchesEveryLevel(open)
        if open {
            mixer.refreshPlayback()
            refreshHardwareLevels()
            engines.checkForDropouts()
        }
    }

    private func handle(_ change: AudioChange) {
        switch change {
        case .engines: engines.reconcile()
        case .mix: engines.applyMix()
        }
    }

    // MARK: - Watching

    /// A speaker that reconnects gets a new object ID, which changes the needed setups, so
    /// the speakers playing together pick it up again with its saved volume and delay.
    private func devicesChanged() {
        let wasPlaying = rooms.outputsInSync == nil ? [] : rooms.playingSet
        let (arrivals, move) = devices.refresh()
        if arrivals != nil {
            engines.recordDepartures(from: wasPlaying)
        }
        // Restarting Core Audio for the driver moves the Mac's output by itself.
        if !soundMenu.isInstalling {
            if let move {
                rooms.defaultOutputMoved(move)
            }
            if let arrivals {
                rooms.followOutputs(arrivals: arrivals)
            }
        }
        refreshHardwareLevels()
        engines.reconcile()
        rooms.rememberBalance()
    }

    private func refreshHardwareLevels() {
        // In case the listener missed a key press.
        rooms.followOutputLevel()
        devices.refreshHardwareLevels()
    }
}
