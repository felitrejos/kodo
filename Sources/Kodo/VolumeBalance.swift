import CoreAudio

/// Each speaker's volume as a share of the Mac output's, so the volume keys can move speakers
/// playing together without changing their balance.
struct VolumeBalance {
    typealias Level = (id: AudioObjectID, volume: Float)

    private var shares: [AudioObjectID: Float] = [:]

    /// Notes each speaker's volume next to the Mac output's `level`. A silent output keeps the
    /// balance it had.
    mutating func remember(level: Float, volumes: [Level]) {
        guard level > 0.001 else {
            return
        }
        shares = Dictionary(uniqueKeysWithValues: volumes.map { ($0.id, $0.volume / level) })
    }

    /// The volumes that keep every speaker's share as the Mac output moves from `previous` to
    /// `level`. A speaker that joined since the balance was noted takes its share from now.
    mutating func follow(from previous: Float, to level: Float, volumes: [Level]) -> [Level] {
        volumes.map { speaker in
            let share = shares[speaker.id] ?? (previous > 0.001 ? speaker.volume / previous : 1)
            shares[speaker.id] = share
            return (speaker.id, min(max(share * level, 0), 1))
        }
    }
}
