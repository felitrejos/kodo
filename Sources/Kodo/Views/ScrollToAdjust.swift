import AppKit
import SwiftUI

/// Lets the scroll wheel or a two-finger swipe nudge a slider while the pointer is over it,
/// like the system volume. Moving up is louder, whichever way scrolling is set to go.
struct ScrollToAdjust: ViewModifier {
    let adjust: (_ delta: Double, _ startsGesture: Bool) -> Void

    @State private var monitor: Any?
    @State private var latest = LatestAdjust()

    func body(content: Content) -> some View {
        latest.adjust = adjust
        return content
            .onHover(perform: hover)
            .onDisappear(perform: stopListening)
    }

    private func hover(_ hovering: Bool) {
        if hovering {
            startListening()
        } else {
            stopListening()
        }
    }

    private func startListening() {
        stopListening()
        let latest = latest
        let gesture = ScrollGesture()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard gesture.adjusts(phase: event.phase, momentumPhase: event.momentumPhase) else {
                return event
            }
            let direction: Double = event.isDirectionInvertedFromDevice ? -1 : 1
            // Trackpads report fine-grained points; wheels report whole lines.
            let step = event.hasPreciseScrollingDeltas ? 1 / 300.0 : 1 / 25.0
            let delta = Double(event.scrollingDeltaY) * direction * step
            guard delta != 0 else {
                return event
            }
            let starts = gesture.takesStart(phase: event.phase, momentumPhase: event.momentumPhase)
            MainActor.assumeIsolated {
                latest.adjust(delta, starts)
            }
            // Swallow it, so the list doesn't scroll while you're changing the volume.
            return nil
        }
    }

    private func stopListening() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }
}

/// The newest `adjust` the view was given. Each one carries the slider's value from when it
/// was made, and one hover's monitor outlives many of them.
@MainActor
private final class LatestAdjust {
    var adjust: (Double, Bool) -> Void = { _, _ in }
}

extension View {
    func scrollToAdjust(_ adjust: @escaping (_ delta: Double, _ startsGesture: Bool) -> Void) -> some View {
        modifier(ScrollToAdjust(adjust: adjust))
    }
}

/// Tells a swipe meant for the slider from one scrolling the list past it: only a swipe that
/// starts over the slider, and its momentum, changes the volume.
final class ScrollGesture {
    private var startedHere = false
    private var startPending = false

    func adjusts(phase: NSEvent.Phase, momentumPhase: NSEvent.Phase) -> Bool {
        if phase.contains(.began) {
            startedHere = true
            startPending = true
        }
        return Self.isMouseWheel(phase: phase, momentumPhase: momentumPhase) || startedHere
    }

    /// Whether the adjustment about to be made is its gesture's first. A swipe's first touch
    /// may not move, so its start waits for the first movement; a wheel's every click stands alone.
    func takesStart(phase: NSEvent.Phase, momentumPhase: NSEvent.Phase) -> Bool {
        if Self.isMouseWheel(phase: phase, momentumPhase: momentumPhase) {
            return true
        }
        defer { startPending = false }
        return startPending
    }

    private static func isMouseWheel(phase: NSEvent.Phase, momentumPhase: NSEvent.Phase) -> Bool {
        phase.isEmpty && momentumPhase.isEmpty
    }
}
