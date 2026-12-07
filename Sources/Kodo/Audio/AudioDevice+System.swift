import AudioToolbox
import CoreAudio

/// The Mac's own output setting and each device's hardware volume: what Control Center's
/// Sound module changes.
extension AudioDevice {
    static var defaultOutputID: AudioObjectID? {
        let id = (try? AudioObjectID.system.read(kAudioHardwarePropertyDefaultOutputDevice, default: AudioObjectID(0))) ?? 0
        return id == kAudioObjectUnknown ? nil : id
    }

    func makeDefaultOutput() throws {
        try AudioObjectID.system.write(kAudioHardwarePropertyDefaultOutputDevice, id)
    }

    static var defaultInputID: AudioObjectID? {
        let id = (try? AudioObjectID.system.read(kAudioHardwarePropertyDefaultInputDevice, default: AudioObjectID(0))) ?? 0
        return id == kAudioObjectUnknown ? nil : id
    }

    func makeDefaultInput() throws {
        try AudioObjectID.system.write(kAudioHardwarePropertyDefaultInputDevice, id)
    }

    private static var volumeAddress: AudioObjectPropertyAddress {
        AudioObjectID.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioObjectPropertyScopeOutput)
    }

    /// The device's own volume, if it has one you can set. Many HDMI and some USB devices don't.
    var hardwareVolume: Float? {
        var address = Self.volumeAddress
        var settable: DarwinBoolean = false
        guard
            AudioObjectHasProperty(id, &address),
            AudioObjectIsPropertySettable(id, &address, &settable) == noErr,
            settable.boolValue
        else {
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

    /// The device's own mute switch, if it has one.
    var hardwareMute: Bool? {
        mute(scope: kAudioObjectPropertyScopeOutput)
    }

    func setHardwareMute(_ muted: Bool) {
        try? id.write(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput, UInt32(muted ? 1 : 0))
    }

    /// The mic's own mute switch, if it has one. The iPhone's mic, for one, has none.
    var inputMute: Bool? {
        mute(scope: kAudioObjectPropertyScopeInput)
    }

    func setInputMute(_ muted: Bool) throws {
        try id.write(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeInput, UInt32(muted ? 1 : 0))
    }

    private func mute(scope: AudioObjectPropertyScope) -> Bool? {
        var address = AudioObjectID.address(kAudioDevicePropertyMute, scope: scope)
        var settable: DarwinBoolean = false
        guard
            AudioObjectHasProperty(id, &address),
            AudioObjectIsPropertySettable(id, &address, &settable) == noErr,
            settable.boolValue
        else {
            return nil
        }
        return (try? id.read(kAudioDevicePropertyMute, scope: scope, default: UInt32(0))).map { $0 != 0 }
    }
}
