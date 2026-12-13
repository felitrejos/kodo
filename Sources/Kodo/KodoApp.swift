import AppKit

@main
enum Entry {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--list-devices") {
            listDevices()
            return
        }
        if CommandLine.arguments.contains("--list-apps") {
            for app in AudioAppCatalog.scan().apps {
                print("\(app.isPlaying ? "▶︎" : " ") \(app.name) — \(app.id), processes \(app.processes)")
            }
            return
        }
        // A second copy would capture the first one's output and feed it back, so leave.
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        guard !others.contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) else {
            return
        }
        let delegate = AppDelegate()
        NSApplication.shared.delegate = delegate
        withExtendedLifetime(delegate) {
            NSApplication.shared.run()
        }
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

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = KodoModel()
    private var menuBar: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.mainMenu
        menuBar = MenuBarController(model: model)
        model.soundMenu.failed = { SoundMenuPrompt.showFailure($0) }
        SoundMenuPrompt.askIfNeeded(model.soundMenu)
    }

    /// Never shown, since Kodo has no Dock icon; it's what answers ⌘Q while the panel is open.
    private static var mainMenu: NSMenu {
        let appMenu = NSMenu()
        appMenu.addItem(.quitKodo)
        let appItem = NSMenuItem()
        appItem.submenu = appMenu
        let menu = NSMenu()
        menu.addItem(appItem)
        return menu
    }
}
