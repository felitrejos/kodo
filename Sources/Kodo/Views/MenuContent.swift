import SwiftUI

/// The panel: the room's status, its speakers, then the apps playing.
struct MenuContent: View {
    let model: KodoModel

    @State private var highlight: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            if let offer = model.soundMenu.offer {
                SoundMenuOffer(model: model, offer: offer)
                    .padding(.horizontal, Design.headingInset)
                    .padding(.bottom, 10)
            }
            if let problem = model.problems.current {
                ProblemLabel(problem: problem)
                    .font(.subheadline)
                    .padding(.horizontal, Design.headingInset)
                    .padding(.bottom, 8)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    speakers
                    section("Apps")
                    apps
                }
                .padding([.horizontal, .bottom], Design.listInset)
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectStyle(.hard, for: .bottom)
        }
        .animation(Design.animation, value: model.rooms.isSyncOn)
    }

    private var heading: some View {
        HStack(spacing: 8) {
            Text(status)
                .font(.title3.weight(.semibold))
                .lineLimit(1)
                .contentTransition(.opacity)
            Spacer(minLength: 8)
            Toggle("Speaker Sync", isOn: Binding(get: { model.rooms.isSyncEnabled }, set: { model.rooms.setSyncOn($0) }))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, Design.headingInset)
        .frame(minHeight: Design.headingHeight)
    }

    @ViewBuilder private var speakers: some View {
        ForEach(model.devices.listedOutputs) { output in
            SpeakerRow(model: model, output: output, highlight: $highlight)
        }
        if model.rooms.isSyncOn {
            CalibrateRow(model: model, highlight: $highlight)
        }
        if model.devices.hiddenOutputCount > 0 {
            footer(model.devices.showsHiddenOutputs ? "Hide Hidden Speakers" : "Show \(model.devices.hiddenOutputCount) Hidden") {
                model.devices.showsHiddenOutputs.toggle()
            }
        }
    }

    @ViewBuilder private var apps: some View {
        let apps = model.mixer.visibleApps
        if apps.isEmpty {
            Text("Apps show up here while they play sound.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Design.rowInset)
                .padding(.vertical, Design.rowVerticalPadding)
        }
        ForEach(apps) { app in
            AppRow(model: model, app: app, highlight: $highlight)
        }
        if model.mixer.hiddenAppCount > 0 {
            footer(model.mixer.showsHiddenApps ? "Hide Hidden Apps" : "Show \(model.mixer.hiddenAppCount) Hidden") {
                model.mixer.showsHiddenApps.toggle()
            }
        }
    }

    /// The room's name and how it's doing, like "Living Room · 2 in sync".
    private var status: String {
        "\(model.rooms.group.name) · \(roomState)"
    }

    private var roomState: String {
        if model.rooms.isSyncPaused {
            return "Waiting for its speakers"
        }
        guard model.rooms.isSyncOn else {
            return "Sync off"
        }
        switch model.rooms.activeOutputs.count {
        case 0: return "Choose its speakers"
        case 1: return "1 speaker"
        case let count: return "\(count) in sync"
        }
    }

    private func section(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, Design.rowInset)
            .padding(.top, 10)
            .padding(.bottom, 2)
    }

    private func footer(_ title: String, toggle: @escaping () -> Void) -> some View {
        Button(title) {
            withAnimation(Design.animation, toggle)
        }
        .buttonStyle(.plain)
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Design.rowInset)
        .padding(.vertical, Design.rowVerticalPadding)
    }
}

#Preview("Sync on") {
    PanelView(height: Design.maxPanelHeight) { MenuContent(model: PreviewData.model()) }
}

#Preview("Sound menu offer") {
    PanelView(height: Design.maxPanelHeight) { MenuContent(model: PreviewData.model(kodoOutputStatus: .notInstalled)) }
}

#Preview("Sync off") {
    PanelView(height: Design.maxPanelHeight) { MenuContent(model: PreviewData.model(isSyncOn: false)) }
}
