import SwiftUI

/// A Control Center style volume slider: a thick capsule that fills from the left. When it
/// has a glyph, the glyph sits inside the fill and works as the mute button.
struct CapsuleSlider: View {
    let value: Double
    var isMuted = false
    /// Shown inside the left end; tapping it calls `onToggleMute`.
    var showsGlyph = false
    var onToggleMute: (() -> Void)?
    /// A faint tick that drags snap to, such as 100% on a slider that goes up to 200%.
    var marker: Double?
    let onChange: (Double) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let minimumFill = showsGlyph ? Design.sliderHeight : Design.sliderHeight / 2
            let fill = minimumFill + (width - minimumFill) * (isMuted ? 0 : value)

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
                if let marker {
                    let x = minimumFill + (width - minimumFill) * marker
                    Capsule()
                        .fill(fill > x ? Color.black.opacity(0.35) : Color.primary.opacity(0.45))
                        .frame(width: 2, height: Design.sliderHeight / 2)
                        .offset(x: x - 1)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(.capsule)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        onChange(Self.dragValue(atX: drag.location.x, width: width, minimumFill: minimumFill, marker: marker))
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

    /// The value a drag at `x` sets: where the pointer is along the track, landing exactly on
    /// the marker within a few points of it.
    static func dragValue(atX x: CGFloat, width: CGFloat, minimumFill: CGFloat, marker: Double?) -> Double {
        let track = max(width - minimumFill, 1)
        let value = min(max((x - minimumFill) / track, 0), 1)
        if let marker, abs(value - marker) * track <= Design.markerSnap {
            return marker
        }
        return value
    }

    private func toggleMute() {
        onToggleMute?()
    }

    private func nudge(by delta: Double) {
        onChange(Self.nudgedValue(from: value, by: delta, marker: marker))
    }

    /// The value a scroll moves to: along the track, stopping on the marker when it would
    /// cross it.
    static func nudgedValue(from value: Double, by delta: Double, marker: Double?) -> Double {
        let next = min(max(value + delta, 0), 1)
        if let marker, (value - marker) * (next - marker) < 0 {
            return marker
        }
        return next
    }
}

/// The speaker inside a slider's fill: gray on the white fill, red and slashed when muted.
/// The muted glyph sits centered, and the playing one starts at the same edge, so the speaker
/// stays put and its waves reach to the right.
private struct MuteGlyph: View {
    let isMuted: Bool
    let level: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            speaker("speaker.slash.fill")
                .hidden()
                .overlay(alignment: .leading) {
                    speaker(isMuted ? "speaker.slash.fill" : "speaker.wave.3.fill", level: isMuted ? nil : level)
                        .foregroundStyle(isMuted ? Color.red : Color.black.opacity(0.6))
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: Design.sliderHeight, height: Design.sliderHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(isMuted ? "Unmute" : "Mute")
    }

    private func speaker(_ name: String, level: Double? = nil) -> some View {
        Image(systemName: name, variableValue: level)
            .font(.system(size: 8, weight: .semibold))
    }
}
