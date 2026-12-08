import Foundation

/// A saved set of speakers that play together, like "Living room" or "Desk".
struct SpeakerGroup: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    /// Device UIDs, which survive reconnects and reboots.
    var outputs: Set<String> = []

    init(name: String) {
        self.name = name
    }

    /// Fields added later are missing from older saves; default them instead of losing the rest.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Speakers"
        outputs = try container.decodeIfPresent(Set<String>.self, forKey: .outputs) ?? []
    }
}
