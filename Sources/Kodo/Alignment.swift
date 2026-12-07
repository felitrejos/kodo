import AVFoundation
import Foundation
import Observation

/// Lines a group's speakers up by ear: Fine-tune plays a chirp through each one, and Keep
/// in Sync listens to the music now and then to catch drift.
@MainActor
@Observable
final class Alignment {
    struct CalibrationProgress: Equatable {
        var output: String
        var fraction: Double
    }

    private(set) var calibration: CalibrationProgress?
    /// When Keep in Sync last listened, and what it found.
    private(set) var lastSyncCheck: (date: Date, result: SyncChecker.Result)?

    @ObservationIgnored private var calibrationTask: Task<Void, Never>?
    @ObservationIgnored private var syncCheckTask: Task<Void, Never>?
    /// How often Keep in Sync listens while music plays.
    private static let syncCheckInterval: Duration = .seconds(10 * 60)
    private let store: SettingsStore
    private let rooms: Rooms
    private let mixer: Mixer
    private let engines: Engines
    private let problems: Problems

    init(store: SettingsStore, rooms: Rooms, mixer: Mixer, engines: Engines, problems: Problems) {
        self.store = store
        self.rooms = rooms
        self.mixer = mixer
        self.engines = engines
        self.problems = problems
    }

    var isCalibrating: Bool {
        calibration != nil
    }

    var keepsInSync: Bool {
        store.settings.keepsInSync
    }

    /// Fine-tuning lines speakers up against each other, so it takes two.
    var canCalibrate: Bool {
        rooms.activeOutputs.count >= 2
    }

    func calibrate() {
        guard canCalibrate, !isCalibrating, rooms.isSyncPlaying else {
            return
        }
        problems.clear()
        calibrationTask = Task { await runCalibration() }
    }

    func cancelCalibration() {
        calibrationTask?.cancel()
    }

    /// Turns on listening to the music now and then, asking for the microphone first.
    func setKeepsInSync(_ on: Bool) {
        problems.clear()
        guard on else {
            store.settings.keepsInSync = false
            scheduleSyncChecks()
            return
        }
        Task {
            guard await microphoneAllowed() else {
                problems.show("Keep in Sync needs the microphone. Allow it in System Settings → Privacy & Security → Microphone.")
                return
            }
            store.settings.keepsInSync = true
            scheduleSyncChecks()
        }
    }

    // MARK: - Keep in Sync

    /// Whether a check can run now: a fine-tuned group playing, with music to listen to.
    private var canCheckSync: Bool {
        store.settings.keepsInSync && rooms.isSyncPlaying && canCalibrate && !rooms.needsCalibration
            && !isCalibrating && mixer.apps.contains(where: \.isPlaying)
            && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    func scheduleSyncChecks() {
        syncCheckTask?.cancel()
        guard store.settings.keepsInSync else {
            return
        }
        syncCheckTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.syncCheckInterval)
                guard let self, !Task.isCancelled else {
                    return
                }
                if canCheckSync {
                    await checkSync()
                }
            }
        }
    }

    private func checkSync() async {
        guard let engine = engines.syncEngine, let microphone = AudioDevice.calibrationMicrophone() else {
            return
        }
        let groupID = rooms.group.id
        let checker = SyncChecker(engine: engine, microphone: microphone, outputs: rooms.activeOutputs) { [weak self] output in
            self?.engines.applyMix(moving: output)
        }
        do {
            let result = try await checker.check()
            guard rooms.group.id == groupID else {
                return
            }
            if case .corrected(let corrections) = result {
                rooms.addDrifts(corrections)
            }
            lastSyncCheck = (.now, result)
        } catch {
            // A missed check is harmless; the next one tries again.
        }
    }

    // MARK: - Fine-tune

    private func runCalibration() async {
        guard await microphoneAllowed() else {
            problems.show("Kodo needs the microphone to fine-tune. Allow it in System Settings → Privacy & Security → Microphone.")
            return
        }
        guard let microphone = AudioDevice.calibrationMicrophone() else {
            problems.show("There is no microphone to fine-tune with.")
            return
        }
        guard let engine = engines.syncEngine else {
            return
        }

        let groupID = rooms.group.id
        let calibrator = Calibrator(engine: engine, microphone: microphone)
        calibration = CalibrationProgress(output: "", fraction: 0)
        defer { calibration = nil }
        do {
            let outcome = try await calibrator.measure { [weak self] output, fraction in
                self?.calibration = CalibrationProgress(output: output.name, fraction: fraction)
            }
            guard rooms.group.id == groupID else {
                return
            }
            rooms.recordCalibration(outcome, leadUID: engine.clockDevice.uid)
            if let problem = calibrationProblem(outcome, outputs: engine.outputs) {
                problems.show(problem)
            } else {
                problems.clear()
            }
        } catch is CancellationError {
            // Stopped or rebuilt on purpose; nothing to report.
        } catch {
            problems.show(error.localizedDescription)
        }
    }

    private func calibrationProblem(_ outcome: CalibrationOutcome, outputs: [AudioDevice]) -> String? {
        let names = { (uids: [String]) in outputs.filter { uids.contains($0.uid) }.map(\.name).formatted(.list(type: .and)) }
        if !outcome.unsteady.isEmpty {
            return "\(names(outcome.unsteady)) gave a different answer each time, so it stays roughly in step for now. Move it or the Mac a little closer and fine-tune again."
        }
        if !outcome.unheard.isEmpty {
            return "Couldn't hear \(names(outcome.unheard)). Turn it up or move it closer, then try again."
        }
        return nil
    }

    private func microphoneAllowed() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
        default: false
        }
    }
}
