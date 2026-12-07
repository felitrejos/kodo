import SwiftUI

/// One speaker. Clicking it adds it to the room or takes it out; while Sync is off it makes
/// the speaker the Mac's output.
struct SpeakerRow: View {
    let model: KodoModel
    let output: AudioDevice
    @Binding var highlight: String?

    @State private var showsInspector = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func id(_ output: AudioDevice) -> String {
        "speaker \(output.uid)"
    }

    var body: some View {
        HStack(spacing: 10) {
            SpeakerSymbol(symbol: output.symbolName, isActive: isActive)
            VStack(alignment: .leading, spacing: 1) {
                Text(output.name)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(isCuttingOut ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .monospacedDigit()
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(model.devices.isHidden(output) ? 0.5 : isActive ? 1 : 0.7)
            if let volume = model.rooms.volume(for: output) {
                CapsuleSlider(
                    value: Double(volume),
                    isMuted: model.rooms.isMuted(output),
                    showsGlyph: true,
                    onToggleMute: toggleMute,
                    onChange: setVolume)
                    .frame(width: Design.sliderWidth)
                    .transition(.opacity)
            }
        }
        .panelRow(Self.id(output), highlight: $highlight)
        .onTapGesture(perform: choose)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(output.name), \(detail)")
        .accessibilityValue(volumeDescription)
        .accessibilityHint(hint)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose() }
        .accessibilityAdjustableAction(adjust)
        .accessibilityActions {
            if model.rooms.volume(for: output) != nil {
                Button(model.rooms.isMuted(output) ? "Unmute" : "Mute", action: toggleMute)
            }
            Button("Details", action: showInspector)
            Button(model.devices.isHidden(output) ? "Show in Kodo" : "Hide from Kodo", action: toggleHidden)
        }
        .popover(isPresented: $showsInspector, arrowEdge: .leading) {
            DeviceInspector(model: model, output: output)
        }
        .contextMenu {
            Button("Details…", systemImage: "info.circle", action: showInspector)
            Button(model.devices.isHidden(output) ? "Show in Kodo" : "Hide from Kodo", systemImage: model.devices.isHidden(output) ? "eye" : "eye.slash", action: toggleHidden)
        }
        .animation(Design.animation(reducingMotion: reduceMotion), value: isActive)
    }

    private var volumeDescription: String {
        guard let volume = model.rooms.volume(for: output) else {
            return ""
        }
        return model.rooms.isMuted(output) ? "Muted" : Double(volume).formatted(.percent.precision(.fractionLength(0)))
    }

    private var isActive: Bool {
        model.rooms.isActive(output)
    }

    private var hint: String {
        guard model.rooms.isSyncOn else {
            return isActive ? "" : "Plays through this speaker"
        }
        return model.rooms.isSelected(output) ? "Takes it out of the room" : "Adds it to the room"
    }

    /// Only while it's playing in the group, where the dropouts were heard.
    private var isCuttingOut: Bool {
        model.rooms.isSyncOn && model.rooms.isSelected(output) && model.engines.isCuttingOut(output)
    }

    private var detail: String {
        if model.devices.isHidden(output) {
            return "Hidden"
        }
        if isCuttingOut {
            return "\(output.kindDescription) · cutting out"
        }
        if model.rooms.isSyncOn, model.rooms.isSelected(output), let delay = model.rooms.delay(for: output), delay >= 0.0005 {
            return "\(output.kindDescription) · waits \((delay * 1000).formatted(.number.precision(.fractionLength(0)))) ms"
        }
        if model.rooms.isSyncOn, model.rooms.activeOutputs.count > 1, model.rooms.leadSpeaker == output {
            return "\(output.kindDescription) · leads"
        }
        return output.kindDescription
    }

    private func choose() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            model.rooms.choose(output)
        }
    }

    private func setVolume(_ volume: Double) {
        model.rooms.setVolume(Float(volume), for: output)
    }

    private func toggleMute() {
        model.rooms.toggleMute(output)
    }

    private func showInspector() {
        showsInspector = true
    }

    private func adjust(_ direction: AccessibilityAdjustmentDirection) {
        model.rooms.changeVolume(of: output, by: Float(direction == .increment ? Design.volumeStep : -Design.volumeStep))
    }

    private func toggleHidden() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            model.devices.setHidden(!model.devices.isHidden(output), for: output)
        }
    }
}
