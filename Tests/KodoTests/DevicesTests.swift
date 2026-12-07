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
        model.devices.hide(klipsch)
        #expect(changes == [.engines])
        #expect(model.rooms.activeOutputs == [speakers])
        #expect(!model.devices.listedOutputs.contains(klipsch))
        #expect(model.devices.hiddenOutputs == [klipsch, PreviewData.display])
    }

    @Test func showingAHiddenSpeakerPutsItBackInItsGroup() {
        let model = PreviewData.model()
        model.devices.hide(klipsch)
        var changes: [AudioChange] = []
        model.devices.changed = { changes.append($0) }
        model.devices.show(klipsch)
        #expect(changes == [.engines])
        #expect(model.devices.hiddenOutputs == [PreviewData.display])
        #expect(model.rooms.activeOutputs == [speakers, klipsch])
    }
}
