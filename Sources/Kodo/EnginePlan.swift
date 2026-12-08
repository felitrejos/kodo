import CoreAudio

/// Which engines have to run for what you asked Kodo to do.
enum EnginePlan {
    /// Wireless speakers playing together get a roomier IO buffer: drift correction gets more slack, and the
    /// extra 12 ms is nothing next to Bluetooth's quarter of a second.
    static let wirelessBufferFrames: UInt32 = 1024

    /// - Parameters:
    ///   - sync: The speakers playing together and the lead they follow.
    ///   - destinations: Where the apps Kodo captures are sent.
    ///   - levelled: The UIDs of speakers Kodo turns up or down itself. When the Mac plays
    ///     through one, Kodo captures everything to set its level.
    static func setups(
        sync: (speakers: [AudioDevice], leadUID: String?)?, destinations: Set<Destination>,
        defaultOutputID: AudioObjectID?, levelled: Set<String>, outputs: [AudioDevice]
    ) -> [Destination: EngineSetup] {
        var setups: [Destination: EngineSetup] = [:]
        if let sync {
            setups[.kodo] = EngineSetup(
                outputs: sync.speakers.map(\.id),
                capturesEverything: true,
                isSync: true,
                clockUID: sync.leadUID,
                bufferFrames: sync.speakers.count > 1 && sync.speakers.contains(where: \.isWireless) ? wirelessBufferFrames : nil)
        } else if let output = outputs.first(where: { $0.id == defaultOutputID }) {
            let isLevelled = levelled.contains(output.uid)
            if isLevelled || destinations.contains(.kodo) {
                setups[.kodo] = EngineSetup(outputs: [output.id], capturesEverything: isLevelled)
            }
        }
        for output in outputs where destinations.contains(.device(uid: output.uid)) {
            setups[.device(uid: output.uid)] = EngineSetup(outputs: [output.id], capturesEverything: false)
        }
        return setups
    }
}
