import SwiftUI

struct AppRow: View {
    let model: KodoModel
    let app: AudioApp

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: app.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: Design.appIconSize, height: Design.appIconSize)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name)
                    .lineLimit(1)
                // The detail line says what's special about the app; otherwise it shows the
                // app playing, which leaves the whole name line for the name.
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    PlayingIndicator(isPlaying: app.isPlaying, animates: model.isMenuOpen)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            Menu("Play \(app.name) Through", systemImage: model.mixer.route(for: app)?.symbolName ?? "arrow.triangle.branch") {
                RouteMenu(model: model, app: app)
            }
            .labelStyle(.iconOnly)
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .foregroundStyle(.secondary)
            .fixedSize()
            .opacity(isHovering || model.mixer.route(for: app) != nil ? 1 : 0)
            .help("Choose where \(app.name) plays")
            CapsuleSlider(
                title: app.name,
                value: model.mixer.sliderValue(for: app),
                isMuted: model.mixer.isMuted(app),
                showsGlyph: true,
                onToggleMute: toggleMute,
                marker: model.mixer.isBoosted(app) ? 0.5 : nil,
                onChange: setVolume)
            .frame(width: Design.appSliderWidth)
        }
        .opacity(app.isPlaying && !model.mixer.isHidden(app) ? 1 : 0.6)
        .contentShape(.rect)
        .onHover(perform: setHovering)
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

    private func setHovering(_ hovering: Bool) {
        isHovering = hovering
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
