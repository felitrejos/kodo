import CoreAudio
import Foundation
import Observation

/// Every app with an audio connection, and the volume, mute, boost and speaker you gave it.
@MainActor
@Observable
final class Mixer {
    /// Every app with an audio connection, playing or not.
    private(set) var apps: [AudioApp] = []
    var showsHiddenApps = false
    /// Apps that played long enough to be listed. Observed, and changing only when an app
    /// joins or leaves, so the menu redraws exactly then. Not the listing itself, which ticks
    /// every second while anything plays.
    private var listedApps: Set<String> = []

    /// Told when a change needs the engines to catch up.
    @ObservationIgnored var changed: (AudioChange) -> Void = { _ in }
    @ObservationIgnored private var listing: AppListing
    /// Apps resting at full volume, waiting to be handed back to macOS untouched.
    @ObservationIgnored private var releaseTasks: [String: Task<Void, Never>] = [:]
    /// How long an app has to sit at 100% before Kodo stops capturing it. Long enough that
    /// dragging around full volume doesn't keep tapping and untapping the app.
    private static let releaseDelay: Duration = .seconds(2)
    private let store: SettingsStore
    private let devices: Devices

    /// - Parameter apps: Apps to start with, all listed: fixed ones for previews and tests,
    ///   none for the app, which finds them with ``refresh()``.
    init(store: SettingsStore, devices: Devices, apps: [AudioApp]) {
        self.store = store
        self.devices = devices
        self.apps = apps
        listing = AppListing(listing: apps.map(\.id))
        listedApps = listing.listed
    }

    /// Looks at which apps are playing, and asks for the engines to catch up if they changed.
    func refresh() {
        let current = AudioAppCatalog.current()
        listing.update(current, at: .now)
        let listed = listing.listed
        if listed != listedApps {
            listedApps = listed
        }
        guard current != apps else {
            return
        }
        apps = current
        changed(.engines)
    }

    /// Refreshes as soon as an app opens or closes an audio process, like a browser starting
    /// a tab's helper, so a new helper of an adjusted app joins its tap right away.
    func listenForProcessChanges() {
        var address = AudioObjectID.address(kAudioHardwarePropertyProcessObjectList)
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.refresh()
            }
        }
        AudioObjectAddPropertyListenerBlock(.system, &address, .main, listener)
    }

    // MARK: - State for the menu

    /// Apps worth a row: playing for more than a moment, played in the last few minutes, or
    /// adjusted. Hidden apps only while you ask to see them.
    var visibleApps: [AudioApp] {
        apps.filter { app in
            guard showsHiddenApps || !isHidden(app) else {
                return false
            }
            return isAdjusted(app) || listedApps.contains(app.id)
        }
            .sorted { lhs, rhs in
                lhs.isPlaying != rhs.isPlaying ? lhs.isPlaying : lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }

    var hiddenAppCount: Int {
        apps.filter(isHidden).count
    }

    /// The app's gain: 0 to 1, or up to 2 when boosted.
    func volume(for app: AudioApp) -> Float {
        store.settings.appVolumes[app.id] ?? 1
    }

    func isMuted(_ app: AudioApp) -> Bool {
        store.settings.mutedApps.contains(app.id)
    }

    func isHidden(_ app: AudioApp) -> Bool {
        store.settings.hiddenApps.contains(app.id)
    }

    func isBoosted(_ app: AudioApp) -> Bool {
        store.settings.boostedApps.contains(app.id)
    }

    /// The speaker an app was sent to, if it's connected.
    func route(for app: AudioApp) -> AudioDevice? {
        guard let uid = store.settings.appRoutes[app.id] else {
            return nil
        }
        return devices.routableOutputs.first { $0.uid == uid }
    }

    func sliderValue(for app: AudioApp) -> Double {
        Double(volume(for: app)) / (isBoosted(app) ? 2 : 1)
    }

    // MARK: - What the engines play

    /// Apps Kodo has to capture: turned down or up, muted, or sent to a speaker.
    var adjustedApps: [AudioApp] {
        apps.filter(isAdjusted)
    }

    /// Where an app plays right now. A route to a speaker that's away falls back to Kodo.
    func destination(for app: AudioApp) -> Destination {
        route(for: app).map { .device(uid: $0.uid) } ?? .kodo
    }

    private func isAdjusted(_ app: AudioApp) -> Bool {
        store.settings.appVolumes[app.id] != nil || store.settings.mutedApps.contains(app.id) || route(for: app) != nil
    }

    // MARK: - Actions

    /// Takes the slider's position, 0 to 1, which covers twice the range for a boosted app.
    /// Called for every step of a drag, so it does as little as it can: only an app getting
    /// its first tap rebuilds anything.
    func setSliderValue(_ position: Double, for app: AudioApp) {
        let gain = Float(position) * (isBoosted(app) ? 2 : 1)
        guard gain != store.settings.appVolumes[app.id] || store.settings.mutedApps.contains(app.id) else {
            return
        }
        let hadTap = isAdjusted(app)
        store.settings.appVolumes[app.id] = gain
        // Reaching for the slider means you want to hear it.
        store.settings.mutedApps.remove(app.id)
        changed(hadTap ? .mix : .engines)
        scheduleRelease(of: app)
    }

    func toggleMute(_ app: AudioApp) {
        if store.settings.mutedApps.remove(app.id) == nil {
            store.settings.mutedApps.insert(app.id)
        }
        changed(.engines)
        scheduleRelease(of: app)
    }

    func setBoosted(_ boosted: Bool, for app: AudioApp) {
        if boosted {
            store.settings.boostedApps.insert(app.id)
        } else {
            store.settings.boostedApps.remove(app.id)
            if volume(for: app) > 1 {
                store.settings.appVolumes[app.id] = 1
                changed(.mix)
                scheduleRelease(of: app)
            }
        }
    }

    /// Sends an app to one speaker, or back to wherever Kodo plays with `nil`.
    func setRoute(_ output: AudioDevice?, for app: AudioApp) {
        store.settings.appRoutes[app.id] = output?.uid
        changed(.engines)
        scheduleRelease(of: app)
    }

    /// Hides an app from the menu and puts it back to normal, so Kodo leaves it alone.
    func setHidden(_ hidden: Bool, for app: AudioApp) {
        if hidden {
            store.settings.hiddenApps.insert(app.id)
            reset(app)
        } else {
            store.settings.hiddenApps.remove(app.id)
        }
        if hiddenAppCount == 0 {
            showsHiddenApps = false
        }
    }

    /// Puts the app back to normal: full volume, unmuted, played wherever Kodo plays.
    func reset(_ app: AudioApp) {
        store.settings.appVolumes[app.id] = nil
        store.settings.mutedApps.remove(app.id)
        store.settings.boostedApps.remove(app.id)
        store.settings.appRoutes[app.id] = nil
        changed(.engines)
    }

    /// Once an app has rested at 100%, unmuted and unrouted for a moment, stops capturing
    /// it, so Kodo only records system audio while something actually needs it.
    private func scheduleRelease(of app: AudioApp) {
        releaseTasks[app.id]?.cancel()
        guard needsNothing(app) else {
            releaseTasks[app.id] = nil
            return
        }
        releaseTasks[app.id] = Task { [weak self] in
            try? await Task.sleep(for: Self.releaseDelay)
            guard let self, !Task.isCancelled, needsNothing(app) else {
                return
            }
            releaseTasks[app.id] = nil
            store.settings.appVolumes[app.id] = nil
            changed(.engines)
        }
    }

    private func needsNothing(_ app: AudioApp) -> Bool {
        KodoSettings.isFullVolume(volume(for: app)) && !isMuted(app) && store.settings.appRoutes[app.id] == nil
    }
}
