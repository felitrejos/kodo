import SwiftUI

struct AppRow: View {
    let model: KodoModel
    let app: AudioApp
    @Binding var highlight: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func id(_ app: AudioApp) -> String {
        "app \(app.id)"
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: app.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: Design.symbolSize, height: Design.symbolSize)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name)
                Text(detail ?? "Playing")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .opacity(detail == nil ? 0 : 1)
                    .overlay(alignment: .leading) {
                        if detail == nil {
                            PlayingBars()
                        }
                    }
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
            CapsuleSlider(
                value: model.mixer.sliderValue(for: app),
                isMuted: model.mixer.isMuted(app),
                showsGlyph: true,
                onToggleMute: toggleMute,
                marker: model.mixer.isBoosted(app) ? 0.5 : nil,
                onChange: setVolume)
                .frame(width: Design.sliderWidth)
        }
        .opacity(app.isPlaying && !model.mixer.isHidden(app) ? 1 : 0.6)
        .panelRow(Self.id(app), highlight: $highlight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(app.name), \(detail ?? "playing")")
        .accessibilityValue(model.mixer.isMuted(app) ? "Muted" : Double(model.mixer.volume(for: app)).formatted(.percent.precision(.fractionLength(0))))
        .accessibilityAction { toggleMute() }
        .accessibilityAdjustableAction(adjust)
        .accessibilityActions {
            Button(model.mixer.isMuted(app) ? "Unmute" : "Mute", action: toggleMute)
            Button(model.mixer.isHidden(app) ? "Show in Kodo" : "Hide App", action: toggleHidden)
        }
        .contextMenu {
            Menu("Play Through") {
                RouteMenu(model: model, app: app)
            }
            Toggle("Boost to 200%", isOn: Binding(get: { model.mixer.isBoosted(app) }, set: { model.mixer.setBoosted($0, for: app) }))
            Divider()
            Button("Reset", systemImage: "arrow.counterclockwise", action: reset)
            Button(model.mixer.isHidden(app) ? "Show in Kodo" : "Hide App", systemImage: model.mixer.isHidden(app) ? "eye" : "eye.slash", action: toggleHidden)
        }
    }

    private var detail: String? {
        if model.mixer.isHidden(app) {
            return "Hidden"
        }
        if let route = model.mixer.route(for: app) {
            return "On \(route.name)"
        }
        if model.mixer.isBoosted(app) {
            return "Boosted"
        }
        return app.isPlaying ? nil : "Paused"
    }

    private func toggleMute() {
        model.mixer.toggleMute(app)
    }

    private func setVolume(_ position: Double) {
        model.mixer.setSliderValue(position, for: app)
    }

    private func reset() {
        model.mixer.reset(app)
    }

    private func adjust(_ direction: AccessibilityAdjustmentDirection) {
        model.mixer.changeVolume(of: app, by: direction == .increment ? Design.volumeStep : -Design.volumeStep)
    }

    private func toggleHidden() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            model.mixer.setHidden(!model.mixer.isHidden(app), for: app)
        }
    }
}
