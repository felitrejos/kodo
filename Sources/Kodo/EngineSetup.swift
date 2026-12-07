import CoreAudio

/// What one engine has to be running. Rebuilding is only needed when this changes; app
/// volumes and mutes change in place.
struct EngineSetup: Equatable {
    var outputs: [AudioObjectID]
    /// Speaker Sync captures every app; otherwise only the apps sent to this engine.
    var capturesEverything: Bool
    /// The device whose clock the others follow.
    var clockUID: String?
    var bufferFrames: UInt32?
}
