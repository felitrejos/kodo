import Foundation
import Carbon.HIToolbox
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SettingsTests {
    @Test func aMeasurementSavedWithItsOldStrengthStillLoads() throws {
        let saved = #"{"groups":[{"name":"Desk","outputs":["klipsch"],"measurements":{"klipsch":{"latency":0.25,"spread":0.001,"strength":0.4}}}]}"#
        let settings = try JSONDecoder().decode(KodoSettings.self, from: Data(saved.utf8))
        #expect(settings.activeGroup.measurements["klipsch"] == Measurement(latency: 0.25, spread: 0.001))
    }

    @Test func aSavedNudgeCarriesOverAsACorrection() throws {
        let saved = #"{"groups":[{"name":"Desk","trims":{"klipsch":0.002},"drifts":{"klipsch":0.002,"speakers":0.001}}]}"#
        let settings = try JSONDecoder().decode(KodoSettings.self, from: Data(saved.utf8))
        #expect(settings.activeGroup.drifts == ["klipsch": 0.004, "speakers": 0.001])
    }

    @Test func aNudgeSavedBeforeGroupsCarriesOverAsACorrection() throws {
        let saved = #"{"selectedOutputs":["klipsch"],"trims":{"klipsch":0.001}}"#
        let settings = try JSONDecoder().decode(KodoSettings.self, from: Data(saved.utf8))
        #expect(settings.activeGroup.drifts == ["klipsch": 0.001])
    }

    @Test func theMuteShortcutIsKeptBetweenLaunches() throws {
        let suiteName = "KodoTests.theMuteShortcutIsKeptBetweenLaunches"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let shortcut = try #require(Shortcut(event: try keyEvent("m", code: UInt16(kVK_ANSI_M), modifiers: [.control, .option])))
        var settings = KodoSettings()
        settings.muteShortcut = shortcut
        settings.save(to: defaults)
        #expect(SettingsStore(defaults: defaults).settings.muteShortcut == shortcut)
    }

    @Test func theDeviceListsAreKeptBetweenLaunches() throws {
        let suiteName = "KodoTests.theDeviceListsAreKeptBetweenLaunches"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var settings = KodoSettings()
        settings.outputRanking.isOn = true
        _ = settings.outputRanking.learn([(uid: "airpods", name: "AirPods"), (uid: "monitor", name: "Monitor")])
        settings.outputRanking.setNeverUse(true, for: "monitor")
        _ = settings.inputRanking.learn([(uid: "mic", name: "MacBook Microphone")])
        settings.save(to: defaults)
        let loaded = SettingsStore(defaults: defaults).settings
        #expect(loaded.outputRanking == settings.outputRanking)
        #expect(loaded.inputRanking == settings.inputRanking)
    }

    @Test func anOlderSaveLoadsWithBothDeviceListsOff() throws {
        let settings = try JSONDecoder().decode(KodoSettings.self, from: Data(#"{"syncEnabled":true}"#.utf8))
        #expect(!settings.outputRanking.isOn && settings.outputRanking.entries.isEmpty)
        #expect(!settings.inputRanking.isOn && settings.inputRanking.entries.isEmpty)
    }

    @Test func scenesAreKeptBetweenLaunchesAndAnOlderSaveHasNone() throws {
        let suiteName = "KodoTests.scenesAreKeptBetweenLaunchesAndAnOlderSaveHasNone"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var settings = KodoSettings()
        settings.scenes = [SavedScene(
            name: "Work", groupID: settings.activeGroupID, syncOn: true,
            apps: ["Zoom": AppMix(volume: 0.5, muted: false, routeUID: "airpods")], inputUID: "mic", micMuted: true)]
        settings.save(to: defaults)
        #expect(SettingsStore(defaults: defaults).settings.scenes == settings.scenes)
        let older = try JSONDecoder().decode(KodoSettings.self, from: Data(#"{"syncEnabled":true}"#.utf8))
        #expect(older.scenes.isEmpty)
    }

    @Test func aNewLaunchDropsWildAlignmentsAndUntouchedFullVolumeApps() throws {
        let suiteName = "KodoTests.aNewLaunchDropsWildAlignmentsAndUntouchedFullVolumeApps"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var settings = KodoSettings()
        settings.activeGroup.measurements = [
            "steady": Measurement(latency: 0.25, spread: KodoSettings.trustedSpread),
            "wild": Measurement(latency: 0.25, spread: 0.02),
        ]
        settings.appVolumes = ["Untouched": 1, "Quiet": 0.4, "Muted": 1, "Routed": 1]
        settings.mutedApps = ["Muted"]
        settings.appRoutes = ["Routed": "klipsch"]
        settings.save(to: defaults)
        let loaded = SettingsStore(defaults: defaults).settings
        #expect(Set(loaded.activeGroup.measurements.keys) == ["steady"])
        #expect(Set(loaded.appVolumes.keys) == ["Quiet", "Muted", "Routed"])
    }

    @Test func aNewLaunchForgetsWhatWasSetForAHiddenApp() throws {
        var settings = KodoSettings()
        settings.hiddenApps = ["Hidden"]
        settings.appVolumes = ["Hidden": 0.3, "Shown": 0.3]
        settings.mutedApps = ["Hidden", "Shown"]
        settings.appRoutes = ["Hidden": "klipsch", "Shown": "klipsch"]
        settings.tidyForLaunch()
        #expect(Set(settings.appVolumes.keys) == ["Shown"])
        #expect(settings.mutedApps == ["Shown"])
        #expect(Set(settings.appRoutes.keys) == ["Shown"])
    }

    @Test func changesAreWrittenOnceTheyHaveBeenStillForAMoment() async throws {
        let suiteName = "KodoTests.changesAreWrittenOnceTheyHaveBeenStillForAMoment"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = SettingsStore(defaults: defaults)
        store.settings.declinedSoundMenu = true
        store.settings.syncEnabled = true
        #expect(!KodoSettings.load(from: defaults).declinedSoundMenu)
        let deadline = ContinuousClock.now + .seconds(5)
        while !KodoSettings.load(from: defaults).declinedSoundMenu, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let saved = KodoSettings.load(from: defaults)
        #expect(saved.declinedSoundMenu)
        #expect(saved.syncEnabled)
    }

    @Test func savingNowWritesAtOnce() throws {
        let suiteName = "KodoTests.savingNowWritesAtOnce"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = SettingsStore(defaults: defaults)
        store.settings.declinedSoundMenu = true
        store.saveNow()
        #expect(KodoSettings.load(from: defaults).declinedSoundMenu)
    }
}
