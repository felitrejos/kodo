import AppKit
import Testing

/// The keys the panel tests press.
enum Key {
    case down, right, `return`, escape

    var characters: String {
        switch self {
        case .down: "\u{F701}"
        case .right: "\u{F703}"
        case .return: "\r"
        case .escape: "\u{1B}"
        }
    }

    var code: UInt16 {
        switch self {
        case .down: 125
        case .right: 124
        case .return: 36
        case .escape: 53
        }
    }
}

/// A key-down event, as if typed.
func keyEvent(_ characters: String, code: UInt16 = 0, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
    try #require(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
        context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
}

extension NSWindow {
    /// Sends a key press to the window, as if typed while it's key.
    func press(_ key: Key) throws {
        sendEvent(try keyEvent(key.characters, code: key.code))
    }
}
