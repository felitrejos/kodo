import SwiftUI

struct SpeakersCard: View {
    let model: KodoModel

    var body: some View {
        Card {
            SyncRow(model: model)
            Divider()
            ForEach(model.devices.listedOutputs) { output in
                DeviceRow(model: model, output: output)
            }
            if model.rooms.isSyncOn {
                Divider()
                CalibrateRow(model: model)
            }
            if model.devices.hiddenOutputCount > 0 {
                Button(hiddenTitle, action: toggleHidden)
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var hiddenTitle: String {
        model.devices.showsHiddenOutputs ? "Hide Hidden Speakers" : "Show \(model.devices.hiddenOutputCount) Hidden"
    }

    private func toggleHidden() {
        withAnimation(Design.animation) {
            model.devices.showsHiddenOutputs.toggle()
        }
    }
}
