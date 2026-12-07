import CoreAudio
import Foundation
import KodoCore

/// Sample speakers and apps for SwiftUI previews and screenshots.
@MainActor
enum PreviewData {
    static let speakers = AudioDevice(id: 1, uid: "speakers", name: "MacBook Pro Speakers", transport: .builtIn, outputChannels: 2, inputChannels: 0)
    static let klipsch = AudioDevice(id: 2, uid: "klipsch", name: "Klipsch KD-400", transport: .bluetooth, outputChannels: 2, inputChannels: 0)
    static let airPods = AudioDevice(id: 3, uid: "airpods", name: "AirPods Pro", transport: .bluetooth, outputChannels: 2, inputChannels: 1)
    static let airPodsMax = AudioDevice(id: 5, uid: "airpodsmax", name: "AirPods Max", transport: .bluetooth, outputChannels: 2, inputChannels: 1)
    static let display = AudioDevice(id: 4, uid: "display", name: "LG UltraFine", transport: .display, outputChannels: 2, inputChannels: 0)
    static let macMicrophone = AudioDevice(id: 6, uid: "mic", name: "MacBook Pro Microphone", transport: .builtIn, outputChannels: 0, inputChannels: 1)
    /// An iPhone used as a Continuity mic, which has no mute switch.
    static let iPhone = AudioDevice(id: 7, uid: "iphone", name: "iPhone Microphone", transport: .other, outputChannels: 0, inputChannels: 1)

    static func app(_ name: String, at path: String, processes: [AudioObjectID], playing: Bool) -> AudioApp {
        AudioApp(id: name, name: name, bundleURL: URL(filePath: path), processes: processes, isPlaying: playing)
    }

    static let apps = [
        app("Music", at: "/System/Applications/Music.app", processes: [101], playing: true),
        app("Dia", at: "/Applications/Dia.app", processes: [102, 103], playing: true),
        app("Discord", at: "/Applications/Discord.app", processes: [104], playing: true),
        app("Zoom", at: "/Applications/zoom.us.app", processes: [105], playing: false),
    ]

    static var settings: KodoSettings {
        var settings = KodoSettings()
        var livingRoom = SpeakerGroup(name: "Living Room")
        livingRoom.outputs = ["speakers", "klipsch"]
        livingRoom.measurements = [
            "speakers": Measurement(latency: 0.2685, spread: 0),
            "klipsch": Measurement(latency: 0.2496, spread: 0.0002),
        ]
        livingRoom.volumes = ["speakers": 0.7, "klipsch": 1]
        livingRoom.calibratedAt = .now.addingTimeInterval(-2 * 86_400)
        var desk = SpeakerGroup(name: "Desk")
        desk.outputs = ["speakers", "airpodsmax"]
        settings.groups = [livingRoom, desk]
        settings.activeGroupID = livingRoom.id
        settings.hiddenOutputs = ["display"]
        settings.appVolumes = ["Dia": 0.45, "Discord": 0.8, "Music": 1.3]
        settings.mutedApps = ["Discord"]
        settings.appRoutes = ["Zoom": "airpods"]
        _ = settings.outputRanking.learn([(uid: "homepod", name: "Kitchen HomePod")])
        return settings
    }

    static func model(isSyncOn: Bool = true, kodoOutputStatus: KodoOutput.Status = .unavailable, hiddenApps: Set<String> = []) -> KodoModel {
        var settings = settings
        settings.hiddenApps = hiddenApps
        return KodoModel(
            previewOutputs: [speakers, klipsch, airPods, airPodsMax, display],
            inputs: [macMicrophone, airPods, airPodsMax, iPhone], mutableInputs: [macMicrophone.id, airPods.id, airPodsMax.id],
            apps: apps, settings: settings, isSyncOn: isSyncOn,
            defaultOutputID: klipsch.id, defaultInputID: macMicrophone.id, kodoOutputStatus: kodoOutputStatus)
    }
}
