import Foundation

/// Analytic drop shadow.
///
/// The shadow is a rectangle [x0, x1] × [y0, y1] blurred by a Gaussian of standard deviation σ.
/// Since the 2D Gaussian is separable, the intensity is `profileX(x) · profileY(y)`: we compute
/// two 1D profiles (cost proportional to width + height) instead of a 2D blur
/// (cost proportional to area × radius).
///
/// 1D profile of a box [a, b] convolved with the Gaussian:
///     g(x) = ½ [ erf((b − x) / (σ√2)) − erf((a − x) / (σ√2)) ]
/// Each pixel i gets the exact average of g over [i, i+1], thanks to the antiderivative
///     ∫ erf(k·u) du = u·erf(k·u) + exp(−(k·u)²) / (k·√π)
/// which avoids any aliasing, even for a very small blur.
enum ShadowProfile {
    /// Profile values 0…1 for pixels `0..<count`.
    static func values(count: Int, from a: Double, to b: Double, sigma: Double) -> [Float] {
        guard count > 0 else { return [] }
        guard b > a else { return [Float](repeating: 0, count: count) }

        if sigma < 1e-3 {
            // No blur: pixel coverage by the box.
            return (0..<count).map { i in
                let lo = max(Double(i), a), hi = min(Double(i + 1), b)
                return Float(max(0, hi - lo))
            }
        }

        let k = 1 / (sigma * 2.0.squareRoot())
        let invSqrtPi = 1 / Double.pi.squareRoot()
        @inline(__always) func primitive(_ u: Double) -> Double {
            let z = u * k
            return (z * erf(z) + exp(-z * z) * invSqrtPi) / k
        }

        // Beyond 6σ from the box, the value is zero within 1e-9: skip it.
        let margin = 6 * sigma
        let first = max(0, Int((a - margin).rounded(.down)))
        let last = min(count, Int((b + margin).rounded(.up)) + 1)
        var result = [Float](repeating: 0, count: count)
        guard first < last else { return result }
        for i in first..<last {
            let x = Double(i)
            let integralB = primitive(b - x) - primitive(b - x - 1)
            let integralA = primitive(a - x) - primitive(a - x - 1)
            result[i] = Float(min(1, max(0, 0.5 * (integralB - integralA))))
        }
        return result
    }

    /// Range of indices of `range` where `values[i] >= threshold` (the profile is unimodal).
    static func activeRange(_ values: [Float], within range: Range<Int>, threshold: Float) -> Range<Int>? {
        let lo = max(range.lowerBound, 0), hi = min(range.upperBound, values.count)
        guard lo < hi else { return nil }
        guard let start = (lo..<hi).first(where: { values[$0] >= threshold }),
              let end = (lo..<hi).last(where: { values[$0] >= threshold })
        else { return nil }
        return start..<(end + 1)
    }
}
