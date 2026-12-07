import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MenuContentTests {
    @Test func theHeadingAddsANoteOnlyWhenSyncNeedsYou() {
        #expect(MenuContent.note(for: PreviewData.model().rooms) == nil)
        #expect(MenuContent.note(for: PreviewData.model(isSyncOn: false).rooms) == nil)

        let empty = PreviewData.model()
        empty.rooms.addGroup(named: "Desk")
        #expect(MenuContent.note(for: empty.rooms) == "Choose speakers below")

        let away = KodoModel(previewOutputs: [PreviewData.airPods], apps: [], settings: PreviewData.settings, isSyncOn: true, defaultOutputID: PreviewData.airPods.id)
        #expect(MenuContent.note(for: away.rooms) == "Waiting for the speakers in Living Room")
    }

    @Test func alignIsOfferedOnlyWhileSpeakersPlayInSync() {
        #expect(PreviewData.model().alignment.canCalibrate)
        #expect(!PreviewData.model(isSyncOn: false).alignment.canCalibrate)
    }
}
