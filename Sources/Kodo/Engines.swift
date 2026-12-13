import CoreAudio
import KodoCore
import Observation

/// The running audio engines, one for Kodo and one per speaker an app was sent to, kept in
/// step with what's needed and watched for dropouts.
@MainActor
@Observable
final class Engines {
    /// Speakers that keep cutting out. Observed, and changing only when one starts or stops.
    private(set) var cuttingOut: Set<String> = []

    /// Called before Kodo's engine stops, so nothing keeps measuring through it.
    @ObservationIgnored var kodoEngineStopping: () -> Void = {}
    /// Called after every reconcile, which may have started or stopped Kodo's engine.
    @ObservationIgnored var reconciled: () -> Void = {}
    /// Called with the reason when the speakers playing together couldn't start, before the
    /// engines are matched to what's needed once more.
    @ObservationIgnored var couldNotPlayTogether: (String) -> Void = { _ in }

    /// One running engine with the taps that feed it.
    private struct Slot {
        let setup: EngineSetup
        let router: TapRouter
        let engine: UnisonEngine
    }

    /// What a device looked like when its engine was built. A Bluetooth speaker that changes
    /// its rate or channels mid-stream, as when it renegotiates its codec, can leave the
    /// engine sounding broken until it's rebuilt.
    private struct DeviceState: Equatable {
        var sampleRate: Double
        var outputChannels: [Int]
        var isAlive: Bool

        init(_ device: AudioDevice) {
            sampleRate = device.nominalSampleRate
            outputChannels = device.id.streamChannelCounts(scope: kAudioObjectPropertyScopeOutput)
            isAlive = device.isAlive
        }
    }

    @ObservationIgnored private var slots: [Destination: Slot] = [:]
    /// How each device an engine plays through looked when its engine started.
    @ObservationIgnored private var deviceStates: [AudioObjectID: DeviceState] = [:]
    @ObservationIgnored private let deviceListeners = AudioListeners([
        AudioObjectID.address(kAudioDevicePropertyNominalSampleRate),
        AudioObjectID.address(kAudioDevicePropertyStreamConfiguration, scope: kAudioObjectPropertyScopeOutput),
        AudioObjectID.address(kAudioDevicePropertyDeviceIsAlive),
    ])
    @ObservationIgnored private var deviceCheckTask: Task<Void, Never>?
    /// Recent dropouts per speaker UID: a gap in the engine's timeline, a speaker restarting
    /// its stream mid-song, or a speaker dropping out of those playing together.
    @ObservationIgnored private var dropoutLog = DropoutLog<String>()
    /// The sync engine's glitch count when last looked at, to notice new ones.
    @ObservationIgnored private var seenGlitches: (engine: ObjectIdentifier, count: Int)?
    /// Looks at the sync engine's glitch count every few seconds while it runs.
    @ObservationIgnored private var dropoutCheckTask: Task<Void, Never>?
    private static let dropoutCheckInterval: Duration = .seconds(5)
    private let devices: Devices
    private let rooms: Rooms
    private let mixer: Mixer
    private let problems: Problems

    init(devices: Devices, rooms: Rooms, mixer: Mixer, problems: Problems) {
        self.devices = devices
        self.rooms = rooms
        self.mixer = mixer
        self.problems = problems
        deviceListeners.changed = { [weak self] _ in self?.deviceMayHaveChanged() }
    }

    /// The engine playing speakers together in sync.
    var syncEngine: UnisonEngine? {
        syncSlot?.engine
    }

    private var syncSlot: Slot? {
        slots[.kodo].flatMap { $0.setup.isSync ? $0 : nil }
    }

    /// Starts, stops, or rebuilds each engine to match what's needed, then routes the apps.
    func reconcile() {
        if let failure = startEngines() {
            couldNotPlayTogether(failure)
            startEngines()
        }
        routeApps()
        applyMix()
        watchEngineDevices()
        watchForDropouts()
        reconciled()
    }

    /// Starts and stops engines to match what's needed. Returns why the sync engine couldn't
    /// start, if it couldn't.
    @discardableResult
    private func startEngines() -> String? {
        var syncFailure: String?
        let needed = EnginePlan.setups(
            sync: rooms.outputsInSync.map { ($0, rooms.leadSpeaker?.uid) },
            destinations: Set(mixer.adjustedApps.map { mixer.destination(for: $0) }),
            defaultOutputID: devices.defaultOutputID,
            levelled: Set(devices.kodoGains.keys),
            outputs: devices.outputs)
        for (destination, slot) in slots where needed[destination] != slot.setup {
            stop(destination)
        }
        for (destination, setup) in needed where slots[destination] == nil {
            if setup.isSync {
                matchKodoOutputRate()
            }
            do {
                let router = try TapRouter(capturesEverything: setup.capturesEverything)
                _ = try router.route(apps(for: destination), excluding: processesCaptured(outsideOf: destination))
                let engine = try UnisonEngine(
                    outputs: setup.outputs.compactMap { id in devices.outputs.first { $0.id == id } },
                    taps: router.taps,
                    clockUID: setup.clockUID,
                    bufferFrames: setup.bufferFrames)
                slots[destination] = Slot(setup: setup, router: router, engine: engine)
                try engine.start()
                if case .device(let uid) = destination {
                    problems.clear(about: .speaker(uid: uid))
                }
            } catch {
                slots[destination] = nil
                if setup.isSync {
                    syncFailure = error.localizedDescription
                } else {
                    problems.show(error.localizedDescription, about: destination.problemSubject)
                }
            }
        }
        return syncFailure
    }

    private func stop(_ destination: Destination) {
        if destination == .kodo {
            kodoEngineStopping()
        }
        slots[destination] = nil
    }

    /// Applies every engine's delays and volumes. Only the sync engine lines speakers up; the
    /// sync check moves one a little later while it listens, to tell its arrival apart from
    /// the others.
    func applyMix(moving movedOutput: AudioDevice? = nil) {
        for slot in slots.values {
            var delays: [String: Double] = [:]
            if slot.setup.isSync {
                delays = rooms.delays
                if let movedOutput {
                    delays[movedOutput.uid, default: 0] += SyncChecker.shift
                }
            }
            slot.engine.apply(delays: delays, gains: devices.kodoGains)
        }
        applyAppGains()
    }

    /// Apps playing to Kodo run at its rate; matching the lead's spares their audio a
    /// conversion on the way to the speakers.
    private func matchKodoOutputRate() {
        guard let kodoOutput = devices.kodoOutput, let rate = rooms.leadSpeaker?.nominalSampleRate, kodoOutput.supports(sampleRate: rate) else {
            return
        }
        try? kodoOutput.setNominalSampleRate(rate)
    }

    // MARK: - Apps

    private func apps(for destination: Destination) -> [AudioApp] {
        mixer.adjustedApps.filter { mixer.destination(for: $0) == destination }
    }

    /// Processes that engines other than this one capture, so a global tap leaves them out.
    private func processesCaptured(outsideOf destination: Destination) -> [AudioObjectID] {
        mixer.adjustedApps.filter { mixer.destination(for: $0) != destination }.flatMap(\.processes)
    }

    /// Gives each engine's apps their own taps, then sets every tap's gain.
    private func routeApps() {
        for (destination, slot) in slots {
            do {
                let retired = try slot.router.route(apps(for: destination), excluding: processesCaptured(outsideOf: destination))
                if let retired {
                    try withExtendedLifetime(retired) {
                        try slot.engine.setTaps(slot.router.taps)
                    }
                }
                if case .device(let uid) = destination {
                    problems.clear(about: .speaker(uid: uid))
                }
            } catch {
                problems.show(error.localizedDescription, about: destination.problemSubject)
            }
        }
        applyAppGains()
    }

    private func applyAppGains() {
        for slot in slots.values {
            if slot.router.capturesEverything {
                slot.engine.setGain(1, forInput: 0)
            }
        }
        for app in mixer.adjustedApps {
            guard let slot = slots[mixer.destination(for: app)], let input = slot.router.input(for: app.id) else {
                continue
            }
            slot.engine.setGain(mixer.isMuted(app) ? 0 : mixer.volume(for: app), forInput: input)
        }
    }

    // MARK: - Keeping engines healthy

    /// Watches every device an engine plays through for changes that can break the stream.
    private func watchEngineDevices() {
        let inUse = Set(slots.values.flatMap { $0.engine.outputs })
        let ids = Set(inUse.map(\.id))
        deviceListeners.listen(to: ids)
        deviceStates = deviceStates.filter { ids.contains($0.key) }
        for device in inUse where deviceStates[device.id] == nil {
            deviceStates[device.id] = DeviceState(device)
        }
    }

    /// Kodo's own sample rate changes set these off too, so wait for things to settle, then
    /// rebuild only the engines whose devices really look different from when they started.
    private func deviceMayHaveChanged() {
        deviceCheckTask?.cancel()
        deviceCheckTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, !Task.isCancelled else {
                return
            }
            let changed = Set(deviceStates.compactMap { id, state in
                devices.outputs.first { $0.id == id }.flatMap { DeviceState($0) == state ? nil : id }
            })
            guard !changed.isEmpty else {
                return
            }
            for output in rooms.outputsInSync ?? [] where changed.contains(output.id) {
                recordDropout(output.uid)
            }
            for (destination, slot) in slots where slot.engine.outputs.contains(where: { changed.contains($0.id) }) {
                stop(destination)
            }
            for id in changed {
                deviceStates[id] = nil
            }
            reconcile()
        }
    }

    // MARK: - Dropouts

    func isCuttingOut(_ output: AudioDevice) -> Bool {
        cuttingOut.contains(output.uid)
    }

    func dropoutCount(for output: AudioDevice) -> Int {
        dropoutLog.count(for: output.uid, at: .now)
    }

    private func watchForDropouts() {
        guard syncSlot != nil else {
            dropoutCheckTask?.cancel()
            dropoutCheckTask = nil
            return
        }
        guard dropoutCheckTask == nil else {
            return
        }
        dropoutCheckTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.dropoutCheckInterval)
                guard let self, !Task.isCancelled else {
                    return
                }
                checkForDropouts()
            }
        }
    }

    /// New glitches in the sync engine since the last look. The speakers run on the lead's
    /// clock, so a stall in the lead's link shows up here; it's charged to the lead.
    func checkForDropouts() {
        guard let slot = syncSlot else {
            seenGlitches = nil
            updateCuttingOut()
            return
        }
        let health = slot.engine.health
        let count = health.discontinuities + health.overloads
        let engine = ObjectIdentifier(slot.engine)
        if let seen = seenGlitches, seen.engine == engine, count > seen.count {
            recordDropout(slot.engine.clockDevice.uid)
        }
        seenGlitches = (engine, count)
        updateCuttingOut()
    }

    /// Counts a dropout for each speaker that was playing together with others and no longer is.
    func recordDepartures(from wasPlaying: Set<String>) {
        for uid in wasPlaying.subtracting(rooms.playingSet) {
            recordDropout(uid)
        }
    }

    private func recordDropout(_ uid: String) {
        dropoutLog.record(uid, at: .now)
        updateCuttingOut()
    }

    private func updateCuttingOut() {
        let current = dropoutLog.cuttingOut(at: .now)
        if current != cuttingOut {
            cuttingOut = current
        }
    }
}

private extension Destination {
    var problemSubject: Problems.Subject {
        switch self {
        case .kodo: .general
        case .device(let uid): .speaker(uid: uid)
        }
    }
}
