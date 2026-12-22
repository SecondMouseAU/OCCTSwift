import Foundation
import Testing

@testable import OCCTSwift

// Issue #185: helical (worm-thread) sweep via auxiliary-spine framing. Separate file
// so edits don't trigger a full ShapeTests.swift recompile (cf. #183).
@Suite("Issue #185 helical sweep, worm-thread helicoid")
struct Issue185HelicalSweepTests {

    // Worm m=1, q=10, z1=1: pitch radius 5, root 3.8, crest 6, axial pitch π.
    // Trapezoid rib at the helix start (5,0,0) in the (radial=X, axis=Z) plane.
    private func wormRib() -> Wire? {
        Wire.polygon3D(
            [
                SIMD3(3.7, 0, -1.26),  // root bottom
                SIMD3(6.0, 0, -0.63),  // crest bottom
                SIMD3(6.0, 0, 0.63),  // crest top
                SIMD3(3.7, 0, 1.26),  // root top
            ], closed: true)
    }

    @Test(
        "helicalSweep builds a valid, radial worm helicoid (not nil), both handedness",
        arguments: [false, true])
    func helicalSweepIsValidAndRadial(clockwise: Bool) throws {
        guard let rib = wormRib() else {
            Issue.record("no rib")
            return
        }
        let worm = Shape.helicalSweep(
            profile: rib,
            axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1),
            radius: 5, pitch: .pi, turns: 4.77, clockwise: clockwise)
        // The user's hand-rolled aux-spine returned nil; the helper must not.
        #expect(worm != nil)
        if let worm {
            #expect(worm.isValid)
            // Full XY envelope check (the original test only checked max.x and missed the
            // opposite side). The rib crest is at radius 6; the aux-spine framing is not
            // perfectly radial, it bulges ~10–15% (measured ~6.9), so the realistic
            // envelope is ~radius 7. The point of this bound is to catch the CATASTROPHIC
            // failure mode (radius ~8–11) seen with narrow / fine-pitch profiles, while
            // documenting the mild bulge that helicalSweep does have. See #187.
            let b = try #require(worm.bounds)
            let maxR = 7.0
            #expect(b.max.x <= maxR)
            #expect(b.min.x >= -maxR)
            #expect(b.max.y <= maxR)
            #expect(b.min.y >= -maxR)
        }
    }

    // NOTE: a multi-profile `helicalSweep(profiles:)` overload exists for varying
    // sections (thread runout), but each profile must be positioned at its actual helix
    // station (point + radial frame), non-trivial to set up correctly, so it is exercised
    // by the single-profile path here and documented rather than unit-tested with
    // hand-placed ribs that would mis-locate the section.

    @Test("helicalSweep rejects degenerate parameters")
    func helicalSweepGuards() {
        guard let rib = wormRib() else {
            Issue.record("no rib")
            return
        }
        #expect(
            Shape.helicalSweep(
                profiles: [], axisOrigin: .zero,
                axisDirection: SIMD3(0, 0, 1), radius: 5, pitch: .pi, turns: 2) == nil)
        #expect(
            Shape.helicalSweep(
                profile: rib, axisOrigin: .zero,
                axisDirection: SIMD3(0, 0, 1), radius: 0, pitch: .pi, turns: 2) == nil)
    }

    /// Pins the worm `helicalSweep` built before `Wire.helix` took `leftHanded` (#3618).
    ///
    /// The sweep builds its spine with `Wire.helix` and does not pass the new parameter, so the
    /// result must be the one it always was. The numbers were measured on the build before the
    /// parameter existed; `clockwise` alone still picks which way the right-handed spine runs
    /// along the axis, which is why the two settings differ.
    @Test("helicalSweep still builds the worm it built before Wire.helix took leftHanded")
    func helicalSweepIsUnchanged() throws {
        let rib = try #require(wormRib())
        // (clockwise, volume, min corner, max corner) of the swept solid. The first volume was
        // 615.22606089575243 until `Shape.volume` began integrating a BSpline face of many knot
        // spans to a checked error (#3625); the second did not move. The corners did not move.
        let expected: [(Bool, Double, SIMD3<Double>, SIMD3<Double>)] = [
            (
                false, 615.2240852580667,
                SIMD3(-6.0011167187929253, -6.798899465056305, -14.674600730828805),
                SIMD3(6.4889337599644996, 6.7972217622298761, 2.8307964267949264)
            ),
            (
                true, 615.22462481823402,
                SIMD3(-6.5243192867657216, -6.9011076442487882, -1.2600001000000001),
                SIMD3(6.0004476006449883, 6.9019658475179266, 16.24539705762373)
            ),
        ]
        for (clockwise, volume, lower, upper) in expected {
            let worm = try #require(
                Shape.helicalSweep(
                    profile: rib, axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1), radius: 5,
                    pitch: .pi, turns: 4.77, clockwise: clockwise))
            let bounds = try #require(worm.bounds)
            let label = "clockwise: \(clockwise)"
            #expect(worm.isValid, "\(label) valid")
            #expect(abs((worm.volume ?? 0) - volume) / volume < 1e-6, "\(label) volume")
            #expect(vectorDistance(bounds.min, lower) < 1e-6, "\(label) lower corner")
            #expect(vectorDistance(bounds.max, upper) < 1e-6, "\(label) upper corner")
        }
    }
}
