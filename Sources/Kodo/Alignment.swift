import AVFoundation
import Foundation
import Observation

/// Lines speakers playing together up by ear: Align plays a chirp through each one, then a
/// check listens to the music now and then to catch drift.
@MainActor
@Observable
final class Alignment {
    struct CalibrationProgress: Equatable {
        var output: String
        var fraction: Double
    }

    private(set) var calibration: CalibrationProgress?
    /// When the sync check last heard a set of speakers in step, or put it back in step.
    private(set) var lastSyncCheck: (speakers: Set<String>, date: Date)?

    @ObservationIgnored private var calibrationTask: Task<Void, Never>?
    @ObservationIgnored private var syncCheckTask: Task<Void, Never>?
    /// How often the sync check listens while music plays.
    private static let syncCheckInterval: Duration = .seconds(10 * 60)
    private let rooms: Rooms
    private let mixer: Mixer
    private let engines: Engines
    private let problems: Problems

    init(rooms: Rooms, mixer: Mixer, engines: Engines, problems: Problems) {
        self.rooms = rooms
        self.mixer = mixer
        self.engines = engines
        self.problems = problems
    }

    var isCalibrating: Bool {
        calibration != nil
    }

    /// Aligning lines speakers up against each other, so it takes two playing in sync.
    var canCalibrate: Bool {
        (rooms.outputsInSync?.count ?? 0) > 1
    }

    func calibrate() {
        guard canCalibrate, !isCalibrating else {
            return
        }
        problems.clear()
        calibrationTask = Task { await runCalibration() }
    }

    func cancelCalibration() {
        calibrationTask?.cancel()
    }

    /// What choosing the Align row does: starts aligning, or stops it while it runs.
    func calibrateOrCancel() {
        isCalibrating ? cancelCalibration() : calibrate()
    }

    // MARK: - Sync check

    /// Whether a check can run now: aligned speakers playing together, with music to listen to.
    private var canCheckSync: Bool {
        canCalibrate && !rooms.needsCalibration
            && !isCalibrating && mixer.apps.contains(where: \.isPlaying)
            && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    /// Runs the sync check every 10 minutes while Kodo's engine runs, and stops with it.
    func followSyncEngine() {
        guard engines.syncEngine != nil else {
            syncCheckTask?.cancel()
            syncCheckTask = nil
            return
        }
        guard syncCheckTask == nil else {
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
        let speakers = rooms.playingSet
        let checker = SyncChecker(engine: engine, microphone: microphone, outputs: rooms.activeOutputs) { [weak self] output in
            self?.engines.applyMix(moving: output)
        }
        do {
            let result = try await checker.check()
            guard rooms.playingSet == speakers else {
                return
            }
            switch result {
            case .corrected(let corrections):
                rooms.addDrifts(corrections)
                lastSyncCheck = (speakers, .now)
            case .inStep:
                lastSyncCheck = (speakers, .now)
            case .unclear:
                break
            }
        } catch {
            // A missed check is harmless; the next one tries again.
        }
    }

    // MARK: - Align

    private func runCalibration() async {
        guard await microphoneAllowed() else {
            problems.show("Kodo needs the microphone to align your speakers.", about: .align, fix: .openMicrophoneSettings)
            return
        }
        guard let microphone = AudioDevice.calibrationMicrophone() else {
            problems.show("There is no microphone to align with.", about: .align)
            return
        }
        guard let engine = engines.syncEngine else {
            return
        }

        let speakers = rooms.playingSet
        let calibrator = Calibrator(engine: engine, microphone: microphone)
        calibration = CalibrationProgress(output: "", fraction: 0)
        defer { calibration = nil }
        do {
            let outcome = try await calibrator.measure { [weak self] output, fraction in
                self?.calibration = CalibrationProgress(output: output.name, fraction: fraction)
            }
            guard rooms.playingSet == speakers else {
                return
            }
            rooms.recordCalibration(outcome, leadUID: engine.clockDevice.uid)
            if let problem = calibrationProblem(outcome, outputs: engine.outputs) {
                problems.show(problem, about: .align)
            } else {
                problems.clear()
            }
        } catch is CancellationError {
            // Stopped or rebuilt on purpose; nothing to report.
        } catch {
            problems.show(error.localizedDescription, about: .align)
        }
    }

    private func calibrationProblem(_ outcome: CalibrationOutcome, outputs: [AudioDevice]) -> String? {
        let names = { (uids: [String]) in outputs.filter { uids.contains($0.uid) }.map(\.name).formatted(.list(type: .and)) }
        if !outcome.unsteady.isEmpty {
            return "\(names(outcome.unsteady)) gave a different answer each time, so it stays roughly in step for now. Move it or the Mac a little closer and align again."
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
