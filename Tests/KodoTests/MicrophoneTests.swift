import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MicrophoneTests {
    private let macMicrophone = PreviewData.macMicrophone
    private let airPods = PreviewData.airPods
    private let iPhone = PreviewData.iPhone

    @Test func mutingTheMicMutesTheMacsInputAndUnmutingLetsItListen() {
        let model = PreviewData.model()
        model.microphone.toggleMute()
        #expect(model.microphone.isMuted)
        #expect(model.devices.inputMutes[macMicrophone.id] == true)
        model.microphone.toggleMute()
        #expect(!model.microphone.isMuted)
        #expect(model.devices.inputMutes[macMicrophone.id] == false)
    }

    @Test func theMuteFollowsTheMacToAnotherMic() {
        let model = PreviewData.model()
        model.microphone.setMuted(true)
        model.microphone.choose(airPods)
        #expect(model.devices.defaultInputID == airPods.id)
        #expect(model.devices.inputMutes[airPods.id] == true)
        #expect(model.microphone.isMuted)
    }

    @Test func aMicWithNoMuteSwitchIsReportedLiveUntilYouUnmute() {
        let model = PreviewData.model()
        model.microphone.setMuted(true)
        model.microphone.choose(iPhone)
        #expect(!model.microphone.canMute)
        #expect(model.problems.current == "iPhone Microphone has no mute switch, so it's live.")
        model.microphone.setMuted(false)
        #expect(model.problems.current == nil)
    }

    @Test func aMicWithNoMuteSwitchIgnoresAskingToMute() {
        let model = PreviewData.model()
        model.microphone.choose(iPhone)
        model.microphone.toggleMute()
        #expect(!model.microphone.isMuted)
        #expect(model.problems.current == nil)
    }

    @Test func movingBackToAMicThatMutesTakesTheWarningBackButNothingElse() throws {
        let model = PreviewData.model()
        model.microphone.setMuted(true)
        try model.devices.chooseInput(iPhone)
        model.microphone.inputMoved()
        try model.devices.chooseInput(airPods)
        model.microphone.inputMoved()
        #expect(model.problems.current == nil)
        try model.devices.chooseInput(iPhone)
        model.microphone.inputMoved()
        model.problems.show("Klipsch KD-400 disconnected.")
        try model.devices.chooseInput(macMicrophone)
        model.microphone.inputMoved()
        #expect(model.problems.current == "Klipsch KD-400 disconnected.")
    }

    @Test func kodoFollowsAMuteFlippedOutsideIt() {
        let model = PreviewData.model()
        model.devices.note(inputMuted: true, of: macMicrophone.id)
        model.microphone.followInputMute()
        #expect(model.microphone.isMuted)
        model.devices.note(inputMuted: false, of: macMicrophone.id)
        model.microphone.followInputMute()
        #expect(!model.microphone.isMuted)
    }
}
