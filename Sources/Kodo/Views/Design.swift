import SwiftUI

/// Shared measurements and timings, so every part of the menu feels like one piece. The grid
/// is Magi's: rows sit 16 pt in from the glass, half from the list and half from the row.
enum Design {
    static let menuWidth: CGFloat = 360
    static let panelCornerRadius: CGFloat = 16
    static let maxPanelHeight: CGFloat = 560
    static let maxPanelScreenShare: CGFloat = 0.7
    static let headingHeight: CGFloat = 48
    static let rowHeight: CGFloat = 40
    static let headingInset: CGFloat = 16
    static let listInset: CGFloat = 8
    static let rowInset: CGFloat = 8
    static let rowVerticalPadding: CGFloat = 6
    static let symbolSize: CGFloat = 22
    static let sliderWidth: CGFloat = 120
    static let sliderHeight: CGFloat = 20
    static let animation = Animation.snappy(duration: 0.25)
}
