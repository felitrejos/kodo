import CoreAudio

/// Each group speaker's volume as a share of the Mac output's, so the volume keys can move
/// the whole group without changing its balance.
struct VolumeBalance {
    typealias Level = (id: AudioObjectID, volume: Float)

    private(set) var shares: [AudioObjectID: Float] = [:]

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

/// The volume keys and Control Center change only the Mac's output. While Sync plays, Kodo
/// carries the same change over to every other speaker in the group, keeping their balance,
/// so the keys turn the whole group up and down.
@MainActor
final class VolumeKeys {
    private let devices: Devices
    private let isPreview: Bool
    private var balance = VolumeBalance()
    /// The Mac output's last known volume and mute, to tell the volume keys apart from
    /// Kodo's own changes.
    private var followedVolume: Float?
    private var followedMute: Bool?
    /// Takes the Mac output's settled level as the new balance once Kodo's writes stop echoing.
    private var settleTask: Task<Void, Never>?

    init(devices: Devices, isPreview: Bool) {
        self.devices = devices
        self.isPreview = isPreview
    }

    /// Notes how loud each group speaker is next to the Mac's output, the balance the volume
    /// keys keep. Called after anything that changes it on purpose.
    func remember(group: [AudioDevice]) {
        guard let defaultOutputID = devices.defaultOutputID else {
            return
        }
        followedVolume = devices.hardwareVolumes[defaultOutputID]
        followedMute = devices.hardwareMutes[defaultOutputID]
        guard let level = followedVolume else {
            return
        }
        balance.remember(level: level, volumes: levels(of: group))
    }

    /// Takes in the Mac output's current level, and while Sync plays `group`, carries a change
    /// over to the group's other speakers.
    func follow(group: [AudioDevice]?) {
        guard !isPreview, settleTask == nil, let output = devices.defaultOutput, !devices.isSettling(output.id) else {
            return
        }
        let volume = output.hardwareVolume
        let muted = output.hardwareMute
        defer {
            followedVolume = volume
            followedMute = muted
        }
        // The menu bar icon and the output's slider show these, and with the menu closed
        // this listener is what keeps them current.
        devices.note(volume: volume, muted: muted, of: output.id)
        guard let group, let volume, let previous = followedVolume else {
            return
        }
        let others = group.filter { $0.id != output.id }

        if let muted, let wasMuted = followedMute, muted != wasMuted {
            for other in others where devices.hardwareMutes[other.id] != nil {
                setMute(muted, for: other)
            }
        }
        guard abs(volume - previous) > 0.001 else {
            return
        }
        for level in balance.follow(from: previous, to: volume, volumes: levels(of: others)) {
            if let other = others.first(where: { $0.id == level.id }) {
                devices.writeVolume(level.volume, to: other)
            }
        }
    }

    /// You moved one speaker on purpose, which sets a new balance for the keys to keep. When
    /// it's the Mac's output, the balance waits until Kodo's own writes stop echoing back.
    func moved(_ output: AudioDevice, group: @escaping () -> [AudioDevice]) {
        if output.id == devices.defaultOutputID {
            settle(group: group)
        }
        remember(group: group())
    }

    func setMute(_ muted: Bool, for output: AudioDevice) {
        devices.writeMute(muted, to: output)
        if output.id == devices.defaultOutputID {
            followedMute = muted
        }
    }

    /// Ignores the Mac output's volume changes until Kodo's own writes stop echoing back, then
    /// takes the level the speaker settled on as the new balance, never as a key press.
    private func settle(group: @escaping () -> [AudioDevice]) {
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: Devices.volumeSettleTime)
            guard !Task.isCancelled, let self else {
                return
            }
            settleTask = nil
            if let output = devices.defaultOutput, let settled = output.hardwareVolume {
                devices.note(volume: settled, muted: nil, of: output.id)
            }
            remember(group: group())
        }
    }

    private func levels(of speakers: [AudioDevice]) -> [VolumeBalance.Level] {
        speakers.compactMap { speaker in
            devices.hardwareVolumes[speaker.id].map { (speaker.id, $0) }
        }
    }
}
