import SwiftUI

/// A row of the panel: padded onto the grid and lit with a soft pill while the pointer is
/// over it.
private struct PanelRow: ViewModifier {
    let id: String
    @Binding var highlight: String?

    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, Design.rowInset)
            .padding(.vertical, Design.rowVerticalPadding)
            .frame(maxWidth: .infinity, minHeight: Design.rowHeight, alignment: .leading)
            .background {
                if highlight == id {
                    let pill = ConcentricRectangle(corners: .concentric(minimum: 8), isUniform: true)
                    pill.fill(.quaternary)
                        .overlay {
                            if contrast == .increased {
                                pill.stroke(.separator)
                            }
                        }
                }
            }
            .contentShape(.rect)
            .onHover(perform: hover)
            .onDisappear(perform: leave)
            .id(id)
    }

    private func hover(_ inside: Bool) {
        if inside {
            highlight = id
        } else {
            leave()
        }
    }

    /// A row that goes away under the pointer gets no hover exit, so it lets go here.
    private func leave() {
        if highlight == id {
            highlight = nil
        }
    }
}

extension View {
    func panelRow(_ id: String, highlight: Binding<String?>) -> some View {
        modifier(PanelRow(id: id, highlight: highlight))
    }
}
