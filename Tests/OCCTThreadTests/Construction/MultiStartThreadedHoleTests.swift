import Foundation
import Testing

@testable import OCCTSwift

/// Regression for #3622, an n-start `threadedHole` that was n single-start threads.
///
/// `threadedHole(starts: n)` advanced every start's cutter by one pitch per
/// turn, so n starts were n single-start helices offset by `pitch / n` (overlapping copies of one
/// wide groove), not n interleaved starts of lead `n * pitch`. The results ran from a wrong thread
/// to a corrupt two-shell solid, and the call took minutes. A second defect sat behind it: for some
/// lengths the boolean silently ignored one of the disjoint cutters, so a two-start hole came back
/// with one groove, a valid solid that removed half the volume.
///
/// What an n-start internal thread of pitch P must satisfy, each stated without reading the
/// builder:
///
/// - **Lead.** The groove root is a helix of lead `n * P`: for a root point at height `z` and polar
///   angle `a`, `z - lead * a / 360` is a whole number of pitches (the root flat is a little wide, so
///   a fraction of one pitch either side of it).
/// - **Starts.** Those whole numbers, taken modulo n, cover 0 ... n - 1: the n helices are `360 / n`
///   degrees apart, which is one groove per pitch in any half-plane, and none is missing.
/// - **Volume.** n grooves of lead `n * P` each remove `1 / n` of what one groove of lead `P` does,
///   so the removed volume per mm of depth does not depend on the number of starts. The old build
///   removed 1.86 times a single start's volume for two starts. It is checked against the
///   single-start hole of the same spec, which does not move when the groove profile changes, and
///   against the Pappus integral of the profile with a wide tolerance.
@Suite("Multi-start threaded hole")
struct MultiStartThreadedHoleTests {

    struct Fixture {
        let name: String
        let spec: ThreadSpec
        let outerRadius: Double
        let depth: Double
    }

    /// ISO 60 degree V, whose analytic helicoid cutter is tried first.
    ///
    /// At this depth the boolean ignores one of the two cutters of a two-start hole (see
    /// `startIsCut` in the builder).
    static let metric = Fixture(
        name: "M10x1.5", spec: ThreadSpec(form: .iso68, nominalDiameter: 10, pitch: 1.5),
        outerRadius: 10, depth: 12)
    /// Trapezoidal, which builds from the screw-swept loft cutter, not the analytic one.
    ///
    /// This is the issue's own thread (Tr16x4, 16 mm of it): its two-start smooth cutter loses a
    /// start.
    static let trapezoidal = Fixture(
        name: "Tr16x4", spec: ThreadSpec(form: .trapezoidal, nominalDiameter: 16, pitch: 4),
        outerRadius: 16, depth: 16)

    /// The block, bored through at the spec's minor diameter.
    private func bored(_ f: Fixture) throws -> Shape {
        let block = try #require(Shape.cylinder(radius: f.outerRadius, height: f.depth))
        let bore = try #require(
            Shape.cylinder(radius: f.spec.minorDiameter / 2, height: f.depth + 2)?
                .translated(by: SIMD3(0, 0, -1)))
        return try #require(block.subtracting(bore))
    }

    private func tapped(_ body: Shape, _ f: Fixture, starts: Int) throws -> Shape {
        try #require(
            body.threadedHole(
                axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1), spec: f.spec, depth: f.depth,
                starts: starts),
            "\(f.name) starts \(starts) returned nil")
    }

    /// Signed volume of the tessellation. `Shape.volume` is not used: it answers nil for some
    /// analytic-path holes (#3625), and this suite is about the geometry, not that accessor.
    private func tessellatedVolume(_ mesh: Mesh) -> Double {
        let v = mesh.vertices
        let ix = mesh.indices
        func at(_ i: Int) -> SIMD3<Double> {
            let p = v[Int(ix[i])]
            return SIMD3(Double(p.x), Double(p.y), Double(p.z))
        }
        var total = 0.0
        var i = 0
        while i + 2 < ix.count {
            let a = at(i)
            let b = at(i + 1)
            let c = at(i + 2)
            let cross = SIMD3(
                b.y * c.z - b.z * c.y, b.z * c.x - b.x * c.z, b.x * c.y - b.y * c.x)
            total += (a.x * cross.x + a.y * cross.y + a.z * cross.z) / 6
            i += 3
        }
        return total
    }

    /// The volume one start's groove removes per mm of depth, by Pappus.
    ///
    /// It is `(2 pi / P)` times the integral of `r * w(r)` over the groove's radial extent, `w`
    /// being its axial width at radius `r`. Here `w` runs linearly from the mouth width at the bore
    /// to the root flat at the major radius.
    private func pappusPerMillimetre(_ spec: ThreadSpec) -> Double {
        let rootFlat = spec.profile.flatWidthFraction(atDepth: 1) * spec.pitch
        let crestFlat = spec.profile.flatWidthFraction(atDepth: 0) * spec.pitch
        let mouth = spec.pitch - crestFlat
        let r0 = spec.minorDiameter / 2
        let steps = 1000
        var integral = 0.0
        for i in 0..<steps {
            let t = (Double(i) + 0.5) / Double(steps)
            let r = r0 + spec.cutDepth * t
            let w = mouth + (rootFlat - mouth) * t
            integral += r * w * spec.cutDepth / Double(steps)
        }
        return 2 * Double.pi * integral / spec.pitch
    }

    /// For every mesh vertex on the groove root, the whole number of pitches `n` (with the fraction
    /// left over) that puts it on a helix of the given lead: `z - lead * a / 360 = (n + fraction) *
    /// pitch`, `a` the polar angle measured from the thread's radial datum (0, 1, 0) towards -X, the
    /// direction a right-handed helix turns as it advances along +Z.
    ///
    /// The groove ends are included: a cap's root corners lie on the same helix as the rest.
    private func rootPhases(
        _ mesh: Mesh, _ f: Fixture, lead: Double
    ) -> [(whole: Int, fraction: Double)] {
        let rootRadius = f.spec.minorDiameter / 2 + f.spec.cutDepth
        var out: [(Int, Double)] = []
        for p in mesh.vertices {
            let x = Double(p.x)
            let y = Double(p.y)
            let z = Double(p.z)
            // A faceted cutter's root corners sit up to 0.7% of the radius outside the nominal root
            // at its section planes, its chords sharing the sag either side of it (#3621), so the
            // window is that plus 0.03 mm. It stays well inside the groove's depth.
            guard abs((x * x + y * y).squareRoot() - rootRadius) < 0.03 + 0.01 * rootRadius
            else { continue }
            let turn = atan2(-x, y) / (2 * Double.pi)
            let pitches = (z - lead * turn) / f.spec.pitch
            out.append((Int(pitches.rounded()), pitches - pitches.rounded()))
        }
        return out
    }

    private func check(_ f: Fixture) throws {
        let body = try bored(f)
        let before = tessellatedVolume(try #require(body.mesh(linearDeflection: 0.02)))
        var removed: [Int: Double] = [:]
        for n in [1, 2, 3] {
            let hole = try tapped(body, f, starts: n)
            let label = "\(f.name) starts \(n)"
            #expect(hole.isValid, "\(label) is not a valid solid")
            #expect(
                hole.subShapeCount(ofType: .shell) == 1,
                "\(label) has \(hole.subShapeCount(ofType: .shell)) shells")
            let mesh = try #require(hole.mesh(linearDeflection: 0.02), "\(label) did not mesh")
            removed[n] = before - tessellatedVolume(mesh)

            // Lead and starts, from the groove root.
            let lead = Double(n) * f.spec.pitch
            let phases = rootPhases(mesh, f, lead: lead)
            #expect(phases.count > 20, "\(label): only \(phases.count) root vertices to measure")
            // The root flat spans at most 0.2 of a pitch each side of its centre line.
            let worst = phases.map { abs($0.fraction) }.max() ?? 1
            #expect(
                worst < 0.25,
                "\(label): a root vertex is \(worst) pitches off the lead-\(lead) helix")
            var seen = Set<Int>()
            for p in phases { seen.insert(((p.whole % n) + n) % n) }
            #expect(
                seen == Set(0..<n),
                "\(label): grooves present modulo \(n) starts are \(seen.sorted())")
        }

        // Volume: independent of the number of starts, and of the size Pappus predicts.
        let single = try #require(removed[1])
        let predicted = pappusPerMillimetre(f.spec) * f.depth
        #expect(
            abs(single - predicted) < 0.3 * predicted,
            "\(f.name) single start removed \(single), Pappus predicts \(predicted)")
        for n in [2, 3] {
            let got = try #require(removed[n])
            // The groove ends differ by a few per cent. The tolerance is wider than that because
            // the boolean often ignores a smooth multi-start cutter (see `startIsCut`), so the
            // thread is built from the faceted cutter, whose chords undercut the groove by up to
            // 15%. The defects are far outside it: the overlapped starts removed 1.86 times the
            // single-start volume, and a start left out removes half.
            #expect(
                abs(got - single) < 0.25 * single,
                "\(f.name) starts \(n) removed \(got), the single-start hole removed \(single)")
        }
    }

    @Test("ISO metric 2- and 3-start holes follow a lead of starts times pitch")
    func metricStarts() throws {
        try check(Self.metric)
    }

    @Test("Trapezoidal 2- and 3-start holes follow a lead of starts times pitch")
    func trapezoidalStarts() throws {
        try check(Self.trapezoidal)
    }
}
