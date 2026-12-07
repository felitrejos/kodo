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

    /// Whether Kodo was just added to the Sound list, which is a wish to play through it.
    /// Answers once.
    static func takeSelectsAtLaunch() -> Bool {
        guard UserDefaults.standard.bool(forKey: selectsAtLaunchKey) else {
            return false
        }
        UserDefaults.standard.removeObject(forKey: selectsAtLaunchKey)
        return true
    }

    /// What to offer about the Sound list, once each: adding Kodo the first time you use
    /// Speaker Sync, and updating it when this copy of Kodo carries a newer driver.
    var offer: Offer? {
        switch status {
        case .notInstalled:
            rooms.isSyncEnabled && !store.settings.declinedSoundMenu ? .add : nil
        case .outdated:
            store.settings.skippedDriverVersion != KodoOutput.bundledVersion ? .update : nil
        case .installed, .unavailable:
            nil
        }
    }

    /// You said Not Now to adding Kodo, or took it out, so only More offers it.
    var wasDeclined: Bool {
        store.settings.declinedSoundMenu
    }

    func decline() {
        switch offer {
        case .add:
            store.settings.declinedSoundMenu = true
        case .update:
            store.settings.skippedDriverVersion = KodoOutput.bundledVersion
        case nil:
            break
        }
    }

    func install() {
        run {
            try await KodoOutput.install()
            UserDefaults.standard.set(true, forKey: Self.selectsAtLaunchKey)
        }
    }

    func remove() {
        // You took it out on purpose, so don't offer it again; More can still add it.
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
            }
        }
    }
}
