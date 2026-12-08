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
    /// Set across the restart that follows adding Kodo to the Sound list.
    nonisolated private static let selectsAtLaunchKey = "selectsKodoOutputAtLaunch"

    init(store: SettingsStore, rooms: Rooms, problems: Problems, status: KodoOutput.Status) {
        self.store = store
        self.rooms = rooms
        self.problems = problems
        self.status = status
    }

    /// Whether Kodo was just added to the Sound list with Sync on, which is a wish to play
    /// through it. Answers once.
    static func takeSelectsAtLaunch() -> Bool {
        guard UserDefaults.standard.bool(forKey: selectsAtLaunchKey) else {
            return false
        }
        UserDefaults.standard.removeObject(forKey: selectsAtLaunchKey)
        return true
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

    /// Adds or updates Kodo's driver, then restarts Kodo. After the restart Kodo plays through
    /// it only if Sync was already on, so it never switches the Mac to a room with no speakers.
    func install() {
        let selectsKodoOutput = rooms.isSyncEnabled
        run {
            try await KodoOutput.install()
            UserDefaults.standard.set(selectsKodoOutput, forKey: Self.selectsAtLaunchKey)
        }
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
