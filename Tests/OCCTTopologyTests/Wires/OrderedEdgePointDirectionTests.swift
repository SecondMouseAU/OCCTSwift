import Foundation
import Testing

@testable import OCCTSwift

// BRepTools_WireExplorer gives the edges in connected order, but an edge it marks reversed is
// traversed against its curve's parameter. Sampling every edge in curve order returned a reversed
// edge's points end to start.
@Suite("Ordered edge points run the way the wire traverses each edge")
struct OrderedEdgePointDirectionTests {

    private let a = SIMD3<Double>(0, 0, 0)
    private let b = SIMD3<Double>(10, 0, 0)

    private func distance(_ p: SIMD3<Double>, _ q: SIMD3<Double>) -> Double {
        let d = p - q
        return (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot()
    }

    /// A line from (0,0) to (10,0), then the quarter circle about the origin from (10,0) to
    /// (0,10), drawn from its far end so that the wire holds it reversed.
    private func lineThenReversedArc() throws -> Wire {
        let line = try #require(Wire.line(from: a, to: b))
        let arc = try #require(
            Wire.arc(
                start: SIMD3(0, 10, 0),
                midpoint: SIMD3(10 * cos(.pi / 4), 10 * sin(.pi / 4), 0),
                end: b))
        let wire = try #require(Wire.join([line, arc]))
        let shape = try #require(Shape.fromWire(wire))
        #expect(shape.wireEdgeOrientations() == [.forward, .reversed])
        return wire
    }

    @Test("A line drawn backwards comes back forwards")
    func reversedLine() throws {
        let first = try #require(Wire.line(from: a, to: b))
        let second = try #require(Wire.line(from: SIMD3(10, 10, 0), to: b))
        let wire = try #require(Wire.join([first, second]))
        let points = try #require(wire.orderedEdgePoints(at: 1))
        #expect(points.count == 2)
        #expect(distance(try #require(points.first), b) < 1e-9)
        #expect(distance(try #require(points.last), SIMD3(10, 10, 0)) < 1e-9)
    }

    @Test("Every point of a reversed arc is in traversal order, and maxPoints takes the first ones")
    func reversedArc() throws {
        let wire = try lineThenReversedArc()
        let points = try #require(wire.orderedEdgePoints(at: 1))
        #expect(points.count > 8)
        #expect(distance(try #require(points.first), b) < 1e-9)
        #expect(distance(try #require(points.last), SIMD3(0, 10, 0)) < 1e-9)
        let angles = points.map { atan2($0.y, $0.x) }
        #expect(zip(angles, angles.dropFirst()).allSatisfy { $0.0 < $0.1 })

        let firstThree = try #require(wire.orderedEdgePoints(at: 1, maxPoints: 3))
        #expect(firstThree == Array(points.prefix(3)))
    }

    @Test("The edges of every face wire of a box chain end to start")
    func boxFaceWires() throws {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        var reversedSeen = 0
        let wires = box.subShapes(ofType: .wire)
        #expect(wires.count == 6)
        for shape in wires {
            reversedSeen += shape.wireEdgeOrientations().filter { $0 == .reversed }.count
            let wire = try #require(Wire(shape))
            var edges: [[SIMD3<Double>]] = []
            for i in 0..<wire.orderedEdgeCount {
                edges.append(try #require(wire.orderedEdgePoints(at: i)))
            }
            #expect(edges.count == 4)
            for (i, edge) in edges.enumerated() {
                let end = try #require(edge.last)
                let next = try #require(edges[(i + 1) % edges.count].first)
                #expect(distance(end, next) < 1e-9, "edge \(i)")
            }
        }
        // The case under test is present.
        #expect(reversedSeen > 0)
    }

    // The consumer in this package: trimming a surface by a polyline whose chords do not lie on
    // it projects these points to UV, so a reversed edge made a self-crossing boundary.
    @Test("A surface trimmed by a boundary with reversed edges is valid")
    func faceFromSurfaceBoundary() throws {
        let cylinder = try #require(
            Surface.cylinder(origin: .zero, axis: SIMD3(0, 0, 1), radius: 10))
        func corner(_ angle: Double, _ z: Double) -> SIMD3<Double> {
            SIMD3(10 * cos(angle), 10 * sin(angle), z)
        }
        // Centred on angle pi, away from the seam. One radian of a radius-10 cylinder, 10 high.
        let p = [
            corner(.pi - 0.5, 0), corner(.pi + 0.5, 0), corner(.pi + 0.5, 10),
            corner(.pi - 0.5, 10),
        ]
        for reversed in [[1, 3], [2], [1, 2, 3], [1]] {
            var lines: [Wire] = []
            for i in 0..<4 {
                let from = p[i]
                let to = p[(i + 1) % 4]
                let line =
                    reversed.contains(i)
                    ? Wire.line(from: to, to: from) : Wire.line(from: from, to: to)
                lines.append(try #require(line))
            }
            let boundary = try #require(Wire.join(lines))
            let face = try #require(Shape.face(from: cylinder, boundary: boundary), "\(reversed)")
            #expect(face.isValid, "\(reversed)")
            let area = try #require(face.surfaceArea, "\(reversed)")
            #expect(abs(area - 100) < 1e-6, "\(reversed)")
        }
    }
}
