import KodoCore

/// Your order for speakers and for mics. When a device connects or leaves, the Mac switches
/// to the highest one connected; whatever you pick yourself afterwards stays until the next.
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
    private let rooms: Rooms
    private let soundMenu: SoundMenuDriver
    private let microphone: Microphone

    init(store: SettingsStore, devices: Devices, rooms: Rooms, soundMenu: SoundMenuDriver, microphone: Microphone) {
        self.store = store
        self.devices = devices
        self.rooms = rooms
        self.soundMenu = soundMenu
        self.microphone = microphone
    }

    func ranking(_ kind: Kind) -> DeviceRanking {
        store.settings[keyPath: kind.setting]
    }

    func setOn(_ isOn: Bool, for kind: Kind) {
        store.settings[keyPath: kind.setting].isOn = isOn
    }

    func move(_ kind: Kind, fromOffsets offsets: Set<Int>, toOffset destination: Int) {
        store.settings[keyPath: kind.setting].move(fromOffsets: offsets, toOffset: destination)
    }

    func setNeverUse(_ neverUse: Bool, for uid: String, in kind: Kind) {
        store.settings[keyPath: kind.setting].setNeverUse(neverUse, for: uid)
    }

    func forget(_ uid: String, in kind: Kind) {
        store.settings[keyPath: kind.setting].forget(uid)
    }

    /// Adds the devices connected now to the bottom of their lists, and keeps the names of
    /// the ones already there current. Speakers you hid stay out, since Kodo leaves them alone.
    func learnDevices() {
        learn(devices.listedOutputs, into: .outputs)
        learn(devices.inputs, into: .inputs)
    }

    /// Learns the devices, then switches the Mac to the highest speaker if a speaker connected
    /// or left, and to the highest mic if a mic did. While Sync is on, or the Sound menu driver
    /// installs, the Mac's output stays where it is.
    func devicesConnectedOrLeft(outputs: Bool, inputs: Bool) {
        learnDevices()
        if outputs, !rooms.isSyncEnabled, !soundMenu.isInstalling,
           let best = ranking(.outputs).best(of: devices.listedOutputs), best.id != devices.defaultOutputID {
            rooms.choose(best)
        }
        if inputs, let best = ranking(.inputs).best(of: devices.inputs), best.id != devices.defaultInputID {
            microphone.choose(best)
        }
    }

    private func learn(_ seen: [AudioDevice], into kind: Kind) {
        var updated = ranking(kind)
        if updated.learn(seen.map { (uid: $0.uid, name: $0.name) }) {
            store.settings[keyPath: kind.setting] = updated
        }
    }
}

extension DeviceRanking {
    /// The highest of `devices` to switch to, or nil when none is or the list is off.
    func best(of devices: [AudioDevice]) -> AudioDevice? {
        best(among: Set(devices.map(\.uid))).flatMap { uid in devices.first { $0.uid == uid } }
    }
}
