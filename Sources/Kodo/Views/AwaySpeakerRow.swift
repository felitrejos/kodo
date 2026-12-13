import SwiftUI

/// A speaker you ticked that isn't connected, drawn ticked but faded. It joins in again when
/// it's back; clicking it takes its tick off, unless that's the only tick, when it's no button.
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
            SpeakerSymbol(symbol: AudioDevice.symbolName(named: speaker.name), isActive: true)
                .opacity(0.5)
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
        .panelRow(Self.id(speaker), highlight: canUntick ? $highlight : .constant(nil))
        .disabled(!canUntick)
        .onTapGesture(perform: untick)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(speaker.name), not connected")
        .accessibilityHint(canUntick ? "Takes its tick off" : "")
        .accessibilityAddTraits(canUntick ? [.isButton, .isSelected] : .isSelected)
        .accessibilityAction { untick() }
    }

    private var canUntick: Bool {
        model.rooms.canUntick(speaker.uid)
    }

    private func untick() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            model.rooms.untick(speaker.uid)
        }
    }
}
