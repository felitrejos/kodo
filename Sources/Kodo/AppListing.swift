import Foundation

/// Which apps get a row: an app has to play for a moment to earn one, and keeps it for a
/// while after it pauses, so a song you paused doesn't vanish at once.
struct AppListing {
    /// How long an app has to play before it gets a row, so a dictation chime or a
    /// notification doesn't add one.
    static let playingToBeListed: TimeInterval = 2
    /// How long a paused app keeps its row. Adjusted apps keep theirs while they run.
    static let pausedAppLinger: TimeInterval = 10 * 60

    /// When each app last played.
    private var lastHeard: [String: Date] = [:]
    /// When each app started its current stretch of playing.
    private var playingSince: [String: Date] = [:]

    init(listing ids: [String] = [], at now: Date = .now) {
        lastHeard = Dictionary(uniqueKeysWithValues: ids.map { ($0, now) })
    }

    var listed: Set<String> {
        Set(lastHeard.keys)
    }

    mutating func update(_ apps: [AudioApp], at now: Date) {
        for app in apps {
            guard app.isPlaying else {
                playingSince[app.id] = nil
                continue
            }
            let since = playingSince[app.id] ?? now
            playingSince[app.id] = since
            if now.timeIntervalSince(since) >= Self.playingToBeListed {
                lastHeard[app.id] = now
            }
        }
        let cutoff = now.addingTimeInterval(-Self.pausedAppLinger)
        lastHeard = lastHeard.filter { $0.value > cutoff }
    }
}
