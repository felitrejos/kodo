import SwiftUI

/// One speaker. Clicking ticks it or takes its tick off, and Option-click plays through it
/// alone. Two or more ticked play together in sync.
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
                    .truncationMode(.middle)
                    .opacity(isActive && !isWaiting ? 1 : 0.7)
                if let problem {
                    Text(problem)
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                } else if isWaiting {
                    Text("Waiting")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if isCuttingOut {
                    Text("Cutting out")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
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
        .onTapGesture(perform: click)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(volumeDescription)
        .accessibilityHint(hint)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { toggle() }
        .accessibilityAdjustableAction(adjust)
        .accessibilityActions {
            if model.rooms.volume(for: output) != nil {
                Button(model.rooms.isMuted(output) ? "Unmute" : "Mute", action: toggleMute)
            }
            Button("Play Only Here", action: playOnly)
            Button("Details", action: showInspector)
            Button("Hide from Kodo", action: hide)
        }
        .popover(isPresented: $showsInspector, arrowEdge: .leading) {
            DeviceInspector(model: model, output: output)
        }
        .contextMenu {
            Button("Play Only Here", systemImage: "speaker.wave.2", action: playOnly)
            Divider()
            Button("Details…", systemImage: "info.circle", action: showInspector)
            Button("Hide from Kodo", systemImage: "eye.slash", action: hide)
        }
        .animation(Design.animation(reducingMotion: reduceMotion), value: isActive)
        .animation(Design.animation(reducingMotion: reduceMotion), value: isWaiting)
    }

    private var volumeDescription: String {
        guard let volume = model.rooms.volume(for: output) else {
            return ""
        }
        return model.rooms.isMuted(output) ? "Muted" : Double(volume).formatted(.percent.precision(.fractionLength(0)))
    }

    private var problem: String? {
        model.problems.problem(about: .speaker(uid: output.uid))?.message ?? model.rooms.holdReason(for: output)
    }

    private var accessibilityLabel: String {
        if let problem {
            return "\(output.name), \(problem)"
        }
        if isWaiting {
            return "\(output.name), waiting"
        }
        return isCuttingOut ? "\(output.name), cutting out" : output.name
    }

    private var isActive: Bool {
        model.rooms.isTicked(output)
    }

    private var isWaiting: Bool {
        model.rooms.isWaiting(output)
    }

    private var hint: String {
        guard isActive else {
            return "Plays through it too"
        }
        guard model.rooms.canUntick(output.uid) else {
            return ""
        }
        return isWaiting ? "Takes its tick off" : "Stops playing through it"
    }

    /// Only while it plays together with others, where the dropouts were heard.
    private var isCuttingOut: Bool {
        model.rooms.playsTogether && isActive && model.engines.isCuttingOut(output)
    }

    private func click() {
        if NSEvent.modifierFlags.contains(.option) {
            playOnly()
        } else {
            toggle()
        }
    }

    private func toggle() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            model.rooms.toggle(output)
        }
    }

    private func playOnly() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            model.rooms.playOnly(output)
        }
    }

    private func setVolume(_ volume: Double, gestureStart: Double) {
        model.rooms.setVolume(Float(volume), for: output, gestureStart: Float(gestureStart))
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

    private func hide() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            model.rooms.hide(output)
        }
    }
}
