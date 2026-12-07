import AppKit

/// Kodo's menu bar glyph: the sliced barrel from the app icon, as a symbol macOS tints like
/// any other menu bar icon. It changes only to show that what you hear is muted.
@MainActor
enum MenuBarIcon {
    private static let configuration = NSImage.SymbolConfiguration(pointSize: 14.5, weight: .regular, scale: .large)

    static func show(muted: Bool, on button: NSStatusBarButton) {
        let image = NSImage(symbolName: muted ? "kodo.slash" : "kodo", bundle: #bundle, variableValue: 1)
        button.image = image?.withSymbolConfiguration(configuration)
    }
}
