import SwiftUI

/// One speaker. Clicking it adds it to the room or takes it out; while Sync is off it makes
/// the speaker the Mac's output.
struct SpeakerRow: View {
    let model: KodoModel
    let output: AudioDevice
    @Binding var highlight: String?

    @State private var showsInspector = false

    var body: some View {
        let isActive = model.rooms.isActive(output)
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
            if isActive, let volume = model.rooms.volume(for: output) {
                CapsuleSlider(
                    title: output.name,
                    value: Double(volume),
                    isMuted: model.rooms.isMuted(output),
                    showsGlyph: true,
                    onToggleMute: toggleMute,
                    onChange: setVolume)
                    .frame(width: Design.sliderWidth)
                    .transition(.opacity)
            }
        }
        .panelRow("speaker \(output.uid)", highlight: $highlight)
        .onTapGesture(perform: choose)
        .popover(isPresented: $showsInspector, arrowEdge: .leading) {
            DeviceInspector(model: model, output: output)
        }
        .contextMenu {
            Button("Details…", systemImage: "info.circle", action: showInspector)
            Button(model.devices.isHidden(output) ? "Show in Kodo" : "Hide from Kodo", systemImage: model.devices.isHidden(output) ? "eye" : "eye.slash", action: toggleHidden)
        }
        .animation(Design.animation, value: isActive)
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
        withAnimation(Design.animation) {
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

    private func toggleHidden() {
        withAnimation(Design.animation) {
            model.devices.setHidden(!model.devices.isHidden(output), for: output)
        }
    }
}
