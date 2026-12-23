import Testing

@testable import OCCTSwift

/// A radius or a chamfer distance that is negative, NaN, infinite, or a constant 0 is refused.
///
/// `biTgteBlend` is the exception for the sign, which OCCT reads as the side to roll on.
///
///
/// The builders used to answer `true` for all of these, a NaN beside a good radius was ignored by
/// the build, and two free functions answered with a shape (#3613, Scripts/repro/3613/).
@Suite("Blend radius and distance refusals (#3613)")
struct BlendRadiusRefusalTests {
    /// Refused wherever a constant radius or a distance is asked for.
    static let notALength: [Double] = [-1, 0, .nan, .infinity, -.infinity]
    /// Refused at one point of a variable law too, where 0 is allowed.
    static let notAPoint: [Double] = [-1, .nan, .infinity, -.infinity]

    private func box() throws -> Shape {
        try #require(Shape.box(width: 10, height: 10, depth: 10))
    }

    @Test("addEdge refuses a bad radius and makes no contour")
    func addEdgeRadius() throws {
        let box = try box()
        let edge = box.edges()[0]
        for bad in Self.notALength {
            let builder = try #require(FilletBuilder(shape: box))
            #expect(builder.addEdge(edge, radius: bad) == false, "radius \(bad)")
            #expect(builder.contourCount == 0, "radius \(bad)")
        }
    }

    @Test("evolving addEdge refuses a bad end, and keeps a 0 at one end")
    func addEdgeEvolving() throws {
        let box = try box()
        let edge = box.edges()[0]
        for bad in Self.notAPoint {
            for (r1, r2) in [(bad, 2.0), (2.0, bad), (bad, bad)] {
                let builder = try #require(FilletBuilder(shape: box))
                #expect(builder.addEdge(edge, radius1: r1, radius2: r2) == false, "\(r1), \(r2)")
                #expect(builder.contourCount == 0, "\(r1), \(r2)")
            }
        }
        let flat = try #require(FilletBuilder(shape: box))
        #expect(flat.addEdge(edge, radius1: 0, radius2: 0) == false)
        for (r1, r2) in [(0.0, 2.0), (2.0, 0.0)] {
            let builder = try #require(FilletBuilder(shape: box))
            #expect(builder.addEdge(edge, radius1: r1, radius2: r2), "\(r1), \(r2)")
            #expect(builder.build() != nil, "\(r1), \(r2)")
        }
    }

    @Test("setRadius on an edge refuses a bad radius and keeps the one set")
    func setRadiusOnEdge() throws {
        let box = try box()
        let edge = box.edges()[0]
        for bad in Self.notALength {
            let builder = try #require(FilletBuilder(shape: box))
            try #require(builder.addEdge(edge, radius: 2))
            #expect(builder.setRadius(bad, contour: 1, edge: edge) == false, "radius \(bad)")
            #expect(builder.radius(contour: 1) == 2, "radius \(bad)")
        }
    }

    @Test("setRadius at a vertex refuses a bad radius, and keeps 0")
    func setRadiusAtVertex() throws {
        let box = try box()
        let edge = box.edges()[0]
        for bad in Self.notAPoint {
            let builder = try #require(FilletBuilder(shape: box))
            try #require(builder.addEdge(edge, radius: 2))
            let vertex = try #require(builder.firstVertex(contour: 1))
            #expect(builder.setRadius(bad, contour: 1, vertex: vertex) == false, "radius \(bad)")
        }
        let builder = try #require(FilletBuilder(shape: box))
        try #require(builder.addEdge(edge, radius: 2))
        let vertex = try #require(builder.firstVertex(contour: 1))
        #expect(builder.setRadius(0, contour: 1, vertex: vertex))
        #expect(builder.build() != nil)

        // With no other radius on the contour, that 0 is a constant 0: build() does not run it.
        builder.reset()
        builder.resetContour(1)
        #expect(builder.setRadius(0, contour: 1, vertex: vertex))
        #expect(builder.build() == nil)
        #expect(builder.faultyContourCount == 0)
    }

    @Test("setTwoRadii refuses a bad end, and keeps a 0 at one end")
    func setTwoRadii() throws {
        let box = try box()
        let edge = box.edges()[0]
        for bad in Self.notAPoint + [0] {
            let pairs = bad == 0 ? [(0.0, 0.0)] : [(bad, 2.0), (2.0, bad), (bad, bad)]
            for (r1, r2) in pairs {
                let builder = try #require(FilletBuilder(shape: box))
                try #require(builder.addEdge(edge, radius: 2))
                #expect(
                    builder.setTwoRadii(r1, r2, contour: 1, edgeInContour: 1) == false,
                    "\(r1), \(r2)")
            }
        }
        let builder = try #require(FilletBuilder(shape: box))
        try #require(builder.addEdge(edge, radius: 2))
        #expect(builder.setTwoRadii(0, 2, contour: 1, edgeInContour: 1))
        #expect(builder.build() != nil)
    }

    @Test("ChamferBuilder adds refuse a bad distance or angle")
    func chamferAdds() throws {
        let box = try box()
        let edge = box.edges()[0]
        let face = try #require(edge.adjacentFaces(in: box)?.first)
        for bad in Self.notALength {
            let builder = try #require(ChamferBuilder(shape: box))
            #expect(builder.addEdge(edge, distance: bad) == false, "\(bad)")
            #expect(
                builder.addEdge(edge, face: face, distance1: bad, distance2: 2) == false, "\(bad)")
            #expect(
                builder.addEdge(edge, face: face, distance1: 2, distance2: bad) == false, "\(bad)")
            #expect(builder.addEdge(edge, face: face, distance: bad, angle: 0.5) == false, "\(bad)")
            #expect(builder.addEdge(edge, face: face, distance: 2, angle: bad) == false, "\(bad)")
            #expect(builder.contourCount == 0, "\(bad)")
        }
    }

    @Test("ChamferBuilder setters refuse a bad distance or angle and keep the one set")
    func chamferSetters() throws {
        let box = try box()
        let edge = box.edges()[0]
        let face = try #require(edge.adjacentFaces(in: box)?.first)
        for bad in Self.notALength {
            let builder = try #require(ChamferBuilder(shape: box))
            try #require(builder.addEdge(edge, distance: 1))
            #expect(builder.setDistance(bad, contour: 1, face: face) == false, "\(bad)")
            #expect(builder.setDistances(bad, 2, contour: 1, face: face) == false, "\(bad)")
            #expect(builder.setDistances(2, bad, contour: 1, face: face) == false, "\(bad)")
            #expect(
                builder.setDistAngle(distance: bad, angle: 0.5, contour: 1, face: face) == false,
                "\(bad)")
            #expect(
                builder.setDistAngle(distance: 2, angle: bad, contour: 1, face: face) == false,
                "\(bad)")
            #expect(builder.getDistance(contour: 1) == 1, "\(bad)")
        }
    }

    @Test("BiTgte blend refuses 0, NaN and infinity, and keeps the sign")
    func biTgte() throws {
        let box = try box()
        for bad in [0, Double.nan, .infinity, -.infinity] {
            #expect(box.biTgteBlend(edgeIndices: [0], radius: bad) == nil, "\(bad)")
        }
        // The sign is OCCT's choice of side, so a negative radius still reaches it.
        #expect(box.biTgteBlend(edgeIndices: [0], radius: 1) != nil)
        #expect(box.biTgteBlend(edgeIndices: [0], radius: -1) != nil)
    }

    @Test("A 2D chamfer between two edges refuses a bad distance")
    func chamferTwoEdges() throws {
        let first = try #require(Wire.line(from: SIMD3(0, 0, 0), to: SIMD3(10, 0, 0)))
        let second = try #require(Wire.line(from: SIMD3(10, 0, 0), to: SIMD3(10, 10, 0)))
        let e1 = try #require(Shape.fromEdge(first.edges()[0]))
        let e2 = try #require(Shape.fromEdge(second.edges()[0]))
        for bad in Self.notALength {
            #expect(Shape.chamfer2dEdges(edge1: e1, edge2: e2, d1: bad, d2: 1) == nil, "\(bad)")
            #expect(Shape.chamfer2dEdges(edge1: e1, edge2: e2, d1: 1, d2: bad) == nil, "\(bad)")
        }
        #expect(Shape.chamfer2dEdges(edge1: e1, edge2: e2, d1: 1, d2: 1) != nil)
    }

    @Test("Filleting or chamfering every corner of a wire refuses a bad value")
    func wireAllCorners() throws {
        let rect = try #require(Wire.rectangle(width: 10, height: 10))
        for bad in Self.notALength {
            #expect(rect.filletedAll2D(radius: bad) == nil, "\(bad)")
            #expect(rect.chamferedAll2D(distance: bad) == nil, "\(bad)")
        }
    }
}
