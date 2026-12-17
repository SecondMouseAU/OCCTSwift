import Foundation
import Testing

@testable import OCCTSwift

// Every chamfer call that names a face measures from that face's side of the contour, or refuses
// it. OCCT's own `Add` uses the face only when it is one of the edge's two and otherwise takes the
// first face of its edge-face map; `SetDistAngle` never applies the face, and `SetDists` exchanged
// the distances after an add that named the edge's other face. Measured by
// `Scripts/repro/3608/`. Areas, not volumes, are what tell the two sides apart: the two
// chamfers remove the same amount.

/// A 10 mm box centred on the origin and its edge 0, which lies between `faces()[0]` (the plane
/// x = -5) and `faces()[2]` (y = -5). `faces()[1]` is opposite the first and touches neither.
private struct Box {
    let shape: Shape
    let edge: Edge
    let faceX: Face
    let faceY: Face
    let opposite: Face
    let edgeIndex = 0
    let faceXIndex = 0
    let faceYIndex = 2
    let oppositeIndex = 1

    init() throws {
        shape = try #require(Shape.box(width: 10, height: 10, depth: 10))
        edge = try #require(shape.edges().first)
        let faces = shape.faces()
        try #require(faces.count == 6)
        faceX = faces[0]
        faceY = faces[2]
        opposite = faces[1]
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

/// The same box with its four upright edges rounded at 2, so that the top rim is one chain of
/// tangent edges: four straight 6 mm edges and four arcs.
private struct RoundedBox {
    let shape: Shape
    let front: Edge
    let back: Edge
    let left: Edge
    let top: Face
    let frontFace: Face
    let leftFace: Face
    let backFace: Face
    let bottom: Face
    let frontIndex: Int
    let backIndex: Int
    let topIndex: Int
    let frontFaceIndex: Int
    let leftFaceIndex: Int
    let backFaceIndex: Int
    let bottomIndex: Int

    init() throws {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let upright = box.edges().filter {
            let (a, b) = $0.endpoints
            return abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9
        }
        try #require(upright.count == 4)
        let rounded = try #require(box.filleted(edges: upright, radius: 2))
        shape = rounded

        let edges = rounded.edges()
        func rim(_ axis: Int, _ value: Double) throws -> Int {
            try #require(
                edges.firstIndex {
                    let (a, b) = $0.endpoints
                    return abs(a[axis] - value) < 1e-6 && abs(b[axis] - value) < 1e-6
                        && abs(a.z - 5) < 1e-6 && abs(b.z - 5) < 1e-6
                })
        }
        frontIndex = try rim(1, -5)
        backIndex = try rim(1, 5)
        front = edges[frontIndex]
        back = edges[backIndex]
        left = edges[try rim(0, -5)]

        let faces = rounded.faces()
        func plane(_ axis: Int, _ value: Double) throws -> Int {
            try #require(faces.firstIndex { liesIn($0, axis: axis, at: value) })
        }
        topIndex = try plane(2, 5)
        frontFaceIndex = try plane(1, -5)
        leftFaceIndex = try plane(0, -5)
        backFaceIndex = try plane(1, 5)
        bottomIndex = try plane(2, -5)
        top = faces[topIndex]
        frontFace = faces[frontFaceIndex]
        leftFace = faces[leftFaceIndex]
        backFace = faces[backFaceIndex]
        bottom = faces[bottomIndex]
    }

    /// The setback of the whole rim on the top face and on the upright side faces.
    ///
    /// The front face is 6 mm wide, and the top face a 10 mm square with corners rounded at 2,
    /// offset inward by the setback.
    func expect(
        _ result: Shape?, top: Double, side: Double,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let r = try #require(result, "the chamfer did not build", sourceLocation: sourceLocation)
        #expect(r.isValid, sourceLocation: sourceLocation)
        let front = try planeArea(r, axis: 1, at: -5)
        let upper = try planeArea(r, axis: 2, at: 5)
        let wantFront = 6 * (10 - side)
        let wantUpper =
            (10 - 2 * top) * (10 - 2 * top) - (4 - Double.pi) * (2 - top) * (2 - top)
        #expect(
            abs(front - wantFront) < 1e-6, "front face \(front), want \(wantFront)",
            sourceLocation: sourceLocation)
        #expect(
            abs(upper - wantUpper) < 1e-6, "top face \(upper), want \(wantUpper)",
            sourceLocation: sourceLocation)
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

@Suite("A chamfer add that names a face measures from it or refuses it")
struct ChamferAddReferenceFaceTests {

    @Test("two distances: each face of the edge takes the first distance")
    func twoDistancesOnEitherFace() throws {
        let box = try Box()
        for (face, x, y) in [(box.faceX, 1.0, 2.0), (box.faceY, 2.0, 1.0)] {
            let builder = try #require(ChamferBuilder(shape: box.shape))
            #expect(builder.addEdge(box.edge, face: face, distance1: 1, distance2: 2))
            let got = try box.setbacks(builder.build())
            #expect(abs(got.x - x) < 1e-6 && abs(got.y - y) < 1e-6, "\(got)")
        }
    }

    @Test("two distances: a face that does not touch the edge is refused")
    func twoDistancesForeignFace() throws {
        let box = try Box()
        let other = try #require(Shape.box(origin: SIMD3(20, 0, 0), width: 1, height: 1, depth: 1))
        let elsewhere = try #require(other.faces().first)
        let builder = try #require(ChamferBuilder(shape: box.shape))
        #expect(!builder.addEdge(box.edge, face: box.opposite, distance1: 1, distance2: 2))
        #expect(!builder.addEdge(box.edge, face: elsewhere, distance1: 1, distance2: 2))
        #expect(builder.contourCount == 0)
        #expect(builder.build() == nil)
    }

    @Test("two distances: a face beside another edge of the chain takes the first distance")
    func twoDistancesChainFace() throws {
        let box = try RoundedBox()
        for (face, top, side) in [
            (box.top, 0.5, 1.0), (box.frontFace, 1.0, 0.5), (box.leftFace, 1.0, 0.5),
            (box.backFace, 1.0, 0.5),
        ] {
            let builder = try #require(ChamferBuilder(shape: box.shape))
            #expect(builder.addEdge(box.front, face: face, distance1: 0.5, distance2: 1))
            try box.expect(builder.build(), top: top, side: side)
        }
        let builder = try #require(ChamferBuilder(shape: box.shape))
        #expect(!builder.addEdge(box.front, face: box.bottom, distance1: 0.5, distance2: 1))
        #expect(builder.contourCount == 0)
    }

    @Test("distance and angle: each face of the edge takes the distance")
    func distanceAngleOnEitherFace() throws {
        let box = try Box()
        let far = tan(thirty)
        for (face, x, y) in [(box.faceX, 1.0, far), (box.faceY, far, 1.0)] {
            let builder = try #require(ChamferBuilder(shape: box.shape))
            #expect(builder.addEdge(box.edge, face: face, distance: 1, angle: thirty))
            let got = try box.setbacks(builder.build())
            #expect(abs(got.x - x) < 1e-6 && abs(got.y - y) < 1e-6, "\(got)")
        }
    }

    @Test("distance and angle: a face that does not touch the edge is refused")
    func distanceAngleForeignFace() throws {
        let box = try Box()
        let builder = try #require(ChamferBuilder(shape: box.shape))
        #expect(!builder.addEdge(box.edge, face: box.opposite, distance: 1, angle: thirty))
        #expect(builder.contourCount == 0)
        #expect(builder.build() == nil)
    }

    @Test("distance and angle: a face beside another edge of the chain takes the distance")
    func distanceAngleChainFace() throws {
        let box = try RoundedBox()
        let far = 0.5 * tan(thirty)
        for (face, top, side) in [
            (box.top, 0.5, far), (box.leftFace, far, 0.5), (box.backFace, far, 0.5),
        ] {
            let builder = try #require(ChamferBuilder(shape: box.shape))
            #expect(builder.addEdge(box.front, face: face, distance: 0.5, angle: thirty))
            try box.expect(builder.build(), top: top, side: side)
        }
        let builder = try #require(ChamferBuilder(shape: box.shape))
        #expect(!builder.addEdge(box.front, face: box.bottom, distance: 0.5, angle: thirty))
        #expect(builder.contourCount == 0)
    }

    // OCCT's Add does nothing for an edge that is already in a contour, so a second add on the
    // chain is kept only when the contour already measures what it asks.
    @Test("a second add on the same chain is accepted only when it asks for what is there")
    func secondAddOnChain() throws {
        let box = try RoundedBox()
        let builder = try #require(ChamferBuilder(shape: box.shape))
        try #require(builder.addEdge(box.front, face: box.frontFace, distance1: 0.5, distance2: 1))

        #expect(builder.addEdge(box.back, face: box.backFace, distance1: 0.5, distance2: 1))
        #expect(builder.addEdge(box.left, face: box.top, distance1: 1, distance2: 0.5))
        #expect(!builder.addEdge(box.back, face: box.backFace, distance1: 1, distance2: 0.5))
        #expect(!builder.addEdge(box.back, face: box.top, distance1: 0.5, distance2: 1))
        #expect(!builder.addEdge(box.back, face: box.bottom, distance1: 0.5, distance2: 1))
        #expect(!builder.addEdge(box.back, face: box.backFace, distance: 0.5, angle: thirty))

        #expect(builder.contourCount == 1)
        try box.expect(builder.build(), top: 1, side: 0.5)

        let angled = try #require(ChamferBuilder(shape: box.shape))
        try #require(angled.addEdge(box.front, face: box.frontFace, distance: 0.5, angle: thirty))
        #expect(angled.addEdge(box.back, face: box.backFace, distance: 0.5, angle: thirty))
        #expect(!angled.addEdge(box.back, face: box.backFace, distance: 1, angle: thirty))
        #expect(!angled.addEdge(box.back, face: box.top, distance: 0.5, angle: thirty))
        #expect(!angled.addEdge(box.back, face: box.backFace, distance1: 0.5, distance2: 1))
    }
}

@Suite("Shape chamfers that take a face index measure from it or refuse it")
struct ShapeChamferReferenceFaceTests {

    @Test("chamferedTwoDistances measures from either face of the edge")
    func twoDistancesOnEitherFace() throws {
        let box = try Box()
        for (face, x, y) in [(box.faceXIndex, 1.0, 2.0), (box.faceYIndex, 2.0, 1.0)] {
            let got = try box.setbacks(
                box.shape.chamferedTwoDistances([
                    (edgeIndex: box.edgeIndex, faceIndex: face, dist1: 1, dist2: 2)
                ]))
            #expect(abs(got.x - x) < 1e-6 && abs(got.y - y) < 1e-6, "\(got)")
        }
    }

    @Test("chamferedTwoDistances refuses a face that does not touch the edge")
    func twoDistancesForeignFace() throws {
        let box = try Box()
        #expect(
            box.shape.chamferedTwoDistances([
                (edgeIndex: box.edgeIndex, faceIndex: box.oppositeIndex, dist1: 1, dist2: 2)
            ]) == nil)
    }

    @Test("chamferedTwoDistances measures from a face beside another edge of the chain")
    func twoDistancesChainFace() throws {
        let box = try RoundedBox()
        try box.expect(
            box.shape.chamferedTwoDistances([
                (edgeIndex: box.frontIndex, faceIndex: box.leftFaceIndex, dist1: 0.5, dist2: 1)
            ]), top: 1, side: 0.5)
        #expect(
            box.shape.chamferedTwoDistances([
                (edgeIndex: box.frontIndex, faceIndex: box.bottomIndex, dist1: 0.5, dist2: 1)
            ]) == nil)
    }

    @Test("chamferedTwoDistances refuses two entries that ask one chain for different chamfers")
    func twoDistancesConflictingEntries() throws {
        let box = try RoundedBox()
        let first = (
            edgeIndex: box.frontIndex, faceIndex: box.frontFaceIndex, dist1: 0.5, dist2: 1.0
        )
        try box.expect(
            box.shape.chamferedTwoDistances([
                first,
                (edgeIndex: box.backIndex, faceIndex: box.backFaceIndex, dist1: 0.5, dist2: 1),
            ]), top: 1, side: 0.5)
        #expect(
            box.shape.chamferedTwoDistances([
                first,
                (edgeIndex: box.backIndex, faceIndex: box.topIndex, dist1: 0.5, dist2: 1),
            ]) == nil)
    }

    @Test("chamferedDistAngle measures from either face of the edge")
    func distanceAngleOnEitherFace() throws {
        let box = try Box()
        let far = tan(thirty)
        for (face, x, y) in [(box.faceXIndex, 1.0, far), (box.faceYIndex, far, 1.0)] {
            let got = try box.setbacks(
                box.shape.chamferedDistAngle([
                    (edgeIndex: box.edgeIndex, faceIndex: face, distance: 1, angleDegrees: 30)
                ]))
            #expect(abs(got.x - x) < 1e-6 && abs(got.y - y) < 1e-6, "\(got)")
        }
    }

    @Test("chamferedDistAngle refuses a face that does not touch the edge")
    func distanceAngleForeignFace() throws {
        let box = try Box()
        #expect(
            box.shape.chamferedDistAngle([
                (
                    edgeIndex: box.edgeIndex, faceIndex: box.oppositeIndex, distance: 1,
                    angleDegrees: 30
                )
            ]) == nil)
    }

    @Test("chamferedDistAngle measures from a face beside another edge of the chain")
    func distanceAngleChainFace() throws {
        let box = try RoundedBox()
        try box.expect(
            box.shape.chamferedDistAngle([
                (
                    edgeIndex: box.frontIndex, faceIndex: box.leftFaceIndex, distance: 0.5,
                    angleDegrees: 30
                )
            ]), top: 0.5 * tan(thirty), side: 0.5)
        #expect(
            box.shape.chamferedDistAngle([
                (
                    edgeIndex: box.frontIndex, faceIndex: box.bottomIndex, distance: 0.5,
                    angleDegrees: 30
                )
            ]) == nil)
    }
}

@Suite("Chamfer setters that take a face measure from it or refuse it")
struct ChamferSetterReferenceFaceTests {

    // The contour's first side is the face the add named; the setter may name either.
    @Test("setDistances puts the first distance on the face it names, whichever face the add named")
    func setDistancesOnEitherFace() throws {
        let box = try Box()
        for added in [box.faceX, box.faceY] {
            for (face, x, y) in [(box.faceX, 3.0, 4.0), (box.faceY, 4.0, 3.0)] {
                let builder = try #require(ChamferBuilder(shape: box.shape))
                try #require(builder.addEdge(box.edge, face: added, distance1: 1, distance2: 2))
                #expect(builder.setDistances(3, 4, contour: 1, face: face))
                let got = try box.setbacks(builder.build())
                #expect(abs(got.x - x) < 1e-6 && abs(got.y - y) < 1e-6, "\(got)")
            }
        }
    }

    @Test("setDistances measures from a face of the chain, and refuses one that is not on it")
    func setDistancesOnChain() throws {
        let box = try RoundedBox()
        for added in [box.top, box.frontFace] {
            for (face, top, side) in [(box.top, 0.5, 1.0), (box.leftFace, 1.0, 0.5)] {
                let builder = try #require(ChamferBuilder(shape: box.shape))
                try #require(builder.addEdge(box.front, face: added, distance1: 2, distance2: 1))
                #expect(builder.setDistances(0.5, 1, contour: 1, face: face))
                try box.expect(builder.build(), top: top, side: side)
            }
        }
        let builder = try #require(ChamferBuilder(shape: box.shape))
        try #require(builder.addEdge(box.front, distance: 1))
        #expect(!builder.setDistances(0.5, 1, contour: 1, face: box.bottom))
        #expect(builder.isSymmetric(contour: 1))
    }

    // With one upright edge rounded the top rim is an open chain (front edge, arc, left edge), and
    // the contour's first edge is not the edge that was added. OCCT's SetDists took its bearings
    // from that first edge and exchanged the distances even after an add that named no face.
    @Test("setDistances and addEdge measure from the named face on an open chain")
    func openChain() throws {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let corner = try #require(
            box.edges().first {
                let (a, b) = $0.endpoints
                return abs(a.x + 5) < 1e-9 && abs(a.y + 5) < 1e-9 && abs(b.x + 5) < 1e-9
                    && abs(b.y + 5) < 1e-9
            })
        let rounded = try #require(box.filleted(edges: [corner], radius: 2))
        func rim(_ axis: Int) throws -> Edge {
            try #require(
                rounded.edges().first {
                    let (a, b) = $0.endpoints
                    return abs(a[axis] + 5) < 1e-6 && abs(b[axis] + 5) < 1e-6
                        && abs(a.z - 5) < 1e-6 && abs(b.z - 5) < 1e-6
                })
        }
        func plane(_ axis: Int, _ value: Double) throws -> Face {
            try #require(rounded.faces().first { liesIn($0, axis: axis, at: value) })
        }
        let top = try plane(2, 5)
        let frontFace = try plane(1, -5)
        let leftFace = try plane(0, -5)

        // The front face is 8 mm wide, and the top face a 10 mm square with one corner rounded at
        // 2, offset inward on the two chamfered sides.
        func expect(_ result: Shape?, top t: Double, side s: Double) throws {
            let r = try #require(result, "the chamfer did not build")
            #expect(r.isValid)
            let front = try planeArea(r, axis: 1, at: -5)
            let upper = try planeArea(r, axis: 2, at: 5)
            let wantUpper = (10 - t) * (10 - t) - (1 - Double.pi / 4) * (2 - t) * (2 - t)
            #expect(abs(front - 8 * (10 - s)) < 1e-6, "front face \(front), side \(s)")
            #expect(abs(upper - wantUpper) < 1e-6, "top face \(upper), want \(wantUpper)")
        }

        let named = [(top, 0.5, 1.0), (frontFace, 1.0, 0.5), (leftFace, 1.0, 0.5)]
        for edge in [try rim(1), try rim(0)] {
            for (face, t, s) in named {
                let set = try #require(ChamferBuilder(shape: rounded))
                try #require(set.addEdge(edge, distance: 0.5))
                #expect(set.setDistances(0.5, 1, contour: 1, face: face))
                try expect(set.build(), top: t, side: s)

                let added = try #require(ChamferBuilder(shape: rounded))
                #expect(added.addEdge(edge, face: face, distance1: 0.5, distance2: 1))
                try expect(added.build(), top: t, side: s)
            }
        }
    }

    // OCCT checks the face and then drops it, so the other side cannot be measured from.
    @Test("setDistAngle accepts the side the contour measures on and refuses the other")
    func setDistAngleSides() throws {
        let box = try Box()
        for (added, other, addedIsX) in [
            (box.faceX, box.faceY, true), (box.faceY, box.faceX, false),
        ] {
            let builder = try #require(ChamferBuilder(shape: box.shape))
            try #require(builder.addEdge(box.edge, face: added, distance1: 1, distance2: 1))
            #expect(!builder.setDistAngle(distance: 2, angle: thirty, contour: 1, face: other))
            let off = box.opposite
            #expect(!builder.setDistAngle(distance: 2, angle: thirty, contour: 1, face: off))
            #expect(!builder.isDistanceAngle(contour: 1))
            let unchanged = try box.setbacks(builder.build())
            #expect(abs(unchanged.x - 1) < 1e-6 && abs(unchanged.y - 1) < 1e-6, "\(unchanged)")

            #expect(builder.setDistAngle(distance: 2, angle: thirty, contour: 1, face: added))
            let got = try box.setbacks(builder.build())
            let (near, far) = addedIsX ? (got.x, got.y) : (got.y, got.x)
            #expect(abs(near - 2) < 1e-6 && abs(far - 2 * tan(thirty)) < 1e-6, "\(got)")
        }
    }

    @Test("setDistAngle on a chain accepts any face of the measured side")
    func setDistAngleOnChain() throws {
        let box = try RoundedBox()
        let builder = try #require(ChamferBuilder(shape: box.shape))
        try #require(builder.addEdge(box.front, face: box.frontFace, distance1: 1, distance2: 1))
        #expect(!builder.setDistAngle(distance: 0.5, angle: thirty, contour: 1, face: box.top))
        #expect(builder.setDistAngle(distance: 0.5, angle: thirty, contour: 1, face: box.leftFace))
        try box.expect(builder.build(), top: 0.5 * tan(thirty), side: 0.5)
    }

    // The distance is the same on both sides, so there is no side to get wrong; OCCT refuses a face
    // that is not on the contour itself.
    @Test("setDistance takes a face of the contour and refuses one that is not on it")
    func setDistanceFace() throws {
        let box = try Box()
        let builder = try #require(ChamferBuilder(shape: box.shape))
        try #require(builder.addEdge(box.edge, distance: 1))
        #expect(!builder.setDistance(2, contour: 1, face: box.opposite))
        #expect(builder.getDistance(contour: 1) == 1)
        #expect(builder.setDistance(2, contour: 1, face: box.faceY))
        let got = try box.setbacks(builder.build())
        #expect(abs(got.x - 2) < 1e-6 && abs(got.y - 2) < 1e-6, "\(got)")
    }
}
