import Testing

@testable import OCCTSwift

// OCCT makes no fillet or chamfer contour of an edge between tangent faces, or of one the shape
// does not hold, and says nothing. `FilletBuilder.addEdge` answered `true` for it, and
// `chamferedWithFullHistory` answered with the other edges chamfered and that one sharp (#3617).
// Measured by `Scripts/repro/3617/`.

/// A 10 mm box whose four upright edges are rounded at 2, so the line where a round meets a side
/// plane joins tangent faces, and the top rim is a chain of tangent edges.
private struct RoundedBox {
    let shape: Shape
    let rim: Edge
    let rimIndex: Int
    let tangent: Edge
    let tangentIndex: Int

    init() throws {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let upright = box.edges().filter {
            let (a, b) = $0.endpoints
            return abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9
        }
        try #require(upright.count == 4)
        shape = try #require(box.filleted(edges: upright, radius: 2))
        let edges = shape.edges()
        rimIndex = try #require(
            edges.firstIndex {
                let (a, b) = $0.endpoints
                return abs(a.y + 5) < 1e-6 && abs(b.y + 5) < 1e-6 && abs(a.z - 5) < 1e-6
                    && abs(b.z - 5) < 1e-6
            })
        tangentIndex = try #require(
            edges.firstIndex {
                let (a, b) = $0.endpoints
                return abs(a.x + 3) < 1e-6 && abs(b.x + 3) < 1e-6 && abs(a.y + 5) < 1e-6
                    && abs(b.y + 5) < 1e-6 && abs(a.z - b.z) > 9
            })
        rim = edges[rimIndex]
        tangent = edges[tangentIndex]
    }
}

@Suite("A blend request OCCT makes no contour of is refused (#3617)")
struct BlendNoContourTests {

    @Test("FilletBuilder refuses a tangent edge and a foreign edge, and records neither")
    func filletAdds() throws {
        let box = try RoundedBox()
        let other = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let foreign = try #require(other.edges().first)
        let builder = try #require(FilletBuilder(shape: box.shape))
        for edge in [box.tangent, foreign] {
            #expect(!builder.addEdge(edge, radius: 1))
            #expect(!builder.addEdge(edge, radius1: 1, radius2: 2))
        }
        #expect(builder.contourCount == 0)

        // The refused calls left nothing behind.
        #expect(builder.addEdge(box.rim, radius: 1))
        let fresh = try #require(FilletBuilder(shape: box.shape))
        #expect(fresh.addEdge(box.rim, radius: 1))
        let built = try #require(builder.build()?.volume)
        let wanted = try #require(fresh.build()?.volume)
        #expect(abs(built - wanted) < 1e-6)
    }

    @Test("a second add for an edge in a contour is applied, so it still answers true")
    func secondAdd() throws {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let edge = box.edges()[0]
        let twice = try #require(FilletBuilder(shape: box))
        #expect(twice.addEdge(edge, radius: 1))
        #expect(twice.addEdge(edge, radius: 3))
        let once = try #require(FilletBuilder(shape: box))
        #expect(once.addEdge(edge, radius: 3))
        let built = try #require(twice.build()?.volume)
        let wanted = try #require(once.build()?.volume)
        #expect(abs(built - wanted) < 1e-6)
    }

    @Test("chamferedWithFullHistory refuses a list naming a tangent edge")
    func historyChamfer() throws {
        let box = try RoundedBox()
        for edges in [[box.tangentIndex], [box.rimIndex, box.tangentIndex]] {
            #expect(
                box.shape.chamferedWithFullHistory(distance: 1, edges: edges) == nil, "\(edges)")
        }
        #expect(box.shape.chamferedWithFullHistory(distance: 1, edges: [box.rimIndex]) != nil)
        // A repeat asks for what the contour already has, and stands.
        #expect(
            box.shape.chamferedWithFullHistory(distance: 1, edges: [box.rimIndex, box.rimIndex])
                != nil)
    }

    @Test("a reconstructor chamfer of all edges leaves tangent seams out and keeps its history")
    func reconstructorChamferAll() throws {
        let extrude = FeatureSpec.Extrude(
            profilePoints2D: [
                SIMD2(0, 0), SIMD2(20, 0), SIMD2(20, 20), SIMD2(0, 20),
            ],
            planeOrigin: .zero, planeNormal: SIMD3(0, 0, 1),
            length: 10, id: "block")
        let fillet = FeatureSpec.Fillet(
            edgeSelector: .nearPoint(SIMD3(0, 0, 5), tolerance: 1), radius: 3, id: "round")
        let chamfer = FeatureSpec.Chamfer(edgeSelector: .all, distance: 0.5, id: "bevel")
        let result = FeatureReconstructor.build(
            from: [.extrude(extrude), .fillet(fillet), .chamfer(chamfer)])
        #expect(result.fulfilled.contains("round"))
        #expect(result.fulfilled.contains("bevel"), "\(result.skipped)")
        #expect(result.histories["bevel"] != nil)
    }
}
