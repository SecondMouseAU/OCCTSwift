import Testing

@testable import OCCTSwift

// #3746: the Frenet frame of one spine edge turns at once where its curvature vector does, and the
// surface OCCT approximates across the turn is narrowed: a circle swept along such an edge enclosed
// less than pi r^2 times the length, with no error. The same curve as one edge per piece is right,
// which is how the bridge now hands it to `BRepOffsetAPI_MakePipeShell`.
@Suite("pipeShell along an edge whose Frenet frame jumps")
struct PipeShellFrameJumpTests {
    // The three poles of one quadratic piece.
    private typealias Piece = [SIMD3<Double>]

    private func spine(_ pieces: [Piece]) throws -> Wire {
        let count: Int = pieces.count
        var poles: [SIMD3<Double>] = [pieces[0][0]]
        for piece in pieces {
            poles.append(piece[1])
            poles.append(piece[2])
        }
        let knots: [Double] = (0...count).map { Double($0) }
        var multiplicities = [Int32](repeating: 2, count: count + 1)
        multiplicities[0] = 3
        multiplicities[count] = 3
        let curve = try #require(
            Curve3D.bspline(
                poles: poles, knots: knots, multiplicities: multiplicities, degree: 2))
        let edge = try #require(Shape.edgeFromCurve(curve))
        let wire = try #require(Shape.wireFromEdges([edge]))
        return try #require(Wire(wire))
    }

    // Midpoint rule over every quadratic piece.
    private func length(_ pieces: [Piece]) -> Double {
        var total = 0.0
        for p in pieces {
            let first: SIMD3<Double> = p[1] - p[0]
            let second: SIMD3<Double> = p[2] - p[1]
            for i in 0..<2000 {
                let t: Double = (Double(i) + 0.5) / 2000
                let d: SIMD3<Double> = first * (2 * (1 - t)) + second * (2 * t)
                total += vectorLength(d) / 2000
            }
        }
        return total
    }

    private func straight(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Piece { [a, (a + b) / 2, b] }

    // A bend met by a straight piece, an inflection at a knot, and a closed rounded rectangle.
    private func planarSpines() -> [[Piece]] {
        let rectangle: [Piece] = [
            straight(SIMD3(5, 0, 0), SIMD3(25, 0, 0)),
            [SIMD3(25, 0, 0), SIMD3(30, 0, 0), SIMD3(30, 5, 0)],
            straight(SIMD3(30, 5, 0), SIMD3(30, 15, 0)),
            [SIMD3(30, 15, 0), SIMD3(30, 20, 0), SIMD3(25, 20, 0)],
            straight(SIMD3(25, 20, 0), SIMD3(5, 20, 0)),
            [SIMD3(5, 20, 0), SIMD3(0, 20, 0), SIMD3(0, 15, 0)],
            straight(SIMD3(0, 15, 0), SIMD3(0, 5, 0)),
            [SIMD3(0, 5, 0), SIMD3(0, 0, 0), SIMD3(5, 0, 0)],
        ]
        let bend: [Piece] = [
            straight(SIMD3(0, 0, 0), SIMD3(10, 0, 0)),
            [SIMD3(10, 0, 0), SIMD3(15, 0, 0), SIMD3(15, 5, 0)],
        ]
        let inflection: [Piece] = [
            [SIMD3(0, 0, 0), SIMD3(10, 0, 0), SIMD3(10, 10, 0)],
            [SIMD3(10, 10, 0), SIMD3(10, 20, 0), SIMD3(20, 20, 0)],
        ]
        return [bend, inflection, rectangle]
    }

    private func circle(on pieces: [Piece]) throws -> Wire {
        try #require(
            Wire.circle(
                origin: pieces[0][0], normal: normalizedVector(pieces[0][1] - pieces[0][0]),
                radius: 1))
    }

    @Test("a circle swept along one edge encloses its area times the length")
    func planarVolume() throws {
        for pieces in planarSpines() {
            let solid = try #require(
                Shape.pipeShell(
                    spine: try spine(pieces), profile: try circle(on: pieces), mode: .frenet))
            let volume = try #require(solid.volume)
            #expect(abs(volume / (.pi * length(pieces)) - 1) < 1e-4)
        }
    }

    // The issue's line on a cylinder of radius 10: five quadratics in (angle, z), one pcurve.
    @Test("a line on a cylinder whose pitch changes, as one edge")
    func cylinderLine() throws {
        let turn = 2 * Double.pi
        let total = 8 * turn
        let half = Double.pi / 4
        let slow = 2.0012 / turn
        let fast = 332.0 / turn
        let spans: [(Double, Double, Double, Double)] = [
            (0, turn - half, slow, slow), (turn - half, turn + half, slow, fast),
            (turn + half, total - turn - half, fast, fast),
            (total - turn - half, total - turn + half, fast, slow),
            (total - turn + half, total, slow, slow),
        ]
        var z = 0.0
        var poles: [SIMD2<Double>] = [SIMD2<Double>(0, 0)]
        var knots: [Double] = [0]
        // The same pieces with the angle unrolled to arc length on the cylinder, to measure them.
        var unrolled: [Piece] = []
        for s in spans {
            let span: Double = s.1 - s.0
            let rise: Double = (s.2 + s.3) / 2 * span
            let end: Double = z + rise
            let middle = SIMD2<Double>(s.0 + span / 2, z + s.2 * span / 2)
            let last = SIMD2<Double>(s.1, end)
            poles.append(middle)
            poles.append(last)
            knots.append(s.1)
            unrolled.append([
                SIMD3<Double>(10 * s.0, z, 0), SIMD3<Double>(10 * middle.x, middle.y, 0),
                SIMD3<Double>(10 * s.1, end, 0),
            ])
            z = end
        }
        let arc: Double = length(unrolled)
        let multiplicities: [Int32] = [3, 2, 2, 2, 2, 3]
        let pcurve = try #require(
            Curve2D.bspline(
                poles: poles, knots: knots, multiplicities: multiplicities, degree: 2))
        let surface = try #require(Surface.cylindricalSurface(radius: 10))
        let edge = try #require(Shape.edgeOnSurface(pcurve: pcurve, surface: surface))
        #expect(edge.buildCurves3d(tolerance: 1e-7))
        let joined = try #require(Shape.wireFromEdges([edge]))
        let spine = try #require(Wire(joined))
        let section = try #require(
            Wire.circle(
                origin: SIMD3(10, 0, 0), normal: normalizedVector(SIMD3(0, 10, slow)), radius: 1))

        let solid = try #require(Shape.pipeShell(spine: spine, profile: section, mode: .frenet))
        #expect(solid.isValid)
        let volume = try #require(solid.volume)
        #expect(abs(volume / (.pi * arc) - 1) < 1e-5)

        // Two sections, one at each end of the spine, take the same path.
        let twice = try #require(
            Shape.pipeShellMultiSection(spine: spine, profiles: [section], mode: .frenet))
        let again = try #require(twice.volume)
        #expect(abs(again / (.pi * arc) - 1) < 1e-5)
    }

    @Test("the builder gives the same solid")
    func builder() throws {
        for pieces in planarSpines() {
            let wire = try spine(pieces)
            let path = try #require(Shape.fromWire(wire))
            let sweep = try #require(PipeShellBuilder(spine: path))
            sweep.setFrenet()
            let section = try circle(on: pieces)
            sweep.add(profile: try #require(Shape.fromWire(section)))
            #expect(sweep.build())
            #expect(sweep.makeSolid())
            let volume = try #require(sweep.shape?.volume)
            #expect(abs(volume / (.pi * length(pieces)) - 1) < 1e-4)
        }
    }

    // The bent edge walked backwards, after a straight edge that is left whole.
    @Test("a reversed edge in a longer spine is cut in the order the wire walks it")
    func reversedEdgeInAWire() throws {
        let lead = try #require(Wire.line(from: SIMD3(-10, 0, 0), to: .zero))
        let curve = try #require(
            Curve3D.bspline(
                poles: [
                    SIMD3(15, 5, 0), SIMD3(15, 0, 0), SIMD3(10, 0, 0), SIMD3(5, 0, 0), .zero,
                ],
                knots: [0, 1, 2], multiplicities: [3, 2, 3], degree: 2))
        let forward = try #require(Shape.edgeFromCurve(curve))
        let edges = [
            try #require(Shape.fromWire(lead)?.subShapes(ofType: .edge).first),
            try #require(forward.reversed),
        ]
        let joined = try #require(Shape.wireFromEdges(edges))
        let path = try #require(Wire(joined))
        let section = try #require(
            Wire.circle(origin: SIMD3(-10, 0, 0), normal: SIMD3(1, 0, 0), radius: 1))
        let solid = try #require(Shape.pipeShell(spine: path, profile: section, mode: .frenet))
        let volume = try #require(solid.volume)
        let arc = 10 + (try #require(Edge(forward)).length)
        #expect(abs(volume / (.pi * arc) - 1) < 1e-4)
    }

    // Corrected Frenet carries its own angle across the jump and keeps the edge whole.
    @Test("corrected Frenet keeps one face for one edge")
    func correctedFrenetUnchanged() throws {
        let pieces = planarSpines()[1]
        let shell = try #require(
            Shape.pipeShell(
                spine: try spine(pieces), profile: try circle(on: pieces), mode: .correctedFrenet,
                solid: false))
        #expect(shell.subShapeCount(ofType: .face) == 1)
    }
}
