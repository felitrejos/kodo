import Accelerate

/// Where a known signal shows up inside a recording.
public struct Arrival: Equatable, Sendable {
    /// Offset into the recording, in frames, where the signal starts.
    public var frame: Int
    /// Normalized correlation at the peak, from 0 (nothing like the signal) to 1 (an exact copy).
    public var strength: Float
}

/// Finds a reference signal in a recording with an FFT cross-correlation (a matched filter).
public enum ArrivalDetector {
    /// Below this the peak is more likely noise than the chirp.
    public static let minimumStrength: Float = 0.08

    public static func locate(_ reference: [Float], in recording: [Float]) -> Arrival? {
        guard !reference.isEmpty, recording.count >= reference.count else {
            return nil
        }

        let correlation = CrossCorrelation.correlate(reference, with: recording, phaseOnly: false)
        let searchCount = recording.count - reference.count + 1

        var bestFrame = 0
        var bestValue: Float = 0
        for frame in 0..<searchCount where abs(correlation[frame]) > bestValue {
            bestValue = abs(correlation[frame])
            bestFrame = frame
        }

        let referenceEnergy = vDSP.sumOfSquares(reference)
        let windowEnergy = recording.withUnsafeBufferPointer { samples in
            vDSP.sumOfSquares(UnsafeBufferPointer(rebasing: samples[bestFrame..<bestFrame + reference.count]))
        }
        guard referenceEnergy > 0, windowEnergy > 0 else {
            return nil
        }

        let strength = bestValue / (referenceEnergy * windowEnergy).squareRoot()
        return Arrival(frame: bestFrame, strength: min(strength, 1))
    }
}
