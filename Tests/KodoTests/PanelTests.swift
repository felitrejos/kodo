import AppKit
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct PanelTests {
    @Test func commandCommaAsksForSettingsAndOtherKeysPassThrough() throws {
        let panel = Panel()
        var opened = 0
        panel.opensSettings = { opened += 1 }
        #expect(panel.performKeyEquivalent(with: try keyEvent(",", modifiers: .command)))
        #expect(!panel.performKeyEquivalent(with: try keyEvent(",", modifiers: [.command, .shift])))
        #expect(!panel.performKeyEquivalent(with: try keyEvent("w", modifiers: .command)))
        #expect(opened == 1)
    }
}
