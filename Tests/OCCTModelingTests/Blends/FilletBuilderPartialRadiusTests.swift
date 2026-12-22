import Testing

@testable import OCCTSwift

/// #3604: a contour needs a radius somewhere on it, not on every edge.
///
/// OCCT carries one radius along the whole contour, so a tangent chain given one radius builds what
/// the same request builds without the builder. The guard #3367 added asked for a radius on every
/// edge and answered nil.
///
/// The same per-edge test hid two writes that land nowhere sensible: a radius given to an edge, or
/// at a vertex, that the contour does not hold.
@Suite("FilletBuilder radius on part of a contour")
struct FilletBuilderPartialRadiusTests {

    /// A 10 box with its upright edges filleted at 2, and one edge of its top rim, which is a closed
    /// chain of eight tangent edges. `filleted` is the same fillet made without the builder.
    private func roundedBox() throws -> (shape: Shape, rim: Edge, filleted: Shape) {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let upright = box.edges().filter {
            let ends = $0.endpoints
            return abs(ends.start.x - ends.end.x) < 1e-9 && abs(ends.start.y - ends.end.y) < 1e-9
        }
        try #require(upright.count == 4)
        let shape = try #require(box.filleted(edges: upright, radius: 2))
        let top = try #require(shape.edges().map { $0.endpoints.start.z }.max())
        let rim = try #require(
            shape.edges().first {
                abs($0.endpoints.start.z - top) < 1e-9 && abs($0.endpoints.end.z - top) < 1e-9
            })
        return (shape, rim, try #require(shape.filleted(edges: [rim], radius: 1)))
    }

    /// Fails unless `built` is a valid solid with the volume of `wanted`.
    private func expectSame(_ built: Shape?, _ wanted: Shape, _ what: String) {
        guard let built, let volume = built.volume, let expected = wanted.volume else {
            Issue.record("\(what): no solid")
            return
        }
        #expect(built.isValid, "\(what)")
        #expect(abs(volume - expected) < 1e-6, "\(what): \(volume) against \(expected)")
    }

    @Test("a chain given one radius builds what filleted(edges:radius:) builds, every time")
    func chainGivenOneRadius() throws {
        let (shape, rim, filleted) = try roundedBox()
        let builder = try #require(FilletBuilder(shape: shape))
        try #require(builder.addEdge(rim, radius: 1))
        try #require(builder.edgeCount(contour: 1) == 8)
        expectSame(builder.build(), filleted, "first build")
        expectSame(builder.build(), filleted, "second build")
    }

    @Test("a cleared contour builds once one edge, or one vertex, has a radius again")
    func clearedContourGivenOneRadius() throws {
        let (shape, rim, filleted) = try roundedBox()
        let builder = try #require(FilletBuilder(shape: shape))
        try #require(builder.addEdge(rim, radius: 1))
        builder.resetContour(1)
        #expect(builder.build() == nil, "a contour with no radius")
        try #require(builder.setRadius(1, contour: 1, edge: rim))
        expectSame(builder.build(), filleted, "one edge of the chain")

        builder.reset()
        builder.resetContour(1)
        let onChain = try #require(builder.firstVertex(contour: 1))
        try #require(builder.setRadius(1, contour: 1, vertex: onChain))
        expectSame(builder.build(), filleted, "one vertex of the chain")

        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let single = try #require(FilletBuilder(shape: box))
        try #require(single.addEdge(try #require(box.edges().first), radius: 2))
        let wanted = try #require(single.build())
        single.reset()
        single.resetContour(1)
        let vertex = try #require(single.firstVertex(contour: 1))
        try #require(single.setRadius(2, contour: 1, vertex: vertex))
        expectSame(single.build(), wanted, "one vertex of a single edge")
    }

    // `faultyContourCount` is 1 once OCCT has been asked and declined, so 0 says it was not asked.
    @Test("a radius of zero or less is refused without running, and the contour takes another")
    func nonPositiveRadius() throws {
        let (shape, rim, filleted) = try roundedBox()
        for radius in [0.0, -1.0] {
            let builder = try #require(FilletBuilder(shape: shape))
            try #require(builder.addEdge(rim, radius: radius))
            #expect(builder.build() == nil, "radius \(radius)")
            #expect(builder.faultyContourCount == 0, "radius \(radius) reached OCCT")
            try #require(builder.setRadius(1, contour: 1, edge: rim))
            expectSame(builder.build(), filleted, "after radius \(radius)")
        }
    }

    @Test("setRadius refuses an edge the contour does not hold, and changes nothing")
    func edgeNotOnContour() throws {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let edges = box.edges()
        let builder = try #require(FilletBuilder(shape: box))
        try #require(builder.addEdge(edges[0], radius: 1))
        for (index, edge) in edges.enumerated().dropFirst() {
            #expect(!builder.setRadius(3, contour: 1, edge: edge), "edge \(index)")
        }
        let plain = try #require(FilletBuilder(shape: box))
        try #require(plain.addEdge(edges[0], radius: 1))
        expectSame(builder.build(), try #require(plain.build()), "box edge")

        // On a chain, the eight edges it holds are taken and no other.
        let (shape, rim, filleted) = try roundedBox()
        let chain = try #require(FilletBuilder(shape: shape))
        try #require(chain.addEdge(rim, radius: 1))
        #expect(shape.edges().filter { chain.setRadius(1, contour: 1, edge: $0) }.count == 8)
        expectSame(chain.build(), filleted, "chain")
    }

    @Test("setRadius refuses a vertex that is not on the contour, and changes nothing")
    func vertexNotOnContour() throws {
        let other = try #require(Shape.box(width: 3, height: 3, depth: 3))
        let stranger = try #require(other.subShapes(ofType: .vertex).first)

        // Of the eight vertices of a box, a contour of one edge holds two.
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let edge = try #require(box.edges().first)
        let builder = try #require(FilletBuilder(shape: box))
        try #require(builder.addEdge(edge, radius: 1))
        #expect(!builder.setRadius(3, contour: 1, vertex: stranger))
        let taken = box.subShapes(ofType: .vertex).filter {
            builder.setRadius(2, contour: 1, vertex: $0)
        }
        #expect(taken.count == 2)
        let wider = try #require(FilletBuilder(shape: box))
        try #require(wider.addEdge(edge, radius: 2))
        expectSame(builder.build(), try #require(wider.build()), "box edge")

        // On a chain the radius went to abscissa -1 and changed the solid without saying so.
        let (shape, rim, filleted) = try roundedBox()
        let chain = try #require(FilletBuilder(shape: shape))
        try #require(chain.addEdge(rim, radius: 1))
        #expect(!chain.setRadius(3, contour: 1, vertex: stranger))
        expectSame(chain.build(), filleted, "chain")
    }
}
