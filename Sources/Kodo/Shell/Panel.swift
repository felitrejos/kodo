import AppKit

/// The window under the menu bar icon. It's borderless and clear, so the glass, its shadow
/// and the content are all drawn by SwiftUI and move together.
final class Panel: NSPanel {
    /// Room around the glass for its shadow.
    static let margin: CGFloat = 24

    /// Told when Escape asks the panel to close.
    var closes: () -> Void = {}
    /// Told when ⌘, asks for Settings.
    var opensSettings: () -> Void = {}

    override var canBecomeKey: Bool {
        true
    }

    convenience init() {
        self.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        level = .popUpMenu
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override func cancelOperation(_ sender: Any?) {
        closes()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "," else {
            return super.performKeyEquivalent(with: event)
        }
        opensSettings()
        return true
    }

    /// Hangs the panel from the icon, tall enough for `height` of content and its shadow. The
    /// clear part below shorter content lets clicks through.
    func place(below icon: NSRect, height: CGFloat, on screen: NSScreen) {
        let x = min(icon.minX, screen.visibleFrame.maxX - Design.menuWidth) - Self.margin
        setFrame(
            NSRect(x: x, y: icon.minY - height - Self.margin, width: Design.menuWidth + 2 * Self.margin, height: height + Self.margin),
            display: true)
    }
}
