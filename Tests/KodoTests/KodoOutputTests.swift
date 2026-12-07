import Testing

@Suite(.timeLimit(.minutes(1)))
struct KodoOutputTests {
    @Test func cancelOnThePasswordPromptIsACancellation() {
        let error = KodoOutput.failure(fromPromptError: "0:76: execution error: User canceled. (-128)\n")
        #expect(error is CancellationError)
    }

    @Test func anyOtherPromptErrorIsAFailure() {
        let error = KodoOutput.failure(fromPromptError: "0:76: execution error: cp: /Library/Audio/Plug-Ins/HAL/Kodo.driver: Operation not permitted (1)\n")
        #expect(error as? KodoOutputError == .failed)
    }
}
