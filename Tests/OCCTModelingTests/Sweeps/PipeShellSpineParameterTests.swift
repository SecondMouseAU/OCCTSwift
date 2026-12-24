import Foundation
import OCCTSwift
import Testing
import simd

// OCCT placed each section of a multi-section sweep by arc length and ran between them in the
// spine's curve parameter (BRepFill_Sweep), so a spine whose parameter is not its arc length
// carried differing sections to the wrong points (#3720). Carried patch 0081 (ledger row F0081)
// places each section at the parameter the sweep gives it. A kernel without the fix (the vanilla
// LTS one) still misses, and `pipeShellMultiSection` documents the way round it.
@Suite("pipe shell sections and the spine's parameterisation")
struct PipeShellSpineParameterTests {
    private static let stations = [0.0, 5, 10, 15, 20]

    /// A 2 x 1 rectangle at `x`, turned half round over a length of 20.
    private static func corners(_ x: Double) -> [SIMD3<Double>] {
        let a = Double.pi * x / 20
        return [(-1.0, -0.5), (1.0, -0.5), (1.0, 0.5), (-1.0, 0.5)].map { y, z in
            SIMD3(x, cos(a) * y - sin(a) * z, sin(a) * y + cos(a) * z)
        }
    }

    /// A straight 20-long edge whose parameter is far from its arc length.
    private static func unevenEdge() -> Shape? {
        Curve3D.bezier(poles: [.zero, SIMD3(2, 0, 0), SIMD3(20, 0, 0)])
            .flatMap { Shape.edgeFromCurve($0) }
    }

    /// The farthest any given section corner lies from the swept solid.
    private static func miss(along edge: Shape) -> Double? {
        let sections = stations.compactMap { Wire.path(corners($0), closed: true) }
        guard sections.count == stations.count,
            let spineEdge = Edge(edge),
            let spine = Wire.wireFromEdges([spineEdge]),
            let solid = Shape.pipeShellMultiSection(
                spine: spine, profiles: sections, mode: .fixed(binormal: SIMD3(0, 0, 1)))
        else { return nil }
        var worst = 0.0
        for corner in stations.flatMap(corners) {
            guard let vertex = Shape.vertex(at: corner),
                let nearest = solid.faces().compactMap({ vertex.distance(to: $0)?.distance }).min()
            else { return nil }
            worst = max(worst, nearest)
        }
        return worst
    }

    @Test("turned sections are met on a spine whose parameter is not its arc length")
    func unevenSpineMeetsTurnedSections() {
        let worst = Self.unevenEdge().flatMap { Self.miss(along: $0) }
        #expect(worst != nil)
        guard let worst else { return }
        if Kernel.hasFix("F0081") == true {
            // 7e-14 with the fix, measured by linking the patched files over kernel 8.0.2.
            #expect(worst < 1e-6)
        } else {
            // 0.557 on a kernel without the fix. One that stops missing turns this red.
            #expect(worst > 0.4)
        }
    }

    @Test("a closed spline spine meets sections turned once round it")
    func closedSplineMeetsTurnedSections() {
        let points = (0..<8).map { index -> SIMD3<Double> in
            let a = Double(index) / 8 * 2 * .pi
            let r = 12 + 3 * cos(2 * a)
            return SIMD3(r * cos(a), r * sin(a), 0)
        }
        guard let spine = Wire.interpolate(through: points, closed: true) else {
            Issue.record("no spine")
            return
        }
        func corners(_ u: Double) -> [SIMD3<Double>]? {
            guard let p = spine.point(at: u), let t = spine.tangent(at: u) else { return nil }
            let side = simd_cross(SIMD3(0, 0, 1), simd_normalize(t))
            let a = 2 * Double.pi * u
            return [(-1.0, -0.5), (1.0, -0.5), (1.0, 0.5), (-1.0, 0.5)].map { x, y in
                p + side * (cos(a) * x - sin(a) * y) + SIMD3(0, 0, sin(a) * x + cos(a) * y)
            }
        }
        let count = 64
        let sections = (0..<count).compactMap { index in
            corners(Double(index) / Double(count)).flatMap { Wire.path($0, closed: true) }
        }
        #expect(sections.count == count)
        guard sections.count == count,
            let solid = Shape.pipeShellMultiSection(
                spine: spine, profiles: sections, mode: .fixed(binormal: SIMD3(0, 0, 1)))
        else {
            Issue.record("no solid")
            return
        }
        var worst = 0.0
        for index in [1, 13, 24, 35, 52, 60] {
            for corner in corners(Double(index) / Double(count)) ?? [] {
                guard let vertex = Shape.vertex(at: corner),
                    let nearest = solid.faces().compactMap({ vertex.distance(to: $0)?.distance })
                        .min()
                else {
                    Issue.record("no distance")
                    return
                }
                worst = max(worst, nearest)
            }
        }
        if Kernel.hasFix("F0081") == true {
            // 3.4e-5 with the fix, the same as the unturned sections give.
            #expect(worst < 1e-3)
        } else {
            // 0.055 on a kernel without the fix.
            #expect(worst > 0.03)
        }
    }

    @Test("the same spine reparameterised by arc length passes through the sections")
    func arcLengthSpinePassesThroughTurnedSections() {
        let edge = Self.unevenEdge()?.curvilinearParameter(tolerance: 1e-6)
        let worst = edge.flatMap { Self.miss(along: $0) }
        #expect(worst != nil)
        if let worst { #expect(worst < 1e-3) }
    }
}
