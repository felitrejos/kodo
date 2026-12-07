import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SoundMenuOutputTests {
    private func model() -> KodoModel {
        KodoModel(previewOutputs: [], apps: [], settings: KodoSettings(), isSyncOn: false, defaultOutputID: nil)
    }

    private func finish(_ model: KodoModel) async {
        while model.isInstallingKodoOutput {
            await Task.yield()
        }
    }

    @Test func cancellingThePasswordPromptShowsNoProblem() async {
        let model = model()
        model.runKodoOutputChange { throw CancellationError() }
        await finish(model)
        #expect(model.problem == nil)
    }

    @Test func aFailedChangeSaysWhatWentWrong() async {
        let model = model()
        model.runKodoOutputChange { throw KodoOutputError.failed }
        await finish(model)
        #expect(model.problem == "Couldn't set up Kodo's output.")
    }

    @Test func turningSyncOnOffersToAddKodoOnce() {
        let model = PreviewData.model(kodoOutputStatus: .notInstalled)
        #expect(model.soundMenuOffer == .add)
        model.declineSoundMenuOffer()
        #expect(model.soundMenuOffer == nil)
    }

    @Test func nothingIsOfferedWithSyncOffOrKodoInstalled() {
        #expect(PreviewData.model(isSyncOn: false, kodoOutputStatus: .notInstalled).soundMenuOffer == nil)
        #expect(PreviewData.model(kodoOutputStatus: .installed).soundMenuOffer == nil)
    }

    @Test func cancelOnThePasswordPromptIsACancellation() {
        let error = KodoOutput.failure(fromPromptError: "0:76: execution error: User canceled. (-128)\n")
        #expect(error is CancellationError)
    }

    @Test func anyOtherPromptErrorIsAFailure() {
        let error = KodoOutput.failure(fromPromptError: "0:76: execution error: cp: /Library/Audio/Plug-Ins/HAL/Kodo.driver: Operation not permitted (1)\n")
        #expect(error as? KodoOutputError == .failed)
    }
}
