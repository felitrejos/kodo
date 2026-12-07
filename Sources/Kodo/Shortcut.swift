import AppKit
import Carbon.HIToolbox

/// A key combination for a global shortcut, kept the way Carbon's hot keys take it. Another
/// app's shortcut can't be told apart: macOS takes the same combination from every app.
struct Shortcut: Codable, Equatable, CustomStringConvertible {
    let keyCode: UInt32
    let carbonModifiers: UInt32
    /// The key as typed, like "M" or "Space", to show the shortcut.
    let key: String

    private static let modifiers: [(flag: NSEvent.ModifierFlags, carbon: Int, symbol: String)] = [
        (.control, controlKey, "⌃"), (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘"),
    ]

    /// The combination `event` types, if it's one a global shortcut can take: a letter, digit,
    /// symbol or Space, held with ⌘ or ⌃ and one more modifier. With fewer it would take keys
    /// every app uses, like ⌘C or ⌃A, and macOS ignores shortcuts held with only ⌥ or ⌥⇧.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection([.control, .option, .shift, .command])
        let held = Self.modifiers.filter { flags.contains($0.flag) }
        guard
            held.count >= 2,
            !flags.isDisjoint(with: [.control, .command]),
            let typed = event.charactersIgnoringModifiers,
            let key = Self.name(of: typed)
        else {
            return nil
        }
        keyCode = UInt32(event.keyCode)
        carbonModifiers = held.reduce(0) { $0 | UInt32($1.carbon) }
        self.key = key
    }

    /// Like "⌃⌥M", in the order macOS menus show modifiers.
    var description: String {
        heldModifiers.map(\.symbol).joined() + key
    }

    /// The key and modifiers as a menu item takes them.
    var keyEquivalent: (key: String, modifiers: NSEvent.ModifierFlags) {
        (key == "Space" ? " " : key.lowercased(), heldModifiers.reduce([]) { $0.union($1.flag) })
    }

    private var heldModifiers: [(flag: NSEvent.ModifierFlags, carbon: Int, symbol: String)] {
        Self.modifiers.filter { carbonModifiers & UInt32($0.carbon) != 0 }
    }

    /// Function keys, arrows, Return and the like type no character worth showing.
    private static func name(of typed: String) -> String? {
        guard typed.count == 1, let scalar = typed.unicodeScalars.first else {
            return nil
        }
        if scalar == " " {
            return "Space"
        }
        guard scalar.value > 0x20, scalar.value != 0x7F, !(0xF700...0xF8FF).contains(scalar.value) else {
            return nil
        }
        return typed.uppercased()
    }
}
