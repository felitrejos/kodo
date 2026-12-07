import AppKit
import SwiftUI

/// A small waveform that moves while an app is making sound. The animation is an AppKit
/// symbol effect on its own layer, so it never makes SwiftUI redraw the panel.
struct PlayingIndicator: View {
    let isPlaying: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        WaveformView(isAnimating: isPlaying && !reduceMotion)
            .fixedSize()
            .opacity(isPlaying ? 1 : 0)
            .accessibilityLabel("Playing")
            .accessibilityHidden(!isPlaying)
    }
}

private struct WaveformView: NSViewRepresentable {
    let isAnimating: Bool

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: nil)
        view.symbolConfiguration = NSImage.SymbolConfiguration(textStyle: .caption1)
        view.contentTintColor = .secondaryLabelColor
        view.setContentHuggingPriority(.required, for: .horizontal)
        view.setContentHuggingPriority(.required, for: .vertical)
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {
        guard isAnimating != context.coordinator.isAnimating else {
            return
        }
        context.coordinator.isAnimating = isAnimating
        if isAnimating {
            view.addSymbolEffect(.variableColor.iterative.reversing, options: .repeating)
        } else {
            view.removeAllSymbolEffects()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        var isAnimating = false
    }
}
