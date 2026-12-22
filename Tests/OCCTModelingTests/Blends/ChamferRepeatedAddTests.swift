import Testing

@testable import OCCTSwift

// A chamfer add for an edge that is already in a contour changes nothing, and used to say that it
// had added the edge: OCCT's `Add` does nothing when the edge is in a contour, so the second
// request is dropped and the contour keeps what the first asked for. Measured by
// `Scripts/repro/3615/`.

/// A 10 mm box centred on the origin and its edge 0, which lies between `faces()[0]` (the plane
/// x = -5) and `faces()[2]` (y = -5).
private struct Box {
    let shape: Shape
    let edge: Edge
    let faceX: Face

    init() throws {
        shape = try #require(Shape.box(width: 10, height: 10, depth: 10))
        edge = try #require(shape.edges().first)
        faceX = shape.faces()[0]
        try #require(edge.adjacentFaces(in: shape)?.count == 2)
    }

    /// How far the chamfer set each of the two faces back from the 10 mm edge.
    func setbacks(_ result: Shape?) throws -> (x: Double, y: Double) {
        let r = try #require(result, "the chamfer did not build")
        #expect(r.isValid)
        let x = try planeArea(r, axis: 0, at: -5)
        let y = try planeArea(r, axis: 1, at: -5)
        return (10 - x / 10, 10 - y / 10)
    }
}

private func planeArea(_ shape: Shape, axis: Int, at value: Double) throws -> Double {
    let faces = shape.faces().filter {
        guard let b = $0.bounds else { return false }
        return abs(b.min[axis] - value) < 1e-3 && abs(b.max[axis] - value) < 1e-3
    }
    try #require(faces.count == 1, "\(faces.count) faces in the plane")
    return faces[0].area()
}

private let thirty = Double.pi / 6

@Suite("A chamfer add for an edge already in a contour is refused unless it asks for what is there")
struct ChamferRepeatedAddTests {

    @Test("a symmetric add for another distance is refused, and the contour keeps its own")
    func symmetricThenOtherDistance() throws {
        let box = try Box()
        let builder = try #require(ChamferBuilder(shape: box.shape))
        #expect(builder.addEdge(box.edge, distance: 1))
        #expect(!builder.addEdge(box.edge, distance: 3))
        #expect(builder.addEdge(box.edge, distance: 1))
        #expect(builder.contourCount == 1)
        #expect(abs(builder.getDistance(contour: 1) - 1) < 1e-12)
        let got = try box.setbacks(builder.build())
        #expect(abs(got.x - 1) < 1e-6 && abs(got.y - 1) < 1e-6, "\(got)")
    }

    @Test("a symmetric add on a contour that measures something else is refused")
    func symmetricOnOtherKindOfContour() throws {
        let box = try Box()

        let twoDistances = try #require(ChamferBuilder(shape: box.shape))
        #expect(twoDistances.addEdge(box.edge, face: box.faceX, distance1: 1, distance2: 2))
        #expect(!twoDistances.addEdge(box.edge, distance: 1))
        #expect(!twoDistances.addEdge(box.edge, distance: 2))
        let got = try box.setbacks(twoDistances.build())
        #expect(abs(got.x - 1) < 1e-6 && abs(got.y - 2) < 1e-6, "\(got)")

        // Two equal distances are the symmetric chamfer.
        let equal = try #require(ChamferBuilder(shape: box.shape))
        #expect(equal.addEdge(box.edge, face: box.faceX, distance1: 1, distance2: 1))
        #expect(equal.addEdge(box.edge, distance: 1))
        #expect(!equal.addEdge(box.edge, distance: 2))

        let distAngle = try #require(ChamferBuilder(shape: box.shape))
        #expect(distAngle.addEdge(box.edge, face: box.faceX, distance: 2, angle: thirty))
        #expect(!distAngle.addEdge(box.edge, distance: 2))
        #expect(distAngle.isDistanceAngle(contour: 1))
    }

    @Test("an edge that is in the contour through its chain is answered by the same rule")
    func chainEdgeAlreadyInContour() throws {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let upright = box.edges().filter {
            let (a, b) = $0.endpoints
            return abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9
        }
        let rounded = try #require(box.filleted(edges: upright, radius: 2))
        func rim(_ axis: Int) throws -> Edge {
            try #require(
                rounded.edges().first {
                    let (a, b) = $0.endpoints
                    return abs(a[axis] + 5) < 1e-6 && abs(b[axis] + 5) < 1e-6
                        && abs(a.z - 5) < 1e-6 && abs(b.z - 5) < 1e-6
                })
        }
        let builder = try #require(ChamferBuilder(shape: rounded))
        #expect(builder.addEdge(try rim(1), distance: 0.5))
        #expect(builder.contourCount == 1)
        // The left rim edge is already in the front edge's contour.
        #expect(builder.addEdge(try rim(0), distance: 0.5))
        #expect(!builder.addEdge(try rim(0), distance: 2))
        #expect(builder.contourCount == 1)
        #expect(abs(builder.getDistance(contour: 1) - 0.5) < 1e-12)
    }
}
