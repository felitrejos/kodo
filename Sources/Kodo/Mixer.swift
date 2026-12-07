import AppKit
import CoreAudio
import Observation

/// Every app with an audio connection, and the volume, mute, boost and speaker you gave it.
@MainActor
@Observable
final class Mixer {
    /// Every app with an audio connection, playing or not.
    private(set) var apps: [AudioApp] = []
    var showsHiddenApps = false
    /// Apps that played long enough to be listed. Observed, and changing only when an app
    /// joins or leaves, so the menu redraws exactly then. Not the listing itself, which
    /// changes with every start and stop.
    private var listedApps: Set<String> = []

    /// Told when a change needs the engines to catch up.
    @ObservationIgnored var changed: (AudioChange) -> Void = { _ in }
    @ObservationIgnored private var listing: AppListing
    /// Wakes when an app that's playing has played long enough for its row.
    @ObservationIgnored private var listingCheckTask: Task<Void, Never>?
    /// A look queued behind the process-list changes Core Audio announced together.
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    /// Notices apps launching, background ones included.
    @ObservationIgnored private var launchObservation: NSKeyValueObservation?
    /// Unlisted owners of the audio processes the last look couldn't credit to an app.
    @ObservationIgnored private var unclaimedPIDs: Set<pid_t> = []
    /// Hears each audio process start and stop playing. Core Audio announces 'is running'
    /// changing but not 'is running output', which is read fresh when the first one moves.
    @ObservationIgnored private let playbackListeners = AudioListeners([AudioObjectID.address(kAudioProcessPropertyIsRunning)])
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
        playbackListeners.changed = { [weak self] in self?.playbackChanged(in: $0) }
    }

    /// Looks at every app with an audio connection, and listens to each of its processes
    /// starting and stopping playback.
    func refresh() {
        let scan = AudioAppCatalog.scan()
        unclaimedPIDs = scan.unclaimedPIDs
        let added = playbackListeners.listen(to: Set(scan.apps.flatMap(\.processes)))
        update(scan.apps)
        for app in apps where !added.isDisjoint(with: app.processes) {
            rereadPlayback(of: app)
        }
    }

    /// Reads again whether each app plays, for a change Core Audio doesn't announce, as for
    /// an app that also records.
    func refreshPlayback() {
        for app in apps {
            rereadPlayback(of: app)
        }
        refreshListing()
    }

    /// Takes the apps a look found. The engines catch up when an app's processes changed, not
    /// when it only started or stopped playing: its tap follows its processes either way.
    func update(_ current: [AudioApp]) {
        let processesChanged = current.map(\.id) != apps.map(\.id) || current.map(\.processes) != apps.map(\.processes)
        if current != apps {
            apps = current
        }
        refreshListing()
        if processesChanged {
            changed(.engines)
        }
    }

    /// Takes an app starting or stopping playback, without looking at every app again.
    func setPlaying(_ isPlaying: Bool, for appID: String) {
        guard let index = apps.firstIndex(where: { $0.id == appID }), apps[index].isPlaying != isPlaying else {
            return
        }
        apps[index].isPlaying = isPlaying
        refreshListing()
    }

    /// Brings the rows up to date: an app that has played long enough gets one, and a row
    /// paused too long goes.
    private func refreshListing() {
        listing.update(apps, at: .now)
        let listed = listing.listed
        if listed != listedApps {
            listedApps = listed
        }
        scheduleListingCheck()
    }

    /// Looks again when an app opens or closes an audio process, like a browser starting a
    /// tab's helper, so a new helper of an adjusted app joins its tap right away; and when an
    /// app launches that owns a process the last look couldn't credit, since a process is only
    /// credited to an app macOS lists.
    func listenForProcessChanges() {
        var address = AudioObjectID.address(kAudioHardwarePropertyProcessObjectList)
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.scheduleRefresh()
            }
        }
        AudioObjectAddPropertyListenerBlock(.system, &address, .main, listener)
        // The launch notification skips apps without a Dock icon; the list doesn't.
        launchObservation = NSWorkspace.shared.observe(\.runningApplications, options: [.new]) { [weak self] _, change in
            let launched = Set((change.newValue ?? []).map(\.processIdentifier))
            MainActor.assumeIsolated {
                guard let self, !launched.isDisjoint(with: self.unclaimedPIDs) else {
                    return
                }
                self.scheduleRefresh()
            }
        }
    }

    /// Core Audio announces each change to the process list twice in a row; the second
    /// finds the look already queued.
    private func scheduleRefresh() {
        guard refreshTask == nil else {
            return
        }
        refreshTask = Task { [weak self] in
            self?.refreshTask = nil
            self?.refresh()
        }
    }

    private func scheduleListingCheck() {
        listingCheckTask?.cancel()
        guard let next = listing.nextListing else {
            listingCheckTask = nil
            return
        }
        listingCheckTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow)))
            guard let self, !Task.isCancelled else {
                return
            }
            refreshListing()
        }
    }

    private func playbackChanged(in process: AudioObjectID) {
        guard let app = apps.first(where: { $0.processes.contains(process) }) else {
            return
        }
        rereadPlayback(of: app)
    }

    private func rereadPlayback(of app: AudioApp) {
        setPlaying(app.processes.contains(where: AudioAppCatalog.isPlaying), for: app.id)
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

    /// Moves an app's slider by a step, as the arrow keys and VoiceOver do.
    func changeVolume(of app: AudioApp, by step: Double) {
        setSliderValue(min(max(sliderValue(for: app) + step, 0), 1), for: app)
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
