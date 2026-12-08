import SwiftUI

/// The panel: the speakers, ticked where you hear sound, then the apps playing. The arrow keys
/// move between rows and change their volume, Return toggles a row and Escape closes the panel.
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
            if let problem = model.problems.problem(about: .general)?.message {
                ProblemLabel(problem: problem)
                    .font(.subheadline)
                    .padding(.horizontal, Design.listInset + Design.rowInset)
                    .padding(.top, 12)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    section("Speakers")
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
        .animation(Design.animation(reducingMotion: reduceMotion), value: model.problems.problem(about: .general)?.message)
    }

    @ViewBuilder private var speakers: some View {
        ForEach(model.devices.listedOutputs) { output in
            SpeakerRow(model: model, output: output, highlight: $highlight)
        }
        ForEach(model.rooms.awaySpeakers) { speaker in
            AwaySpeakerRow(model: model, speaker: speaker, highlight: $highlight)
        }
        if model.alignment.canCalibrate || model.alignment.isCalibrating {
            AlignRow(model: model, highlight: $highlight)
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
    }

    /// What each row does from the keyboard, in the order they're shown.
    private var choices: [KeyChoice] {
        var choices = model.devices.listedOutputs.map { output in
            KeyChoice(id: SpeakerRow.id(output)) {
                withAnimation(Design.animation(reducingMotion: reduceMotion)) {
                    model.rooms.toggle(output)
                }
            } adjust: { step in
                model.rooms.changeVolume(of: output, by: Float(step))
            }
        }
        choices += model.rooms.awaySpeakers.map { speaker in
            KeyChoice(id: AwaySpeakerRow.id(speaker)) {
                withAnimation(Design.animation(reducingMotion: reduceMotion)) {
                    model.rooms.untick(speaker.uid)
                }
            }
        }
        if model.alignment.canCalibrate || model.alignment.isCalibrating {
            choices.append(KeyChoice(id: AlignRow.id) {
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

    private func section(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, Design.rowInset)
            .padding(.top, 10)
            .padding(.bottom, 2)
    }
}

/// One row as the keyboard sees it: Return runs `activate`, Left and Right call `adjust`.
private struct KeyChoice {
    let id: String
    let activate: () -> Void
    var adjust: ((Double) -> Void)?
}

#Preview("Together") {
    PanelView(height: Design.maxPanelHeight) { MenuContent(model: PreviewData.model()) }
}

#Preview("One speaker") {
    PanelView(height: Design.maxPanelHeight) { MenuContent(model: PreviewData.model(ticks: ["klipsch"])) }
}
