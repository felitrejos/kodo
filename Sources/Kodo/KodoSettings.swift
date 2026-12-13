import Foundation

/// What Kodo remembers between launches, keyed by device UID and bundle ID so it survives
/// reconnects and relaunches.
struct KodoSettings: Codable, Equatable {
    /// The speakers you ticked: one plays like any Mac output, two or more play in sync.
    /// Launch fills it when empty: with the Mac's output, the speakers you last played
    /// together, or the built-in speakers.
    var ticks: Set<String> = []
    /// The last speakers you played together, which picking Kodo in the Sound menu brings back.
    var lastTogether: Set<String> = []
    /// The names of the speakers in `ticks` and `lastTogether`, for listing those that aren't
    /// connected.
    var speakerNames: [String: String] = [:]
    /// Alignment results, one for each set of speakers you aligned.
    var alignments: [SpeakerSet] = []
    /// Speakers you hid from the menu.
    var hiddenOutputs: Set<String> = []

    /// Per-app volume and mute, keyed by bundle ID. Muted apps keep their volume for later.
    var appVolumes: [String: Float] = [:]
    var mutedApps: Set<String> = []
    /// Apps sent to one speaker instead of wherever Kodo plays: bundle ID to device UID.
    var appRoutes: [String: String] = [:]
    /// Apps you hid from the menu. Kodo leaves them alone at full volume.
    var hiddenApps: Set<String> = []
    /// Kodo's own volume and mute for speakers that have none, like most monitors, keyed by
    /// device UID. A speaker is in `kodoVolumes` while Kodo turns it up or down.
    var kodoVolumes: [String: Float] = [:]
    var kodoMutes: Set<String> = []

    /// The driver version you said Not Now to updating to.
    var skippedDriverVersion: String?

    private static let key = "settings"

    init() {}

    private enum CodingKeys: String, CodingKey {
        case ticks, lastTogether, speakerNames, alignments, hiddenOutputs
        case appVolumes, mutedApps, appRoutes, hiddenApps, kodoVolumes, kodoMutes, skippedDriverVersion
    }

    /// Saves from before ticks, read once: named groups with a Speaker Sync switch, and
    /// before groups, one set of speakers whose alignment sat at the top level.
    private enum LegacyKeys: String, CodingKey {
        case groups, activeGroupID, syncEnabled, selectedOutputs
    }

    private struct LegacyGroup: Decodable {
        var id: UUID?
        var outputs: Set<String>?
    }

    /// Fields added later are missing from older saves; default them instead of losing the rest.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        if let ticks = try container.decodeIfPresent(Set<String>.self, forKey: .ticks) {
            self.ticks = ticks
            lastTogether = try container.decodeIfPresent(Set<String>.self, forKey: .lastTogether) ?? []
            speakerNames = try container.decodeIfPresent([String: String].self, forKey: .speakerNames) ?? [:]
        } else {
            try carryOverSync(from: legacy)
        }
        if let alignments = try container.decodeIfPresent([SpeakerSet].self, forKey: .alignments) {
            self.alignments = alignments
        } else if let groups = try legacy.decodeIfPresent([SpeakerSet].self, forKey: .groups) {
            alignments = Self.carriedOver(groups)
        } else {
            var set = try SpeakerSet(from: decoder)
            set.speakers = try legacy.decodeIfPresent(Set<String>.self, forKey: .selectedOutputs) ?? []
            alignments = Self.carriedOver([set])
        }
        hiddenOutputs = try container.decodeIfPresent(Set<String>.self, forKey: .hiddenOutputs) ?? []
        appVolumes = try container.decodeIfPresent([String: Float].self, forKey: .appVolumes) ?? [:]
        mutedApps = try container.decodeIfPresent(Set<String>.self, forKey: .mutedApps) ?? []
        // Saves from 0.4.0 and before kept an app turned all the way down at 0, which is mute
        // now, and could boost one past full volume, which Kodo no longer does.
        for (id, volume) in appVolumes where volume == 0 || volume > 1 {
            appVolumes[id] = nil
            if volume == 0 {
                mutedApps.insert(id)
            }
        }
        appRoutes = try container.decodeIfPresent([String: String].self, forKey: .appRoutes) ?? [:]
        hiddenApps = try container.decodeIfPresent(Set<String>.self, forKey: .hiddenApps) ?? []
        kodoVolumes = try container.decodeIfPresent([String: Float].self, forKey: .kodoVolumes) ?? [:]
        kodoMutes = try container.decodeIfPresent(Set<String>.self, forKey: .kodoMutes) ?? []
        skippedDriverVersion = try container.decodeIfPresent(String.self, forKey: .skippedDriverVersion)
    }

    /// The group Sync played is ticked if Sync was on, and becomes the speakers you last played
    /// together if it had two or more.
    private mutating func carryOverSync(from legacy: KeyedDecodingContainer<LegacyKeys>) throws {
        let groups = try legacy.decodeIfPresent([LegacyGroup].self, forKey: .groups) ?? []
        let activeID = try legacy.decodeIfPresent(UUID.self, forKey: .activeGroupID)
        let selected = try legacy.decodeIfPresent(Set<String>.self, forKey: .selectedOutputs)
        let active = (groups.first { $0.id == activeID } ?? groups.first)?.outputs ?? selected ?? []
        if active.count > 1 {
            lastTogether = active
        }
        if try legacy.decodeIfPresent(Bool.self, forKey: .syncEnabled) == true {
            ticks = active
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ticks, forKey: .ticks)
        try container.encode(lastTogether, forKey: .lastTogether)
        try container.encode(speakerNames, forKey: .speakerNames)
        try container.encode(alignments, forKey: .alignments)
        try container.encode(hiddenOutputs, forKey: .hiddenOutputs)
        try container.encode(appVolumes, forKey: .appVolumes)
        try container.encode(mutedApps, forKey: .mutedApps)
        try container.encode(appRoutes, forKey: .appRoutes)
        try container.encode(hiddenApps, forKey: .hiddenApps)
        try container.encode(kodoVolumes, forKey: .kodoVolumes)
        try container.encode(kodoMutes, forKey: .kodoMutes)
        try container.encodeIfPresent(skippedDriverVersion, forKey: .skippedDriverVersion)
    }

    /// Alignments saved on groups, before they belonged to a set of speakers: those of two or
    /// more speakers with something measured, the newest where groups shared their speakers.
    private static func carriedOver(_ saved: [SpeakerSet]) -> [SpeakerSet] {
        let aligned = saved.filter { $0.speakers.count > 1 && $0.isAligned }
        let newestFirst = aligned.sorted { ($0.calibratedAt ?? .distantPast) > ($1.calibratedAt ?? .distantPast) }
        var seen: Set<Set<String>> = []
        return newestFirst.filter { seen.insert($0.speakers).inserted }
    }

    /// Saved measurements whose runs disagreed by more than this are dropped at launch.
    static let trustedSpread = 0.005

    /// Whether a volume is close enough to 100% that Kodo has nothing to do for it.
    static func isFullVolume(_ volume: Float) -> Bool {
        abs(volume - 1) < 0.005
    }

    /// Drops what shouldn't carry over into a new launch: alignments whose runs disagreed
    /// wildly, from before results had to agree, where the approximate alignment is safer;
    /// apps and speakers left at full volume and otherwise untouched, which Kodo shouldn't
    /// capture; and anything set for an app you hid, which Kodo leaves alone.
    mutating func tidyForLaunch() {
        for index in alignments.indices {
            alignments[index].measurements = alignments[index].measurements.filter { $0.value.spread <= Self.trustedSpread }
        }
        appVolumes = appVolumes.filter { id, volume in
            !hiddenApps.contains(id) && (!Self.isFullVolume(volume) || mutedApps.contains(id) || appRoutes[id] != nil)
        }
        mutedApps.subtract(hiddenApps)
        appRoutes = appRoutes.filter { !hiddenApps.contains($0.key) }
        kodoVolumes = kodoVolumes.filter { uid, volume in !Self.isFullVolume(volume) || kodoMutes.contains(uid) }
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
