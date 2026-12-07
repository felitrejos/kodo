import AppKit
import SwiftUI

/// Kodo's icon in the menu bar: a click opens the panel, a right-click or Control-click its
/// menu. The panel's SwiftUI view exists only while it shows, so a closed menu costs nothing.
@MainActor
final class MenuBarController: NSObject {
    private let model: KodoModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel = Panel()
    private let iconMenu: IconMenu
    private var host: NSView?
    /// Close the panel on a click anywhere else, as a menu would: in another app, or in
    /// another of Kodo's windows.
    private var monitors: [Any] = []
    /// Close the panel when you switch to another app or Space.
    private var leaveObservers: [NSObjectProtocol] = []

    init(model: KodoModel) {
        self.model = model
        iconMenu = IconMenu(model: model)
        super.init()
        let button = item.button!
        button.setAccessibilityLabel("Kodo")
        button.setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Show Menu") { [weak self] in
            self?.showMenu(nil)
            return true
        }])
        button.target = self
        button.action = #selector(clicked)
        if #available(macOS 27, *) {
            item.expandedInterfaceDelegate = self
            button.sendAction(on: .rightMouseUp)
        } else {
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        panel.closes = { [weak self] in self?.close() }
        panel.opensSettings = { [weak self] in self?.openSettings() }
        iconMenu.opensSettings = { [weak self] in self?.openSettings() }
        Task { [rooms = model.rooms, microphone = model.microphone] in
            var shown: NSImage?
            for await (image, micMuted) in Observations({
                (MenuBarIcon.image(rooms.menuBarStyle, micMuted: microphone.isMuted), microphone.isMuted)
            }) where image !== shown {
                button.image = image
                button.setAccessibilityValue(micMuted ? "Microphone muted" : nil)
                shown = image
            }
        }
    }

    @objc private func clicked() {
        guard let event = NSApp.currentEvent, event.window == item.button?.window,
            event.type == .rightMouseUp || event.modifierFlags.contains(.control)
        else {
            return host == nil ? open() : close()
        }
        showMenu(event)
    }

    /// Pops the menu for a click, or, from VoiceOver, hangs it from the icon as a menu bar
    /// menu would.
    private func showMenu(_ event: NSEvent?) {
        close()
        guard let event else {
            item.menu = iconMenu.menu
            item.button?.performClick(nil)
            item.menu = nil
            return
        }
        NSMenu.popUpContextMenu(iconMenu.menu, with: event, for: item.button!)
    }

    private func openSettings() {
        close()
        NSApp.activate()
        EnvironmentValues().openSettings()
        // An agent app's Settings window opens behind the front app unless it's ordered front.
        Task {
            NSApp.windows.first { $0.identifier?.rawValue == "com_apple_SwiftUI_Settings_window" }?.orderFrontRegardless()
        }
    }

    private func open() {
        guard let icon = item.button?.window, let screen = icon.screen else {
            if #available(macOS 27, *) {
                item.expandedInterfaceSession?.cancel()
            }
            return
        }
        model.setMenuOpen(true)
        let height = min(Design.maxPanelHeight, screen.visibleFrame.height * Design.maxPanelScreenShare)
        let host = NSHostingView(rootView: PanelView(height: height) { MenuContent(model: model) })
        host.sizingOptions = []
        panel.contentView = host
        self.host = host
        panel.place(below: icon.frame, height: height, on: screen)
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.animate(.easeOut(duration: 0.18)) {
            panel.animator().alphaValue = 1
        }
        if #unavailable(macOS 27) {
            item.button?.highlight(true)
        }
        watchForLeaving()
    }

    private func watchForLeaving() {
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                guard let self, !iconTakesClick else {
                    return
                }
                close()
            },
            NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                if let self, let window = event.window, !belongsToPanel(window) {
                    close()
                }
                return event
            },
        ].compactMap(\.self)
        let workspace = NSWorkspace.shared.notificationCenter
        leaveObservers = [
            workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated {
                    if app?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                        self?.close()
                    }
                }
            },
            workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.close()
                }
            },
        ]
    }

    /// The panel, its popovers and the icon, whose own click toggles the panel.
    private func belongsToPanel(_ window: NSWindow) -> Bool {
        window == panel || window.parent == panel || window == item.button?.window
    }

    /// A click on the icon toggles the panel itself, so the click monitor leaves it alone.
    private var iconTakesClick: Bool {
        guard item.button?.window?.frame.contains(NSEvent.mouseLocation) == true else {
            return false
        }
        if #available(macOS 27, *) {
            return item.expandedInterfaceSession == nil
        }
        return true
    }

    private func close() {
        guard host != nil else {
            return
        }
        if #available(macOS 27, *), let session = item.expandedInterfaceSession {
            session.cancel()
        } else {
            hide(animated: true)
        }
    }

    private func hide(animated: Bool) {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        leaveObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        leaveObservers = []
        host = nil
        model.setMenuOpen(false)
        if #unavailable(macOS 27) {
            item.button?.highlight(false)
        }
        guard animated else {
            return remove()
        }
        NSAnimationContext.animate(.easeIn(duration: 0.12)) {
            panel.animator().alphaValue = 0
            panel.childWindows?.forEach { $0.animator().alphaValue = 0 }
        } completion: { [weak self] in
            if self?.host == nil {
                self?.remove()
            }
        }
    }

    private func remove() {
        panel.orderOut(nil)
        panel.contentView = nil
    }
}

@available(macOS 27, *)
extension MenuBarController: @MainActor NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) {
        host == nil ? open() : session.cancel()
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        hide(animated: animated)
    }
}
