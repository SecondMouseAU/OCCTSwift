import Foundation
import Testing

@testable import OCCTSwift

/// Regression for #3623: `RunoutStyle` did nothing. `.filleted(radius:)` answered the plain thread
/// whenever the kernel could not fillet it, with no sign the style had been dropped, and
/// `.tapered(turns:)` ignored `turns` and filleted by half a pitch whatever it was given.
///
/// What each style must do, stated without reading the builders:
///
/// - **`.tapered(turns: t)`** fades the groove from its full depth to nearly nothing over the last
///   `t` turns (`t * lead` along the axis, ending at the far end of the thread). The volume a
///   thread removes is the integral over its length of the groove's cross-section area; a groove of
///   depth scale `s` removes `pi * integral over the pitch of (R^2 - (R - s * depth * c)^2)` per mm
///   of axial length. Integrating that with `s` ramping 1 to 0 at the far end predicts the removed
///   volume with no reference to the builder, and more turns must remove strictly less.
/// - **`.filleted(radius: r)`** rounds the finished solid, so a radius the kernel can fillet gives a
///   valid solid with more faces than the plain thread, and one it cannot (a radius above the
///   thread's own depth) answers nil, never the plain thread.
/// - **A turn count that is not a positive number** is nil, not "no runout".
@Suite("Thread runout styles")
struct ThreadRunoutStyleTests {
    private let spec = ThreadSpec.parse("M10")!
    private let up = SIMD3<Double>(0, 0, 1)

    /// A thread as long as the rod, so the smooth direct build takes it (one loft, no boolean).
    private func shaft(_ runout: RunoutStyle, length: Double = 6, starts: Int = 1) -> Shape? {
        guard let blank = Shape.cylinder(radius: spec.nominalDiameter / 2, height: length)
        else { return nil }
        return blank.threadedShaft(
            axisOrigin: .zero, axisDirection: up, spec: spec, length: length, starts: starts,
            runout: runout)
    }

    /// A block bored through at the minor diameter, 3 mm longer than the thread.
    private func boredBlock(depth: Double = 6) -> Shape? {
        guard
            let block = Shape.cylinder(radius: 10, height: depth + 3),
            let bore = Shape.cylinder(radius: spec.minorDiameter / 2, height: depth + 5)?
                .translated(by: SIMD3(0, 0, -1))
        else { return nil }
        return block.subtracting(bore)
    }

    /// The bored block, tapped over `depth` with the cut path (`threadedHole` always cuts).
    private func hole(_ runout: RunoutStyle, depth: Double = 6) -> Shape? {
        boredBlock(depth: depth)?.threadedHole(
            axisOrigin: .zero, axisDirection: up, spec: spec, depth: depth, runout: runout)
    }

    /// Signed volume of the tessellation. `Shape.volume` is not used: it reads low on a long loft
    /// (#3625), and this suite is about the geometry, not that accessor.
    private func tessellatedVolume(_ shape: Shape) throws -> Double {
        let mesh = try #require(shape.mesh(linearDeflection: 0.01))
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

    /// Material a rod thread removes over `length` mm when its groove depth is scaled by
    /// `max(0.02, (length - z) / ramp)` (clamped to 1), integrated section by section.
    private func predictedRemoved(length: Double, rampLength: Double) -> Double {
        let radius = spec.nominalDiameter / 2
        let verts = spec.profile.vertices
        func annulus(scale s: Double) -> Double {
            let n = 400
            var sum = 0.0
            for i in 0..<n {
                let a = (Double(i) + 0.5) / Double(n)
                var depth = 0.0
                for (v0, v1) in zip(verts, verts.dropFirst()) where a >= v0.axial && a <= v1.axial {
                    let t = v1.axial > v0.axial ? (a - v0.axial) / (v1.axial - v0.axial) : 0
                    depth = v0.depth + (v1.depth - v0.depth) * t
                    break
                }
                let inner = radius - s * spec.cutDepth * depth
                sum += radius * radius - inner * inner
            }
            return Double.pi * sum / Double(n)
        }
        let sections = 300
        var total = 0.0
        for i in 0..<sections {
            let z = (Double(i) + 0.5) / Double(sections) * length
            let s = rampLength > 0 ? min(1, max(0.02, (length - z) / rampLength)) : 1
            total += annulus(scale: s) * length / Double(sections)
        }
        return total
    }

    private func removed(_ shape: Shape, from blank: Shape) throws -> Double {
        try tessellatedVolume(blank) - tessellatedVolume(shape)
    }

    @Test("A tapered thread removes the volume its depth ramp predicts, and more turns remove less")
    func taperedShaftFollowsTheRamp() throws {
        let blank = try #require(Shape.cylinder(radius: spec.nominalDiameter / 2, height: 6))
        let lead = spec.pitch
        var previous = Double.greatestFiniteMagnitude
        for turns in [0.0, 1.0, 2.0] {
            let runout: RunoutStyle = turns == 0 ? .none : .tapered(turns: turns)
            let built = try #require(shaft(runout), "turns \(turns) returned nil")
            #expect(built.isValid, "turns \(turns) is not a valid solid")
            let got = try removed(built, from: blank)
            let want = predictedRemoved(length: 6, rampLength: turns * lead)
            #expect(
                abs(got - want) < 0.03 * want,
                "turns \(turns) removed \(got), the depth ramp predicts \(want)")
            // The ramp is what separates them: 80.4, 70.6 and 60.8 mm^3 against a spread of 10.
            #expect(got < previous - 5, "turns \(turns) removed \(got), no less than \(previous)")
            previous = got
        }
    }

    @Test("The ramp of a multi-start thread is turns times its lead, not times its pitch")
    func taperedRampFollowsTheLead() throws {
        let blank = try #require(Shape.cylinder(radius: spec.nominalDiameter / 2, height: 6))
        // Two starts of pitch 1.5 advance 3 mm a turn: one turn of runout is a 3 mm ramp, which
        // a single start would need two turns to match. The transverse section of n starts tiles
        // the same annulus, so the single-start prediction applies to the ramp length alone.
        let built = try #require(shaft(.tapered(turns: 1), starts: 2), "two starts returned nil")
        #expect(built.isValid)
        let got = try removed(built, from: blank)
        let byLead = predictedRemoved(length: 6, rampLength: 1 * 2 * spec.pitch)
        let byPitch = predictedRemoved(length: 6, rampLength: 1 * spec.pitch)
        #expect(
            abs(got - byLead) < 0.03 * byLead,
            "two starts removed \(got), a ramp of one lead predicts \(byLead), one pitch \(byPitch)"
        )
    }

    @Test("A tapered threaded hole removes the volume of a linear depth ramp")
    func taperedHoleFollowsTheRamp() throws {
        let body = try #require(boredBlock())
        let plain = try #require(hole(.none))
        let full = try removed(plain, from: body)
        #expect(full > 0, "the plain hole removed nothing")
        for turns in [1.0, 2.0] {
            let tapered = try #require(hole(.tapered(turns: turns)), "turns \(turns) nil")
            let got = try removed(tapered, from: body)
            // The groove area is proportional to its depth, so a ramp over `turns * pitch` of the
            // 6 mm of thread removes `1 - ramp / (2 * length)` of the full-depth volume.
            let want = full * (1 - turns * spec.pitch / (2 * 6))
            #expect(
                abs(got - want) < 0.05 * want,
                "turns \(turns) removed \(got), a linear ramp predicts \(want) of \(full)")
        }
    }

    @Test("A fillet radius the kernel cannot build is refused, never replaced by the plain thread")
    func filletedRefusesWhatItCannotBuild() throws {
        let plain = try #require(shaft(.none))
        let rounded = try #require(shaft(.filleted(radius: 0.1)))
        #expect(rounded.isValid)
        let plainFaces = plain.subShapes(ofType: .face).count
        let roundedFaces = rounded.subShapes(ofType: .face).count
        #expect(
            roundedFaces > plainFaces,
            "a fillet of 0.1 left \(roundedFaces) faces, the plain thread has \(plainFaces)")
        // A radius of half a millimetre is wider than the thread is deep (0.81 mm at M10).
        #expect(shaft(.filleted(radius: 0.5)) == nil)
    }

    @Test("A turn count that is not a positive number is refused")
    func taperedRefusesBadTurns() {
        for turns in [0.0, -1.0, Double.nan, Double.infinity] {
            #expect(shaft(.tapered(turns: turns)) == nil, "shaft accepted turns \(turns)")
            #expect(hole(.tapered(turns: turns)) == nil, "hole accepted turns \(turns)")
        }
    }
}
