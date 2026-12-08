/// The scale of an app's volume slider, which goes past 100%: the first three quarters of the
/// track cover 0 to 100%, and the last quarter boosts up to 200%, so everyday levels keep most
/// of the width.
public enum VolumeScale {
    /// The loudest gain the slider reaches: 200%.
    public static let maximum: Float = 2
    /// Where 100% sits on the track, from 0 at the left end to 1 at the right.
    public static let fullPosition = 0.75

    /// The slider position, from 0 to 1, for a gain from 0 to ``maximum``.
    public static func position(of gain: Float) -> Double {
        let gain = Double(gain)
        guard gain > 1 else {
            return gain * fullPosition
        }
        return fullPosition + (gain - 1) / Double(maximum - 1) * (1 - fullPosition)
    }

    /// The gain, from 0 to ``maximum``, for a slider position from 0 to 1.
    public static func gain(at position: Double) -> Float {
        guard position > fullPosition else {
            return Float(position / fullPosition)
        }
        return 1 + Float((position - fullPosition) / (1 - fullPosition)) * (maximum - 1)
    }
}
