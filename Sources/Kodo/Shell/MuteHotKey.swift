import Carbon.HIToolbox

/// The shortcut that mutes and unmutes the mic from any app. Carbon's hot keys need no
/// Accessibility permission, unlike watching every key press. It lets go while Settings
/// records a new one, so typing the same combination there doesn't toggle the mic.
@MainActor
final class MuteHotKey {
    private let microphone: Microphone
    private let problems: Problems
    private var hotKey: EventHotKeyRef?

    /// Lives as long as Kodo: the handler holds it unretained.
    init(model: KodoModel) {
        microphone = model.microphone
        problems = model.problems
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, owner in
            let hotKey = Unmanaged<MuteHotKey>.fromOpaque(owner!).takeUnretainedValue()
            MainActor.assumeIsolated {
                hotKey.microphone.toggleMute()
            }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), nil)
        Task {
            var registered: Shortcut?
            for await shortcut in Observations({ model.isRecordingShortcut ? nil : model.muteShortcut }) where shortcut != registered {
                register(shortcut)
                registered = shortcut
            }
        }
    }

    private func register(_ shortcut: Shortcut?) {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        guard let shortcut else {
            return
        }
        let status = RegisterEventHotKey(
            shortcut.keyCode, shortcut.carbonModifiers, EventHotKeyID(signature: 0x4B6F_646F, id: 1), GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr {
            problems.show("Couldn't use \(shortcut) to mute the mic.")
        }
    }
}
