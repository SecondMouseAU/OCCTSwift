import Testing

@testable import OCCTSwift

// `BRepFill_PipeShell::MakeSolid()` answers true for a solid that encloses nothing and for one
// `BRepCheck_Analyzer` rejects. `PipeShellBuilder.makeSolid()` refuses both, as the `pipeShell`
// sweeps do, and `shape` is then nil.
@Suite("PipeShellBuilder solid checks")
struct PipeShellBuilderSolidTests {
    private func builder(spine: Wire, profile: Wire) throws -> PipeShellBuilder {
        let spineShape = try #require(Shape.fromWire(spine))
        let profileShape = try #require(Shape.fromWire(profile))
        let builder = try #require(PipeShellBuilder(spine: spineShape))
        builder.add(profile: profileShape)
        return builder
    }

    @Test("an edge-on profile gives no solid")
    func edgeOnRefused() throws {
        let spine = try #require(Wire.line(from: .zero, to: SIMD3(100, 0, 0)))
        // A circle in the XY plane, and one in the XZ plane: both hold +X.
        let profiles = [
            try #require(Wire.circle(radius: 2)),
            try #require(Wire.circle(origin: .zero, normal: SIMD3(0, 1, 0), radius: 2)),
        ]
        for profile in profiles {
            let builder = try builder(spine: spine, profile: profile)
            #expect(builder.build())
            // The shell is not judged.
            #expect(builder.shape != nil)
            #expect(!builder.makeSolid())
            #expect(builder.shape == nil)
        }
    }

    @Test("a solid that fails BRepCheck is refused")
    func invalidRefused() throws {
        // A cornered spine under the transformed transition, which OCCT documents as building a
        // self-intersected shell.
        let spine = try #require(
            Wire.path([SIMD3(0, 0, 0), SIMD3(12, 0, 0), SIMD3(12, 12, 0)], closed: false))
        let profile = try #require(
            Wire.path(
                [SIMD3(0, 2, 2), SIMD3(0, -2, 2), SIMD3(0, -2, -2), SIMD3(0, 2, -2)],
                closed: true))
        let builder = try builder(spine: spine, profile: profile)
        builder.setTransition(.modified)
        #expect(builder.build())
        #expect(!builder.makeSolid())
        #expect(builder.shape == nil)
    }

    @Test("a profile across the spine is still a solid")
    func acrossStillBuilt() throws {
        let spine = try #require(Wire.line(from: .zero, to: SIMD3(100, 0, 0)))
        let profile = try #require(
            Wire.circle(origin: .zero, normal: SIMD3(1, 0, 0), radius: 2))
        let builder = try builder(spine: spine, profile: profile)
        #expect(builder.build())
        #expect(builder.makeSolid())
        let solid = try #require(builder.shape)
        #expect(solid.shapeType == .solid)
        let volume = try #require(solid.volume)
        #expect(abs(volume - Double.pi * 4 * 100) < 1e-6)
    }
}
