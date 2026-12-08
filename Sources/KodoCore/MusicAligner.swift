/// Finds where each speaker's copy of the music arrives in a microphone recording, without
/// a test signal.
public enum MusicAligner {
    /// Spikes this much weaker than the strongest are treated as noise or reflections.
    public static let relativeThreshold: Float = 0.35

    /// Arrival offsets of `reference` within `recording`, in frames, strongest first.
    /// - Parameters:
    ///   - maximumLag: How far into the recording to look.
    ///   - separation: Spikes closer than this count as one.
    public static func arrivals(of reference: [Float], in recording: [Float], maximumLag: Int, separation: Int) -> [Int] {
        guard !reference.isEmpty, recording.count > reference.count else {
            return []
        }
        let correlation = CrossCorrelation.correlate(reference, with: recording, phaseOnly: true)
        let searchCount = min(maximumLag, correlation.count - 1)
        guard searchCount > 2 else {
            return []
        }

        var peaks: [(lag: Int, value: Float)] = []
        for lag in 1..<searchCount where correlation[lag] > correlation[lag - 1] && correlation[lag] >= correlation[lag + 1] {
            peaks.append((lag, correlation[lag]))
        }
        peaks.sort { $0.value > $1.value }
        guard let strongest = peaks.first?.value, strongest > 0 else {
            return []
        }

        var kept: [Int] = []
        for peak in peaks where peak.value >= strongest * relativeThreshold {
            if kept.allSatisfy({ abs($0 - peak.lag) >= separation }) {
                kept.append(peak.lag)
            }
        }
        return kept
    }

    /// Linear resampling, enough for correlating music recorded at another rate.
    public static func resample(_ samples: [Float], from sourceRate: Double, to targetRate: Double) -> [Float] {
        guard sourceRate != targetRate, sourceRate > 0, samples.count > 1 else {
            return samples
        }
        let ratio = sourceRate / targetRate
        let count = Int(Double(samples.count - 1) / ratio)
        return (0..<count).map { index in
            let position = Double(index) * ratio
            let lower = Int(position)
            let fraction = Float(position - Double(lower))
            return samples[lower] * (1 - fraction) + samples[min(lower + 1, samples.count - 1)] * fraction
        }
    }
}
