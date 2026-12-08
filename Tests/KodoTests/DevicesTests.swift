import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DevicesTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch

    @Test func aHiddenSpeakerLeavesTheListAndStopsPlayingAndRebuildsTheEngines() {
        let model = PreviewData.model()
        var changes: [AudioChange] = []
        model.devices.changed = { changes.append($0) }
        model.devices.hide(klipsch)
        #expect(changes == [.engines])
        #expect(model.rooms.activeOutputs == [speakers])
        #expect(!model.devices.listedOutputs.contains(klipsch))
        #expect(model.devices.hiddenOutputs == [klipsch, PreviewData.display])
    }

    @Test func showingAHiddenSpeakerPlaysItAgainWhereItWasTicked() {
        let model = PreviewData.model()
        model.devices.hide(klipsch)
        var changes: [AudioChange] = []
        model.devices.changed = { changes.append($0) }
        model.devices.show(klipsch)
        #expect(changes == [.engines])
        #expect(model.devices.hiddenOutputs == [PreviewData.display])
        #expect(model.rooms.activeOutputs == [speakers, klipsch])
    }

    @Test func aMoveAwayFromAnOutputThatLeftIsADeparture() {
        let move = OutputMove(from: klipsch.id, to: speakers, connected: [speakers.id], connectedAt: nil)
        #expect(move.departed)
        #expect(!move.arrived)
        #expect(!OutputMove(from: klipsch.id, to: speakers, connected: [speakers.id, klipsch.id], connectedAt: nil).departed)
    }

    @Test func aMoveToAnOutputThatJustConnectedIsAnArrival() {
        let now = ContinuousClock.now
        #expect(OutputMove(from: speakers.id, to: klipsch, connected: [speakers.id, klipsch.id], connectedAt: now - .seconds(3), now: now).arrived)
        #expect(!OutputMove(from: speakers.id, to: klipsch, connected: [speakers.id, klipsch.id], connectedAt: now - .seconds(60), now: now).arrived)
    }

    @Test func hidingASpeakerDropsKodosVolumeForIt() {
        let model = PreviewData.model()
        let display = PreviewData.display
        model.devices.show(display)
        model.devices.writeVolume(0.4, to: display)
        model.devices.writeMute(true, to: display)
        model.devices.hide(display)
        #expect(model.devices.kodoGains.isEmpty)
    }

    @Test func kodosMuteLeavesASpeakersOwnVolumeAlone() {
        let dac = AudioDevice(id: 6, uid: "dac", name: "USB DAC", transport: .usb, outputChannels: 2, inputChannels: 0, hasOwnMute: false)
        let model = KodoModel(previewOutputs: [dac], apps: [], settings: KodoSettings(), defaultOutputID: dac.id)
        model.devices.writeMute(true, to: dac)
        #expect(model.devices.kodoGains == [dac.uid: 0])
        model.devices.writeMute(false, to: dac)
        #expect(model.devices.kodoGains == [dac.uid: 1])
        #expect(model.devices.volume(of: dac) == 0.6)
    }

    @Test func aSpeakerBackAtFullVolumeIsHandedBackToMacOS() async throws {
        let model = PreviewData.model()
        let display = PreviewData.display
        model.devices.show(display)
        model.devices.writeVolume(0.4, to: display)
        var changes: [AudioChange] = []
        model.devices.changed = { changes.append($0) }
        model.devices.writeVolume(1, to: display)
        #expect(changes == [.mix])
        let deadline = ContinuousClock.now + .seconds(10)
        while !model.devices.kodoGains.isEmpty, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(model.devices.kodoGains.isEmpty)
        #expect(changes == [.mix, .engines])
    }
}
