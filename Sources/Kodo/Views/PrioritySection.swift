import KodoCore
import SwiftUI

/// One of your device lists in Settings: whether it switches for you, and its devices in your
/// order, connected or not, to drag into place.
struct PrioritySection: View {
    let kind: Priority.Kind
    let priority: Priority
    let connected: [AudioDevice]

    var body: some View {
        let ranking = priority.ranking(kind)
        Section {
            Toggle("Switch Automatically", isOn: Binding(get: { ranking.isOn }, set: { priority.setOn($0, for: kind) }))
            if ranking.isOn {
                ForEach(Array(ranking.entries.enumerated()), id: \.element.uid) { index, entry in
                    row(entry, at: index, of: ranking.entries.count)
                }
                .onMove { priority.move(kind, fromOffsets: Set($0), toOffset: $1) }
            }
        } header: {
            Text(title)
        } footer: {
            Text(footer)
                .foregroundStyle(.secondary)
        }
    }

    private var title: String {
        switch kind {
        case .outputs: "Speaker Priority"
        case .inputs: "Microphone Priority"
        }
    }

    private var footer: String {
        switch kind {
        case .outputs:
            "When a speaker connects or leaves, Kodo switches to the highest one here, except while Speaker Sync is on. Drag to reorder."
        case .inputs:
            "When a mic connects or leaves, Kodo switches to the highest one here. Drag to reorder."
        }
    }

    private func row(_ entry: DeviceRanking.Entry, at index: Int, of count: Int) -> some View {
        let isConnected = connected.contains { $0.uid == entry.uid }
        return LabeledContent {
            HStack {
                if !isConnected {
                    Button("Forget") { priority.forget(entry.uid, in: kind) }
                }
                Toggle("Never Use", isOn: Binding(
                    get: { entry.neverUse },
                    set: { priority.setNeverUse($0, for: entry.uid, in: kind) }))
                    .toggleStyle(.checkbox)
            }
        } label: {
            Text(entry.name)
            if !isConnected {
                Text("Not connected")
            }
        }
        .accessibilityAction(named: "Move Up") {
            if index > 0 {
                priority.move(kind, fromOffsets: [index], toOffset: index - 1)
            }
        }
        .accessibilityAction(named: "Move Down") {
            if index < count - 1 {
                priority.move(kind, fromOffsets: [index], toOffset: index + 2)
            }
        }
    }
}
