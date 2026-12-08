import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct EnginePlanTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch
    private let airPods = PreviewData.airPods
    private let display = PreviewData.display

    private func setups(
        sync: [AudioDevice]? = nil, lead: AudioDevice? = nil, destinations: Set<Destination> = [], defaultOutput: AudioDevice? = nil,
        levelled: Set<String> = []
    ) -> [Destination: EngineSetup] {
        EnginePlan.setups(
            sync: sync.map { ($0, lead?.uid) }, destinations: destinations,
            defaultOutputID: defaultOutput?.id, levelled: levelled, outputs: [speakers, klipsch, airPods, display])
    }

    @Test func syncCapturesEverythingOnTheLeadsClock() {
        let plan = setups(sync: [speakers, klipsch], lead: klipsch)
        #expect(plan == [.kodo: EngineSetup(outputs: [speakers.id, klipsch.id], capturesEverything: true, isSync: true, clockUID: klipsch.uid, bufferFrames: EnginePlan.wirelessBufferFrames)])
    }

    @Test func wiredSpeakersOrALoneSpeakerKeepTheUsualBuffer() {
        #expect(setups(sync: [speakers, display], lead: speakers)[.kodo]?.bufferFrames == nil)
        #expect(setups(sync: [klipsch], lead: klipsch)[.kodo]?.bufferFrames == nil)
    }

    @Test func withSyncOffAnAdjustedAppPlaysThroughTheMacsOutput() {
        let plan = setups(destinations: [.kodo], defaultOutput: klipsch)
        #expect(plan == [.kodo: EngineSetup(outputs: [klipsch.id], capturesEverything: false)])
    }

    @Test func nothingAdjustedRunsNoEngine() {
        #expect(setups(defaultOutput: klipsch).isEmpty)
    }

    @Test func aMacOutputKodoDoesNotListRunsNoEngine() {
        let kodo = AudioDevice(id: 99, uid: "kodo", name: "Kodo", transport: .other, outputChannels: 2, inputChannels: 0)
        #expect(setups(destinations: [.kodo], defaultOutput: kodo).isEmpty)
    }

    @Test func anAppSentToASpeakerGetsAnEngineThereAlongsideSync() {
        let plan = setups(sync: [speakers, klipsch], lead: klipsch, destinations: [.device(uid: airPods.uid)])
        #expect(plan[.device(uid: airPods.uid)] == EngineSetup(outputs: [airPods.id], capturesEverything: false))
        #expect(plan[.kodo]?.isSync == true)
    }

    @Test func withSyncOffAMacOutputAtKodosLevelHasEverythingCaptured() {
        let plan = setups(defaultOutput: display, levelled: [display.uid])
        #expect(plan == [.kodo: EngineSetup(outputs: [display.id], capturesEverything: true)])
    }

    @Test func aSpeakerAtKodosLevelThatIsNotPlayingRunsNoEngine() {
        #expect(setups(defaultOutput: klipsch, levelled: [display.uid]).isEmpty)
    }
}
