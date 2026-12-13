import AppKit

/// The menu a right-click on the icon shows: Open at Login, hidden speakers and apps to bring
/// back, Kodo's entry in the Sound menu, and Quit. It's built again each time it opens, so it
/// always matches the model.
@MainActor
final class IconMenu: NSObject, NSMenuDelegate, NSMenuItemValidation {
    let menu = NSMenu()

    private let model: KodoModel

    init(model: KodoModel) {
        self.model = model
        super.init()
        menu.delegate = self
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let openAtLogin = item("Open at Login", #selector(toggleOpenAtLogin))
        openAtLogin.state = model.launchesAtLogin ? .on : .off
        menu.addItem(openAtLogin)
        if let hidden = hiddenMenu {
            let showHidden = NSMenuItem(title: "Show Hidden", action: nil, keyEquivalent: "")
            showHidden.submenu = hidden
            menu.addItem(showHidden)
        }
        let soundMenuItems = soundMenuItems
        if !soundMenuItems.isEmpty {
            menu.addItem(.separator())
            soundMenuItems.forEach(menu.addItem)
        }
        menu.addItem(.separator())
        menu.addItem(.quitKodo)
    }

    /// Hidden speakers, then hidden apps; choosing one lists it again.
    private var hiddenMenu: NSMenu? {
        let outputs = model.devices.hiddenOutputs.map { output in
            item(output.name, #selector(showOutput), represents: output)
        }
        let apps = model.mixer.hiddenApps.map { app in
            item(app.name, #selector(showApp), represents: app.id)
        }
        guard !outputs.isEmpty || !apps.isEmpty else {
            return nil
        }
        let menu = NSMenu()
        menu.items = outputs + apps
        return menu
    }

    private var soundMenuItems: [NSMenuItem] {
        switch model.soundMenu.status {
        case .notInstalled: [item("Add Kodo to Sound Menu…", #selector(installSoundMenu))]
        case .outdated: [item("Update Kodo in Sound Menu…", #selector(installSoundMenu)), removeSoundMenuItem]
        case .installed: [removeSoundMenuItem]
        case .unavailable: []
        }
    }

    private var removeSoundMenuItem: NSMenuItem {
        item("Remove Kodo from Sound Menu…", #selector(removeSoundMenu))
    }

    /// The Sound menu can't change while it's changing.
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(installSoundMenu), #selector(removeSoundMenu): !model.soundMenu.isInstalling
        default: true
        }
    }

    private func item(_ title: String, _ action: Selector, represents object: Any? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = object
        return item
    }

    @objc private func toggleOpenAtLogin() {
        model.setLaunchesAtLogin(!model.launchesAtLogin)
    }

    @objc private func showOutput(_ item: NSMenuItem) {
        model.rooms.show(item.representedObject as! AudioDevice)
    }

    @objc private func showApp(_ item: NSMenuItem) {
        model.mixer.show(appID: item.representedObject as! String)
    }

    @objc private func installSoundMenu() {
        model.soundMenu.install()
    }

    @objc private func removeSoundMenu() {
        model.soundMenu.remove()
    }
}

extension NSMenuItem {
    static var quitKodo: NSMenuItem {
        NSMenuItem(title: "Quit Kodo", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }
}
