import KodoCore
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
                .opacity(app.isPlaying ? 1 : 0.6)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .opacity(app.isPlaying ? 1 : 0.6)
                    if app.isPlaying {
                        PlayingBars()
                    }
                }
                if let route = model.mixer.route(for: app) {
                    Text("On \(route.name)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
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
                marker: VolumeScale.fullPosition,
                onChange: setVolume)
                .frame(width: Design.sliderWidth)
        }
        .animation(Design.animation(reducingMotion: reduceMotion), value: app.isPlaying)
        .panelRow(Self.id(app), highlight: $highlight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([app.name, app.isPlaying ? "playing" : "paused", model.mixer.route(for: app).map { "on \($0.name)" }].compactMap(\.self).joined(separator: ", "))
        .accessibilityValue(model.mixer.isMuted(app) ? "Muted" : Double(model.mixer.volume(for: app)).formatted(.percent.precision(.fractionLength(0))))
        .accessibilityAction { toggleMute() }
        .accessibilityAdjustableAction(adjust)
        .accessibilityActions {
            Button(model.mixer.isMuted(app) ? "Unmute" : "Mute", action: toggleMute)
            Button("Hide App", action: hide)
        }
        .contextMenu {
            Menu("Play Through") {
                RouteMenu(model: model, app: app)
            }
            Divider()
            Button("Hide App", systemImage: "eye.slash", action: hide)
        }
    }

    private func toggleMute() {
        model.mixer.toggleMute(app)
    }

    private func setVolume(_ position: Double) {
        model.mixer.setSliderValue(position, for: app)
    }

    private func adjust(_ direction: AccessibilityAdjustmentDirection) {
        model.mixer.changeVolume(of: app, by: direction == .increment ? Design.volumeStep : -Design.volumeStep)
    }

    private func hide() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            model.mixer.hide(app)
        }
    }
}
