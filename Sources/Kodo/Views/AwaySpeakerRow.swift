import SwiftUI

/// A speaker you ticked that isn't connected. It joins in again when it's back; clicking it
/// takes its tick off, unless it's the only one.
struct AwaySpeakerRow: View {
    let model: KodoModel
    let speaker: AwaySpeaker
    @Binding var highlight: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func id(_ speaker: AwaySpeaker) -> String {
        "away \(speaker.uid)"
    }

    var body: some View {
        HStack(spacing: 10) {
            SpeakerSymbol(symbol: "speaker.slash", isActive: false)
            VStack(alignment: .leading, spacing: 1) {
                Text(speaker.name)
                    .truncationMode(.middle)
                    .opacity(0.7)
                Text("Not connected")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .panelRow(Self.id(speaker), highlight: $highlight)
        .onTapGesture(perform: untick)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(speaker.name), not connected")
        .accessibilityHint(model.rooms.canUntick(speaker.uid) ? "Takes its tick off" : "")
        .accessibilityAddTraits([.isButton, .isSelected])
        .accessibilityAction { untick() }
    }

    private func untick() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            model.rooms.untick(speaker.uid)
        }
    }
}
