import Foundation
import Testing

@testable import OCCTSwift

private typealias Curve = SketchElement.CurveKind

private let up = SIMD3<Double>(0, 0, 1)

private func profile(
    of curves: [Curve], origin: SIMD3<Double> = .zero, normal: SIMD3<Double> = up
) throws -> SketchProfile? {
    let box = try #require(Shape.box(width: 1, height: 1, depth: 1), "no box for the graph")
    let graph = try #require(BRepGraph(shape: box), "no graph")
    let ctx = ConstructionContext()
    let plane = ctx.add(.absolute(origin: origin, normal: normal))
    let sketch = Sketch(hostPlane: plane, elements: curves.map { SketchElement(curve: $0) })
    return sketch.buildExactProfile(in: ctx, graph: graph)
}

private func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> Curve {
    .line(from: SIMD2(x0, y0), to: SIMD2(x1, y1))
}

/// An arc drawn counter-clockwise from `from` to `to`, or the same arc drawn the other way.
private func arc(
    _ x: Double, _ y: Double, _ r: Double, _ from: Double, _ to: Double, clockwise: Bool = false
) -> Curve {
    .arc(
        center: SIMD2(x, y), radius: r,
        startAngle: clockwise ? to : from, endAngle: clockwise ? from : to)
}

private func square(_ x: Double, _ y: Double, _ side: Double) -> Curve {
    .polyline([
        SIMD2(x, y), SIMD2(x + side, y), SIMD2(x + side, y + side), SIMD2(x, y + side), SIMD2(x, y),
    ])
}

/// The 100 x 60 plate's outline with corner radius 8.
///
/// Bit `i` of `clockwise` draws corner `i` clockwise.
private func roundedOutline(clockwise: Int) -> [Curve] {
    func cw(_ i: Int) -> Bool { clockwise & (1 << i) != 0 }
    return [
        line(8, 0, 92, 0),
        arc(92, 8, 8, 1.5 * .pi, 2 * .pi, clockwise: cw(0)),
        line(100, 8, 100, 52),
        arc(92, 52, 8, 0, 0.5 * .pi, clockwise: cw(1)),
        line(92, 60, 8, 60),
        arc(8, 52, 8, 0.5 * .pi, .pi, clockwise: cw(2)),
        line(0, 52, 0, 8),
        arc(8, 8, 8, .pi, 1.5 * .pi, clockwise: cw(3)),
    ]
}

@Suite("Sketch exact profiles")
struct SketchExactProfileTests {
    @Test("A line and a semicircle make a wire of two edges")
    func dShape() throws {
        let d = try #require(
            try profile(of: [line(0, 0, 10, 0), arc(5, 0, 5, 0, .pi)]), "no profile")
        #expect(d.holes.isEmpty)
        #expect(d.outer.orderedEdgeCount == 2)
        #expect(d.outer.edges().map(\.curveType.rawValue).sorted() == [0, 1])
        let length = try #require(d.outer.length, "no length")
        #expect(abs(length - (10 + 5 * .pi)) < 1e-9, "length \(length)")

        let solid = try #require(d.face()?.extruded(by: 3 * up), "no solid")
        let volume = try #require(solid.volume, "no volume")
        #expect(abs(volume - 3 * 12.5 * .pi) < 1e-9, "volume \(volume)")
    }

    @Test("A rounded plate with a round hole extrudes to its exact volume, however it is drawn")
    func roundedPlate() throws {
        let area = 100.0 * 60 - (4 - .pi) * 64 - .pi * 100
        let circle: [Curve] = [.circle(center: SIMD2(50, 30), radius: 10)]
        let halves = { (clockwise: Bool) -> [Curve] in
            [
                arc(50, 30, 10, 0, .pi, clockwise: clockwise),
                arc(50, 30, 10, .pi, 2 * .pi, clockwise: clockwise),
            ]
        }
        // Every way of drawing the four corners with a circle for the hole, then the hole itself
        // as two half turns drawn each way. The third member counts the cylindrical faces.
        var cases: [(Int, [Curve], Int)] = (0..<16).map { ($0, circle, 5) }
        cases += [(0, halves(false), 6), (0b0101, halves(true), 6)]

        for (clockwise, hole, cylinders) in cases {
            let label: Comment = "corners \(clockwise), hole of \(hole.count) element(s)"
            let plate = try #require(
                try profile(of: roundedOutline(clockwise: clockwise) + hole), label)
            #expect(plate.holes.count == 1, label)
            #expect(plate.outer.orderedEdgeCount == 8, label)

            let solid = try #require(plate.face()?.extruded(by: 5 * up), label)
            #expect(solid.isValid, label)
            let volume = try #require(solid.volume, label)
            #expect(abs(volume - 5 * area) < 1e-6, "volume \(volume), \(label)")
            let kinds = solid.faces().map(\.surfaceType)
            #expect(kinds.filter { $0 == .cylinder }.count == cylinders, label)
            #expect(kinds.filter { $0 == .plane }.count == 6, label)
        }
    }

    @Test("An arc drawn clockwise stays the arc it names, not the rest of its circle")
    func clockwiseArc() throws {
        // Sectors of radius 5: a quarter turn clockwise from +y to +x, and three quarters clockwise
        // from +x round to +y.
        let cases: [(Curve, [Curve], Double)] = [
            (
                .arc(center: .zero, radius: 5, startAngle: 0.5 * .pi, endAngle: 0),
                [line(5, 0, 0, 0), line(0, 0, 0, 5)], 0.25
            ),
            (
                .arc(center: .zero, radius: 5, startAngle: 0, endAngle: -1.5 * .pi),
                [line(0, 5, 0, 0), line(0, 0, 5, 0)], 0.75
            ),
        ]
        for (curve, sides, turns) in cases {
            let sector = try #require(try profile(of: [curve] + sides), "no profile, \(turns)")
            let edge = try #require(
                sector.outer.edges().first { $0.curveType == .circle }, "no arc, \(turns)")
            #expect(abs(edge.length - turns * 10 * .pi) < 1e-9, "arc length \(edge.length)")
            let face = try #require(sector.face()?.faces().first, "no face, \(turns)")
            #expect(abs(face.area() - turns * 25 * .pi) < 1e-9, "area \(face.area())")
        }
    }

    @Test("An arc the finished loop runs clockwise along is the same arc")
    func clockwiseInTheLoop() throws {
        // Loops are re-wound before the edges are built, so only two kinds of arc are built
        // clockwise: a concave one in the outer boundary, and a convex one in a hole.
        let bitten = [
            line(5, 0, 20, 0), line(20, 0, 20, 20), line(20, 20, 0, 20), line(0, 20, 0, 5),
        ]
        let plate = square(0, 0, 40)
        let slot = [
            line(10, 7, 20, 7), line(20, 13, 10, 13),
        ]
        for clockwise in [false, true] {
            let bite = arc(0, 0, 5, 0, 0.5 * .pi, clockwise: clockwise)
            let notched = try #require(
                try profile(of: bitten + [bite]), "no notch, clockwise \(clockwise)")
            let notch = try #require(notched.face()?.faces().first, "no face")
            #expect(abs(notch.area() - (400 - 6.25 * .pi)) < 1e-9, "area \(notch.area())")

            let ends = [
                arc(20, 10, 3, -0.5 * .pi, 0.5 * .pi, clockwise: clockwise),
                arc(10, 10, 3, 0.5 * .pi, 1.5 * .pi, clockwise: clockwise),
            ]
            let slotted = try #require(
                try profile(of: [plate] + slot + ends), "no slot, clockwise \(clockwise)")
            let face = try #require(slotted.face()?.faces().first, "no face")
            #expect(abs(face.area() - (1600 - 60 - 9 * .pi)) < 1e-9, "area \(face.area())")
        }
    }

    @Test("Elements may be listed in any order and drawn from either end")
    func anyOrder() throws {
        let shuffled = [
            line(10, 10, 0, 10), line(0, 0, 10, 0), line(0, 0, 0, 10), line(10, 10, 10, 0),
        ]
        let p = try #require(try profile(of: shuffled), "no profile")
        #expect(p.outer.orderedEdgeCount == 4)
        let face = try #require(p.face()?.faces().first, "no face")
        #expect(abs(face.area() - 100) < 1e-9, "area \(face.area())")
    }

    @Test("Holes are sorted from the outer loop and wound against it, on any plane")
    func loopsAndWinding() throws {
        let normal = SIMD3<Double>(1, 1, 1) / 3.0.squareRoot()
        let origin = SIMD3<Double>(100, -20, 7)
        // The outer boundary is listed between its two holes and drawn clockwise.
        let curves: [Curve] = [
            square(2, 2, 4),
            .polyline([
                SIMD2(0, 0), SIMD2(0, 20), SIMD2(20, 20), SIMD2(20, 0), SIMD2(0, 0),
            ]),
            .circle(center: SIMD2(13, 13), radius: 3),
        ]
        let p = try #require(
            try profile(of: curves, origin: origin, normal: normal), "no profile")
        #expect(p.holes.count == 2)

        // A face made from one wire has the normal that the wire runs counter-clockwise about.
        let outerNormal = try #require(
            Shape.face(from: p.outer)?.faces().first?.normal, "no outer normal")
        #expect(vectorDistance(outerNormal, normal) < 1e-9, "outer \(outerNormal)")
        for hole in p.holes {
            let holeNormal = try #require(
                Shape.face(from: hole)?.faces().first?.normal, "no hole normal")
            #expect(vectorDistance(holeNormal, -normal) < 1e-9, "hole \(holeNormal)")
        }

        let face = try #require(p.face()?.faces().first, "no face")
        let faceNormal = try #require(face.normal, "no face normal")
        #expect(vectorDistance(faceNormal, normal) < 1e-9, "face \(faceNormal)")
        let area = 400 - 16 - 9 * Double.pi
        #expect(abs(face.area() - area) < 1e-9, "area \(face.area())")
        for edge in p.outer.edges() {
            let ends = edge.endpoints
            #expect(abs(dotProduct(ends.start - origin, normal)) < 1e-9)
            #expect(abs(dotProduct(ends.end - origin, normal)) < 1e-9)
        }
    }

    @Test("A loop of arcs is wound by the area it encloses, not by its chords")
    func lune() throws {
        // A crescent between the right half of a circle of radius 5 and an arc of radius 13 through
        // the same two points. Both arcs subtend the chord on the y axis, so the chords alone
        // enclose nothing.
        let half = atan2(5.0, 12.0)
        let area = 12.5 * .pi - (169 * half - 60)
        for clockwise in [false, true] {
            let p = try #require(
                try profile(of: [
                    arc(0, 0, 5, -0.5 * .pi, 0.5 * .pi, clockwise: clockwise),
                    arc(-12, 0, 13, -half, half, clockwise: clockwise),
                ]), "no profile, clockwise \(clockwise)")
            let outerNormal = try #require(
                Shape.face(from: p.outer)?.faces().first?.normal, "no outer normal")
            #expect(vectorDistance(outerNormal, up) < 1e-9, "outer \(outerNormal)")
            let face = try #require(p.face()?.faces().first, "no face")
            #expect(abs(face.area() - area) < 1e-9, "area \(face.area())")
        }
    }

    @Test("Construction elements are left out")
    func construction() throws {
        let box = try #require(Shape.box(width: 1, height: 1, depth: 1), "no box")
        let graph = try #require(BRepGraph(shape: box), "no graph")
        let ctx = ConstructionContext()
        let plane = ctx.add(.absolute(origin: .zero, normal: up))
        var sketch = Sketch(hostPlane: plane)
        sketch.add(SketchElement(curve: square(0, 0, 10)))
        sketch.add(SketchElement(curve: line(0, 0, 10, 10), isConstruction: true))
        sketch.add(
            SketchElement(curve: .circle(center: SIMD2(5, 5), radius: 2), isConstruction: true))
        let p = try #require(sketch.buildExactProfile(in: ctx, graph: graph), "no profile")
        #expect(p.holes.isEmpty)
        #expect(p.outer.orderedEdgeCount == 4)

        sketch.elements.removeAll { !$0.isConstruction }
        #expect(sketch.buildExactProfile(in: ctx, graph: graph) == nil)
    }

    @Test("An unresolvable host plane gives no profile")
    func brokenPlane() throws {
        let box = try #require(Shape.box(width: 1, height: 1, depth: 1), "no box")
        let graph = try #require(BRepGraph(shape: box), "no graph")
        let ctx = ConstructionContext()
        let plane = ctx.add(
            .offsetFromFace(
                face: .createdBy(operationName: "NeverHappened", kind: .face), distance: 5))
        let sketch = Sketch(hostPlane: plane, elements: [SketchElement(curve: square(0, 0, 1))])
        #expect(sketch.buildExactProfile(in: ctx, graph: graph) == nil)
    }

    @Test("Ends within 1e-7 join, and a wider gap is refused rather than bridged")
    func gaps() throws {
        func triangle(gap: Double) -> [Curve] {
            [line(0, 0, 10, 0), line(10, 0, 0, 10), line(0, 10, 0, gap)]
        }
        #expect(try profile(of: triangle(gap: 5e-8)) != nil)
        #expect(try profile(of: triangle(gap: 1e-6)) == nil)
    }

    @Test("Loops that do not make one planar face are refused")
    func badLoops() throws {
        let outer = square(0, 0, 20)
        func circle(_ x: Double, _ y: Double, _ r: Double) -> Curve {
            .circle(center: SIMD2(x, y), radius: r)
        }
        // The control: the same outer loop with a hole that does lie inside it.
        #expect(try profile(of: [outer, circle(10, 10, 3)]) != nil)

        let cases: [(String, [Curve])] = [
            ("open chain", [line(0, 0, 10, 0), line(10, 0, 10, 10)]),
            ("branch", [square(0, 0, 10), line(0, 0, 10, 10)]),
            ("two loops sharing a corner", [square(0, 0, 10), square(10, 10, 5)]),
            ("loop outside the outer", [outer, circle(40, 10, 3)]),
            ("loop inside a hole", [outer, circle(10, 10, 6), circle(10, 10, 2)]),
            ("hole crossing the outer", [outer, circle(20, 10, 3)]),
            ("hole touching the outer", [outer, circle(17, 10, 3)]),
            ("overlapping holes", [outer, circle(8, 10, 3), circle(12, 10, 3)]),
            (
                "self-crossing loop",
                [.polyline([SIMD2(0, 0), SIMD2(10, 10), SIMD2(10, 0), SIMD2(0, 4), SIMD2(0, 0)])]
            ),
            ("outer loop enclosing nothing", [line(0, 0, 10, 0), line(10, 0, 0, 0)]),
            // `Shape.isValid` accepts the face this one makes, with nothing removed.
            (
                "hole enclosing nothing",
                [outer, arc(10, 10, 4, 0, .pi), arc(10, 10, 4, 0, .pi, clockwise: true)]
            ),
        ]
        for (name, curves) in cases {
            #expect(try profile(of: curves) == nil, "\(name)")
        }
    }

    @Test("Elements with no size, no finite value or more than a full turn are refused")
    func badElements() throws {
        let outer = square(0, 0, 20)
        let cases: [(String, Curve)] = [
            ("zero-length line", line(5, 5, 5, 5)),
            ("one-point polyline", .polyline([SIMD2(5, 5), SIMD2(5, 5)])),
            ("empty polyline", .polyline([])),
            ("zero radius", .circle(center: SIMD2(5, 5), radius: 0)),
            ("negative radius", .circle(center: SIMD2(5, 5), radius: -2)),
            ("no sweep", arc(5, 5, 2, 1, 1)),
            // If it were let through, it would be the whole circle: a hole in the square.
            ("over a full turn", arc(5, 5, 2, 0, 7)),
            ("NaN", line(.nan, 0, 1, 1)),
            ("infinite radius", .circle(center: SIMD2(5, 5), radius: .infinity)),
            ("infinite angle", arc(5, 5, 2, 0, .infinity)),
        ]
        #expect(try profile(of: [outer]) != nil)
        for (name, curve) in cases {
            #expect(try profile(of: [outer, curve]) == nil, "\(name)")
        }
    }

    @Test("An arc too small for OCCT to trim is refused, not read as its whole circle")
    func tinyArc() {
        // At radius 1000 both sweeps are longer than 1e-7, so only the angle tells them apart.
        // `Curve2D.arcOfCircle` builds the whole circle, 6283 long, for the smaller one.
        let below = Curve.arc(center: .zero, radius: 1000, startAngle: 1, endAngle: 1 + 5e-10)
        let above = Curve.arc(center: .zero, radius: 1000, startAngle: 1, endAngle: 1 + 2e-9)
        #expect(ProfileSegment.segments(of: below) == nil)
        #expect(ProfileSegment.segments(of: above)?.count == 1)
    }

    @Test("A full-turn arc is a circle, either way round")
    func fullTurnArc() throws {
        for clockwise in [false, true] {
            let p = try #require(
                try profile(of: [arc(0, 0, 4, 0.5, 0.5 + 2 * .pi, clockwise: clockwise)]),
                "no profile, clockwise \(clockwise)")
            #expect(p.outer.orderedEdgeCount == 1)
            let face = try #require(p.face()?.faces().first, "no face")
            #expect(abs(face.area() - 16 * .pi) < 1e-9, "area \(face.area())")
        }
    }

    @Test("A repeated polyline point adds no edge")
    func repeatedPoint() throws {
        let p = try #require(
            try profile(of: [
                .polyline([
                    SIMD2(0, 0), SIMD2(10, 0), SIMD2(10, 0), SIMD2(0, 10), SIMD2(0, 0),
                ])
            ]), "no profile")
        #expect(p.outer.orderedEdgeCount == 3)
    }
}
