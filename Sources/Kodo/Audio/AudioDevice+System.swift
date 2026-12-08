import AudioToolbox
import CoreAudio

/// The Mac's own output setting and each device's hardware volume: what Control Center's
/// Sound module changes.
extension AudioDevice {
    static var defaultOutputID: AudioObjectID? {
        let id = (try? AudioObjectID.system.read(kAudioHardwarePropertyDefaultOutputDevice, default: AudioObjectID(0))) ?? 0
        return id == kAudioObjectUnknown ? nil : id
    }

    /// Whether the device is still there to play to.
    var isAlive: Bool {
        Self.isAlive(id)
    }

    /// The devices Core Audio has that are still alive, of any kind.
    static func aliveIDs() -> Set<AudioObjectID> {
        Set(allIDs().filter(isAlive))
    }

    private static func isAlive(_ id: AudioObjectID) -> Bool {
        ((try? id.read(kAudioDevicePropertyDeviceIsAlive, default: UInt32(1))) ?? 1) != 0
    }

    func makeDefaultOutput() throws {
        try AudioObjectID.system.write(kAudioHardwarePropertyDefaultOutputDevice, id)
    }

    static var volumeAddress: AudioObjectPropertyAddress {
        AudioObjectID.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioObjectPropertyScopeOutput)
    }

    /// The device's own volume, if it has one you can set. Many HDMI and some USB devices don't.
    var hardwareVolume: Float? {
        var address = Self.volumeAddress
        guard id.canSet(address) else {
            return nil
        }
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &volume) == noErr else {
            return nil
        }
        return volume
    }

    func setHardwareVolume(_ volume: Float) {
        var address = Self.volumeAddress
        var volume = Float32(min(max(volume, 0), 1))
        AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &volume)
    }

    static var muteAddress: AudioObjectPropertyAddress {
        AudioObjectID.address(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput)
    }

    /// The device's own mute switch, if it has one.
    var hardwareMute: Bool? {
        var address = Self.muteAddress
        guard id.canSet(address) else {
            return nil
        }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &muted) == noErr else {
            return nil
        }
        return muted != 0
    }

    func setHardwareMute(_ muted: Bool) {
        var address = Self.muteAddress
        var value: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }
}

extension AudioObjectID {
    func canSet(_ address: AudioObjectPropertyAddress) -> Bool {
        var address = address
        var settable: DarwinBoolean = false
        return AudioObjectHasProperty(self, &address) && AudioObjectIsPropertySettable(self, &address, &settable) == noErr && settable.boolValue
    }
}
