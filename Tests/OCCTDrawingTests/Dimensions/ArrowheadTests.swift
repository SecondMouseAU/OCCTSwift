import Foundation
import Testing

@testable import OCCTSwift

// #3662. Sizes and the inside/outside rule are OCCT's `Prs3d_DimensionAspect` and
// `PrsDim_Dimension`: 6 long, half width 6 tan 12 degrees, outside when the span is shorter
// than the label and two heads.
@Suite("Dimension arrowheads")
struct DimensionArrowheadTests {
    private let half = 6 * tan(12 * Double.pi / 180)

    private struct Drawn {
        var lines: [(SIMD2<Double>, SIMD2<Double>)] = []
        var arcs: [(start: Double, end: Double)] = []
        var fills: [[SIMD2<Double>]] = []
    }

    private func draw(_ dimension: DrawingDimension) -> Drawn {
        var drawn = Drawn()
        emitDimension(
            dimension,
            into: DrawingPrimitiveOps(
                addLine: { a, b, _ in drawn.lines.append((a, b)) },
                addPolyline: { _, _, _ in },
                addCircle: { _, _, _ in },
                addArc: { _, _, start, end, _ in drawn.arcs.append((start, end)) },
                addText: { _, _, _, _, _ in },
                addFilledPolygon: { points, _ in drawn.fills.append(points) }))
        return drawn
    }

    private func expect(
        _ got: [SIMD2<Double>], _ want: [SIMD2<Double>], _ name: Comment
    ) {
        #expect(got.count == want.count, name)
        for (a, b) in zip(got, want) { #expect(vectorLength(a - b) < 1e-9, name) }
    }

    private func hasLine(_ drawn: Drawn, _ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Bool {
        drawn.lines.contains {
            vectorLength($0.0 - a) < 1e-9 && vectorLength($0.1 - b) < 1e-9
        }
    }

    @Test("A long linear dimension has its heads inside and its line between them")
    func inside() {
        let drawn = draw(.linear(.init(from: SIMD2(0, 0), to: SIMD2(40, 0), offset: 10)))
        #expect(drawn.fills.count == 2)
        guard drawn.fills.count == 2 else { return }
        expect(drawn.fills[0], [SIMD2(0, 10), SIMD2(6, 10 - half), SIMD2(6, 10 + half)], "from")
        expect(drawn.fills[1], [SIMD2(40, 10), SIMD2(34, 10 + half), SIMD2(34, 10 - half)], "to")
        #expect(hasLine(drawn, SIMD2(6, 10), SIMD2(34, 10)))
        #expect(drawn.lines.count == 3)
    }

    @Test("A linear dimension shorter than its label and heads has them outside, with tails")
    func outside() {
        let drawn = draw(.linear(.init(from: SIMD2(0, 0), to: SIMD2(5, 0), offset: 10)))
        #expect(drawn.fills.count == 2)
        guard drawn.fills.count == 2 else { return }
        expect(drawn.fills[0], [SIMD2(0, 10), SIMD2(-6, 10 + half), SIMD2(-6, 10 - half)], "from")
        expect(drawn.fills[1], [SIMD2(5, 10), SIMD2(11, 10 - half), SIMD2(11, 10 + half)], "to")
        #expect(hasLine(drawn, SIMD2(0, 10), SIMD2(5, 10)))
        #expect(hasLine(drawn, SIMD2(-6, 10), SIMD2(-12, 10)))
        #expect(hasLine(drawn, SIMD2(11, 10), SIMD2(17, 10)))
    }

    // "40.00" is 5 characters, 5 * 0.556 * 3.5 = 9.73 wide, so the limit is 21.73.
    @Test("The limit is the label width plus two heads")
    func limit() {
        for (span, tipsBase) in [(21.7, -6.0), (21.8, 6.0)] {
            let drawn = draw(
                .linear(.init(from: SIMD2(0, 0), to: SIMD2(span, 0), offset: 0, label: "40.00")))
            #expect(abs((drawn.fills.first?.last?.x ?? 0) - tipsBase) < 1e-9, "span \(span)")
        }
    }

    @Test("A radius has one head on the leader, pointing at the centre")
    func radial() {
        let drawn = draw(.radial(.init(centre: SIMD2(0, 0), radius: 8, leaderAngle: 0)))
        #expect(drawn.fills.count == 1)
        expect(
            drawn.fills.first ?? [], [SIMD2(8, 0), SIMD2(14, -half), SIMD2(14, half)], "radius")
    }

    @Test("A diameter has two heads on the circle")
    func diameter() {
        let wide = draw(.diameter(.init(centre: SIMD2(0, 0), radius: 20, leaderAngle: 0)))
        #expect(wide.fills.map { $0[0] } == [SIMD2(-20, 0), SIMD2(20, 0)])
        #expect(hasLine(wide, SIMD2(-14, 0), SIMD2(14, 0)))
        let narrow = draw(.diameter(.init(centre: SIMD2(0, 0), radius: 3, leaderAngle: 0)))
        #expect(narrow.fills.map { $0[0] } == [SIMD2(-3, 0), SIMD2(3, 0)])
        #expect(narrow.fills.map { $0[1].x } == [-9, 9])
    }

    @Test("An angle has a tangent head at each end of its arc")
    func angular() {
        let drawn = draw(
            .angular(
                .init(
                    vertex: SIMD2(0, 0), ray1: SIMD2(1, 0), ray2: SIMD2(0, 1), arcRadius: 30)))
        #expect(drawn.fills.count == 2)
        guard drawn.fills.count == 2, let arc = drawn.arcs.first else { return }
        // Inside: the bases lie along the end tangents, and the arc stops short of the tips.
        expect(drawn.fills[0], [SIMD2(30, 0), SIMD2(30 + half, 6), SIMD2(30 - half, 6)], "start")
        expect(drawn.fills[1], [SIMD2(0, 30), SIMD2(6, 30 - half), SIMD2(6, 30 + half)], "end")
        let trim = atan(6.0 / 30) * 180 / .pi
        #expect(abs(arc.start - trim) < 1e-9)
        #expect(abs(arc.end - (90 - trim)) < 1e-9)
    }
}
