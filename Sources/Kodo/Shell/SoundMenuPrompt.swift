import AppKit

/// Asks at launch, until you answer, whether to update Kodo in the Sound menu when this copy
/// of Kodo carries a newer driver. Also says when a change fails, since it may have been
/// asked for here or from the icon's menu, far from the panel.
@MainActor
enum SoundMenuPrompt {
    static func askIfNeeded(_ soundMenu: SoundMenuDriver) {
        onRunLoop { ask(soundMenu) }
    }

    static func showFailure(_ message: String) {
        onRunLoop { _ = show("Couldn't change Kodo in the Sound menu", message, buttons: ["OK"]) }
    }

    private static func ask(_ soundMenu: SoundMenuDriver) {
        guard soundMenu.offersUpdate else {
            return
        }
        let answer = show("Update Kodo in your Sound menu?", "This version of Kodo comes with a newer Sound menu driver. Kodo asks for your password, then restarts.", buttons: ["Update", "Not Now"])
        soundMenu.skipUpdate()
        if answer == .alertFirstButtonReturn {
            soundMenu.install()
        }
    }

    /// A modal alert run inside a main-queue job, as a Task would run it, stalls every other
    /// main-queue job until it's dismissed; from a run loop callout it doesn't.
    private static func onRunLoop(_ work: @escaping @MainActor () -> Void) {
        RunLoop.main.perform { MainActor.assumeIsolated(work) }
    }

    /// Floats above the front app: Kodo has no windows of its own to come forward with, and
    /// macOS may not let it become the active app.
    private static func show(_ title: String, _ message: String, buttons: [String]) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        for button in buttons {
            alert.addButton(withTitle: button)
        }
        alert.window.level = .floating
        NSApp.activate()
        return alert.runModal()
    }
}
