import Observation

/// The last thing that went wrong and where it belongs in the panel, shown until the next
/// action succeeds.
@MainActor
@Observable
final class Problems {
    struct Problem {
        let message: String
        let subject: Subject
        let fix: Fix?
    }

    /// The row a problem is shown in.
    enum Subject: Equatable {
        case speaker(uid: String)
        case align
        /// Not about any one row: shown under the panel's heading.
        case general
    }

    /// A step that solves the problem, offered beside it.
    enum Fix {
        case openMicrophoneSettings
    }

    private(set) var current: Problem?

    func show(_ message: String, about subject: Subject, fix: Fix? = nil) {
        current = Problem(message: message, subject: subject, fix: fix)
    }

    /// The last problem, if it belongs in the row for `subject`.
    func problem(about subject: Subject) -> Problem? {
        current?.subject == subject ? current : nil
    }

    func clear() {
        current = nil
    }

    /// Clears the last problem if it belongs in the row for `subject`, which works now.
    func clear(about subject: Subject) {
        if problem(about: subject) != nil {
            current = nil
        }
    }
}
