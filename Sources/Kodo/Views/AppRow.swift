import SwiftUI

struct AppRow: View {
    let model: KodoModel
    let app: AudioApp
    @Binding var highlight: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: app.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: Design.symbolSize, height: Design.symbolSize)
                .accessibilityHidden(true)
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
                title: app.name,
                value: model.mixer.sliderValue(for: app),
                isMuted: model.mixer.isMuted(app),
                showsGlyph: true,
                onToggleMute: toggleMute,
                marker: model.mixer.isBoosted(app) ? 0.5 : nil,
                onChange: setVolume)
                .frame(width: Design.sliderWidth)
        }
        .opacity(app.isPlaying && !model.mixer.isHidden(app) ? 1 : 0.6)
        .panelRow("app \(app.id)", highlight: $highlight)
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

    private func toggleHidden() {
        withAnimation(Design.animation) {
            model.mixer.setHidden(!model.mixer.isHidden(app), for: app)
        }
    }
}
