import SwiftUI

/// The panel: the room's status, its speakers, then the apps playing. The arrow keys move
/// between rows and change their volume, Return toggles a row and Escape closes the panel.
struct MenuContent: View {
    let model: KodoModel

    @State private var highlight: String?
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            rows
                .focusable()
                .focusEffectDisabled()
                .focused($focused)
                .onAppear { focused = true }
                .onMoveCommand { move($0, proxy) }
                .onKeyPress(.return, action: activate)
        }
    }

    private var rows: some View {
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
        .animation(Design.animation(reducingMotion: reduceMotion), value: model.rooms.isSyncOn)
    }

    private var heading: some View {
        HStack(spacing: 8) {
            Text(status)
                .font(.title3.weight(.semibold))
                .lineLimit(1)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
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

    /// What each row does from the keyboard, in the order they're shown.
    private var choices: [KeyChoice] {
        var choices = model.devices.listedOutputs.map { output in
            KeyChoice(id: SpeakerRow.id(output)) {
                withAnimation(Design.animation(reducingMotion: reduceMotion)) {
                    model.rooms.choose(output)
                }
            } adjust: { step in
                model.rooms.changeVolume(of: output, by: Float(step))
            }
        }
        if model.rooms.isSyncOn {
            choices.append(KeyChoice(id: CalibrateRow.id) {
                model.alignment.isCalibrating ? model.alignment.cancelCalibration() : model.alignment.calibrate()
            })
        }
        choices += model.mixer.visibleApps.map { app in
            KeyChoice(id: AppRow.id(app)) {
                model.mixer.toggleMute(app)
            } adjust: { step in
                model.mixer.changeVolume(of: app, by: step)
            }
        }
        return choices
    }

    private func move(_ direction: MoveCommandDirection, _ proxy: ScrollViewProxy) {
        if direction == .left || direction == .right {
            choices.first { $0.id == highlight }?.adjust?(direction == .right ? Design.volumeStep : -Design.volumeStep)
            return
        }
        guard let next = RowSelection.next(after: highlight, in: choices.map(\.id), down: direction == .down) else {
            return
        }
        highlight = next
        proxy.scrollTo(next)
    }

    private func activate() -> KeyPress.Result {
        guard let choice = choices.first(where: { $0.id == highlight }) else {
            return .ignored
        }
        choice.activate()
        return .handled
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
            withAnimation(Design.animation(reducingMotion: reduceMotion), toggle)
        }
        .buttonStyle(.plain)
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Design.rowInset)
        .padding(.vertical, Design.rowVerticalPadding)
    }
}

/// One row as the keyboard sees it: Return runs `activate`, Left and Right call `adjust`.
private struct KeyChoice {
    let id: String
    let activate: () -> Void
    var adjust: ((Double) -> Void)?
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
