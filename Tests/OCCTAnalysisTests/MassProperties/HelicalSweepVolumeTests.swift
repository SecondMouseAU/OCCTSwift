import Foundation
import OCCTSwift
import Testing
import simd

/// The volume of a circle swept along a helix and cut by a plane through each end of the path.
///
/// The end caps are planes bounded by approximated curves of many knot spans, and the side is a
/// BSpline surface trimmed by the same curves. The expected value is Pappus, less what the two
/// planes take off the ends, `4 R r^3 / (3 c)` with `c = pitch / 2 pi`.
@Suite("Volume of a helical sweep cut by planes")
struct HelicalSweepVolumeTests {

    private static let sectionRadius = 0.5

    private static func cutSweep(radius: Double, pitch: Double, turns: Double) -> Shape? {
        guard
            let path = Wire.helix(radius: radius, pitch: pitch, turns: turns, clockwise: true),
            let curve = path.edges().first?.curve3D
        else { return nil }
        let (origin, tangent) = curve.d1(at: curve.domain.lowerBound)
        guard
            let section = Wire.circle(
                origin: origin, normal: simd_normalize(tangent), radius: sectionRadius),
            let swept = Shape.pipeShell(spine: path, profile: section, mode: .frenet, solid: true),
            let blank = Shape.cylinder(
                at: .zero, bottomZ: origin.z, radius: radius + 4 * sectionRadius,
                height: pitch * turns)
        else { return nil }
        return swept.intersection(blank)
    }

    private static func expectedVolume(radius R: Double, pitch: Double, turns: Double) -> Double {
        let r = sectionRadius
        let full = Double.pi * r * r * turns * hypot(2 * .pi * R, pitch)
        return full - 4 * R * r * r * r / (3 * pitch / (2 * .pi))
    }

    // Walked in one test: each case is a boolean, and the message carries the parameters.
    @Test("volume and the volume of the inertia match Pappus")
    func volumeMatchesPappus() throws {
        let cases: [(radius: Double, pitch: Double, turns: Double)] = [
            (100, 3, 3), (12.5, 3, 3), (30, 2.2, 4.6), (30, 8, 3), (10, 4, 8),
            (100, 1.5, 2.3),
        ]
        for c in cases {
            let cut = try #require(Self.cutSweep(radius: c.radius, pitch: c.pitch, turns: c.turns))
            let expected = Self.expectedVolume(radius: c.radius, pitch: c.pitch, turns: c.turns)
            let volume = try #require(cut.volume)
            #expect(abs(volume - expected) < 1e-4 * expected, "\(c): \(volume) not \(expected)")
            let inertia = try #require(cut.volumeInertia)
            #expect(
                abs(inertia.volume - expected) < 1e-4 * expected,
                "\(c): \(inertia.volume) not \(expected)")
        }
    }
}
