import Foundation
import Observation

/// Kodo's own entry in the Sound output list: whether its driver is installed, and adding,
/// updating or removing it.
@MainActor
@Observable
final class SoundMenuDriver {
    private(set) var status: KodoOutput.Status
    private(set) var isInstalling = false
    /// Told when adding, updating or removing fails, with what went wrong.
    @ObservationIgnored var failed: (String) -> Void = { _ in }

    private let store: SettingsStore
    private let rooms: Rooms
    private let problems: Problems

    init(store: SettingsStore, rooms: Rooms, problems: Problems, status: KodoOutput.Status) {
        self.store = store
        self.rooms = rooms
        self.problems = problems
        self.status = status
    }

    /// Whether to ask at launch, until you answer, to update Kodo in the Sound list: it's
    /// there, and this copy of Kodo carries a newer driver.
    var offersUpdate: Bool {
        status == .outdated && store.settings.skippedDriverVersion != KodoOutput.bundledVersion
    }

    /// Stops asking about this version's update at launch, whatever the answer was.
    func skipUpdate() {
        store.settings.skippedDriverVersion = KodoOutput.bundledVersion
    }

    /// Adds or updates Kodo's driver, then restarts Kodo. After the restart the Mac plays
    /// through it if speakers play together.
    func install() {
        run(KodoOutput.install)
    }

    func remove() {
        rooms.leaveKodoOutput()
        run(KodoOutput.uninstall)
    }

    func run(_ change: @escaping @Sendable () async throws -> Void) {
        guard !isInstalling else {
            return
        }
        problems.clear()
        isInstalling = true
        Task {
            defer {
                isInstalling = false
                status = KodoOutput.status
            }
            do {
                try await change()
                KodoOutput.relaunch()
            } catch is CancellationError {
            } catch {
                problems.show(error.localizedDescription, about: .general)
                failed(error.localizedDescription)
            }
        }
    }
}
