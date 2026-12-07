import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DevicesTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch

    @Test func aHiddenSpeakerLeavesTheListAndTheGroupAndRebuildsTheEngines() {
        let model = PreviewData.model()
        var changes: [AudioChange] = []
        model.devices.changed = { changes.append($0) }
        model.devices.setHidden(true, for: klipsch)
        #expect(changes == [.engines])
        #expect(model.rooms.activeOutputs == [speakers])
        #expect(!model.devices.listedOutputs.contains(klipsch))
        #expect(!model.devices.routableOutputs.contains(klipsch))
        model.devices.showsHiddenOutputs = true
        #expect(model.devices.listedOutputs.contains(klipsch))
    }

    @Test func showingHiddenSpeakersEndsWhenNoneAreLeft() {
        let model = PreviewData.model()
        model.devices.showsHiddenOutputs = true
        model.devices.setHidden(false, for: PreviewData.display)
        #expect(model.devices.hiddenOutputCount == 0)
        #expect(!model.devices.showsHiddenOutputs)
    }
}
