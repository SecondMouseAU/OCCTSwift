import Testing

@testable import OCCTSwift

@Suite("ISO 5456-2 projection symbol")
struct ProjectionSymbolTests {
    private typealias Line = (a: SIMD2<Double>, b: SIMD2<Double>)

    private func symbol(_ angle: ProjectionAngle) -> (
        outline: [Line], centre: [Line], circles: [(centre: SIMD2<Double>, radius: Double)]
    ) {
        let writer = DXFWriter()
        ProjectionSymbol.render(angle, at: .zero, into: writer)
        let lines = writer.entityBuffer.lines
        return (
            outline: lines.filter { $0.layer == "TEXT" }.map { ($0.a, $0.b) },
            centre: lines.filter { $0.layer == "CENTER" }.map { ($0.a, $0.b) },
            circles: writer.entityBuffer.circles.map { ($0.centre, $0.radius) }
        )
    }

    /// The two ends of the cone are the vertical outline lines, listed left to right.
    private func coneEnds(_ outline: [Line]) -> [(x: Double, height: Double)] {
        outline.filter { abs($0.a.x - $0.b.x) < 1e-9 }
            .map { (x: $0.a.x, height: abs($0.a.y - $0.b.y)) }
            .sorted { $0.x < $1.x }
    }

    @Test(
        "The end view has the diameters of the cone's two ends",
        arguments: [ProjectionAngle.first, ProjectionAngle.third])
    func circlesMatchCone(angle: ProjectionAngle) {
        let drawn = symbol(angle)
        let ends = coneEnds(drawn.outline)
        let diameters = drawn.circles.map { 2 * $0.radius }.sorted()
        #expect(ends.count == 2)
        #expect(diameters.count == 2)
        guard ends.count == 2, diameters.count == 2 else { return }
        // Small end on the left in both methods (figures 4 and 7).
        #expect(abs(ends[0].height - diameters[0]) < 1e-9)
        #expect(abs(ends[1].height - diameters[1]) < 1e-9)
        // Proportions: large end = length = twice the small end.
        #expect(abs(ends[1].height - 2 * ends[0].height) < 1e-9)
        #expect(abs((ends[1].x - ends[0].x) - ends[1].height) < 1e-9)
    }

    @Test(
        "Centre lines: the cone's axis and a crossing pair on the circles",
        arguments: [ProjectionAngle.first, ProjectionAngle.third])
    func centreLines(angle: ProjectionAngle) {
        let drawn = symbol(angle)
        let ends = coneEnds(drawn.outline)
        #expect(drawn.centre.count == 3)
        guard ends.count == 2, drawn.centre.count == 3, let centre = drawn.circles.first?.centre,
            let radius = drawn.circles.map({ $0.radius }).max()
        else {
            Issue.record("symbol incomplete")
            return
        }
        let horizontal = drawn.centre.filter { abs($0.a.y - $0.b.y) < 1e-9 }
        let vertical = drawn.centre.filter { abs($0.a.x - $0.b.x) < 1e-9 }
        #expect(horizontal.count == 2)
        #expect(vertical.count == 1)
        // Every horizontal one is at the height of the circles' centre.
        for line in horizontal { #expect(abs(line.a.y - centre.y) < 1e-9) }
        // One runs past both ends of the cone, one past both sides of the outer circle.
        func covers(_ line: Line, _ low: Double, _ high: Double) -> Bool {
            min(line.a.x, line.b.x) < low && max(line.a.x, line.b.x) > high
        }
        #expect(horizontal.contains { covers($0, ends[0].x, ends[1].x) })
        #expect(horizontal.contains { covers($0, centre.x - radius, centre.x + radius) })
        for line in vertical {
            #expect(abs(line.a.x - centre.x) < 1e-9)
            #expect(min(line.a.y, line.b.y) < centre.y - radius)
            #expect(max(line.a.y, line.b.y) > centre.y + radius)
        }
    }

    @Test("First angle has the cone on the left, third angle the circles")
    func order() {
        for (angle, coneFirst) in [(ProjectionAngle.first, true), (ProjectionAngle.third, false)] {
            let drawn = symbol(angle)
            let ends = coneEnds(drawn.outline)
            guard ends.count == 2, let centre = drawn.circles.first?.centre else {
                Issue.record("symbol incomplete")
                continue
            }
            #expect((ends[1].x < centre.x) == coneFirst)
        }
    }
}
