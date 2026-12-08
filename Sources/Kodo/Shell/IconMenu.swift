import AppKit

/// The menu a right-click on the icon shows: adding Kodo to the Sound menu, Settings and Quit.
/// It's built again each time it opens, so it always matches the model.
@MainActor
final class IconMenu: NSObject, NSMenuDelegate, NSMenuItemValidation {
    let menu = NSMenu()
    /// Told when Settings is chosen.
    var opensSettings: () -> Void = {}

    private let model: KodoModel

    init(model: KodoModel) {
        self.model = model
        super.init()
        menu.delegate = self
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let title = soundMenuTitle {
            menu.addItem(item(title, #selector(installSoundMenu)))
        }
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(NSMenuItem(title: "Quit Kodo", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
    }

    /// Offered whenever Kodo isn't in the Sound menu or its driver is out of date.
    private var soundMenuTitle: String? {
        switch model.soundMenu.status {
        case .notInstalled: "Add Kodo to Sound Menu…"
        case .outdated: "Update Kodo in Sound Menu…"
        case .installed, .unavailable: nil
        }
    }

    /// The Sound menu can't change while it's changing.
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(installSoundMenu): !model.soundMenu.isInstalling
        default: true
        }
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func installSoundMenu() {
        model.soundMenu.install()
    }

    @objc private func openSettings() {
        opensSettings()
    }
}
