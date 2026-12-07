import Accelerate

/// Cross-correlation through the FFT, shared by the chirp and music detectors.
enum CrossCorrelation {
    /// `result[k]` compares `reference` with `recording` shifted left by `k` frames.
    /// - Parameter phaseOnly: Keeps only the phase of each frequency (GCC-PHAT), which turns
    ///   every arrival into a sharp spike even in music that correlates with itself.
    static func correlate(_ reference: [Float], with recording: [Float], phaseOnly: Bool) -> [Float] {
        var length = 1
        while length < recording.count + reference.count {
            length <<= 1
        }
        guard
            let forward = try? vDSP.DiscreteFourierTransform(count: length, direction: .forward, transformType: .complexComplex, ofType: Float.self),
            let inverse = try? vDSP.DiscreteFourierTransform(count: length, direction: .inverse, transformType: .complexComplex, ofType: Float.self)
        else {
            return []
        }

        let zeros = [Float](repeating: 0, count: length)
        let recordingSpectrum = run(forward, real: padded(recording, to: length), imaginary: zeros)
        let referenceSpectrum = run(forward, real: padded(reference, to: length), imaginary: zeros)

        var productReal = [Float](repeating: 0, count: length)
        var productImaginary = [Float](repeating: 0, count: length)
        for index in 0..<length {
            let (a, b) = (recordingSpectrum.real[index], recordingSpectrum.imaginary[index])
            let (c, d) = (referenceSpectrum.real[index], referenceSpectrum.imaginary[index])
            var real = a * c + b * d
            var imaginary = b * c - a * d
            if phaseOnly {
                let magnitude = (real * real + imaginary * imaginary).squareRoot() + 1e-9
                real /= magnitude
                imaginary /= magnitude
            }
            productReal[index] = real
            productImaginary[index] = imaginary
        }

        let result = run(inverse, real: productReal, imaginary: productImaginary)
        return vDSP.divide(Array(result.real.prefix(recording.count)), Float(length))
    }

    private static func run(
        _ transform: vDSP.DiscreteFourierTransform<Float>, real: [Float], imaginary: [Float]
    ) -> (real: [Float], imaginary: [Float]) {
        var outputReal = [Float](repeating: 0, count: real.count)
        var outputImaginary = [Float](repeating: 0, count: real.count)
        transform.transform(
            inputReal: real, inputImaginary: imaginary,
            outputReal: &outputReal, outputImaginary: &outputImaginary)
        return (outputReal, outputImaginary)
    }

    private static func padded(_ samples: [Float], to length: Int) -> [Float] {
        samples + [Float](repeating: 0, count: length - samples.count)
    }
}
