import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct PriorityTests {
    @Test func everyDeviceSeenButHiddenOnesJoinsItsListOnceBelowTheOnesRemembered() {
        let model = PreviewData.model()
        model.priority.learnDevices()
        model.priority.learnDevices()
        #expect(model.priority.ranking(.outputs).entries.map(\.uid) == ["homepod", "speakers", "klipsch", "airpods", "airpodsmax"])
        #expect(model.priority.ranking(.inputs).entries.map(\.uid) == ["mic", "airpods", "airpodsmax", "iphone"])
        #expect(model.priority.ranking(.inputs).entries[0].name == "MacBook Pro Microphone")
    }
}
