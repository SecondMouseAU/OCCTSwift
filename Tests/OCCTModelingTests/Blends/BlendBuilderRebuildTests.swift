import Testing

@testable import OCCTSwift

/// Regression for #3588: `FilletBuilder` and `ChamferBuilder` kept one OCCT maker and called
/// `Build()`, `Reset()` and setters on it again.
///
/// Measured on the pinned kernel (`Scripts/repro/3588/probe-output.txt`): a second `Build()` of 9 to
/// 12 box edges segfaults, with fewer edges it returns the box, a radius changed after a build is
/// ignored, a contour added after a corner blend is invisible, and `Remove()` of an edge in no
/// contour, `Reset()` after `ResetContour()` and a vertex radius after a build all segfault.
///
/// Every test compares a reused builder with a new builder given the same calls.

/// A 20 mm box, and the blends of it that a new builder makes.
private enum Cube {
    static func shape() throws -> Shape {
        try #require(Shape.box(width: 20, height: 20, depth: 20))
    }

    static func filletBuilder(_ box: Shape, edges: [Edge], radius: Double = 2) throws
        -> FilletBuilder
    {
        let builder = try #require(FilletBuilder(shape: box))
        for edge in edges {
            try #require(builder.addEdge(edge, radius: radius))
        }
        return builder
    }

    static func chamferBuilder(_ box: Shape, edges: [Edge], distance: Double = 2) throws
        -> ChamferBuilder
    {
        let builder = try #require(ChamferBuilder(shape: box))
        for edge in edges {
            try #require(builder.addEdge(edge, distance: distance))
        }
        return builder
    }

    static func firstEdges(_ box: Shape, _ count: Int) throws -> [Edge] {
        let edges = Array(box.edges().prefix(count))
        try #require(edges.count == count)
        return edges
    }

    /// The three edges at one corner, which a blend joins with a corner patch, and an edge that
    /// shares no vertex with them.
    static func cornerEdges(_ box: Shape) throws -> (corner: [Edge], apart: Edge) {
        let edges = box.edges()
        let origin = try #require(edges.first).endpoints.start
        func near(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Bool {
            abs(a.x - b.x) + abs(a.y - b.y) + abs(a.z - b.z) < 1e-6
        }
        let corner = edges.filter {
            near($0.endpoints.start, origin) || near($0.endpoints.end, origin)
        }
        try #require(corner.count == 3)
        let used = corner.flatMap { [$0.endpoints.start, $0.endpoints.end] }
        let apart = try #require(
            edges.first { edge in
                !used.contains {
                    near($0, edge.endpoints.start) || near($0, edge.endpoints.end)
                }
            })
        return (corner, apart)
    }

    /// Requires `got` to be a valid solid with the faces and volume of `want`, which must itself
    /// differ from the plain box, so that a blend that did nothing cannot pass.
    static func expectSame(_ got: Shape?, _ want: Shape?, _ label: String) throws {
        let want = try #require(want, "\(label): the new builder did not build")
        let wantVolume = try #require(want.volume)
        #expect(abs(wantVolume - 8000) > 1, "\(label): the expected blend did nothing")
        let got = try #require(got, "\(label): no result")
        #expect(got.isValid, "\(label)")
        #expect(got.faces().count == want.faces().count, "\(label)")
        let gotVolume = try #require(got.volume)
        #expect(abs(gotVolume - wantVolume) < 1e-6, "\(label): \(gotVolume) against \(wantVolume)")
    }
}

/// Alone in its own suite: without the fix these end the test process.
@Suite("Blend builders survive the calls that reused makers crash on")
struct BlendBuilderReusedMakerCrashTests {

    @Test("a fillet of nine or twelve edges builds the same solid twice")
    func filletManyEdges() throws {
        let box = try Cube.shape()
        for count in [9, 12] {
            let builder = try Cube.filletBuilder(box, edges: Cube.firstEdges(box, count))
            let first = try #require(builder.build(), "\(count) edges")
            try Cube.expectSame(builder.build(), first, "\(count) edges")
        }
    }

    @Test("a chamfer of nine or twelve edges builds the same solid twice")
    func chamferManyEdges() throws {
        let box = try Cube.shape()
        for count in [9, 12] {
            let builder = try Cube.chamferBuilder(box, edges: Cube.firstEdges(box, count))
            let first = try #require(builder.build(), "\(count) edges")
            try Cube.expectSame(builder.build(), first, "\(count) edges")
        }
    }

    @Test("removing an edge in no contour after a corner fillet leaves the contours alone")
    func removeForeignEdgeFillet() throws {
        let box = try Cube.shape()
        let (corner, apart) = try Cube.cornerEdges(box)

        let fillet = try Cube.filletBuilder(box, edges: corner)
        let filleted = try #require(fillet.build())
        fillet.removeEdge(apart)
        #expect(fillet.contourCount == 3)
        try Cube.expectSame(fillet.build(), filleted, "fillet")
    }

    @Test("removing an edge in no contour after a corner chamfer leaves the contours alone")
    func removeForeignEdgeChamfer() throws {
        let box = try Cube.shape()
        let (corner, apart) = try Cube.cornerEdges(box)

        let chamfer = try Cube.chamferBuilder(box, edges: corner)
        let chamfered = try #require(chamfer.build())
        chamfer.removeEdge(apart)
        #expect(chamfer.contourCount == 3)
        try Cube.expectSame(chamfer.build(), chamfered, "chamfer")
    }

    @Test("reset after resetContour keeps the contour, which then takes a radius")
    func resetAfterResetContour() throws {
        let box = try Cube.shape()
        let edge = try Cube.firstEdges(box, 1)
        let builder = try Cube.filletBuilder(box, edges: edge)
        builder.resetContour(1)
        builder.reset()
        #expect(builder.contourCount == 1)
        #expect(builder.build() == nil, "a contour with no radius is refused")
        #expect(builder.addEdge(edge[0], radius: 3))
        try Cube.expectSame(
            builder.build(), try Cube.filletBuilder(box, edges: edge, radius: 3).build(), "radius 3"
        )
    }
}

@Suite("Blend builders build again as a new builder does")
struct BlendBuilderRebuildTests {

    @Test("a second and a third build of a few edges give the first solid")
    func builtAgain() throws {
        let box = try Cube.shape()
        for count in [1, 2, 3, 8] {
            let edges = try Cube.firstEdges(box, count)
            let fillet = try Cube.filletBuilder(box, edges: edges)
            let filleted = try #require(fillet.build())
            try Cube.expectSame(fillet.build(), filleted, "fillet, \(count) edges, second")
            try Cube.expectSame(fillet.build(), filleted, "fillet, \(count) edges, third")

            let chamfer = try Cube.chamferBuilder(box, edges: edges)
            let chamfered = try #require(chamfer.build())
            try Cube.expectSame(chamfer.build(), chamfered, "chamfer, \(count) edges, second")
            try Cube.expectSame(chamfer.build(), chamfered, "chamfer, \(count) edges, third")
        }
    }

    @Test("a build after reset gives the first solid")
    func builtAfterReset() throws {
        let box = try Cube.shape()
        for count in [1, 12] {
            let edges = try Cube.firstEdges(box, count)
            let fillet = try Cube.filletBuilder(box, edges: edges)
            let filleted = try #require(fillet.build())
            fillet.reset()
            try Cube.expectSame(fillet.build(), filleted, "fillet, \(count) edges")

            let chamfer = try Cube.chamferBuilder(box, edges: edges)
            let chamfered = try #require(chamfer.build())
            chamfer.reset()
            try Cube.expectSame(chamfer.build(), chamfered, "chamfer, \(count) edges")
        }
    }

    // Every edge: which of them the reused maker answered with the box differs from edge to edge.
    @Test("a declined radius, reset and a smaller radius builds the same twice")
    func declinedThenSmaller() throws {
        let box = try Cube.shape()
        for (index, edge) in box.edges().enumerated() {
            let builder = try Cube.filletBuilder(box, edges: [edge], radius: 30)
            #expect(builder.build() == nil, "edge \(index)")
            builder.reset()
            #expect(builder.setRadius(3, contour: 1, edge: edge), "edge \(index)")
            let want = try Cube.filletBuilder(box, edges: [edge], radius: 3).build()
            try Cube.expectSame(builder.build(), want, "edge \(index), first build at radius 3")
            try Cube.expectSame(builder.build(), want, "edge \(index), second build at radius 3")
        }
    }

    @Test("chamfers given two distances, or a distance and an angle, build the same twice")
    func chamferForms() throws {
        let box = try Cube.shape()
        let edge = try Cube.firstEdges(box, 1)[0]
        let face = try #require(edge.adjacentFaces(in: box)?.first)

        let two = try #require(ChamferBuilder(shape: box))
        #expect(two.addEdge(edge, face: face, distance1: 2, distance2: 4))
        let twoFirst = try #require(two.build())
        try Cube.expectSame(two.build(), twoFirst, "two distances")

        let angle = try #require(ChamferBuilder(shape: box))
        #expect(angle.addEdge(edge, face: face, distance: 2, angle: 0.5))
        let angleFirst = try #require(angle.build())
        try Cube.expectSame(angle.build(), angleFirst, "distance and angle")
    }

    @Test("the chamfer mode set before an edge is kept by later builds")
    func chamferModeKept() throws {
        let box = try Cube.shape()
        let edge = try Cube.firstEdges(box, 1)
        let classic = try #require(Cube.chamferBuilder(box, edges: edge).build())

        let builder = try #require(ChamferBuilder(shape: box))
        builder.setMode(.constThroat)
        #expect(builder.addEdge(edge[0], distance: 2))
        let first = try #require(builder.build())
        let classicVolume = try #require(classic.volume)
        let firstVolume = try #require(first.volume)
        #expect(abs(classicVolume - firstVolume) > 1, "the mode changed nothing")

        try Cube.expectSame(builder.build(), first, "second build")
        builder.reset()
        try Cube.expectSame(builder.build(), first, "after reset")
    }
}

@Suite("Blend builders changed between builds")
struct BlendBuilderChangeBetweenBuildsTests {

    @Test("a radius set on an edge after a build reaches the next build, with or without reset")
    func radiusOnEdge() throws {
        let box = try Cube.shape()
        let edge = try Cube.firstEdges(box, 1)
        let want = try Cube.filletBuilder(box, edges: edge, radius: 3).build()

        for reset in [false, true] {
            let builder = try Cube.filletBuilder(box, edges: edge)
            try #require(builder.build() != nil)
            if reset { builder.reset() }
            #expect(builder.setRadius(3, contour: 1, edge: edge[0]))
            #expect(builder.radius(contour: 1) == 3, "reset \(reset)")
            #expect(builder.isConstant(contour: 1), "reset \(reset)")
            try Cube.expectSame(builder.build(), want, "reset \(reset)")
        }
    }

    @Test("a distance set on a chamfer after a build reaches the next build")
    func chamferDistance() throws {
        let box = try Cube.shape()
        let edge = try Cube.firstEdges(box, 1)
        let face = try #require(edge[0].adjacentFaces(in: box)?.first)
        let want = try Cube.chamferBuilder(box, edges: edge, distance: 3).build()

        for reset in [false, true] {
            let builder = try Cube.chamferBuilder(box, edges: edge)
            try #require(builder.build() != nil)
            if reset { builder.reset() }
            #expect(builder.setDistance(3, contour: 1, face: face))
            #expect(builder.getDistance(contour: 1) == 3, "reset \(reset)")
            try Cube.expectSame(builder.build(), want, "reset \(reset)")
        }
    }

    @Test("an edge added after a corner blend is a contour, and is built")
    func edgeAddedAfterBuild() throws {
        let box = try Cube.shape()
        let (corner, apart) = try Cube.cornerEdges(box)

        let fillet = try Cube.filletBuilder(box, edges: corner)
        try #require(fillet.build() != nil)
        #expect(fillet.addEdge(apart, radius: 2))
        #expect(fillet.contourCount == 4)
        #expect(fillet.contour(for: apart) == 4)
        try Cube.expectSame(
            fillet.build(), try Cube.filletBuilder(box, edges: corner + [apart]).build(), "fillet")

        let chamfer = try Cube.chamferBuilder(box, edges: corner)
        try #require(chamfer.build() != nil)
        #expect(chamfer.addEdge(apart, distance: 2))
        #expect(chamfer.contourCount == 4)
        #expect(chamfer.contour(for: apart) == 4)
        try Cube.expectSame(
            chamfer.build(), try Cube.chamferBuilder(box, edges: corner + [apart]).build(),
            "chamfer")
    }

    @Test("an edge removed after a build is gone from the next build")
    func edgeRemovedAfterBuild() throws {
        let box = try Cube.shape()
        let edges = try Cube.firstEdges(box, 2)

        let fillet = try Cube.filletBuilder(box, edges: edges)
        try #require(fillet.build() != nil)
        #expect(fillet.removeEdge(edges[0]))
        #expect(fillet.contourCount == 1)
        try Cube.expectSame(
            fillet.build(), try Cube.filletBuilder(box, edges: [edges[1]]).build(), "fillet")

        let chamfer = try Cube.chamferBuilder(box, edges: edges)
        try #require(chamfer.build() != nil)
        #expect(chamfer.removeEdge(edges[0]))
        #expect(chamfer.contourCount == 1)
        try Cube.expectSame(
            chamfer.build(), try Cube.chamferBuilder(box, edges: [edges[1]]).build(), "chamfer")
    }

    // The vertex radius is the setter that segfaults on a maker that has built. It is refused while
    // the contour holds a result, and no setter reaches a maker that has run in any case.
    @Test("a radius at a vertex after a build is refused, and reaches the build after reset")
    func radiusAtVertex() throws {
        let box = try Cube.shape()
        let edges = try Cube.firstEdges(box, 1)
        let builder = try Cube.filletBuilder(box, edges: edges)
        let vertex = try #require(builder.firstVertex(contour: 1))
        let first = try #require(builder.build())

        #expect(!builder.setRadius(4, contour: 1, vertex: vertex))
        #expect(!builder.setTwoRadii(4, 5, contour: 1, edgeInContour: 1))
        #expect(!builder.addEdge(edges[0], radius: 4))
        #expect(builder.radius(contour: 1) == 2)
        try Cube.expectSame(builder.build(), first, "unchanged by the refusals")

        builder.reset()
        #expect(builder.setRadius(4, contour: 1, vertex: vertex))
        let fresh = try Cube.filletBuilder(box, edges: edges)
        #expect(fresh.setRadius(4, contour: 1, vertex: vertex))
        let want = try #require(fresh.build())
        let wantVolume = try #require(want.volume)
        let firstVolume = try #require(first.volume)
        #expect(abs(wantVolume - firstVolume) > 1, "the vertex radius changed nothing")
        try Cube.expectSame(builder.build(), want, "after reset")
    }

    // A new contour is added to a maker that has never run, which holds no result. The contours
    // that ran still do, until reset().
    @Test("a contour that has built still refuses a vertex radius after another is added")
    func refusalOutlivesAChange() throws {
        let box = try Cube.shape()
        let edges = try Cube.firstEdges(box, 2)
        let builder = try Cube.filletBuilder(box, edges: [edges[0]])
        let vertex = try #require(builder.firstVertex(contour: 1))
        try #require(builder.build() != nil)
        #expect(builder.addEdge(edges[1], radius: 2))
        #expect(!builder.setRadius(4, contour: 1, vertex: vertex))
        #expect(!builder.addEdge(edges[0], radius: 4))

        let simulated = try Cube.filletBuilder(box, edges: [edges[0]])
        simulated.simulate(contour: 1)
        #expect(simulated.addEdge(edges[1], radius: 2))
        #expect(!simulated.setRadius(4, contour: 1, vertex: vertex))
        simulated.reset()
        #expect(simulated.setRadius(4, contour: 1, vertex: vertex))
    }
}

@Suite("Blend builder reports after a change and after reset")
struct BlendBuilderReportTests {

    @Test("reset forgets the result and the history")
    func resetForgets() throws {
        let box = try Cube.shape()
        let edges = try Cube.firstEdges(box, 1)
        let faces = box.subShapes(ofType: .face)
        let inputs = faces + box.subShapes(ofType: .edge)
        let edgeShape = try #require(Shape.fromEdge(edges[0]))

        let builder = try Cube.filletBuilder(box, edges: edges)
        try #require(builder.build() != nil)
        try #require(faces.contains { !builder.modified(from: $0).isEmpty })
        try #require(!builder.generated(from: edgeShape).isEmpty)
        builder.reset()

        let new = try Cube.filletBuilder(box, edges: edges)
        #expect(!builder.hasResult)
        #expect(builder.surfaceCount == 0)
        #expect(builder.computedSurfaceCount(contour: 1) == 0)
        #expect(builder.simulatedSurfaceCount(contour: 1) == 0)
        #expect(builder.generated(from: edgeShape).isEmpty)
        #expect(faces.allSatisfy { builder.modified(from: $0).isEmpty })
        #expect(inputs.map { builder.isDeleted($0) } == inputs.map { new.isDeleted($0) })

        let chamfer = try Cube.chamferBuilder(box, edges: edges)
        try #require(chamfer.build() != nil)
        try #require(faces.contains { !chamfer.modified(from: $0).isEmpty })
        chamfer.reset()
        let newChamfer = try Cube.chamferBuilder(box, edges: edges)
        #expect(chamfer.simulatedSurfaceCount(contour: 1) == 0)
        #expect(chamfer.generated(from: edgeShape).isEmpty)
        #expect(faces.allSatisfy { chamfer.modified(from: $0).isEmpty })
        #expect(inputs.map { chamfer.isDeleted($0) } == inputs.map { newChamfer.isDeleted($0) })
    }

    @Test("a change after a build leaves that build's result and history readable")
    func historyOutlivesAChange() throws {
        let box = try Cube.shape()
        let edges = try Cube.firstEdges(box, 2)
        let edgeShape = try #require(Shape.fromEdge(edges[0]))
        let faces = box.subShapes(ofType: .face)

        let builder = try Cube.filletBuilder(box, edges: [edges[0]])
        try #require(builder.build() != nil)
        let surfaces = builder.surfaceCount
        let generated = builder.generated(from: edgeShape).count
        let modified = faces.map { builder.modified(from: $0).count }
        try #require(surfaces > 0 && generated > 0)

        #expect(builder.setRadius(3, contour: 1, edge: edges[0]))
        #expect(builder.addEdge(edges[1], radius: 2))
        #expect(builder.surfaceCount == surfaces)
        #expect(builder.generated(from: edgeShape).count == generated)
        #expect(faces.map { builder.modified(from: $0).count } == modified)
        #expect(builder.isDeleted(edgeShape))
        #expect(builder.computedSurfaceCount(contour: 1) == 1)
        #expect(builder.simulatedSurfaceCount(contour: 1) == 1)
        #expect(builder.computedSurfaceCount(contour: 2) == 0, "contour 2 has not run")
        #expect(builder.simulatedSurfaceCount(contour: 2) == 0, "contour 2 has not run")
    }

    @Test("a contour's status and surfaces follow it when an earlier contour is removed")
    func statusFollowsTheContour() throws {
        let box = try Cube.shape()
        let edges = try Cube.firstEdges(box, 2)
        let builder = try Cube.filletBuilder(box, edges: [edges[0]])
        #expect(builder.addEdge(edges[1], radius: 30))
        #expect(builder.build() == nil)
        let declined = builder.stripeStatus(contour: 2)
        try #require(declined != builder.stripeStatus(contour: 1))
        try #require(builder.computedSurfaceCount(contour: 1) == 1)
        try #require(builder.computedSurfaceCount(contour: 2) == 0)

        #expect(builder.removeEdge(edges[0]))
        #expect(builder.stripeStatus(contour: 1) == declined)
        #expect(builder.computedSurfaceCount(contour: 1) == 0)
        #expect(builder.simulatedSurfaceCount(contour: 1) == 0)
        #expect(builder.faultyContourCount == 1, "the last build's report stands")
    }

    @Test("a contour removed and added again has not run")
    func reAddedContour() throws {
        let box = try Cube.shape()
        let edge = try Cube.firstEdges(box, 1)

        let fillet = try Cube.filletBuilder(box, edges: edge)
        try #require(fillet.build() != nil)
        try #require(fillet.computedSurfaceCount(contour: 1) == 1)
        #expect(fillet.removeEdge(edge[0]))
        #expect(fillet.addEdge(edge[0], radius: 3))
        #expect(fillet.computedSurfaceCount(contour: 1) == 0)
        #expect(fillet.simulatedSurfaceCount(contour: 1) == 0)

        let chamfer = try Cube.chamferBuilder(box, edges: edge)
        try #require(chamfer.build() != nil)
        try #require(chamfer.simulatedSurfaceCount(contour: 1) == 1)
        #expect(chamfer.removeEdge(edge[0]))
        #expect(chamfer.addEdge(edge[0], distance: 3))
        #expect(chamfer.simulatedSurfaceCount(contour: 1) == 0)
    }

    @Test("simulating one contour after a change keeps what a build left on the other")
    func simulateOneContour() throws {
        let box = try Cube.shape()
        let edges = try Cube.firstEdges(box, 2)
        let builder = try Cube.filletBuilder(box, edges: edges)
        try #require(builder.contourCount == 2)
        try #require(builder.build() != nil)

        #expect(builder.setRadius(3, contour: 1, edge: edges[0]))
        builder.simulate(contour: 1)
        #expect(builder.computedSurfaceCount(contour: 1) == 1)
        #expect(builder.computedSurfaceCount(contour: 2) == 1)
        #expect(builder.simulatedSurfaceCount(contour: 2) == 1)
    }

    @Test("setLaw after a build is read back, and does not change the next build")
    func lawAfterBuild() throws {
        let box = try Cube.shape()
        let edge = try Cube.firstEdges(box, 1)[0]
        let builder = try #require(FilletBuilder(shape: box))
        #expect(builder.addEdge(edge, radius1: 1, radius2: 3))
        let first = try #require(builder.build())
        let bounds = try #require(builder.getBounds(contour: 1, edge: edge))
        let law = try #require(
            LawFunction.linear(from: 4, to: 4, parameterRange: bounds.first...bounds.last))
        #expect(builder.setLaw(contour: 1, edge: edge, law: law))
        let read = try #require(builder.getLaw(contour: 1, edge: edge))
        #expect(abs(read.value(at: bounds.first) - 4) < 1e-9)
        try Cube.expectSame(builder.build(), first, "second build")
    }
}
