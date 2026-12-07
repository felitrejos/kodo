import SwiftUI

/// Kodo's Settings window: what it does at login, your speaker and mic order, the mic's
/// shortcut, what you hid, and its entry in the Sound menu.
struct SettingsView: View {
    let model: KodoModel

    var body: some View {
        Form {
            Toggle("Open at Login", isOn: Binding(get: { model.launchesAtLogin }, set: { model.setLaunchesAtLogin($0) }))
            PrioritySection(kind: .outputs, priority: model.priority, connected: model.devices.outputs)
            microphoneSection
            PrioritySection(kind: .inputs, priority: model.priority, connected: model.devices.inputs)
            hiddenSection
            soundMenuSection
            if let problem = model.problems.current {
                ProblemLabel(problem: problem)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .frame(maxHeight: 640)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var microphoneSection: some View {
        Section {
            LabeledContent("Mute Shortcut") {
                ShortcutRecorder(
                    shortcut: Binding(get: { model.muteShortcut }, set: { model.setMuteShortcut($0) }),
                    isRecording: Binding(get: { model.isRecordingShortcut }, set: { model.isRecordingShortcut = $0 }))
            }
        } header: {
            Text("Microphone")
        } footer: {
            Text("Mutes and unmutes the mic from any app.")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var hiddenSection: some View {
        let outputs = model.devices.hiddenOutputs
        let apps = model.mixer.hiddenApps
        if !outputs.isEmpty || !apps.isEmpty {
            Section {
                ForEach(outputs) { output in
                    LabeledContent(output.name) {
                        Button("Show") { model.devices.show(output) }
                    }
                }
                ForEach(apps, id: \.id) { app in
                    LabeledContent(app.name) {
                        Button("Show") { model.mixer.show(appID: app.id) }
                    }
                }
            } header: {
                Text("Hidden")
            } footer: {
                Text("Hidden speakers and apps stay out of the menu, and Kodo leaves them alone.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var soundMenuSection: some View {
        switch model.soundMenu.status {
        case .unavailable:
            EmptyView()
        case .notInstalled:
            section(status: "Kodo isn't in the Sound menu", install: "Add…", removes: false)
        case .outdated:
            section(status: "An update to Kodo's Sound menu entry is ready", install: "Update…", removes: true)
        case .installed:
            section(status: "Kodo is in the Sound menu", install: nil, removes: true)
        }
    }

    /// Adding, updating and removing all ask for your password, then Kodo restarts.
    private func section(status: String, install: String?, removes: Bool) -> some View {
        Section {
            LabeledContent(status) {
                HStack {
                    if let install {
                        Button(install) { model.soundMenu.install() }
                    }
                    if removes {
                        Button("Remove…") { model.soundMenu.remove() }
                    }
                }
            }
            .disabled(model.soundMenu.isInstalling)
        } header: {
            Text("Sound Menu")
        } footer: {
            Text("With Kodo in the Sound menu, choosing it there plays your group of speakers.")
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    let model = PreviewData.model(kodoOutputStatus: .installed, hiddenApps: ["Zoom"])
    model.priority.learnDevices()
    model.priority.setOn(true, for: .outputs)
    return SettingsView(model: model)
}
