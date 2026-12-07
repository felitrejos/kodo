import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct PriorityTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch
    private let airPods = PreviewData.airPods
    private let macMicrophone = PreviewData.macMicrophone

    /// The sample model with Sync off, every device in its list, and the list for `kind` on.
    private func model(on kind: Priority.Kind, isSyncOn: Bool = false) -> KodoModel {
        let model = PreviewData.model(isSyncOn: isSyncOn)
        model.priority.learnDevices()
        model.priority.setOn(true, for: kind)
        return model
    }

    @Test func everyDeviceSeenButHiddenOnesJoinsItsListOnceBelowTheOnesRemembered() {
        let model = PreviewData.model()
        model.priority.learnDevices()
        model.priority.learnDevices()
        #expect(model.priority.ranking(.outputs).entries.map(\.uid) == ["homepod", "speakers", "klipsch", "airpods", "airpodsmax"])
        #expect(model.priority.ranking(.inputs).entries.map(\.uid) == ["mic", "airpods", "airpodsmax", "iphone"])
        #expect(model.priority.ranking(.inputs).entries[0].name == "MacBook Pro Microphone")
    }

    @Test func aConnectSwitchesToTheHighestSpeaker() throws {
        let model = model(on: .outputs)
        let airPodsIndex = try #require(model.priority.ranking(.outputs).entries.firstIndex { $0.uid == airPods.uid })
        model.priority.move(.outputs, fromOffsets: [airPodsIndex], toOffset: 0)
        model.priority.devicesConnectedOrLeft(outputs: true, inputs: false)
        #expect(model.devices.defaultOutputID == airPods.id)
    }

    @Test func nothingMovesWhileTheListIsOffOrNothingConnected() {
        let model = model(on: .inputs)
        model.priority.devicesConnectedOrLeft(outputs: true, inputs: false)
        #expect(model.devices.defaultOutputID == klipsch.id)
        model.priority.setOn(true, for: .outputs)
        model.priority.devicesConnectedOrLeft(outputs: false, inputs: false)
        #expect(model.devices.defaultOutputID == klipsch.id)
    }

    @Test func syncKeepsTheMacsOutput() {
        let model = model(on: .outputs, isSyncOn: true)
        model.priority.devicesConnectedOrLeft(outputs: true, inputs: false)
        #expect(model.devices.defaultOutputID == klipsch.id)
    }

    @Test func aConnectSwitchesBackToTheHighestMicStillMuted() {
        let model = model(on: .inputs)
        model.microphone.choose(airPods)
        model.microphone.setMuted(true)
        model.priority.devicesConnectedOrLeft(outputs: false, inputs: true)
        #expect(model.devices.defaultInputID == macMicrophone.id)
        #expect(model.devices.inputMutes[macMicrophone.id] == true)
    }

    @Test func leavingSyncGoesToTheHighestSpeaker() {
        let model = model(on: .outputs)
        #expect(model.rooms.outputAfterSync == speakers)
        model.priority.setOn(false, for: .outputs)
        #expect(model.rooms.outputAfterSync == klipsch)
    }
}
