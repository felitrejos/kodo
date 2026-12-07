import AppKit
import SwiftUI

/// Lets the scroll wheel or a two-finger swipe nudge a slider while the pointer is over it,
/// like the system volume. Moving up is louder, whichever way scrolling is set to go.
struct ScrollToAdjust: ViewModifier {
    let adjust: (Double) -> Void

    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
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
        let adjust = adjust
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
            MainActor.assumeIsolated {
                adjust(delta)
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

extension View {
    func scrollToAdjust(_ adjust: @escaping (Double) -> Void) -> some View {
        modifier(ScrollToAdjust(adjust: adjust))
    }
}

/// Tells a swipe meant for the slider from one scrolling the list past it: only a swipe that
/// starts over the slider, and its momentum, changes the volume.
final class ScrollGesture {
    private var startedHere = false

    func adjusts(phase: NSEvent.Phase, momentumPhase: NSEvent.Phase) -> Bool {
        if phase.contains(.began) {
            startedHere = true
        }
        let isMouseWheel = phase.isEmpty && momentumPhase.isEmpty
        return isMouseWheel || startedHere
    }
}
