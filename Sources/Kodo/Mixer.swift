import AppKit
import CoreAudio
import KodoCore
import Observation

/// Every app with an audio connection, and the volume, mute and speaker you gave it.
@MainActor
@Observable
final class Mixer {
    /// Every app with an audio connection, playing or not.
    private(set) var apps: [AudioApp] = []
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
    /// Hears each audio process start and stop running. Core Audio announces 'is running'
    /// changing but not 'is running output', so whether it plays and records is read fresh
    /// when that moves. An app already running that only starts or stops recording goes
    /// unannounced, which the panel catches by reading again as it opens.
    @ObservationIgnored private let activityListeners = AudioListeners([AudioObjectID.address(kAudioProcessPropertyIsRunning)])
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
        activityListeners.changed = { [weak self] in self?.activityChanged(in: $0) }
    }

    /// Looks at every app with an audio connection, and listens to each of its processes
    /// starting and stopping playback or recording.
    func refresh() {
        let scan = AudioAppCatalog.scan()
        unclaimedPIDs = scan.unclaimedPIDs
        let added = activityListeners.listen(to: Set(scan.apps.flatMap(\.processes)))
        update(scan.apps)
        for app in apps where !added.isDisjoint(with: app.processes) {
            rereadActivity(of: app)
        }
    }

    /// Reads again whether each app plays and records, for a change Core Audio doesn't
    /// announce, as for an app that already plays starting to record.
    func refreshActivity() {
        for app in apps {
            rereadActivity(of: app)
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

    /// Takes an app starting or stopping playback or recording, without looking at every app
    /// again.
    func setActivity(playing: Bool, recording: Bool, for appID: String) {
        guard let index = apps.firstIndex(where: { $0.id == appID }) else {
            return
        }
        var app = apps[index]
        let startedOrStoppedPlaying = app.isPlaying != playing
        guard startedOrStoppedPlaying || app.isRecording != recording else {
            return
        }
        app.isPlaying = playing
        app.isRecording = recording
        apps[index] = app
        if startedOrStoppedPlaying {
            refreshListing()
        }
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

    private func activityChanged(in process: AudioObjectID) {
        guard let app = apps.first(where: { $0.processes.contains(process) }) else {
            return
        }
        rereadActivity(of: app)
    }

    private func rereadActivity(of app: AudioApp) {
        setActivity(
            playing: app.processes.contains(where: AudioAppCatalog.isPlaying),
            recording: app.processes.contains(where: AudioAppCatalog.isRecording),
            for: app.id)
    }

    // MARK: - State for the menu

    /// Apps listening to a mic right now, hidden ones included, since this is about privacy
    /// rather than volume. Like the volume list it leaves out Siri and system services, which
    /// macOS's own mic indicator names.
    var recordingApps: [AudioApp] {
        apps.filter(\.isRecording)
    }

    /// Apps worth a row: playing for more than a moment, played in the last few minutes, or
    /// adjusted. Never the ones you hid.
    var visibleApps: [AudioApp] {
        apps.filter { app in
            !isHidden(app) && (isAdjusted(app) || listedApps.contains(app.id))
        }
            .sorted { lhs, rhs in
                lhs.isPlaying != rhs.isPlaying ? lhs.isPlaying : lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }

    /// Apps you hid that are running or installed, for Settings to bring back.
    var hiddenApps: [(id: String, name: String)] {
        store.settings.hiddenApps
            .compactMap { id in name(ofApp: id).map { (id, $0) } }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// A running app's name, or else the name of the app installed with that bundle ID.
    private func name(ofApp id: String) -> String? {
        if let app = apps.first(where: { $0.id == id }) {
            return app.name
        }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.deletingPathExtension().lastPathComponent
    }

    /// The app's gain, from 0 to `VolumeScale.maximum`.
    func volume(for app: AudioApp) -> Float {
        store.settings.appVolumes[app.id] ?? 1
    }

    func isMuted(_ app: AudioApp) -> Bool {
        store.settings.mutedApps.contains(app.id)
    }

    private func isHidden(_ app: AudioApp) -> Bool {
        store.settings.hiddenApps.contains(app.id)
    }

    /// The speaker an app was sent to, if it's connected.
    func route(for app: AudioApp) -> AudioDevice? {
        guard let uid = store.settings.appRoutes[app.id] else {
            return nil
        }
        return devices.listedOutputs.first { $0.uid == uid }
    }

    func sliderValue(for app: AudioApp) -> Double {
        VolumeScale.position(of: volume(for: app))
    }

    /// The volume, mute and speaker of every app listed, for a scene to keep.
    var visibleMix: [String: AppMix] {
        Dictionary(uniqueKeysWithValues: visibleApps.map { app in
            (app.id, AppMix(volume: volume(for: app), muted: isMuted(app), routeUID: store.settings.appRoutes[app.id]))
        })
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

    /// Takes the slider's position, 0 to 1, on `VolumeScale`.
    func setSliderValue(_ position: Double, for app: AudioApp) {
        setVolume(VolumeScale.gain(at: position), for: app)
    }

    /// Moves an app's volume by a step, as the arrow keys and VoiceOver do. A step that would
    /// cross 100% stops on it, so the app can rest at full volume and go back to macOS.
    func changeVolume(of app: AudioApp, by step: Double) {
        let volume = volume(for: app)
        let next = min(max(volume + Float(step), 0), VolumeScale.maximum)
        setVolume((volume - 1) * (next - 1) < 0 ? 1 : next, for: app)
    }

    /// Called for every step of a drag, so it does as little as it can: only an app getting
    /// its first tap rebuilds anything.
    private func setVolume(_ gain: Float, for app: AudioApp) {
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

    /// Sends an app to one speaker, or back to wherever Kodo plays with `nil`.
    func setRoute(_ output: AudioDevice?, for app: AudioApp) {
        store.settings.appRoutes[app.id] = output?.uid
        changed(.engines)
        scheduleRelease(of: app)
    }

    /// Gives each app in `mixes` its volume, mute and speaker, leaving other apps alone, and
    /// apps you hid since. An app set back to 100%, unmuted and unrouted, is no longer captured.
    func apply(_ mixes: [String: AppMix]) {
        var settings = store.settings
        for (id, mix) in mixes where !settings.hiddenApps.contains(id) {
            settings.appVolumes[id] = KodoSettings.isFullVolume(mix.volume) ? nil : mix.volume
            if mix.muted {
                settings.mutedApps.insert(id)
            } else {
                settings.mutedApps.remove(id)
            }
            settings.appRoutes[id] = mix.routeUID
        }
        store.settings = settings
        changed(.engines)
    }

    /// Hides an app from the menu and puts it back to normal, so Kodo leaves it alone.
    func hide(_ app: AudioApp) {
        store.settings.hiddenApps.insert(app.id)
        reset(app)
    }

    /// Lists a hidden app in the menu again.
    func show(appID: String) {
        store.settings.hiddenApps.remove(appID)
    }

    /// Puts the app back to normal: full volume, unmuted, played wherever Kodo plays.
    private func reset(_ app: AudioApp) {
        store.settings.appVolumes[app.id] = nil
        store.settings.mutedApps.remove(app.id)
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
