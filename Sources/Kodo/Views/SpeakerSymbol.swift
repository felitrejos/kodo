import SwiftUI

/// A speaker's glyph, in a tinted circle while it plays.
struct SpeakerSymbol: View {
    let symbol: String
    let isActive: Bool

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .frame(width: Design.symbolSize, height: Design.symbolSize)
            .background(isActive ? AnyShapeStyle(.tint.opacity(contrast == .increased ? 0.32 : 0.18)) : AnyShapeStyle(.quinary), in: .circle)
            .overlay {
                if isActive, contrast == .increased {
                    Circle().strokeBorder(.tint)
                }
            }
            .accessibilityHidden(true)
    }
}
