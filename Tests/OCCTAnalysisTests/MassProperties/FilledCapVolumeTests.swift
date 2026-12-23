import Foundation
import OCCTSwift
import Testing

/// Volumes of solids bounded by many-span BSpline surfaces that OCCT builds: a filled cap (a plate
/// surface) and a sweep of a closed spline section. OCCT's default quadrature caps a face at 61
/// Gauss points and read these 6.6% and 0.2% low.
@Suite("Volume of solids with filled and swept spline faces")
struct FilledCapVolumeTests {

    /// The area of the projection onto XY of the region a closed curve bounds, by Green's theorem
    /// over a fine polyline on the curve. A prismatic solid's volume is this times its height,
    /// whatever surface spans the ends.
    private static func projectedArea(_ wire: Wire) -> Double? {
        guard let edge = Shape.fromWire(wire)?.edges().first,
            let range = edge.parameterBounds,
            var previous = edge.point(at: range.first)
        else { return nil }
        let steps = 200000
        var area = 0.0
        for i in 1...steps {
            let t = range.first + (range.last - range.first) * Double(i) / Double(steps)
            guard let next = edge.point(at: t) else { return nil }
            area += (previous.x * next.y - next.x * previous.y) / 2
            previous = next
        }
        return abs(area)
    }

    private static func wavy(z: Double, periods: Double) -> Wire? {
        let points = (0..<24).map { i -> SIMD3<Double> in
            let t = Double(i) / 24 * 2 * .pi
            return SIMD3(2 * cos(t), 2 * sin(t), z + 0.5 * cos(periods * t))
        }
        return Wire.interpolate(through: points, closed: true)
    }

    @Test("volume of a ruled loft capped with filled patches")
    func filledCaps() throws {
        for periods in [2.0, 3.0] {
            let bottom = try #require(Self.wavy(z: 0, periods: periods))
            let top = try #require(Self.wavy(z: 20, periods: periods))
            let sides = try #require(
                Shape.loft(profiles: [bottom, top], solid: false, ruled: true))
            let caps = try [bottom, top].map {
                try #require(
                    Shape.fill(boundaries: [$0], parameters: FillingParameters(continuity: .g0)))
            }
            let sewn = try #require(Shape.sew(shapes: [sides] + caps, tolerance: 1e-4))
            try #require(sewn.isValid)

            let expected = try #require(Self.projectedArea(bottom)) * 20
            let volume = try #require(sewn.volume)
            #expect(abs(volume - expected) < 1e-4 * expected, "\(periods): \(volume) \(expected)")
            let inertia = try #require(sewn.volumeInertia)
            #expect(
                abs(inertia.volume - expected) < 1e-4 * expected,
                "\(periods): \(inertia.volume) \(expected)")
        }
    }

    @Test("volume of a pipe swept from a closed spline section")
    func sweptSplineSection() throws {
        let through = (0..<8).map { i -> SIMD3<Double> in
            let a = Double(i) / 8 * 2 * .pi
            let r = 2 + 0.5 * cos(3 * a)
            return SIMD3(r * cos(a), r * sin(a), 0)
        }
        let profile = try #require(Wire.interpolate(through: through, closed: true))
        let path = try #require(Wire.line(from: .zero, to: SIMD3(0, 0, 20)))
        let solid = try #require(
            Shape.pipeShell(spine: path, profile: profile, mode: .correctedFrenet))

        let expected = try #require(Self.projectedArea(profile)) * 20
        let volume = try #require(solid.volume)
        #expect(abs(volume - expected) < 1e-4 * expected, "\(volume) \(expected)")
    }
}
