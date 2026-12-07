import Observation

/// The Mac's input and its mute. Muted means whichever mic the Mac listens with stays muted:
/// when the Mac switches mic, Kodo mutes the new one too.
@MainActor
@Observable
final class Microphone {
    private(set) var isMuted = false

    private let devices: Devices
    private let problems: Problems
    /// What Kodo last said about the mic, to take back once it no longer holds without
    /// wiping what another part reported since.
    @ObservationIgnored private var shownProblem: String?

    init(devices: Devices, problems: Problems) {
        self.devices = devices
        self.problems = problems
    }

    var input: AudioDevice? {
        devices.defaultInput
    }

    /// Whether the Mac's input has a mute switch Kodo can use.
    var canMute: Bool {
        input.map { devices.inputMutes[$0.id] != nil } ?? false
    }

    /// Whether the Mac's input is muted for real, which a mute you asked for may not be.
    var isSilent: Bool {
        input.flatMap { devices.inputMutes[$0.id] } == true
    }

    /// A mic with no mute switch can't be muted, but a mute asked for while on it can end.
    var canToggleMute: Bool {
        canMute || isMuted
    }

    func toggleMute() {
        guard canToggleMute else {
            return
        }
        setMuted(!isMuted)
    }

    func setMuted(_ muted: Bool) {
        problems.clear()
        isMuted = muted
        applyMute()
    }

    func choose(_ input: AudioDevice) {
        problems.clear()
        do {
            try devices.chooseInput(input)
        } catch {
            show("Couldn't switch to \(input.name).")
            return
        }
        inputMoved()
    }

    /// The Mac moved to another input: carry the mute over to it.
    func inputMoved() {
        applyMute()
    }

    /// Takes the mute the Mac's input has now: at launch, and when its switch flips from
    /// Control Center or another app.
    func followInputMute() {
        guard let muted = input.flatMap({ devices.inputMutes[$0.id] }) else {
            return
        }
        isMuted = muted
        takeBackProblem()
    }

    private func applyMute() {
        guard let input else {
            return takeBackProblem()
        }
        guard let muted = devices.inputMutes[input.id] else {
            return isMuted ? show("\(input.name) has no mute switch, so it's live.") : takeBackProblem()
        }
        if muted != isMuted {
            do {
                try devices.writeInputMute(isMuted, to: input)
            } catch {
                return show("Couldn't \(isMuted ? "mute" : "unmute") \(input.name).")
            }
        }
        takeBackProblem()
    }

    private func show(_ problem: String) {
        problems.show(problem)
        shownProblem = problem
    }

    private func takeBackProblem() {
        if let shownProblem, problems.current == shownProblem {
            problems.clear()
        }
        shownProblem = nil
    }
}
