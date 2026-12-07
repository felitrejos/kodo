import Observation

/// The last thing that went wrong, shown until the next action succeeds.
@MainActor
@Observable
final class Problems {
    private(set) var current: String?

    func show(_ message: String) {
        current = message
    }

    func clear() {
        current = nil
    }
}
