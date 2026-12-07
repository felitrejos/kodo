import SwiftUI

/// Where an app plays: wherever Kodo plays, or one particular speaker.
struct RouteMenu: View {
    let model: KodoModel
    let app: AudioApp

    var body: some View {
        Picker("Play \(app.name) Through", selection: Binding(get: { model.mixer.route(for: app)?.uid }, set: { choose($0) })) {
            Text(model.rooms.isSyncOn ? "Speaker Sync" : "Mac Output")
                .tag(String?.none)
            Divider()
            ForEach(model.devices.routableOutputs) { output in
                Label(output.name, systemImage: output.symbolName)
                    .tag(Optional(output.uid))
            }
        }
        .pickerStyle(.inline)
    }

    private func choose(_ uid: String?) {
        model.mixer.setRoute(model.devices.routableOutputs.first { $0.uid == uid }, for: app)
    }
}
