/// What an action changed that the running audio has to catch up with.
enum AudioChange {
    /// Which engines run, which speakers they play, or which apps they capture.
    case engines
    /// Delays and volumes inside the running engines.
    case mix
    /// Whether Sync is on, or the group's name: what the Control Center control shows.
    case syncState
}
