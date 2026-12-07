import AppKit

/// Kodo's menu bar glyph: the sliced barrel from the app icon, as a symbol macOS tints like
/// any other menu bar icon.
@MainActor
enum MenuBarIcon {
    enum Style {
        /// Speaker Sync playing: the barrel at full strength.
        case solid
        /// Sync not playing: the barrel drawn the way macOS draws a status item that's off.
        case dimmed
        /// The speakers Kodo plays to are muted: the barrel with a slash.
        case muted
    }

    private static let configuration = NSImage.SymbolConfiguration(pointSize: 14.5, weight: .regular, scale: .large)

    static func show(_ style: Style, on button: NSStatusBarButton) {
        let image = NSImage(symbolName: style == .muted ? "kodo.slash" : "kodo", bundle: #bundle, variableValue: 1)
        button.image = image?.withSymbolConfiguration(configuration)
        button.appearsDisabled = style == .dimmed
    }
}
