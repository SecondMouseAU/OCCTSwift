import Testing

@testable import OCCTSwift

// The builder drives the same `BRepOffsetAPI_ThruSections` as `Shape.loft`, which answers `IsDone`
// with a `TopoDS_Solid` of no volume for sections that enclose nothing. A solid builder refuses it
// at `build()`, on the same measure as `loft` (see "Loft Flat Solid"). A shell is unchanged.
@Suite("ThruSections Flat Solid")
struct ThruSectionsFlatSolidTests {
    private func section(z: Double, radius: Double) throws -> Shape {
        let wire = try #require(
            Wire.circle(origin: SIMD3(0, 0, z), normal: SIMD3(0, 0, 1), radius: radius))
        return try #require(Shape.fromWire(wire))
    }

    private func builder(_ sections: [Shape], solid: Bool, ruled: Bool) -> ThruSectionsBuilder {
        let builder = ThruSectionsBuilder(isSolid: solid, isRuled: ruled)
        for s in sections { builder.addWire(s) }
        return builder
    }

    @Test("Sections that enclose nothing give no solid")
    func flatSolidRefused() throws {
        let a = try section(z: 0, radius: 4)
        let b = try section(z: 0, radius: 2)
        let c = try section(z: 5, radius: 2)
        for (sections, label) in [
            ([a, b], "one plane"), ([a, a], "the same wire twice"), ([a, c, a], "out and back"),
        ] {
            for ruled in [true, false] {
                let flat = builder(sections, solid: true, ruled: ruled)
                #expect(!flat.build(), "\(label), ruled: \(ruled)")
                #expect(flat.shape == nil, "\(label), ruled: \(ruled)")
            }
        }
    }

    @Test("A vertex in the plane of the one section gives no solid")
    func coplanarVertexRefused() throws {
        let a = try section(z: 0, radius: 4)
        let tip = try #require(Shape.vertex(at: SIMD3(1, 0, 0)))
        for ruled in [true, false] {
            let flat = builder([a], solid: true, ruled: ruled)
            flat.addVertex(tip)
            #expect(!flat.build(), "ruled: \(ruled)")
            #expect(flat.shape == nil, "ruled: \(ruled)")
        }
    }

    @Test("A refused rebuild leaves no shape or face from the build before it")
    func refusedRebuildClearsResult() throws {
        let a = try section(z: 0, radius: 4)
        let b = try section(z: 5, radius: 2)
        let edge = try #require(a.subShapes(ofType: .edge).first)
        let reused = builder([a, b], solid: true, ruled: true)
        #expect(reused.build())
        #expect(reused.shape != nil)
        #expect(reused.generatedFace(from: edge) != nil)

        reused.addWire(a)
        #expect(!reused.build())
        #expect(reused.shape == nil)
        #expect(reused.generatedFace(from: edge) == nil)
    }

    @Test("A shell through sections in one plane is still built")
    func flatShellStillBuilt() throws {
        let a = try section(z: 0, radius: 4)
        let b = try section(z: 0, radius: 2)
        let annulus = Double.pi * (4 * 4 - 2 * 2)
        for ruled in [true, false] {
            let shell = builder([a, b], solid: false, ruled: ruled)
            #expect(shell.build())
            let shape = try #require(shell.shape)
            let area = try #require(shape.surfaceArea)
            #expect(abs(area - annulus) < 1e-6, "ruled: \(ruled)")
        }
    }

    @Test("A thin solid is still built")
    func thinSolidStillBuilt() throws {
        let a = try section(z: 0, radius: 4)
        let b = try section(z: 1e-5, radius: 4)
        for ruled in [true, false] {
            let thin = builder([a, b], solid: true, ruled: ruled)
            #expect(thin.build())
            let shape = try #require(thin.shape)
            let volume = try #require(shape.volume)
            let expected = Double.pi * 16 * 1e-5
            #expect(abs(volume - expected) < 1e-6 * expected, "ruled: \(ruled)")
        }
    }
}
