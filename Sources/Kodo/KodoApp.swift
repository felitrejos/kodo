import AppIntents
import SwiftUI

@main
enum Entry {
    static func main() {
        if CommandLine.arguments.contains("--list-devices") {
            listDevices()
            return
        }
        if CommandLine.arguments.contains("--list-apps") {
            for app in AudioAppCatalog.scan().apps {
                print("\(app.isPlaying ? "▶︎" : " ")\(app.isRecording ? "●" : " ") \(app.name) — \(app.id), processes \(app.processes)")
            }
            return
        }
        // A second copy would capture the first one's output and feed it back, so leave.
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        guard !others.contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) else {
            return
        }
        KodoApp.main()
    }

    /// A quick look at what Kodo sees, without touching any audio.
    private static func listDevices() {
        for device in AudioDevice.all() {
            let roles = [device.isOutput ? "output" : nil, device.isInput ? "input" : nil].compactMap(\.self)
            let volume = device.hardwareVolume.map { " volume \(Int($0 * 100))%" } ?? ""
            print("\(device.name) [\(device.transport)] \(roles.joined(separator: "+")) @ \(Int(device.nominalSampleRate)) Hz\(volume) — \(device.uid)")
        }
        if let microphone = AudioDevice.calibrationMicrophone() {
            print("Calibration microphone: \(microphone.name)")
        }
    }
}

struct KodoApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Settings {
            SettingsView(model: delegate.model)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = KodoModel()
    private var menuBar: MenuBarController?
    private var muteHotKey: MuteHotKey?

    /// Shortcuts can launch Kodo to apply a scene, so its intents find the model from the start.
    override init() {
        super.init()
        let model = model
        AppDependencyManager.shared.add(dependency: model)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        followScenesInShortcuts()
        menuBar = MenuBarController(model: model)
        muteHotKey = MuteHotKey(model: model)
        model.soundMenu.failed = { SoundMenuPrompt.showFailure($0) }
        SoundMenuPrompt.askIfNeeded(model.soundMenu)
    }

    /// Spotlight and Siri offer Apply Scene once for each scene, so they hear of every
    /// scene saved, renamed or deleted.
    private func followScenesInShortcuts() {
        Task { [model] in
            var known: [SavedScene]?
            for await scenes in Observations({ model.scenes.scenes }) where scenes != known {
                KodoShortcuts.updateAppShortcutParameters()
                known = scenes
            }
        }
    }

    /// The Speaker Sync control in Control Center switches Sync with a `kodo://` link.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if let on = SyncControlState.requestedSync(in: url) {
                model.rooms.setSyncOn(on)
            }
        }
    }
}
