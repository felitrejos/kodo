import SwiftUI

/// A Control Center style volume slider: a thick capsule that fills from the left. When it
/// has a glyph, the glyph sits inside the fill and works as the mute button.
struct CapsuleSlider: View {
    let value: Double
    var isMuted = false
    /// Shown inside the left end; tapping it calls `onToggleMute`.
    var showsGlyph = false
    var onToggleMute: (() -> Void)?
    /// Told each new value, and the value the drag or swipe making it started from.
    let onChange: (_ value: Double, _ gestureStart: Double) -> Void

    @GestureState private var dragStart: Double?
    @State private var swipeStart: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let minimumFill = showsGlyph ? Design.sliderHeight : Design.sliderHeight / 2
            let fill = minimumFill + (width - minimumFill) * value

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.primary.opacity(trackOpacity))
                // White on a darker track, as in Control Center, in both appearances.
                Capsule()
                    .fill(.white.opacity(isMuted ? 0.45 : 1))
                    .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)
                    .overlay {
                        if contrast == .increased {
                            Capsule().strokeBorder(.black.opacity(0.4))
                        }
                    }
                    .frame(width: fill)
                    .animation(Design.animation(reducingMotion: reduceMotion), value: isMuted)
            }
            .contentShape(.capsule)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($dragStart) { drag, dragStart, _ in
                        let start = dragStart ?? value
                        dragStart = start
                        move(to: Self.dragValue(atX: drag.location.x, width: width, minimumFill: minimumFill), from: start)
                    }
            )
            .overlay(alignment: .leading) {
                if showsGlyph {
                    MuteGlyph(isMuted: isMuted, level: value, action: toggleMute)
                }
            }
        }
        .frame(height: Design.sliderHeight)
        .scrollToAdjust(nudge)
    }

    /// Dark mode needs a stronger track to stand off the panel, as Control Center's does.
    private var trackOpacity: Double {
        switch (colorScheme, contrast) {
        case (.dark, .increased): 0.32
        case (.dark, _): 0.18
        case (_, .increased): 0.25
        default: 0.1
        }
    }

    /// The value a drag at `x` sets: where the pointer is along the track.
    static func dragValue(atX x: CGFloat, width: CGFloat, minimumFill: CGFloat) -> Double {
        let track = max(width - minimumFill, 1)
        return min(max((x - minimumFill) / track, 0), 1)
    }

    private func toggleMute() {
        onToggleMute?()
    }

    private func nudge(by delta: Double, startsGesture: Bool) {
        let start = startsGesture ? value : swipeStart ?? value
        swipeStart = start
        move(to: Self.nudgedValue(from: value, by: delta), from: start)
    }

    /// Taps the trackpad on arriving at a stop, which only a finger on it feels.
    private func move(to next: Double, from gestureStart: Double) {
        if Self.landsOnStop(from: value, to: next) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        onChange(next, gestureStart)
    }

    /// Whether moving from `value` to `next` arrives at an end.
    static func landsOnStop(from value: Double, to next: Double) -> Bool {
        next != value && (next == 0 || next == 1)
    }

    /// How many waves the playing speaker shows: one in the first third of the track, two in
    /// the second and three in the last, as in Control Center.
    static func waves(at level: Double) -> Int {
        switch level {
        case ..<(1.0 / 3): 1
        case ..<(2.0 / 3): 2
        default: 3
        }
    }

    /// The value a scroll moves to: along the track, stopping at the ends.
    static func nudgedValue(from value: Double, by delta: Double) -> Double {
        min(max(value + delta, 0), 1)
    }
}

/// The speaker inside a slider's fill: gray on the white fill, red and slashed when muted.
/// The muted glyph sits centered, and the playing one starts at the same edge, so the speaker
/// stays put and its waves, one to three as the level rises, reach to the right. One wave is
/// about as wide as the slash, so the lowest level sits in its bubble as mute does. Only the
/// waves move between levels: the speaker is always the three-wave symbol, cut after the
/// waves the level shows. A muted slider's level is 0, so muting pulls the waves in to one
/// as the slash replaces the speaker, and unmuting lets them out again.
private struct MuteGlyph: View {
    let isMuted: Bool
    let level: Double
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            speaker("speaker.slash.fill")
                .hidden()
                .overlay(alignment: .leading) {
                    speaker(isMuted ? "speaker.slash.fill" : "speaker.wave.3.fill")
                        .foregroundStyle(isMuted ? Color.red : Color.black.opacity(0.6))
                        .contentTransition(.symbolEffect(.replace))
                        .mask(alignment: .leading) {
                            Rectangle().frame(width: Self.width(showing: CapsuleSlider.waves(at: level)))
                        }
                        .animation(Design.animation(reducingMotion: reduceMotion), value: CapsuleSlider.waves(at: level))
                }
                .frame(width: Design.sliderHeight, height: Design.sliderHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(isMuted ? "Unmute" : "Mute")
    }

    // Cuts fall in the gaps between the 8pt symbol's waves, which end at 8.5, 10.5 and 12.5pt.
    private static func width(showing waves: Int) -> CGFloat {
        switch waves {
        case 1: 8.75
        case 2: 10.55
        default: Design.sliderHeight
        }
    }

    private func speaker(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 8, weight: .semibold))
    }
}
