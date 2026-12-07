import AppKit
import SwiftUI
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct PanelTests {
    @Test func escapeInTheMenuAsksToClose() throws {
        let panel = Panel()
        var closed = false
        panel.closes = { closed = true }
        let host = NSHostingView(rootView: Text("Kodo"))
        panel.contentView = host
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(host)
        panel.sendEvent(try key("\u{1b}", [], keyCode: 53))
        panel.orderOut(nil)
        #expect(closed)
    }

    @Test func commandCommaAsksForSettingsAndOtherKeysPassThrough() throws {
        let panel = Panel()
        var opened = 0
        panel.opensSettings = { opened += 1 }
        #expect(panel.performKeyEquivalent(with: try key(",", .command)))
        #expect(!panel.performKeyEquivalent(with: try key(",", [.command, .shift])))
        #expect(!panel.performKeyEquivalent(with: try key("w", .command)))
        #expect(opened == 1)
    }

    private func key(_ characters: String, _ modifiers: NSEvent.ModifierFlags, keyCode: UInt16 = 0) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
            context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
        ))
    }
}
