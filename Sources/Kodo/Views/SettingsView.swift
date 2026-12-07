import SwiftUI

/// Kodo's Settings window: what it does at login, how it keeps speakers aligned, and its
/// entry in the Sound menu.
struct SettingsView: View {
    let model: KodoModel

    var body: some View {
        Form {
            Toggle("Open at Login", isOn: Binding(get: { model.launchesAtLogin }, set: { model.setLaunchesAtLogin($0) }))
            Section {
                Toggle("Keep in Sync Automatically", isOn: Binding(get: { model.alignment.keepsInSync }, set: { model.alignment.setKeepsInSync($0) }))
            } footer: {
                Text("Every 10 minutes while music plays, Kodo listens with the microphone for a few seconds and corrects any drift.")
                    .foregroundStyle(.secondary)
            }
            soundMenuSection
            if let problem = model.problems.current {
                ProblemLabel(problem: problem)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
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
    SettingsView(model: PreviewData.model(kodoOutputStatus: .installed))
}
