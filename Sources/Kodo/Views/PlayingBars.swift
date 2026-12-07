import AppKit
import SwiftUI

/// Three small bars bouncing while an app makes sound. They follow a fixed loop, not the
/// audio, and Core Animation moves them in the render server, so playing costs Kodo nothing
/// to show and never makes SwiftUI redraw.
struct PlayingBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Bars(bounces: !reduceMotion)
            .frame(width: 11, height: 10)
            .accessibilityLabel("Playing")
    }
}

private struct Bars: NSViewRepresentable {
    let bounces: Bool

    func makeNSView(context: Context) -> BarsView {
        BarsView()
    }

    func updateNSView(_ view: BarsView, context: Context) {
        view.bounces = bounces
    }
}

private final class BarsView: NSView {
    /// Each bar's own period and resting height, so the three never move in step.
    private static let periods: [CFTimeInterval] = [0.47, 0.61, 0.53]
    private static let restingHeights: [CGFloat] = [0.55, 1, 0.7]

    private let bars = (0..<3).map { _ in CALayer() }

    var bounces = false {
        didSet {
            if bounces != oldValue {
                animate()
            }
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for bar in bars {
            bar.anchorPoint = CGPoint(x: 0.5, y: 0)
            layer?.addSublayer(bar)
        }
        animate()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("BarsView is made in code")
    }

    override func layout() {
        super.layout()
        let gap: CGFloat = 1.5
        let width = (bounds.width - gap * 2) / 3
        withoutActions {
            for (index, bar) in bars.enumerated() {
                bar.bounds = CGRect(x: 0, y: 0, width: width, height: bounds.height)
                bar.position = CGPoint(x: CGFloat(index) * (width + gap) + width / 2, y: 0)
                bar.cornerRadius = width / 2
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        paint()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        paint()
    }

    private func paint() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            withoutActions {
                for bar in bars {
                    bar.backgroundColor = NSColor.secondaryLabelColor.cgColor
                }
            }
        }
    }

    private func animate() {
        let now = CACurrentMediaTime()
        withoutActions {
            for (index, bar) in bars.enumerated() {
                bar.removeAllAnimations()
                bar.transform = CATransform3DMakeScale(1, Self.restingHeights[index], 1)
                if bounces {
                    bar.add(bounce(index, from: now), forKey: "bounce")
                }
            }
        }
    }

    private func bounce(_ index: Int, from now: CFTimeInterval) -> CABasicAnimation {
        let bounce = CABasicAnimation(keyPath: "transform.scale.y")
        bounce.fromValue = 0.3
        bounce.toValue = 1
        bounce.duration = Self.periods[index]
        bounce.autoreverses = true
        bounce.repeatCount = .infinity
        bounce.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        bounce.beginTime = now - Self.periods[index] * Double(index) / 3
        return bounce
    }

    /// Bars are standalone layers, which would otherwise fade every change in.
    private func withoutActions(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}
