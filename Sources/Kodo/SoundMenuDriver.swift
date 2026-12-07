import Foundation
import Observation

/// Kodo's own entry in the Sound output list: whether its driver is installed, and adding,
/// updating or removing it.
@MainActor
@Observable
final class SoundMenuDriver {
    enum Offer {
        case add, update
    }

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

    /// What to ask about the Sound list at launch, until you answer: adding Kodo, and updating
    /// it when this copy of Kodo carries a newer driver.
    var offer: Offer? {
        switch status {
        case .notInstalled:
            store.settings.declinedSoundMenu ? nil : .add
        case .outdated:
            store.settings.skippedDriverVersion != KodoOutput.bundledVersion ? .update : nil
        case .installed, .unavailable:
            nil
        }
    }

    /// Stops asking about the current offer at launch, whatever the answer was.
    func dismissOffer() {
        switch offer {
        case .add:
            store.settings.declinedSoundMenu = true
        case .update:
            store.settings.skippedDriverVersion = KodoOutput.bundledVersion
        case nil:
            break
        }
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
        // You took it out on purpose, so don't offer it again; Settings can still add it.
        store.settings.declinedSoundMenu = true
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
                problems.show(error.localizedDescription)
                failed(error.localizedDescription)
            }
        }
    }
}
