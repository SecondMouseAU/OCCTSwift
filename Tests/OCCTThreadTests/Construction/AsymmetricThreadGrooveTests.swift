import Foundation
import Testing

@testable import OCCTSwift

/// Regression for #3624.
///
/// The cut path built every groove as a symmetric trapezoid from the profile's two flat widths.
/// For the buttress form (DIN 513) the shaft is built directly and has flanks of 3 and 30 degrees,
/// but a hole cut from the same spec had two flanks of about 16.7 degrees, the mean of the two, so
/// the hole did not mate with the shaft. The knuckle form (DIN 405) has 15 degree flanks and a
/// rounded crest and root, and its hole (and its external cut-path build) had straight flanks of
/// about 38 degrees and no rounding.
///
/// Every measurement is made on the built solid by point classification, along the half-plane
/// from the axis through +X: the groove there is an interval of heights at each radius, and its
/// two edges are the groove's flanks.
///
/// The independent anchors are the DIN flank angles (buttress 3 and 30 degrees, knuckle 15 degrees
/// per flank) and the pitch diameter of the shaft the same spec builds directly. The widths at
/// each radius are compared with the profile's own tooth outline, which is what both the shaft and
/// the groove are meant to follow.
@Suite("threadedHole cuts asymmetric and rounded grooves from the profile")
struct AsymmetricThreadGrooveTests {
    private static let up = SIMD3<Double>(0, 0, 1)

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

    /// Whether the point at radius `r` and height `z` on the measuring half-plane is in the
    /// groove: outside the solid for a hole, inside it for a shaft's tooth.
    private func isGroove(_ solid: Shape, radius r: Double, z: Double, tooth: Bool) -> Bool {
        let point = SIMD3(r, 0, z)
        let state = solid.classifyPoint(point)
        return tooth ? state == .inside : state == .outside
    }

    /// The two edges of the groove at radius `r` that contains `z`, each bisected to 1e-5.
    private func edges(
        _ solid: Shape, radius r: Double, around z: Double, pitch: Double, tooth: Bool
    ) -> (start: Double, end: Double)? {
        func inGroove(_ z: Double) -> Bool {
            isGroove(solid, radius: r, z: z, tooth: tooth)
        }
        guard inGroove(z) else { return nil }
        let step = pitch / 40
        func edge(from z: Double, direction: Double) -> Double? {
            var inside = z
            for _ in 0..<60 {
                let next = inside + direction * step
                if !inGroove(next) {
                    var a = inside
                    var b = next
                    while abs(b - a) > 1e-5 {
                        let m = (a + b) / 2
                        if inGroove(m) { a = m } else { b = m }
                    }
                    return (a + b) / 2
                }
                inside = next
            }
            return nil
        }
        guard let start = edge(from: z, direction: -1), let end = edge(from: z, direction: 1)
        else { return nil }
        return (start, end)
    }

    /// Some height inside the groove at radius `r`, found by scanning one pitch up from `z0`.
    private func groovePoint(
        _ solid: Shape, radius r: Double, from z0: Double, pitch: Double, tooth: Bool
    ) -> Double? {
        let step = pitch / 40
        for i in 0...40 {
            let z = z0 + Double(i) * step
            if isGroove(solid, radius: r, z: z, tooth: tooth) { return z }
        }
        return nil
    }

    /// The groove's edges at each of `radii`, all on the one groove the first radius finds.
    private func grooveEdges(
        _ solid: Shape, radii: [Double], from z0: Double, pitch: Double, tooth: Bool
    ) -> [(radius: Double, start: Double, end: Double)]? {
        var out: [(radius: Double, start: Double, end: Double)] = []
        var centre: Double?
        for r in radii {
            let seed: Double
            if let c = centre {
                seed = c
            } else if let found = groovePoint(
                solid, radius: r, from: z0, pitch: pitch, tooth: tooth)
            {
                seed = found
            } else {
                return nil
            }
            guard let e = edges(solid, radius: r, around: seed, pitch: pitch, tooth: tooth) else {
                return nil
            }
            centre = (e.start + e.end) / 2
            out.append((r, e.start, e.end))
        }
        return out
    }

    /// The tooth of `profile` at `depth` (0 the crest, 1 the root), as an axial interval in pitches.
    private func toothInterval(_ profile: ThreadProfile, atDepth depth: Double) -> (Double, Double)
    {
        var crossings: [Double] = []
        let v = profile.vertices
        for i in 0..<(v.count - 1) {
            let (a, b) = (v[i], v[i + 1])
            guard abs(b.depth - a.depth) > 1e-12,
                depth >= min(a.depth, b.depth) - 1e-12, depth <= max(a.depth, b.depth) + 1e-12
            else { continue }
            crossings.append(
                a.axial + (depth - a.depth) / (b.depth - a.depth) * (b.axial - a.axial))
        }
        return (crossings.min() ?? 0, crossings.max() ?? 0)
    }

    private func radii(_ spec: ThreadSpec, fractions: [Double]) -> [Double] {
        let r1 = spec.minorDiameter / 2
        let r2 = spec.nominalDiameter / 2
        return fractions.map { r1 + $0 * (r2 - r1) }
    }

    /// The angle from the radial of the straight edge through `(r_a, z_a)` and `(r_b, z_b)`.
    private func flankAngleDegrees(
        _ a: (radius: Double, z: Double), _ b: (radius: Double, z: Double)
    )
        -> Double
    {
        atan(abs(b.z - a.z) / abs(b.radius - a.radius)) * 180 / Double.pi
    }

    /// The pitch diameter from a groove's widths at two radii: the radius where the tooth and the
    /// space have equal axial extent, a groove of `P/2`, found by linear interpolation.
    private func pitchDiameter(
        _ edges: [(radius: Double, start: Double, end: Double)], pitch: Double
    ) -> Double {
        let low = (r: edges[0].radius, w: edges[0].end - edges[0].start)
        let high = (r: edges[1].radius, w: edges[1].end - edges[1].start)
        let r = low.r + (low.w - pitch / 2) / (low.w - high.w) * (high.r - low.r)
        return 2 * r
    }

    // MARK: Buttress

    @Test(
        "a buttress hole has the shaft's 3 and 30 degree flanks, and its widths follow the profile",
        arguments: [(16.0, 4.0), (10.0, 2.0)])
    func buttressHoleFlanks(diameter: Double, pitch: Double) throws {
        let spec = ThreadSpec(form: .buttress, nominalDiameter: diameter, pitch: pitch)
        let hole = try #require(tappedHole(spec, depth: 6 * pitch, blockHeight: 7 * pitch))
        #expect(hole.isValid)
        let fractions = [0.3, 0.5, 0.7]
        let measured = try #require(
            grooveEdges(
                hole, radii: radii(spec, fractions: fractions), from: 2 * pitch, pitch: pitch,
                tooth: false))

        // DIN 513: a 3 degree load flank and a 30 degree clearance flank, measured from the
        // radial. Before the fix both edges of the hole read about 16.7 degrees.
        let startAngle = flankAngleDegrees(
            (measured[0].radius, measured[0].start), (measured[2].radius, measured[2].start))
        let endAngle = flankAngleDegrees(
            (measured[0].radius, measured[0].end), (measured[2].radius, measured[2].end))
        #expect(
            abs(startAngle - 3) < 0.25,
            "load flank \(startAngle) degrees, DIN 513 has 3")
        #expect(
            abs(endAngle - 30) < 0.25,
            "clearance flank \(endAngle) degrees, DIN 513 has 30")

        // The widths are the profile's tooth, since the groove of a tapped hole is the tooth of
        // the bolt that mates with it. `fraction` is up from the bore, so depth is its complement.
        for (fraction, edge) in zip(fractions, measured) {
            let (lo, hi) = toothInterval(spec.profile, atDepth: 1 - fraction)
            let width = (edge.end - edge.start) / pitch
            #expect(
                abs(width - (hi - lo)) < 0.005,
                "width at \(fraction) of the depth: \(width) P, the profile's tooth is \(hi - lo) P"
            )
        }
    }

    @Test(
        "a buttress hole and a buttress shaft built from one spec have the same pitch diameter",
        arguments: [(16.0, 4.0), (10.0, 2.0)])
    func buttressHoleMatesShaft(diameter: Double, pitch: Double) throws {
        let spec = ThreadSpec(form: .buttress, nominalDiameter: diameter, pitch: pitch)
        let fractions = [0.3, 0.7]
        let rs = radii(spec, fractions: fractions)

        let hole = try #require(tappedHole(spec, depth: 6 * pitch, blockHeight: 7 * pitch))
        #expect(hole.isValid)
        let holeEdges = try #require(
            grooveEdges(hole, radii: rs, from: 2 * pitch, pitch: pitch, tooth: false))

        let length = 7 * pitch
        let rod = try #require(Shape.cylinder(radius: diameter / 2, height: length))
        let shaft = try #require(
            rod.threadedShaft(axisOrigin: .zero, axisDirection: Self.up, spec: spec, length: length)
        )
        let shaftEdges = try #require(
            grooveEdges(shaft, radii: rs, from: 2 * pitch, pitch: pitch, tooth: true))

        let holePD = pitchDiameter(holeEdges, pitch: pitch)
        let shaftPD = pitchDiameter(shaftEdges, pitch: pitch)
        #expect(
            abs(holePD - shaftPD) < 0.02 * pitch,
            "hole pitch diameter \(holePD), shaft \(shaftPD); the hole was 0.27 P below before")
        // DIN 513 gives the pitch diameter as d2 = d - 0.75 P. Both solids are measured against it,
        // so the two cannot agree with each other at the wrong diameter.
        let d2 = diameter - 0.75 * pitch
        #expect(
            abs(holePD - d2) < 0.002 * pitch,
            "hole pitch diameter \(holePD) against d - 0.75 P = \(d2)")
        #expect(
            abs(shaftPD - d2) < 0.002 * pitch,
            "shaft pitch diameter \(shaftPD) against d - 0.75 P = \(d2)")
    }

    // MARK: Knuckle

    @Test("a knuckle hole has 15 degree flanks and the profile's rounded crest and root")
    func knuckleHoleIsRounded() throws {
        let spec = ThreadSpec(form: .knuckle, nominalDiameter: 12, pitch: 2.54)
        let pitch = spec.pitch
        let hole = try #require(tappedHole(spec, depth: 5 * pitch, blockHeight: 6 * pitch))
        #expect(hole.isValid)
        let fractions = [0.05, 0.4, 0.6, 0.95]
        let measured = try #require(
            grooveEdges(
                hole, radii: radii(spec, fractions: fractions), from: 2 * pitch, pitch: pitch,
                tooth: false))

        // DIN 405: 30 degrees included, so 15 per flank. The straight part of the profile runs
        // from about a quarter to three quarters of the depth; the 0.4 and 0.6 radii are inside
        // it. Before the fix the edges read 37.9 degrees.
        let (a, b) = (measured[1], measured[2])
        let startAngle = flankAngleDegrees((a.radius, a.start), (b.radius, b.start))
        let endAngle = flankAngleDegrees((a.radius, a.end), (b.radius, b.end))
        #expect(abs(startAngle - 15) < 0.5, "start flank \(startAngle) degrees, DIN 405 has 15")
        #expect(abs(endAngle - 15) < 0.5, "end flank \(endAngle) degrees, DIN 405 has 15")

        // Rounded: the widths, including those in the crest and root fillets (0.05 and 0.95 of
        // the depth), are the profile's tooth.
        for (fraction, edge) in zip(fractions, measured) {
            let (lo, hi) = toothInterval(spec.profile, atDepth: 1 - fraction)
            let width = (edge.end - edge.start) / pitch
            #expect(
                abs(width - (hi - lo)) < 0.005,
                "width at \(fraction) of the depth: \(width) P, the profile's tooth is \(hi - lo) P"
            )
        }
    }

    @Test("the external knuckle cut path has 15 degree flanks, not 38")
    func externalKnuckleFlanks() throws {
        // The shaft is built by the faceted cut path, which carries its own sag (the residual of
        // a chord against an arc, a percent of the pitch on the width), so the tolerance on the
        // angle is wider than on the hole's; the straight flank it replaced read 37.5 degrees.
        let spec = ThreadSpec(form: .knuckle, nominalDiameter: 12, pitch: 2.54)
        let pitch = spec.pitch
        let length = 5 * pitch
        let rod = try #require(Shape.cylinder(radius: 6, height: length))
        let shaft = try #require(
            rod.threadedShaft(axisOrigin: .zero, axisDirection: Self.up, spec: spec, length: length)
        )
        let measured = try #require(
            grooveEdges(
                shaft, radii: radii(spec, fractions: [0.4, 0.6]), from: 2 * pitch, pitch: pitch,
                tooth: true))
        let (a, b) = (measured[0], measured[1])
        let startAngle = flankAngleDegrees((a.radius, a.start), (b.radius, b.start))
        let endAngle = flankAngleDegrees((a.radius, a.end), (b.radius, b.end))
        #expect(abs(startAngle - 15) < 2, "start flank \(startAngle) degrees, DIN 405 has 15")
        #expect(abs(endAngle - 15) < 2, "end flank \(endAngle) degrees, DIN 405 has 15")
    }

    // MARK: The outline the cutter is built from

    @Test("the symmetric trapezoids keep the two-flat cutter, buttress and knuckle do not")
    func symmetricTrapezoidClassification() {
        let symmetric: [ThreadProfile] = [
            .iso60V(), .whitworth55, .acme29, .trapezoidalMetric30, .square,
        ]
        for profile in symmetric { #expect(profile.isSymmetricTrapezoid) }
        #expect(!ThreadProfile.buttress.isSymmetricTrapezoid)
        #expect(!ThreadProfile.knuckle.isSymmetricTrapezoid)
        // The shaft is built directly for buttress, so only its hole and non-cylinder targets take
        // the cut path; every knuckle thread does, the docs say, which this pins.
        #expect(ThreadProfile.buttress.supportsSmoothRodBuild)
        #expect(!ThreadProfile.knuckle.supportsSmoothRodBuild)
    }

    @Test("a buttress groove outline is the tooth inside and the space between teeth outside")
    func buttressOutline() throws {
        let profile = ThreadProfile.buttress
        // Internal: the bolt's tooth, from the end of one root flat up the 3 degree flank, along
        // the crest, and down the 30 degree flank to the start of the next root flat.
        let tooth = try #require(profile.grooveOutline(internal: true))
        #expect(tooth.map(\.depth) == [1, 0, 0, 1])
        #expect(
            abs((tooth[3].axial - tooth[0].axial) - 0.810326) < 1e-6,
            "tooth 0.81033 P at the root")
        #expect(abs((tooth[2].axial - tooth[1].axial) - 0.263841) < 1e-6, "crest flat 0.26384 P")

        // External: the space between two teeth, from the end of one crest down the 30 degree
        // flank, across the root and up the 3 degree flank to the next crest.
        let space = try #require(profile.grooveOutline(internal: false))
        #expect(space.first?.depth == 0 && space.last?.depth == 0)
        #expect(
            abs(((space.last?.axial ?? 0) - (space.first?.axial ?? 0)) - 0.736159) < 1e-6,
            "the space is the pitch less the 0.26384 P crest at the crest line")
        #expect(space.map(\.axial) == space.map(\.axial).sorted())
    }

    // MARK: A profile the cut path cannot describe

    /// A custom profile from `(axial, depth)` pairs.
    private func custom(_ points: [(Double, Double)]) -> ThreadProfile? {
        ThreadProfile(vertices: points.map { .init(axial: $0.0, depth: $0.1) })
    }

    /// Regression for #3669: two teeth per pitch have no single groove outline, and the cutter
    /// fell back to one symmetric trapezoid of the summed flat widths.
    @Test("a custom profile with two teeth per pitch is refused, not cut as one trapezoid")
    func twoToothProfileIsRefused() throws {
        let profile = try #require(
            custom([
                (0, 1), (0.05, 1), (0.10, 0), (0.25, 0), (0.30, 1), (0.50, 1), (0.60, 0),
                (0.65, 0), (0.75, 1), (1, 1),
            ]))
        #expect(!profile.isSymmetricTrapezoid)
        #expect(profile.grooveOutline(internal: true) == nil)
        #expect(profile.grooveOutline(internal: false) == nil)
        let spec = ThreadSpec(customProfile: profile, nominalDiameter: 20, pitch: 4, cutDepth: 1.2)

        #expect(tappedHole(spec, depth: 8, blockHeight: 12) == nil)
        // Four flank segments, and the direct rod build takes at most two, so the shaft takes the
        // cut path.
        let rod = try #require(Shape.cylinder(radius: 10, height: 12))
        let shaft = rod.threadedShaft(
            axisOrigin: .zero, axisDirection: Self.up, spec: spec, length: 12)
        #expect(shaft == nil)
    }

    @Test("the refusal is per side: a notched root floor refuses the hole but not the external cut")
    func notchedRootRefusesOnlyTheHole() throws {
        // One crest per pitch, so one external groove. The bump on the root floor makes two
        // excursions from the root line, which is two teeth for the internal cut.
        let profile = try #require(
            custom([
                (0, 1), (0.10, 1), (0.15, 0.8), (0.20, 1), (0.35, 1), (0.45, 0), (0.60, 0),
                (0.70, 1), (1, 1),
            ]))
        #expect(profile.grooveOutline(internal: true) == nil)
        #expect(profile.grooveOutline(internal: false) != nil)
        let spec = ThreadSpec(customProfile: profile, nominalDiameter: 20, pitch: 4, cutDepth: 1.2)
        #expect(tappedHole(spec, depth: 8, blockHeight: 12) == nil)

        func cutter(apexSign: Double) -> Shape? {
            Shape.screwSweptThreadCutter(
                axisOrigin: .zero, axis: Self.up, radial0: SIMD3(1, 0, 0),
                tangential0: SIMD3(0, 1, 0), spec: spec, lead: 4, turns: 1, apexSign: apexSign,
                helixRadius: apexSign > 0 ? spec.minorDiameter / 2 : 10, phase: 0, handed: 1,
                nSections: 24, ruled: true)
        }
        #expect(cutter(apexSign: 1) == nil)
        #expect(cutter(apexSign: -1) != nil)
    }
}
