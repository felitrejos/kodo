import Foundation
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SettingsTests {
    @Test func aMeasurementSavedWithItsOldStrengthStillLoads() throws {
        let saved = #"{"groups":[{"name":"Desk","outputs":["klipsch","speakers"],"measurements":{"klipsch":{"latency":0.25,"spread":0.001,"strength":0.4}}}]}"#
        let settings = try JSONDecoder().decode(KodoSettings.self, from: Data(saved.utf8))
        #expect(settings.alignments.first?.measurements["klipsch"] == Measurement(latency: 0.25, spread: 0.001))
    }

    @Test func aSavedNudgeCarriesOverAsACorrection() throws {
        let saved = #"{"groups":[{"name":"Desk","outputs":["klipsch","speakers"],"trims":{"klipsch":0.002},"drifts":{"klipsch":0.002,"speakers":0.001}}]}"#
        let settings = try JSONDecoder().decode(KodoSettings.self, from: Data(saved.utf8))
        #expect(settings.alignments.first?.drifts == ["klipsch": 0.004, "speakers": 0.001])
    }

    @Test func aNudgeSavedBeforeGroupsCarriesOverAsACorrection() throws {
        let saved = #"{"selectedOutputs":["klipsch","speakers"],"trims":{"klipsch":0.001}}"#
        let settings = try JSONDecoder().decode(KodoSettings.self, from: Data(saved.utf8))
        #expect(settings.alignments.first?.drifts == ["klipsch": 0.001])
    }

    @Test func anAlignmentSavedBeforeGroupsKeepsTheBuiltInSpeakersAsItsLead() throws {
        let saved = #"{"selectedOutputs":["BuiltInSpeakerDevice","klipsch"],"measurements":{"BuiltInSpeakerDevice":{"latency":0.27,"spread":0},"klipsch":{"latency":0.25,"spread":0}}}"#
        let settings = try JSONDecoder().decode(KodoSettings.self, from: Data(saved.utf8))
        #expect(settings.alignments.first?.measuredLeadUID == "BuiltInSpeakerDevice")
    }

    @Test func aGroupsAlignmentCarriesOverToItsSetOfSpeakers() throws {
        let older = #"{"name":"Den","outputs":["klipsch","speakers"],"calibratedAt":1000,"drifts":{"klipsch":0.001}}"#
        let newer = #"{"name":"Living Room","outputs":["speakers","klipsch"],"calibratedAt":2000,"drifts":{"klipsch":0.002}}"#
        let alone = #"{"name":"Desk","outputs":["klipsch"],"drifts":{"klipsch":0.003}}"#
        let unaligned = #"{"name":"Kitchen","outputs":["klipsch","airpods"]}"#
        let saved = #"{"groups":[\#(older),\#(newer),\#(alone),\#(unaligned)]}"#
        let settings = try JSONDecoder().decode(KodoSettings.self, from: Data(saved.utf8))
        #expect(settings.alignments.map(\.speakers) == [["klipsch", "speakers"]])
        #expect(settings.alignments.first?.drifts == ["klipsch": 0.002])
    }

    @Test func syncOnWithAGroupCarriesOverAsTheTicks() throws {
        let active = UUID()
        let groups = #"[{"id":"\#(UUID())","name":"Desk","outputs":["klipsch"]},{"id":"\#(active)","name":"Living Room","outputs":["speakers","klipsch"]}]"#
        let on = try JSONDecoder().decode(KodoSettings.self, from: Data(#"{"syncEnabled":true,"activeGroupID":"\#(active)","groups":\#(groups)}"#.utf8))
        #expect(on.ticks == ["speakers", "klipsch"])
        #expect(on.lastTogether == ["speakers", "klipsch"])
        let off = try JSONDecoder().decode(KodoSettings.self, from: Data(#"{"syncEnabled":false,"activeGroupID":"\#(active)","groups":\#(groups)}"#.utf8))
        #expect(off.ticks.isEmpty)
        #expect(off.lastTogether == ["speakers", "klipsch"])
        let one = try JSONDecoder().decode(KodoSettings.self, from: Data(#"{"syncEnabled":true,"groups":[{"id":"\#(UUID())","name":"Desk","outputs":["klipsch"]}]}"#.utf8))
        #expect(one.ticks == ["klipsch"])
        #expect(one.lastTogether.isEmpty)
        let beforeGroups = try JSONDecoder().decode(KodoSettings.self, from: Data(#"{"syncEnabled":true,"selectedOutputs":["speakers","klipsch"]}"#.utf8))
        #expect(beforeGroups.ticks == ["speakers", "klipsch"])
    }

    @Test func aNewLaunchDropsWildAlignmentsAndUntouchedFullVolumes() throws {
        let suiteName = "KodoTests.aNewLaunchDropsWildAlignmentsAndUntouchedFullVolumes"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var settings = KodoSettings()
        var aligned = SpeakerSet(speakers: ["steady", "wild"])
        aligned.measurements = [
            "steady": Measurement(latency: 0.25, spread: KodoSettings.trustedSpread),
            "wild": Measurement(latency: 0.25, spread: 0.02),
        ]
        settings.alignments = [aligned]
        settings.appVolumes = ["Untouched": 1, "Quiet": 0.4, "Muted": 1, "Routed": 1]
        settings.mutedApps = ["Muted"]
        settings.appRoutes = ["Routed": "klipsch"]
        settings.kodoVolumes = ["untouched": 1, "quiet": 0.4, "muted": 1]
        settings.kodoMutes = ["muted"]
        settings.save(to: defaults)
        let loaded = SettingsStore(defaults: defaults).settings
        #expect(Set(try #require(loaded.alignments.first).measurements.keys) == ["steady"])
        #expect(Set(loaded.appVolumes.keys) == ["Quiet", "Muted", "Routed"])
        #expect(loaded.kodoVolumes == ["quiet": 0.4, "muted": 1])
        #expect(loaded.kodoMutes == ["muted"])
    }

    @Test func anAppSavedAtZeroLoadsMutedAndOneSavedBoostedLoadsAtFullVolume() throws {
        var saved = KodoSettings()
        saved.appVolumes = ["Silent": 0, "Quiet": 0.4, "Boosted": 1.6]
        let loaded = try JSONDecoder().decode(KodoSettings.self, from: JSONEncoder().encode(saved))
        #expect(loaded.appVolumes == ["Quiet": 0.4])
        #expect(loaded.mutedApps == ["Silent"])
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
        store.settings.skippedDriverVersion = "2"
        store.settings.ticks = ["klipsch"]
        #expect(KodoSettings.load(from: defaults).skippedDriverVersion == nil)
        let deadline = ContinuousClock.now + .seconds(5)
        while KodoSettings.load(from: defaults).skippedDriverVersion == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let saved = KodoSettings.load(from: defaults)
        #expect(saved.skippedDriverVersion == "2")
        #expect(saved.ticks == ["klipsch"])
    }

    @Test func savingNowWritesAtOnce() throws {
        let suiteName = "KodoTests.savingNowWritesAtOnce"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = SettingsStore(defaults: defaults)
        store.settings.skippedDriverVersion = "2"
        store.saveNow()
        #expect(KodoSettings.load(from: defaults).skippedDriverVersion == "2")
    }
}
