import Foundation
import Testing

@testable import OCCTSwift

/// Regression for #3621.
///
/// The faceted fallback of the cut path lofts the groove with `ruled: true`, so each corner of the
/// cutter's section, which traces a helix of radius `r`, becomes a polygon of `n` chords a turn
/// whose chord midpoints sit at `r cos(pi / n)`, short of the helix by `r (1 - cos(pi / n))`:
/// 2.5% of the radius at 14 sections a turn and 8% at the 7.6 a long thread got from the cap of
/// 220 sections. For an internal thread the groove root came out short of the nominal diameter
/// (M10 by 0.25 mm and G1 by 1.4 mm in the issue). For an external one the cutter's mouth, which
/// stood only `bleed` (5% of the thread depth) past the blank, dipped below the blank's surface
/// between sections and left a skin across the groove; the skin removes the same volume as the
/// groove it covers to 0.01%, so `isSoundCut`'s box and volume checks passed it.
///
/// The cutter tests below need no boolean: they classify points of the lofted cutter itself, half
/// way between two sections and on one, which is where the chord sag is zero and where it is
/// greatest. The end-to-end tests measure the built solid by point classification, so they hold
/// whichever of the three builds (analytic helicoid, smooth loft, faceted loft) a case takes.
@Suite("faceted thread cutter shares its chord sag and leaves no skin")
struct FacetedThreadCutTests {
    private static let up = SIMD3<Double>(0, 0, 1)

    /// The direction in which the cut path starts its helix for an axis along +Z, and the one a
    /// quarter turn on: the cutter's own `radial0` and `tangential0`.
    private static let radial0 = perpendicularBasis(to: up).1
    private static let tangential0 = normalizedVector(crossProduct(up, radial0))

    /// The point at radius `r` and azimuth `phi` (from the helix's start direction) and height `z`.
    private func cylindrical(radius r: Double, phi: Double, z: Double) -> SIMD3<Double> {
        r * (cos(phi) * Self.radial0 + sin(phi) * Self.tangential0) + z * Self.up
    }

    /// A faceted cutter of `turns` turns, `perTurn` sections a turn, along +Z from the origin.
    private func cutter(
        _ spec: ThreadSpec, apexSign: Double, helixRadius: Double, turns: Double, perTurn: Int
    ) -> Shape? {
        Shape.screwSweptThreadCutter(
            axisOrigin: .zero, axis: Self.up, radial0: SIMD3(1, 0, 0), tangential0: SIMD3(0, 1, 0),
            spec: spec, lead: spec.pitch, turns: turns, apexSign: apexSign,
            helixRadius: helixRadius, phase: 0, handed: 1,
            nSections: Int((turns * Double(perTurn)).rounded()), ruled: true)
    }

    /// The point of the cutter's section at azimuth `fraction` of the way along its sections, at
    /// radius `r` on the groove's axis.
    private func point(
        _ spec: ThreadSpec, turns: Double, fraction f: Double, radius r: Double
    ) -> SIMD3<Double> {
        let theta = 2 * Double.pi * turns * f
        return SIMD3(r * cos(theta), r * sin(theta), spec.pitch * turns * f)
    }

    /// The largest radius at which the cutter still contains the groove's axis point, bisected
    /// between a radius inside it and one outside.
    private func outerRadius(
        _ cutter: Shape, _ spec: ThreadSpec, turns: Double, fraction f: Double,
        inside: Double, outside: Double
    ) -> Double {
        var (lo, hi) = (inside, outside)
        while hi - lo > 1e-5 {
            let mid = (lo + hi) / 2
            if cutter.classifyPoint(point(spec, turns: turns, fraction: f, radius: mid)) == .inside
            {
                lo = mid
            } else {
                hi = mid
            }
        }
        return lo
    }

    @Test(
        "an internal faceted cutter reaches the nominal major radius on a section and between two",
        arguments: ["M20x1.5", "G1"])
    func internalCutterReachesMajorRadius(designation: String) throws {
        let spec = try #require(ThreadSpec.parse(designation))
        let major = spec.nominalDiameter / 2
        let bore = spec.minorDiameter / 2
        let turns = 3.0
        let perTurn = 20
        let sections = Int(turns) * perTurn
        let tool = try #require(
            cutter(spec, apexSign: 1, helixRadius: bore, turns: turns, perTurn: perTurn))

        // Section 30 of 60, and half way between it and the next. The groove root is the
        // outermost radius of the cutter there; the standard's major diameter is the nominal.
        for index in [30.0, 30.5, 31.0, 31.5] {
            let f = index / Double(sections)
            let root = outerRadius(
                tool, spec, turns: turns, fraction: f, inside: bore, outside: major * 1.1)
            #expect(
                abs(root / major - 1) < 0.007,
                "section \(index) of \(sections): groove root radius \(root), nominal \(major)")
        }
    }

    @Test("an external faceted cutter's mouth stands past the blank half way between two sections")
    func externalCutterClearsTheSurface() throws {
        let spec = try #require(ThreadSpec.parse("1/2-14 NPT"))
        let turns = 3.0
        let perTurn = 20
        let sections = Int(turns) * perTurn
        let helix = spec.nominalDiameter / 2
        let tool = try #require(
            cutter(spec, apexSign: -1, helixRadius: helix, turns: turns, perTurn: perTurn))

        // The cone blank's surface at height z is `helix - z / 32` (a 1:16 taper). The cutter has
        // to contain a point half the cutter's bleed (5% of the thread depth) past that surface,
        // at a section and half way between two.
        let bleed = 0.05 * spec.cutDepth
        for index in [30.0, 30.5, 31.0, 31.5] {
            let f = index / Double(sections)
            let z = spec.pitch * turns * f
            let probe = point(spec, turns: turns, fraction: f, radius: helix - z / 32 + 0.5 * bleed)
            #expect(
                tool.classifyPoint(probe) == .inside,
                "section \(index) of \(sections): no cutter \(0.5 * bleed) mm past the surface")
        }
    }

    @Test("a fine external faceted cutter at the section cap still reaches into the blank")
    func longExternalCutterKeepsItsApexInside() throws {
        // M30x1 over 50 turns is 6 sections a turn at the 300-section cap. The radial scale for
        // that density, 1.07, would carry the apex corner (radius 14.4) out to 15.4, through the
        // blank's surface at 15, and the cutter would reach nothing at a section plane; the apex
        // is held to half the thread depth of the move.
        let spec = try #require(ThreadSpec.parse("M30x1"))
        let helix = spec.nominalDiameter / 2
        let turns = 50.0
        let tool = try #require(
            cutter(spec, apexSign: -1, helixRadius: helix, turns: turns, perTurn: 6))
        for index in [150.0, 151.0, 152.0] {
            let f = index / 300
            let probe = point(spec, turns: turns, fraction: f, radius: helix - 0.25 * spec.cutDepth)
            #expect(
                tool.classifyPoint(probe) == .inside,
                "section \(index) of 300: no cutter a quarter of the thread depth down")
        }
    }

    /// A 1:16 cone blank `length` long, as the issue builds it, threaded as 1/2-14 NPT.
    private func nptShaft(
        length: Double, starts: Int = 1
    ) -> (shaft: Shape, spec: ThreadSpec, blank: Shape)? {
        guard let spec = ThreadSpec.parse("1/2-14 NPT") else { return nil }
        let r = spec.nominalDiameter / 2
        guard
            let blank = Shape.cone(bottomRadius: r, topRadius: r - length / 32, height: length),
            let shaft = blank.threadedShaft(
                axisOrigin: .zero, axisDirection: Self.up, spec: spec, length: length,
                starts: starts)
        else { return nil }
        return (shaft, spec, blank)
    }

    @Test("a tapered external thread has no skin across its groove at any azimuth")
    func taperedShaftGrooveIsOpen() throws {
        let length = 19.85
        let built = try #require(nptShaft(length: length))
        let (shaft, spec) = (built.shaft, built.spec)
        let r = spec.nominalDiameter / 2
        // The groove's axis at azimuth `phi` of turn 4 is at height `P (4 + phi / 2 pi)`. A point a
        // tenth of the thread depth inside the cone's surface there is in the groove, so it must
        // be void; sixteen azimuths a turn fall on and between every section the cutter has.
        for k in 0..<16 {
            let phi = Double(k) * 2 * Double.pi / 16 + 0.05
            let z = spec.pitch * (4 + phi / (2 * Double.pi))
            let radius = r - z / 32 - 0.1 * spec.cutDepth
            let probe = cylindrical(radius: radius, phi: phi, z: z)
            #expect(
                shaft.classifyPoint(probe) != .inside,
                "azimuth \(phi * 180 / Double.pi) degrees: material across the groove mouth")
        }
    }

    @Test("the mouth gate rejects an uncut blank and accepts the thread built from it")
    func mouthGate() throws {
        let length = 19.85
        let built = try #require(nptShaft(length: length))
        let sections = Int((length / built.spec.pitch * 20).rounded())
        func open(_ shape: Shape, apexSign: Double) -> Bool {
            Shape.threadGrooveMouthIsOpen(
                in: shape, axisOrigin: .zero, axisDirection: Self.up, spec: built.spec,
                length: length, starts: 1, apexSign: apexSign,
                helixRadius: built.spec.nominalDiameter / 2, nSections: sections)
        }
        #expect(open(built.shaft, apexSign: -1), "the built thread has an open groove")
        #expect(!open(built.blank, apexSign: -1), "an uncut blank is skin all the way across")
        // An internal thread has no skin to find: its chords sag into the bore. This is the gate's
        // shortcut for it, which answers true without classifying anything.
        #expect(open(built.blank, apexSign: 1))
    }

    @Test("the mouth gate follows the lead of a two-start thread, not its pitch")
    func mouthGateFollowsTheLead() throws {
        // Two starts advance two pitches a turn, so at a given height the two grooves sit half a
        // turn apart and nowhere else. A gate that winds its probe once per pitch looks between
        // them, finds the tooth, and calls a sound thread skinned over.
        let length = 19.85
        let built = try #require(nptShaft(length: length, starts: 2), "the two-start shaft is nil")
        let lead = 2 * built.spec.pitch
        let sections = Int((length / lead * 20).rounded())
        #expect(
            Shape.threadGrooveMouthIsOpen(
                in: built.shaft, axisOrigin: .zero, axisDirection: Self.up, spec: built.spec,
                length: length, starts: 2, apexSign: -1,
                helixRadius: built.spec.nominalDiameter / 2, nSections: sections),
            "the gate found material on the groove axis of a two-start thread")
        // The grooves are where the lead puts them: a tenth of the depth inside the cone, on the
        // axis of each start, is void.
        let r = built.spec.nominalDiameter / 2
        for start in 0..<2 {
            for k in 0..<8 {
                let phi = Double(k) * 2 * Double.pi / 8 + 0.05
                let z = lead * (2 + phi / (2 * Double.pi))
                let radius = r - z / 32 - 0.1 * built.spec.cutDepth
                let probe = cylindrical(radius: radius, phi: phi + Double(start) * Double.pi, z: z)
                #expect(
                    built.shaft.classifyPoint(probe) != .inside,
                    "start \(start), azimuth \(phi * 180 / Double.pi) degrees: material in the groove"
                )
            }
        }
    }

    @Test(
        "a hole's groove reaches the nominal diameter at and between sections",
        arguments: ["M20x1.5"])
    func holeRootReachesNominal(designation: String) throws {
        let spec = try #require(ThreadSpec.parse(designation))
        let (major, bore) = (spec.nominalDiameter / 2, spec.minorDiameter / 2)
        // Twelve turns: at 20 sections a turn the faceted cutter's residual is 0.6%, where the
        // 300-section cap leaves ~2% on a thread of 27 turns, the default depth of this size.
        let depth = 12 * spec.pitch
        let block = try #require(Shape.cylinder(radius: spec.nominalDiameter, height: depth + 4))
        let drill = try #require(
            Shape.cylinder(radius: bore, height: depth + 6)?.translated(by: SIMD3(0, 0, -1)))
        let body = try #require(block.subtracting(drill))
        let hole = try #require(
            body.threadedHole(axisOrigin: .zero, axisDirection: Self.up, spec: spec, depth: depth))

        // Which build a hole takes is not asserted, only that the groove it ends with reaches the
        // nominal diameter. At azimuth `phi` the groove axis is at `P (turn + phi / 2 pi)`; the
        // azimuths are the cutter's section planes and mid-chords at 20 sections a turn.
        for degrees in [9.0, 36.0, 63.0] {
            let phi = degrees * Double.pi / 180
            let z = spec.pitch * (5 + phi / (2 * Double.pi))
            func isVoid(_ r: Double) -> Bool {
                hole.classifyPoint(cylindrical(radius: r, phi: phi, z: z)) == .outside
            }
            #expect(isVoid(bore + 0.5 * (major - bore)), "no groove at azimuth \(degrees)")
            var (lo, hi) = (bore + 0.5 * (major - bore), major * 1.1)
            while hi - lo > 1e-4 {
                let mid = (lo + hi) / 2
                if isVoid(mid) { lo = mid } else { hi = mid }
            }
            #expect(
                abs(lo / major - 1) < 0.01,
                "azimuth \(degrees): groove root radius \(lo), nominal \(major)")
        }
    }
}
