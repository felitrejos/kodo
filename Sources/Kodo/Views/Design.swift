import SwiftUI

/// Shared measurements and timings, so every part of the menu feels like one piece. The grid
/// is Magi's: rows sit 16 pt in from the glass, half from the list and half from the row.
enum Design {
    static let menuWidth: CGFloat = 320
    static let panelCornerRadius: CGFloat = 16
    static let maxPanelHeight: CGFloat = 560
    static let maxPanelScreenShare: CGFloat = 0.7
    static let rowHeight: CGFloat = 34
    static let listInset: CGFloat = 8
    static let rowInset: CGFloat = 8
    static let rowVerticalPadding: CGFloat = 4
    static let symbolSize: CGFloat = 26
    static let symbolFontSize: CGFloat = 13
    static let sliderWidth: CGFloat = 100
    static let sliderHeight: CGFloat = 20
    /// How close, in points, a drag has to come to a slider's marker to land on it.
    static let markerSnap: CGFloat = 2
    /// How far one arrow key or VoiceOver swipe moves a volume.
    static let volumeStep = 0.05
    static let animation = Animation.snappy(duration: 0.25)

    /// Under Reduce Motion rows appear and go in place instead of sliding.
    static func animation(reducingMotion: Bool) -> Animation? {
        reducingMotion ? nil : animation
    }
}
