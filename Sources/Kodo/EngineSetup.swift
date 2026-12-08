import CoreAudio

/// What one engine has to be running. Rebuilding is only needed when this changes; app
/// volumes and mutes change in place.
struct EngineSetup: Equatable {
    var outputs: [AudioObjectID]
    /// Speakers playing together, or a speaker Kodo sets the volume of, capture every app; otherwise only
    /// the apps sent to this engine.
    var capturesEverything: Bool
    /// Whether this engine plays speakers in sync, the one Align and the sync check use.
    var isSync = false
    /// The device whose clock the others follow.
    var clockUID: String?
    var bufferFrames: UInt32?
}
