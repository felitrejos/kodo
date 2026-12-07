import Foundation
import Observation

/// Holds Kodo's settings and writes them to disk once they've been still for a moment. A
/// slider drag changes them on every step, and encoding and writing all of them each time
/// added up.
@MainActor
@Observable
final class SettingsStore {
    var settings: KodoSettings {
        didSet {
            scheduleSave()
        }
    }

    private let defaults: UserDefaults?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    private static let saveDelay: Duration = .milliseconds(500)

    /// Loads the saved settings, tidied for a new launch.
    init(defaults: UserDefaults) {
        self.defaults = defaults
        var settings = KodoSettings.load(from: defaults)
        settings.tidyForLaunch()
        self.settings = settings
    }

    /// Settings for previews and tests, never written anywhere.
    init(preview settings: KodoSettings) {
        defaults = nil
        self.settings = settings
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        if let defaults {
            settings.save(to: defaults)
        }
    }

    private func scheduleSave() {
        guard defaults != nil else {
            return
        }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: Self.saveDelay)
            guard !Task.isCancelled else {
                return
            }
            self?.saveNow()
        }
    }
}
