/// Hands apps and speakers back to macOS once they rest where Kodo has nothing to do for
/// them, so Kodo only captures system audio while something actually needs it.
@MainActor
final class Releases {
    /// Long enough that dragging around full volume doesn't keep capturing and releasing.
    static let delay: Duration = .seconds(2)

    private var tasks: [String: Task<Void, Never>] = [:]

    /// Runs `release` for `key` after ``delay`` if `isResting` still holds then. Each call
    /// starts the wait over.
    func schedule(_ key: String, isResting: @escaping () -> Bool, release: @escaping () -> Void) {
        tasks[key]?.cancel()
        guard isResting() else {
            tasks[key] = nil
            return
        }
        tasks[key] = Task { [weak self] in
            try? await Task.sleep(for: Self.delay)
            guard let self, !Task.isCancelled, isResting() else {
                return
            }
            tasks[key] = nil
            release()
        }
    }
}
