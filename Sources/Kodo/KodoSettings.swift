import Foundation
import KodoCore

/// What Kodo remembers between launches, keyed by device UID and bundle ID so it survives
/// reconnects and relaunches.
struct KodoSettings: Codable, Equatable {
    /// Always at least one; the menu shows the active one.
    var groups = [SpeakerGroup(name: "My Speakers")]
    var activeGroupID: UUID
    /// Whether you turned Speaker Sync on. It stays on while the group's speakers are away,
    /// so they pick up where they left off when they reconnect.
    var syncEnabled = false
    /// Speakers you hid from the menu.
    var hiddenOutputs: Set<String> = []

    /// Per-app volume and mute, keyed by bundle ID. Muted apps keep their volume for later.
    var appVolumes: [String: Float] = [:]
    var mutedApps: Set<String> = []
    /// Apps sent to one speaker instead of wherever Kodo plays: bundle ID to device UID.
    var appRoutes: [String: String] = [:]
    /// Apps you hid from the menu. Kodo leaves them alone at full volume.
    var hiddenApps: Set<String> = []

    /// The real speaker the Mac played through before you picked Kodo in Sound, to go back
    /// to when Sync turns off.
    var lastOutputUID: String?
    /// You said Not Now to adding Kodo to the Sound list.
    var declinedSoundMenu = false
    /// The driver version you said Not Now to updating to.
    var skippedDriverVersion: String?
    /// The shortcut that mutes and unmutes the mic from any app, if you set one.
    var muteShortcut: Shortcut?
    /// Your order for speakers and for mics, for the Mac to switch to when devices come and go.
    var outputRanking = DeviceRanking()
    var inputRanking = DeviceRanking()
    /// Setups you saved to switch back to in one go.
    var scenes: [SavedScene] = []

    private static let key = "settings"

    init() {
        activeGroupID = groups[0].id
    }

    private enum CodingKeys: String, CodingKey {
        case groups, activeGroupID, syncEnabled, hiddenOutputs
        case appVolumes, mutedApps, appRoutes, hiddenApps, lastOutputUID, declinedSoundMenu, skippedDriverVersion, muteShortcut
        case outputRanking, inputRanking, scenes
        // From before groups existed, read once to build the first group.
        case selectedOutputs, volumes, mutedOutputs, measurements, trims, calibratedAt
    }

    /// Fields added later are missing from older saves; default them instead of losing the rest.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let groups = try container.decodeIfPresent([SpeakerGroup].self, forKey: .groups), !groups.isEmpty {
            self.groups = groups
        } else {
            var group = SpeakerGroup(name: "My Speakers")
            group.outputs = try container.decodeIfPresent(Set<String>.self, forKey: .selectedOutputs) ?? []
            group.volumes = try container.decodeIfPresent([String: Float].self, forKey: .volumes) ?? [:]
            group.mutedOutputs = try container.decodeIfPresent(Set<String>.self, forKey: .mutedOutputs) ?? []
            group.measurements = try container.decodeIfPresent([String: Measurement].self, forKey: .measurements) ?? [:]
            group.drifts = try container.decodeIfPresent([String: Double].self, forKey: .trims) ?? [:]
            group.calibratedAt = try container.decodeIfPresent(Date.self, forKey: .calibratedAt)
            groups = [group]
        }
        let activeID = try container.decodeIfPresent(UUID.self, forKey: .activeGroupID)
        activeGroupID = groups.contains { $0.id == activeID } ? activeID ?? groups[0].id : groups[0].id
        syncEnabled = try container.decodeIfPresent(Bool.self, forKey: .syncEnabled) ?? false
        hiddenOutputs = try container.decodeIfPresent(Set<String>.self, forKey: .hiddenOutputs) ?? []
        appVolumes = try container.decodeIfPresent([String: Float].self, forKey: .appVolumes) ?? [:]
        mutedApps = try container.decodeIfPresent(Set<String>.self, forKey: .mutedApps) ?? []
        appRoutes = try container.decodeIfPresent([String: String].self, forKey: .appRoutes) ?? [:]
        hiddenApps = try container.decodeIfPresent(Set<String>.self, forKey: .hiddenApps) ?? []
        lastOutputUID = try container.decodeIfPresent(String.self, forKey: .lastOutputUID)
        declinedSoundMenu = try container.decodeIfPresent(Bool.self, forKey: .declinedSoundMenu) ?? false
        skippedDriverVersion = try container.decodeIfPresent(String.self, forKey: .skippedDriverVersion)
        muteShortcut = try container.decodeIfPresent(Shortcut.self, forKey: .muteShortcut)
        outputRanking = try container.decodeIfPresent(DeviceRanking.self, forKey: .outputRanking) ?? DeviceRanking()
        inputRanking = try container.decodeIfPresent(DeviceRanking.self, forKey: .inputRanking) ?? DeviceRanking()
        scenes = try container.decodeIfPresent([SavedScene].self, forKey: .scenes) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(groups, forKey: .groups)
        try container.encode(activeGroupID, forKey: .activeGroupID)
        try container.encode(syncEnabled, forKey: .syncEnabled)
        try container.encode(hiddenOutputs, forKey: .hiddenOutputs)
        try container.encode(appVolumes, forKey: .appVolumes)
        try container.encode(mutedApps, forKey: .mutedApps)
        try container.encode(appRoutes, forKey: .appRoutes)
        try container.encode(hiddenApps, forKey: .hiddenApps)
        try container.encodeIfPresent(lastOutputUID, forKey: .lastOutputUID)
        try container.encode(declinedSoundMenu, forKey: .declinedSoundMenu)
        try container.encodeIfPresent(skippedDriverVersion, forKey: .skippedDriverVersion)
        try container.encodeIfPresent(muteShortcut, forKey: .muteShortcut)
        try container.encode(outputRanking, forKey: .outputRanking)
        try container.encode(inputRanking, forKey: .inputRanking)
        try container.encode(scenes, forKey: .scenes)
    }

    /// The group the menu shows and Sync plays.
    var activeGroup: SpeakerGroup {
        get {
            groups.first { $0.id == activeGroupID } ?? groups[0]
        }
        set {
            guard let index = groups.firstIndex(where: { $0.id == activeGroupID }) else {
                groups[0] = newValue
                return
            }
            groups[index] = newValue
        }
    }

    /// Saved measurements whose runs disagreed by more than this are dropped at launch.
    static let trustedSpread = 0.005

    /// Whether an app's volume is close enough to 100% that Kodo has nothing to do for it.
    static func isFullVolume(_ volume: Float) -> Bool {
        abs(volume - 1) < 0.005
    }

    /// Drops what shouldn't carry over into a new launch: alignments whose runs disagreed
    /// wildly, from before results had to agree, where the approximate alignment is safer;
    /// apps left at full volume and otherwise untouched, which Kodo shouldn't capture; and
    /// anything set for an app you hid, which Kodo leaves alone.
    mutating func tidyForLaunch() {
        for index in groups.indices {
            groups[index].measurements = groups[index].measurements.filter { $0.value.spread <= Self.trustedSpread }
        }
        appVolumes = appVolumes.filter { id, volume in
            !hiddenApps.contains(id) && (!Self.isFullVolume(volume) || mutedApps.contains(id) || appRoutes[id] != nil)
        }
        mutedApps.subtract(hiddenApps)
        appRoutes = appRoutes.filter { !hiddenApps.contains($0.key) }
    }

    static func load(from defaults: UserDefaults) -> KodoSettings {
        guard
            let data = defaults.data(forKey: key),
            let settings = try? JSONDecoder().decode(KodoSettings.self, from: data)
        else {
            return KodoSettings()
        }
        return settings
    }

    func save(to defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(self) else {
            return
        }
        defaults.set(data, forKey: Self.key)
    }
}
