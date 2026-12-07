import Foundation
import Testing

@Suite(.timeLimit(.minutes(1)))
struct SettingsTests {
    @Test func aMeasurementSavedWithItsOldStrengthStillLoads() throws {
        let saved = #"{"groups":[{"name":"Desk","outputs":["klipsch"],"measurements":{"klipsch":{"latency":0.25,"spread":0.001,"strength":0.4}}}]}"#
        let settings = try JSONDecoder().decode(KodoSettings.self, from: Data(saved.utf8))
        #expect(settings.activeGroup.measurements["klipsch"] == Measurement(latency: 0.25, spread: 0.001))
    }
}
