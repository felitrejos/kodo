import AppKit

/// The menu a right-click on the icon shows: the speaker groups, Sync, the mic's mute, adding
/// Kodo to the Sound menu, Settings and Quit.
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
        let groups = NSMenuItem(title: "Groups", action: nil, keyEquivalent: "")
        groups.submenu = groupsMenu()
        menu.addItem(groups)
        menu.addItem(item(model.rooms.isSyncEnabled ? "Turn Sync Off" : "Turn Sync On", #selector(toggleSync)))
        if model.microphone.input != nil {
            let mute = item(model.microphone.isMuted ? "Unmute Microphone" : "Mute Microphone", #selector(toggleMicrophone))
            if let shortcut = model.muteShortcut {
                (mute.keyEquivalent, mute.keyEquivalentModifierMask) = shortcut.keyEquivalent
            }
            menu.addItem(mute)
        }
        menu.addItem(.separator())
        if let title = soundMenuTitle {
            menu.addItem(item(title, #selector(installSoundMenu)))
        }
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(NSMenuItem(title: "Quit Kodo", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
    }

    private func groupsMenu() -> NSMenu {
        let menu = NSMenu()
        for group in model.rooms.groups {
            let choice = item(group.name, #selector(selectGroup))
            choice.representedObject = group.id
            choice.state = group.id == model.rooms.group.id ? .on : .off
            menu.addItem(choice)
        }
        menu.addItem(.separator())
        menu.addItem(item("New Group…", #selector(addGroup)))
        menu.addItem(item("Rename…", #selector(renameGroup)))
        menu.addItem(item("Delete “\(model.rooms.group.name)”", #selector(deleteGroup)))
        return menu
    }

    /// Offered whenever Kodo isn't in the Sound menu or its driver is out of date, whatever
    /// the answer at launch was.
    private var soundMenuTitle: String? {
        switch model.soundMenu.status {
        case .notInstalled: "Add Kodo to Sound Menu…"
        case .outdated: "Update Kodo in Sound Menu…"
        case .installed, .unavailable: nil
        }
    }

    /// The last group can't be deleted, a mic with no mute switch can't be muted, and the
    /// Sound menu can't change while it's changing.
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(deleteGroup): model.rooms.groups.count > 1
        case #selector(toggleMicrophone): model.microphone.canToggleMute
        case #selector(installSoundMenu): !model.soundMenu.isInstalling
        default: true
        }
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func selectGroup(_ item: NSMenuItem) {
        model.rooms.selectGroup(item.representedObject as! SpeakerGroup.ID)
    }

    @objc private func addGroup() {
        guard let name = askForName("New Group", button: "Create", name: "") else {
            return
        }
        model.rooms.addGroup(named: name)
    }

    @objc private func renameGroup() {
        guard let name = askForName("Rename Group", button: "Rename", name: model.rooms.group.name) else {
            return
        }
        model.rooms.renameGroup(to: name)
    }

    /// The name typed, or nil if you cancelled.
    private func askForName(_ title: String, button: String, name: String) -> String? {
        let field = NSTextField(string: name)
        field.placeholderString = "Group name"
        field.frame.size.width = 240
        let alert = NSAlert()
        alert.messageText = title
        alert.accessoryView = field
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
    }

    @objc private func deleteGroup() {
        model.rooms.deleteGroup()
    }

    @objc private func toggleSync() {
        model.rooms.setSyncOn(!model.rooms.isSyncEnabled)
    }

    @objc private func toggleMicrophone() {
        model.microphone.toggleMute()
    }

    @objc private func installSoundMenu() {
        model.soundMenu.install()
    }

    @objc private func openSettings() {
        opensSettings()
    }
}
