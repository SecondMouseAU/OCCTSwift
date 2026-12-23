import Testing

@testable import OCCTSwift

// #3681: `BRepFill_CompatibleWires` cannot match an L-shaped polygon to a circle. With unequal edge
// counts it carries each vertex of one section to the other along the ray from the L's centroid of
// length, and this L's outer and reflex corners lie on one ray (Scripts/repro/3681). It is a kernel
// limitation, so the two refusal tests pin today's answer: if a kernel change makes them fail, the
// limitation is gone and the doc comments that name it want removing.
@Suite("Loft Mismatched Sections")
struct LoftMismatchedSectionsTests {
    private func ell() throws -> Wire {
        let outline = [(0.0, 0.0), (4, 0), (4, 1.5), (1.5, 1.5), (1.5, 4), (0, 4)]
        return try #require(
            Wire.path(outline.map { SIMD3($0.0 - 1, $0.1 - 1, 0) }, closed: true))
    }

    private func circle() throws -> Wire {
        try #require(Wire.circle(origin: SIMD3(0, 0, 20), radius: 2))
    }

    @Test("An L and a circle of one edge do not loft")
    func lToCircleRefused() throws {
        let profiles = [try ell(), try circle()]
        #expect(Shape.loft(profiles: profiles) == nil)
        for ruled in [true, false] {
            #expect(Shape.loft(profiles: profiles, solid: true, ruled: ruled) == nil, "\(ruled)")
        }
    }

    @Test("An L and a circle of one edge do not sweep as two sections")
    func lToCircleSweepRefused() throws {
        let spine = try #require(Wire.line(from: .zero, to: SIMD3(0, 0, 20)))
        #expect(
            Shape.pipeShellMultiSection(spine: spine, profiles: [try ell(), try circle()]) == nil)
    }

    // The workaround the doc comments give: as many arcs as the L has sides, so the kernel matches
    // edge to edge and never takes the path above.
    @Test("The same circle as six arcs lofts to the L")
    func lToSixArcsLofts() throws {
        let arcs = try (0..<6).map { i in
            try #require(
                Wire.arc(
                    center: SIMD3(0, 0, 20), radius: 2,
                    startAngle: Double(i) * .pi / 3, endAngle: Double(i + 1) * .pi / 3))
        }
        let split = try #require(Wire.join(arcs))
        for ruled in [true, false] {
            let shape = try #require(
                Shape.loft(profiles: [try ell(), split], solid: true, ruled: ruled))
            #expect(shape.isValid, "ruled: \(ruled)")
            #expect(shape.shapeType == .solid, "ruled: \(ruled)")
            #expect(shape.faceCount == 8, "six sides and two caps, ruled: \(ruled)")
        }
    }
}
