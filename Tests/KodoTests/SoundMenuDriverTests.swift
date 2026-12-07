import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SoundMenuDriverTests {
    private func model() -> KodoModel {
        KodoModel(previewOutputs: [], apps: [], settings: KodoSettings(), isSyncOn: false, defaultOutputID: nil)
    }

    private func finish(_ model: KodoModel) async {
        while model.soundMenu.isInstalling {
            await Task.yield()
        }
    }

    @Test func cancellingThePasswordPromptShowsNoProblem() async {
        let model = model()
        model.soundMenu.run { throw CancellationError() }
        await finish(model)
        #expect(model.problems.current == nil)
    }

    @Test func aFailedChangeSaysWhatWentWrong() async {
        let model = model()
        model.soundMenu.run { throw KodoOutputError.failed }
        await finish(model)
        #expect(model.problems.current == "Couldn't set up Kodo's output.")
    }

    @Test func aFailedChangeIsReportedOutsideThePanel() async {
        let model = model()
        var reported: [String] = []
        model.soundMenu.failed = { reported.append($0) }
        model.soundMenu.run { throw KodoOutputError.failed }
        await finish(model)
        #expect(reported == ["Couldn't set up Kodo's output."])
    }

    @Test func kodoOffersToJoinTheSoundMenuUntilAnsweredEvenWithSyncOff() {
        let model = PreviewData.model(isSyncOn: false, kodoOutputStatus: .notInstalled)
        #expect(model.soundMenu.offer == .add)
        model.soundMenu.dismissOffer()
        #expect(model.soundMenu.offer == nil)
    }

    @Test func nothingIsOfferedOnceKodoIsInstalled() {
        #expect(PreviewData.model(kodoOutputStatus: .installed).soundMenu.offer == nil)
    }
}
