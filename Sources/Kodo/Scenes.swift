import Foundation

/// An app's volume, mute and speaker as a scene keeps them.
struct AppMix: Codable, Equatable {
    var volume: Float
    var muted: Bool
    /// The UID of the speaker the app was sent to, if any.
    var routeUID: String?
}

/// A setup saved to switch back to in one go: the room and whether Sync plays it, the apps,
/// and the mic.
struct SavedScene: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var groupID: SpeakerGroup.ID
    var syncOn: Bool
    /// Every app listed when the scene was saved, by bundle ID.
    var apps: [String: AppMix]
    var inputUID: String?
    var micMuted: Bool
}

/// Your saved scenes. Applying one sets only what it saved: apps that came along later keep
/// their volume, and a mic that isn't connected stays unchosen, though the mute still applies.
@MainActor
final class Scenes {
    private let store: SettingsStore
    private let rooms: Rooms
    private let mixer: Mixer
    private let devices: Devices
    private let microphone: Microphone

    init(store: SettingsStore, rooms: Rooms, mixer: Mixer, devices: Devices, microphone: Microphone) {
        self.store = store
        self.rooms = rooms
        self.mixer = mixer
        self.devices = devices
        self.microphone = microphone
    }

    var scenes: [SavedScene] {
        store.settings.scenes
    }

    /// Saves the room, Sync, every app listed and the mic as they are now. A blank name
    /// becomes "Scene 1", "Scene 2" and so on.
    func save(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        store.settings.scenes.append(SavedScene(
            name: trimmed.isEmpty ? nextFreeSceneName : trimmed, groupID: rooms.group.id, syncOn: rooms.isSyncEnabled, apps: mixer.visibleMix,
            inputUID: devices.defaultInput?.uid, micMuted: microphone.isMuted))
    }

    private var nextFreeSceneName: String {
        let taken = Set(scenes.map(\.name))
        return (1...).lazy.map { "Scene \($0)" }.first { !taken.contains($0) }!
    }

    /// The mute goes first, so the mic switched to is never live for a moment. The room goes
    /// last, so a problem starting Sync stays on screen, and Sync turns off before the group
    /// changes, so the engines rebuild once.
    func apply(_ id: SavedScene.ID) {
        guard let scene = scenes.first(where: { $0.id == id }) else {
            return
        }
        microphone.setMuted(scene.micMuted)
        if let input = devices.inputs.first(where: { $0.uid == scene.inputUID }), input.id != devices.defaultInputID {
            microphone.choose(input)
        }
        mixer.apply(scene.apps)
        if !scene.syncOn, rooms.isSyncEnabled {
            rooms.setSyncOn(false)
        }
        if scene.groupID != rooms.group.id {
            rooms.selectGroup(scene.groupID)
        }
        if scene.syncOn, !rooms.isSyncEnabled {
            rooms.setSyncOn(true)
        }
    }

    func delete(_ id: SavedScene.ID) {
        store.settings.scenes.removeAll { $0.id == id }
    }
}
