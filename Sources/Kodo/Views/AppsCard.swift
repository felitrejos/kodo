import SwiftUI

struct AppsCard: View {
    let model: KodoModel

    var body: some View {
        Card {
            Text("Apps")
                .bold()
                .accessibilityAddTraits(.isHeader)
            let apps = model.mixer.visibleApps
            if apps.isEmpty {
                Text("Apps show up here while they play sound.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(apps) { app in
                    AppRow(model: model, app: app)
                }
            }
            if model.mixer.hiddenAppCount > 0 {
                Button(model.mixer.showsHiddenApps ? "Hide Hidden Apps" : "Show \(model.mixer.hiddenAppCount) Hidden", action: toggleHidden)
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func toggleHidden() {
        withAnimation(Design.animation) {
            model.mixer.showsHiddenApps.toggle()
        }
    }
}
