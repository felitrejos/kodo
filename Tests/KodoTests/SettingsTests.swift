import Foundation
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SettingsTests {
    private let defaults = UserDefaults(suiteName: "SettingsTests.\(UUID().uuidString)")!

    @Test func aMeasurementSavedWithItsOldStrengthStillLoads() throws {
        let saved = #"{"groups":[{"name":"Desk","outputs":["klipsch"],"measurements":{"klipsch":{"latency":0.25,"spread":0.001,"strength":0.4}}}]}"#
        let settings = try JSONDecoder().decode(KodoSettings.self, from: Data(saved.utf8))
        #expect(settings.activeGroup.measurements["klipsch"] == Measurement(latency: 0.25, spread: 0.001))
    }

    @Test func aChangeIsWrittenOnceItHasBeenStillForAMoment() async throws {
        let store = SettingsStore(defaults: defaults)
        store.settings.keepsInSync = true
        #expect(!KodoSettings.load(from: defaults).keepsInSync)
        try await Task.sleep(for: .milliseconds(800))
        #expect(KodoSettings.load(from: defaults).keepsInSync)
    }

    @Test func savingNowWritesAtOnce() {
        let store = SettingsStore(defaults: defaults)
        store.settings.keepsInSync = true
        store.saveNow()
        #expect(KodoSettings.load(from: defaults).keepsInSync)
    }
}
