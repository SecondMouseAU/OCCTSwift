import Foundation
import OCCTSwift
import Testing

// OCCT places each section of a multi-section sweep by arc length and runs between them in the
// spine's curve parameter (BRepFill_Sweep), so a spine whose parameter is not its arc length
// carries differing sections to the wrong points (#3720). Not fixed: these pin the limit, which
// `pipeShellMultiSection` documents, and the way round it.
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

    @Test("turned sections are missed on a spine whose parameter is not its arc length")
    func unevenSpineMissesTurnedSections() {
        let worst = Self.unevenEdge().flatMap { Self.miss(along: $0) }
        #expect(worst != nil)
        // 0.557 on kernel 8.0.2. A kernel that stops missing turns this red: retire the note.
        if let worst { #expect(worst > 0.4) }
    }

    @Test("the same spine reparameterised by arc length passes through the sections")
    func arcLengthSpinePassesThroughTurnedSections() {
        let edge = Self.unevenEdge()?.curvilinearParameter(tolerance: 1e-6)
        let worst = edge.flatMap { Self.miss(along: $0) }
        #expect(worst != nil)
        if let worst { #expect(worst < 1e-3) }
    }
}
