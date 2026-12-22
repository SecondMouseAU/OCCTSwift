import Foundation
import Testing

@testable import OCCTSwift

/// Regression for #3620.
///
/// `Shape.threadedHole` cut its groove with the EXTERNAL profile's crest and root flats. For forms
/// whose two flats differ (ISO 68-1 metric, Unified) the internal basic profile has them the other
/// way round, so the tapped hole's pitch diameter came out about 0.2 P above ISO 724 D2 and the
/// groove removed about a quarter more material per millimetre than the standard internal profile.
///
/// The figures below are the basic profile of ISO 68-1 / ISO 724 and ASME B1.1, which are the same
/// for both, with `H = (sqrt(3) / 2) P`:
///
/// - flat at the major diameter `D` (the internal thread's root): `P / 8`
/// - flat at the minor diameter `D1` (the internal thread's crest): `P / 4`
/// - `D1 = D - 5H/4 = D - 1.082532 P`, `D2 = D - 3H/4 = D - 0.649519 P`
///
/// So the groove a tap leaves is a trapezoid between `r1 = D1 / 2` and `r2 = D / 2`, `3P/4` wide at
/// `r1`, `P/8` wide at `r2`, with 30 degree flanks. Nothing here reads `ThreadSpec.cutDepth`,
/// `crestFlat` or `rootFlat`: the expectations are the standard's numbers, so a wrong flat in the
/// cutter cannot also be wrong in the expectation.
///
/// Every measurement is made on the built solid by point classification (the section of the hole
/// along a half-plane through the axis) or on its tessellation. `Shape.volume` is not used: it
/// reads a few percent off on some analytic-helicoid holes (#3625).
@Suite("threadedHole groove follows the internal basic profile")
struct InternalThreadGrooveProfileTests {

    private static let h60 = 3.0.squareRoot() / 2  // H = h60 * P for a 60 degree form
    private static let up = SIMD3<Double>(0, 0, 1)

    /// Basic profile figures of an ISO 68-1 / ASME B1.1 thread, from `D` and `P` alone.
    private struct BasicProfile {
        let diameter: Double
        let pitch: Double
        var majorRadius: Double { diameter / 2 }
        var minorRadius: Double {
            (diameter - 5.0 / 4 * InternalThreadGrooveProfileTests.h60 * pitch) / 2
        }
        var pitchDiameter: Double {
            diameter - 3.0 / 4 * InternalThreadGrooveProfileTests.h60 * pitch
        }

        /// Axial width of the internal groove at radius `r`: `3P/4` at `D1`, `P/8` at `D`.
        func grooveWidth(atRadius r: Double) -> Double {
            pitch / 8 + 2 * (majorRadius - r) * tan(Double.pi / 6)
        }

        /// Volume the groove removes per millimetre of thread length, by Pappus: `2 pi r_c A / P`.
        var removedPerMillimetre: Double {
            let w1 = grooveWidth(atRadius: minorRadius)
            let w2 = grooveWidth(atRadius: majorRadius)
            let h = majorRadius - minorRadius
            let area = (w1 + w2) / 2 * h
            let centroid = minorRadius + h * (w1 + 2 * w2) / (3 * (w1 + w2))
            return 2 * Double.pi * centroid * area / pitch
        }
    }

    /// A block bored through at the minor diameter, as `threadedHole` expects, then tapped.
    private func tappedHole(_ spec: ThreadSpec, depth: Double, blockHeight: Double) -> Shape? {
        guard
            let block = Shape.cylinder(radius: spec.nominalDiameter, height: blockHeight),
            let bore = Shape.cylinder(radius: spec.minorDiameter / 2, height: blockHeight + 2)?
                .translated(by: SIMD3(0, 0, -1)),
            let body = block.subtracting(bore)
        else { return nil }
        return body.threadedHole(
            axisOrigin: .zero, axisDirection: Self.up, spec: spec, depth: depth)
    }

    /// The axial width of the void at radius `r`, measured on the solid.
    ///
    /// One pitch of a single-start helix crosses a fixed azimuth once, so along `(r, 0, z)` the
    /// points outside the solid form one interval per pitch. The first interval wholly inside the
    /// two-pitch window from `z0` is found by classifying points, and its two edges are bisected
    /// to 1e-5, so the width does not depend on the sampling step. Nil if no complete groove is
    /// found.
    private func voidWidth(_ solid: Shape, radius r: Double, from z0: Double, pitch: Double)
        -> Double?
    {
        func out(_ z: Double) -> Bool { solid.classifyPoint(SIMD3(r, 0, z)) == .outside }
        func edge(inside: Double, outside: Double) -> Double {
            var a = inside
            var b = outside
            while abs(b - a) > 1e-5 {
                let m = (a + b) / 2
                if out(m) { b = m } else { a = m }
            }
            return (a + b) / 2
        }
        let step = pitch / 40
        let samples = Int((2 * pitch / step).rounded())
        var previous = out(z0)
        var start: Double?
        for i in 1...samples {
            let z = z0 + Double(i) * step
            let now = out(z)
            if !previous && now {
                start = edge(inside: z - step, outside: z)
            } else if previous && !now, let s = start {
                return edge(inside: z, outside: z - step) - s
            }
            previous = now
        }
        return nil
    }

    /// The pitch diameter of a thread from the void's axial width at two radii.
    ///
    /// The void is bounded by straight flanks, so its width is linear in the radius, and the pitch
    /// radius is where the void and the tooth have equal axial extent: a void of `P/2`.
    private func pitchDiameter(
        _ solid: Shape, minorRadius r1: Double, majorRadius r2: Double, from z0: Double,
        pitch: Double
    ) -> (diameter: Double, widths: [(radius: Double, width: Double)])? {
        var widths: [(radius: Double, width: Double)] = []
        for fraction in [0.25, 0.75] {
            let r = r1 + fraction * (r2 - r1)
            guard let w = voidWidth(solid, radius: r, from: z0, pitch: pitch) else { return nil }
            widths.append((r, w))
        }
        let (low, high) = (widths[0], widths[1])
        let pitchRadius =
            low.radius + (low.width - pitch / 2) / (low.width - high.width)
            * (high.radius - low.radius)
        return (2 * pitchRadius, widths)
    }

    @Test(
        "the groove is 3P/4 wide at D1 narrowing to P/8 at D, so the pitch diameter is D2",
        arguments: ["M3", "M6", "M12", "1/4-20 UNC", "3/8-16 UNC"])
    func grooveWidthsAndPitchDiameter(designation: String) throws {
        let spec = try #require(ThreadSpec.parse(designation))
        let basic = BasicProfile(diameter: spec.nominalDiameter, pitch: spec.pitch)
        let hole = try #require(tappedHole(spec, depth: 8 * spec.pitch + 6, blockHeight: 40))
        let z0 = 3 * spec.pitch + 2
        let measured = try #require(
            pitchDiameter(
                hole, minorRadius: basic.minorRadius, majorRadius: basic.majorRadius, from: z0,
                pitch: spec.pitch))

        // A quarter and three quarters of the way from D1 up to D.
        let tol = 0.01 * spec.pitch
        for w in measured.widths {
            let expected = basic.grooveWidth(atRadius: w.radius)
            #expect(
                abs(w.width - expected) < tol,
                """
                \(designation): groove width at r = \(w.radius) is \(w.width) mm, \
                the internal basic profile has \(expected) mm
                """)
        }
        #expect(
            abs(measured.diameter - basic.pitchDiameter) < 0.02 * spec.pitch,
            "\(designation): pitch diameter \(measured.diameter), D2 = \(basic.pitchDiameter)")
    }

    @Test(
        "a tapped hole and a threaded shaft built from one spec have the same pitch diameter",
        arguments: ["M10", "1/4-20 UNC"])
    func holeMatchesShaft(designation: String) throws {
        let spec = try #require(ThreadSpec.parse(designation))
        let basic = BasicProfile(diameter: spec.nominalDiameter, pitch: spec.pitch)
        let length = 8 * spec.pitch + 6
        let z0 = 3 * spec.pitch + 2
        let hole = try #require(tappedHole(spec, depth: length, blockHeight: 40))
        let rod = try #require(Shape.cylinder(radius: spec.nominalDiameter / 2, height: length))
        let shaft = try #require(
            rod.threadedShaft(
                axisOrigin: .zero, axisDirection: Self.up, spec: spec, length: length))
        let holePD = try #require(
            pitchDiameter(
                hole, minorRadius: basic.minorRadius, majorRadius: basic.majorRadius, from: z0,
                pitch: spec.pitch))
        let shaftPD = try #require(
            pitchDiameter(
                shaft, minorRadius: basic.minorRadius, majorRadius: basic.majorRadius, from: z0,
                pitch: spec.pitch))
        #expect(
            abs(holePD.diameter - shaftPD.diameter) < 0.03 * spec.pitch,
            """
            \(designation): hole pitch diameter \(holePD.diameter), shaft \(shaftPD.diameter); \
            before the fix the hole read about 0.2 P above the shaft
            """)
    }

    /// The volume of a tessellation, summed as signed tetrahedra about the origin. `Shape.volume`
    /// is not used (see the suite comment).
    private func tessellatedVolume(_ shape: Shape) -> Double? {
        guard let mesh = shape.mesh(linearDeflection: 0.01, angularDeflection: 0.1) else {
            return nil
        }
        let vertices = mesh.vertices.map { SIMD3<Double>(Double($0.x), Double($0.y), Double($0.z)) }
        let indices = mesh.indices
        var volume = 0.0
        for k in stride(from: 0, to: indices.count, by: 3) {
            let a = vertices[Int(indices[k])]
            let b = vertices[Int(indices[k + 1])]
            let c = vertices[Int(indices[k + 2])]
            volume += dotProduct(a, crossProduct(b, c)) / 6
        }
        return volume
    }

    @Test(
        "the thread removes the volume per millimetre that Pappus predicts for the basic profile",
        arguments: ["M6", "M12", "1/4-20 UNC"])
    func removedVolumePerMillimetre(designation: String) throws {
        let spec = try #require(ThreadSpec.parse(designation))
        let basic = BasicProfile(diameter: spec.nominalDiameter, pitch: spec.pitch)
        // Two depths in the same block, a whole number of turns apart, so the end effects of the
        // cutter cancel and the difference is the thread's own removal.
        let shallow = 6 * spec.pitch
        let deep = 12 * spec.pitch
        let a = try #require(tappedHole(spec, depth: shallow, blockHeight: 14 * spec.pitch))
        let b = try #require(tappedHole(spec, depth: deep, blockHeight: 14 * spec.pitch))
        let va = try #require(tessellatedVolume(a))
        let vb = try #require(tessellatedVolume(b))
        let perMillimetre = (va - vb) / (deep - shallow)
        #expect(
            abs(perMillimetre - basic.removedPerMillimetre) < 0.01 * basic.removedPerMillimetre,
            """
            \(designation): the thread removes \(perMillimetre) mm^3 per mm, \
            Pappus on the internal basic profile gives \(basic.removedPerMillimetre)
            """)
    }
}
