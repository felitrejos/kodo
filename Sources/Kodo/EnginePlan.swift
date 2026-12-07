import CoreAudio

/// Which engines have to run for what you asked Kodo to do.
enum EnginePlan {
    /// A wireless group gets a roomier IO buffer: drift correction gets more slack, and the
    /// extra 12 ms is nothing next to Bluetooth's quarter of a second.
    static let wirelessBufferFrames: UInt32 = 1024

    /// - Parameters:
    ///   - sync: The group's speakers and the lead they follow, while Sync plays them.
    ///   - destinations: Where the apps Kodo captures are sent.
    static func setups(
        sync: (speakers: [AudioDevice], leadUID: String?)?, destinations: Set<Destination>,
        defaultOutputID: AudioObjectID?, outputs: [AudioDevice]
    ) -> [Destination: EngineSetup] {
        var setups: [Destination: EngineSetup] = [:]
        if let sync {
            setups[.kodo] = EngineSetup(
                outputs: sync.speakers.map(\.id),
                capturesEverything: true,
                clockUID: sync.leadUID,
                bufferFrames: sync.speakers.count > 1 && sync.speakers.contains(where: \.isWireless) ? wirelessBufferFrames : nil)
        } else if destinations.contains(.kodo), let defaultOutputID, outputs.contains(where: { $0.id == defaultOutputID }) {
            setups[.kodo] = EngineSetup(outputs: [defaultOutputID], capturesEverything: false)
        }
        for output in outputs where destinations.contains(.device(uid: output.uid)) {
            setups[.device(uid: output.uid)] = EngineSetup(outputs: [output.id], capturesEverything: false)
        }
        return setups
    }
}
