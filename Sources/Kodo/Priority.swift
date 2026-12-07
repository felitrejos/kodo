import KodoCore

/// Your order for speakers and for mics, and every device Kodo has seen in them.
@MainActor
final class Priority {
    enum Kind {
        case outputs, inputs

        fileprivate var setting: WritableKeyPath<KodoSettings, DeviceRanking> {
            switch self {
            case .outputs: \.outputRanking
            case .inputs: \.inputRanking
            }
        }
    }

    private let store: SettingsStore
    private let devices: Devices

    init(store: SettingsStore, devices: Devices) {
        self.store = store
        self.devices = devices
    }

    func ranking(_ kind: Kind) -> DeviceRanking {
        store.settings[keyPath: kind.setting]
    }

    /// Adds the devices connected now to the bottom of their lists, and keeps the names of
    /// the ones already there current. Speakers you hid stay out, since Kodo leaves them alone.
    func learnDevices() {
        learn(devices.listedOutputs, into: .outputs)
        learn(devices.inputs, into: .inputs)
    }

    private func learn(_ seen: [AudioDevice], into kind: Kind) {
        var updated = ranking(kind)
        if updated.learn(seen.map { (uid: $0.uid, name: $0.name) }) {
            store.settings[keyPath: kind.setting] = updated
        }
    }
}
