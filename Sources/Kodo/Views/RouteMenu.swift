import SwiftUI

/// Where an app plays: wherever the Mac plays, or one particular speaker.
struct RouteMenu: View {
    let model: KodoModel
    let app: AudioApp

    var body: some View {
        let unlisted = model.mixer.unlistedRoute(for: app)
        Picker("Play \(app.name) Through", selection: Binding(get: { model.mixer.route(for: app)?.uid ?? unlisted?.uid }, set: { choose($0) })) {
            Text("Same as Mac")
                .tag(String?.none)
            Divider()
            ForEach(model.devices.listedOutputs) { output in
                Label(output.name, systemImage: output.symbolName)
                    .tag(Optional(output.uid))
            }
            if let unlisted {
                let name = unlisted.name ?? "Speaker"
                Label("\(name) (\(unlisted.isHidden ? "Hidden" : "Not Connected"))", systemImage: AudioDevice.symbolName(named: name))
                    .tag(Optional(unlisted.uid))
                    .disabled(true)
            }
        }
        .pickerStyle(.inline)
    }

    private func choose(_ uid: String?) {
        model.mixer.setRoute(model.devices.listedOutputs.first { $0.uid == uid }, for: app)
    }
}
