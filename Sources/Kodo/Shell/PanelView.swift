import SwiftUI

/// The panel's glass and shadow around its content, hung from the top of the window with room
/// for the shadow to fall. The glass fits the content up to `height`, past which the content
/// scrolls.
struct PanelView<Content: View>: View {
    let height: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        Cap(height: height) {
            content
        }
        .frame(width: Design.menuWidth)
        .containerShape(.rect(cornerRadius: Design.panelCornerRadius))
        .glassEffect(.regular, in: .rect(cornerRadius: Design.panelCornerRadius))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding([.horizontal, .bottom], Panel.margin)
    }
}

/// Gives its one view the height it wants, up to a cap.
private struct Cap: Layout {
    let height: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let ideal = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        guard ideal.height > height else {
            return ideal
        }
        return subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
