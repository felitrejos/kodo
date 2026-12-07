import SwiftUI

/// The panel's glass and shadow around its content, hung from the top of the window with room
/// for the shadow to fall.
struct PanelView<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(width: Design.menuWidth)
            .glassEffect(.regular, in: .rect(cornerRadius: Design.panelCornerRadius))
            .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding([.horizontal, .bottom], Panel.margin)
    }
}
