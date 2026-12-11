import Testing

@testable import OCCTSwift

/// What a fillet's or a chamfer's history says was deleted.
///
/// OCCT's two blend makers answer `IsDeleted` from a map of the result's faces, so every edge and
/// vertex read as deleted, survivors included (OCCT#1036). The bridge answers from the result.
///
/// Measured on a box: blending one edge removes that edge and its two ends, trims four edges and
/// leaves the other seven edges and six vertices as they were.
@Suite("Blend history deletion")
struct BlendDeletionHistoryTests {

    /// The three entry points that hand back a blend's history.
    enum Blend: CaseIterable {
        case fillet, variableFillet, chamfer

        func apply(to shape: Shape, edge: Int) -> (result: Shape, history: ShapeHistoryRef)? {
            switch self {
            case .fillet: shape.filletedWithFullHistory(radius: 2, edges: [edge])
            case .variableFillet:
                shape.filletedWithFullHistory(edge: edge, startRadius: 1, endRadius: 2)
            case .chamfer: shape.chamferedWithFullHistory(distance: 2, edges: [edge])
            }
        }
    }

    static func box() throws -> Shape {
        try #require(Shape.box(width: 20, height: 20, depth: 20))
    }

    static func survives(_ shape: Shape, in result: Shape, as type: ShapeType) -> Bool {
        result.subShapes(ofType: type).contains { $0.isSame(as: shape) }
    }

    /// Faces, edges and vertices a one-edge blend of a box deletes.
    static let deletedByOneEdge: [(type: ShapeType, count: Int)] = [
        (.face, 0), (.edge, 1), (.vertex, 2),
    ]

    @Test("one blended edge deletes itself and its two ends, nothing else")
    func oneEdge() throws {
        let box = try Self.box()
        let edgeCount = box.subShapes(ofType: .edge).count
        #expect(edgeCount == 12)

        for blend in Blend.allCases {
            for index in 0..<edgeCount {
                let (result, history) = try #require(blend.apply(to: box, edge: index))
                for (type, expected) in Self.deletedByOneEdge {
                    let deleted = box.subShapes(ofType: type).filter {
                        history.record(of: $0).isDeleted
                    }
                    #expect(deleted.count == expected, "\(blend) of edge \(index), \(type)")
                    for sub in deleted {
                        #expect(
                            !Self.survives(sub, in: result, as: type),
                            "\(blend) of edge \(index): a surviving \(type) reads deleted")
                    }
                }
            }
        }
    }

    // The other direction. On a box with a corner notched out, a chamfered edge can be split into
    // nothing: it is not in the result, nothing replaces it, and OCCT reads its split flag as
    // "not deleted".
    @Test("a sub-shape is deleted exactly when it is gone and nothing replaces it")
    func goneOrReplaced() throws {
        let tool = try #require(
            Shape.box(origin: SIMD3(5, 5, 5), width: 20, height: 20, depth: 20))
        let notched = try #require(try Self.box() - tool)
        var built = 0

        for index in 0..<notched.subShapes(ofType: .edge).count {
            guard
                let (result, history) = notched.chamferedWithFullHistory(
                    distance: 2, edges: [index])
            else { continue }
            built += 1
            for type in [ShapeType.face, .edge, .vertex] {
                for sub in notched.subShapes(ofType: type) {
                    let record = history.record(of: sub)
                    let gone = !Self.survives(sub, in: result, as: type)
                    #expect(
                        record.isDeleted == (gone && record.modified.isEmpty),
                        "chamfer of edge \(index), \(type)")
                }
            }
        }
        #expect(built > 0)
    }

    // `BRepGraph` reads the history through a `BRepTools_History` synthesized from the maker, a
    // second reader of the same answer.
    @Test("a graph that absorbs a blend deletes only the blended edge")
    func absorbed() throws {
        for blend in Blend.allCases {
            let box = try Self.box()
            let graph = try #require(BRepGraph(shape: box))
            let found = try #require(graph.findNode(for: box))
            let root = BRepGraph.NodeRef(kind: found.kind, index: found.index)
            let pinned = try box.subShapes(ofType: .edge).map { edge in
                let node = try #require(graph.findNode(for: edge))
                return BRepGraph.NodeRef(kind: node.kind, index: node.index)
            }

            let (result, history) = try #require(blend.apply(to: box, edge: 0))
            _ = try #require(
                graph.add(result, absorbing: history, inputRoots: [root], operationName: "blend"))

            #expect(pinned.filter { graph.historyIsDeleted($0) }.count == 1, "\(blend)")
        }
    }

    @Test("the incremental builders give the same answer")
    func builders() throws {
        let box = try Self.box()
        let edge = try #require(box.edges().first)
        let corner = try #require(box.subShapes(ofType: .vertex).first)

        let fillet = try #require(FilletBuilder(shape: box))
        #expect(fillet.addEdge(edge, radius: 2))
        let chamfer = try #require(ChamferBuilder(shape: box))
        #expect(chamfer.addEdge(edge, distance: 2))

        // Before a build there is no result to ask, so OCCT's own answer stands. Asking must not
        // build.
        #expect(fillet.isDeleted(corner))
        #expect(chamfer.isDeleted(corner))

        let filleted = try #require(fillet.build())
        let chamfered = try #require(chamfer.build())
        for (type, expected) in Self.deletedByOneEdge {
            let inputs = box.subShapes(ofType: type)
            let goneByFillet = inputs.filter { fillet.isDeleted($0) }
            let goneByChamfer = inputs.filter { chamfer.isDeleted($0) }
            #expect(goneByFillet.count == expected, "fillet, \(type)")
            #expect(goneByChamfer.count == expected, "chamfer, \(type)")
            #expect(!goneByFillet.contains { Self.survives($0, in: filleted, as: type) })
            #expect(!goneByChamfer.contains { Self.survives($0, in: chamfered, as: type) })
        }
    }
}
