import Testing

@testable import OCCTSwift

// A chamfer add for an edge that gets no contour changes nothing, and used to say that it had
// added the edge. OCCT's `Add` and `AddDA` make no contour for an edge between tangent faces or
// for an edge the shape does not hold, and report neither; `Build` then runs on the other
// contours and answers a shape, or throws when there are none. Measured by `Scripts/repro/3614/`.

/// A 10 mm box centred on the origin whose four upright edges are rounded at 2.
///
/// The line where each round meets a side plane joins tangent faces, so OCCT makes no chamfer
/// contour of it; the top rim is a chain of tangent edges and does make one.
private struct RoundedBox {
    let shape: Shape
    let rim: Edge
    let rimIndex: Int
    let topIndex: Int
    let tangent: Edge
    let tangentIndex: Int
    let tangentFace: Face
    let tangentFaceIndex: Int

    init() throws {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let upright = box.edges().filter {
            let (a, b) = $0.endpoints
            return abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9
        }
        try #require(upright.count == 4)
        shape = try #require(box.filleted(edges: upright, radius: 2))

        let edges = shape.edges()
        // The front rim edge, in the plane y = -5 at the top.
        rimIndex = try #require(
            edges.firstIndex {
                let (a, b) = $0.endpoints
                return abs(a.y + 5) < 1e-6 && abs(b.y + 5) < 1e-6 && abs(a.z - 5) < 1e-6
                    && abs(b.z - 5) < 1e-6
            })
        // The straight line where the round at the front left corner meets the plane y = -5.
        tangentIndex = try #require(
            edges.firstIndex {
                let (a, b) = $0.endpoints
                return abs(a.x + 3) < 1e-6 && abs(b.x + 3) < 1e-6 && abs(a.y + 5) < 1e-6
                    && abs(b.y + 5) < 1e-6 && abs(a.z - b.z) > 9
            })
        rim = edges[rimIndex]
        tangent = edges[tangentIndex]

        let faces = shape.faces()
        topIndex = try #require(faces.firstIndex { liesIn($0, axis: 2, at: 5) })
        tangentFaceIndex = try #require(faces.firstIndex { liesIn($0, axis: 1, at: -5) })
        tangentFace = faces[tangentFaceIndex]
        try #require(tangent.adjacentFaces(in: shape)?.count == 2)
    }

    /// The rim chamfered by `distance` on both sides, and nothing else: the front face is 6 mm
    /// wide, and the top face a 10 mm square with corners rounded at 2, offset inward.
    func expectRim(_ result: Shape?, distance d: Double) throws {
        let r = try #require(result, "the chamfer did not build")
        #expect(r.isValid)
        let front = try planeArea(r, axis: 1, at: -5)
        let upper = try planeArea(r, axis: 2, at: 5)
        let wantUpper = (10 - 2 * d) * (10 - 2 * d) - (4 - Double.pi) * (2 - d) * (2 - d)
        #expect(abs(front - 6 * (10 - d)) < 1e-6, "front face \(front)")
        #expect(abs(upper - wantUpper) < 1e-6, "top face \(upper), want \(wantUpper)")
    }
}

private func liesIn(_ face: Face, axis: Int, at value: Double) -> Bool {
    guard let b = face.bounds else { return false }
    return abs(b.min[axis] - value) < 1e-3 && abs(b.max[axis] - value) < 1e-3
}

private func planeArea(_ shape: Shape, axis: Int, at value: Double) throws -> Double {
    let faces = shape.faces().filter { liesIn($0, axis: axis, at: value) }
    try #require(faces.count == 1, "\(faces.count) faces in the plane")
    return faces[0].area()
}

private let thirty = Double.pi / 6

@Suite("A chamfer add that gives its edge no contour is refused")
struct ChamferNoContourAddTests {

    @Test("the builder refuses an edge between tangent faces, whichever add it is")
    func builderTangentEdge() throws {
        let box = try RoundedBox()
        let builder = try #require(ChamferBuilder(shape: box.shape))
        #expect(!builder.addEdge(box.tangent, distance: 1))
        #expect(!builder.addEdge(box.tangent, face: box.tangentFace, distance1: 1, distance2: 2))
        #expect(
            !builder.addEdge(box.tangent, face: box.tangentFace, distance: 1, angle: thirty))
        #expect(builder.contourCount == 0)

        // The refused calls left nothing behind: the next add and the build are as on a new builder.
        #expect(builder.addEdge(box.rim, distance: 0.5))
        #expect(builder.contourCount == 1)
        try box.expectRim(builder.build(), distance: 0.5)
    }

    @Test("the builder refuses an edge of another shape")
    func builderForeignEdge() throws {
        let box = try RoundedBox()
        let other = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let foreign = try #require(other.edges().first)
        let builder = try #require(ChamferBuilder(shape: box.shape))
        #expect(!builder.addEdge(foreign, distance: 1))
        #expect(builder.contourCount == 0)
        #expect(builder.addEdge(box.rim, distance: 0.5))
        #expect(builder.contourCount == 1)
    }

    @Test("chamferedTwoDistances refuses an entry whose edge gets no contour")
    func shapeTwoDistances() throws {
        let box = try RoundedBox()
        let rim = (edgeIndex: box.rimIndex, faceIndex: box.topIndex, dist1: 0.5, dist2: 0.5)
        let tangent = (
            edgeIndex: box.tangentIndex, faceIndex: box.tangentFaceIndex, dist1: 0.5, dist2: 0.5
        )
        // The first entry on its own is a chamfer; adding the second must not hide that it did
        // nothing.
        try box.expectRim(box.shape.chamferedTwoDistances([rim]), distance: 0.5)
        #expect(box.shape.chamferedTwoDistances([rim, tangent]) == nil)
        #expect(box.shape.chamferedTwoDistances([tangent, rim]) == nil)
    }

    @Test("chamferedDistAngle refuses an entry whose edge gets no contour")
    func shapeDistAngle() throws {
        let box = try RoundedBox()
        let rim = (
            edgeIndex: box.rimIndex, faceIndex: box.topIndex, distance: 0.5, angleDegrees: 45.0
        )
        let tangent = (
            edgeIndex: box.tangentIndex, faceIndex: box.tangentFaceIndex, distance: 0.5,
            angleDegrees: 45.0
        )
        try box.expectRim(box.shape.chamferedDistAngle([rim]), distance: 0.5)
        #expect(box.shape.chamferedDistAngle([rim, tangent]) == nil)
        #expect(box.shape.chamferedDistAngle([tangent, rim]) == nil)
    }
}
