import Foundation
import Testing
@testable import FramerCore

@Suite struct ShadowProfileTests {
    @Test func plateauAndEdges() {
        let v = ShadowProfile.values(count: 200, from: 50, to: 150, sigma: 5)
        #expect(abs(v[100] - 1) < 1e-6)
        #expect(v[0] < 1e-6)
        #expect(v[199] < 1e-6)
        // Isolated edge: the two pixels on either side of the edge add up to 1.
        #expect(abs(v[49] + v[50] - 1) < 1e-5)
        #expect(abs(v[149] + v[150] - 1) < 1e-5)
        // Profile symmetry.
        for i in 0..<100 { #expect(abs(v[i] - v[199 - i]) < 1e-5) }
    }

    @Test func noBlurGivesPixelCoverage() {
        let v = ShadowProfile.values(count: 8, from: 2.25, to: 5.5, sigma: 0)
        #expect(v == [0, 0, 0.75, 1, 1, 0.5, 0, 0])
    }

    @Test func matchesNumericalConvolution() {
        let a = 20.3, b = 41.7, sigma = 3.0
        let v = ShadowProfile.values(count: 64, from: a, to: b, sigma: sigma)
        // Reference: numerical convolution of the box with the Gaussian, averaged over the pixel.
        func gaussian(_ x: Double) -> Double { exp(-x * x / (2 * sigma * sigma)) / (sigma * (2 * Double.pi).squareRoot()) }
        let dt = 0.01
        for i in 0..<64 {
            var pixelSum = 0.0
            let samples = 20
            for s in 0..<samples {
                let x = Double(i) + (Double(s) + 0.5) / Double(samples)
                var conv = 0.0
                var t = a + dt / 2
                while t < b { conv += gaussian(x - t) * dt; t += dt }
                pixelSum += conv
            }
            let reference = pixelSum / Double(samples)
            #expect(abs(Double(v[i]) - reference) < 2e-3, "pixel \(i) : \(v[i]) ≠ \(reference)")
        }
    }

    @Test func activeRangeFindsNonZeroSpan() {
        let v = ShadowProfile.values(count: 100, from: 40, to: 60, sigma: 2)
        let r = ShadowProfile.activeRange(v, within: 0..<100, threshold: 0.001)!
        #expect(r.lowerBound > 25 && r.lowerBound < 40)
        #expect(r.upperBound > 60 && r.upperBound < 75)
        #expect(ShadowProfile.activeRange(v, within: 80..<100, threshold: 0.001) == nil)
    }
}
