import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MenuContentTests {
    @Test func alignIsOfferedOnlyWhileSpeakersPlayInSync() {
        #expect(PreviewData.model().alignment.canCalibrate)
        #expect(!PreviewData.model(ticks: ["klipsch"]).alignment.canCalibrate)
    }
}
