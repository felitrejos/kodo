import AppKit
import Carbon.HIToolbox
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ShortcutTests {
    private let m = UInt16(kVK_ANSI_M)

    @Test func aShortcutHoldsCommandOrControlAndOneMoreModifier() throws {
        #expect(Shortcut(event: try keyEvent("m", code: m)) == nil)
        #expect(Shortcut(event: try keyEvent("m", code: m, modifiers: .command)) == nil)
        #expect(Shortcut(event: try keyEvent("m", code: m, modifiers: .control)) == nil)
        #expect(Shortcut(event: try keyEvent("m", code: m, modifiers: [.option, .shift])) == nil)
        let shortcut = try #require(Shortcut(event: try keyEvent("m", code: m, modifiers: [.control, .option, .shift])))
        #expect(shortcut.keyCode == UInt32(kVK_ANSI_M))
        #expect(shortcut.carbonModifiers == UInt32(controlKey | optionKey | shiftKey))
        #expect(shortcut.description == "⌃⌥⇧M")
        #expect(shortcut.keyEquivalent.key == "m")
        #expect(shortcut.keyEquivalent.modifiers == [.control, .option, .shift])
    }

    @Test func theSpaceBarIsNamedAndKeysThatTypeNothingAreRefused() throws {
        let space = try #require(Shortcut(event: try keyEvent(" ", code: UInt16(kVK_Space), modifiers: [.command, .shift])))
        #expect(space.description == "⇧⌘Space")
        #expect(space.keyEquivalent.key == " ")
        #expect(Shortcut(event: try keyEvent("\u{F704}", code: UInt16(kVK_F1), modifiers: [.control, .option])) == nil)
        #expect(Shortcut(event: try keyEvent("\r", code: UInt16(kVK_Return), modifiers: [.control, .option])) == nil)
    }
}
