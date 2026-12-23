import Testing

@testable import OCCTSwift

// #3627: `BRepOffsetAPI_ThruSections` with `isSolid` answers `IsDone` and a `TopoDS_Solid` for
// sections that enclose nothing: every section in one plane, or a stack that goes out and comes
// back. `BRepCheck_Analyzer` calls the flat one valid, so `isValid` cannot tell the caller. Asked
// for a solid, both `loft` overloads answer nil for it. A shell (`solid: false`) is unchanged.
@Suite("Loft Flat Solid")
struct LoftFlatSolidTests {
    private func circle(z: Double, radius: Double) throws -> Wire {
        try #require(
            Wire.circle(origin: SIMD3(0, 0, z), normal: SIMD3(0, 0, 1), radius: radius))
    }

    private func square(side: Double) throws -> Wire {
        let h = side / 2
        return try #require(
            Wire.polygon3D([SIMD3(-h, -h, 0), SIMD3(h, -h, 0), SIMD3(h, h, 0), SIMD3(-h, h, 0)]))
    }

    private func expectRefused(_ profiles: [Wire], _ label: String) {
        #expect(Shape.loft(profiles: profiles) == nil, "\(label)")
        for ruled in [true, false] {
            #expect(
                Shape.loft(profiles: profiles, solid: true, ruled: ruled) == nil,
                "\(label), ruled: \(ruled)")
        }
    }

    @Test("Profiles in one plane give no solid")
    func coplanarProfilesRefused() throws {
        let a = try circle(z: 0, radius: 4)
        let b = try circle(z: 0, radius: 2)
        let c = try circle(z: 0, radius: 1)
        expectRefused([a, b], "two concentric circles")
        expectRefused([a, b, c], "three concentric circles")
        expectRefused([try square(side: 4), try square(side: 2)], "two squares")
    }

    @Test("The same profile twice gives no solid")
    func repeatedProfileRefused() throws {
        let a = try circle(z: 0, radius: 4)
        expectRefused([a, a], "the same wire twice")
    }

    @Test("A stack that comes back to where it started gives no solid")
    func outAndBackRefused() throws {
        let a = try circle(z: 0, radius: 4)
        let b = try circle(z: 5, radius: 2)
        expectRefused([a, b, a], "a b a")
    }

    @Test("A vertex in the plane of the one profile gives no solid")
    func coplanarVertexRefused() throws {
        let a = try circle(z: 0, radius: 4)
        for ruled in [true, false] {
            #expect(
                Shape.loft(profiles: [a], solid: true, ruled: ruled, lastVertex: SIMD3(1, 0, 0))
                    == nil,
                "ruled: \(ruled)")
        }
    }

    @Test("A shell through profiles in one plane is still built")
    func coplanarShellStillBuilt() throws {
        let a = try circle(z: 0, radius: 4)
        let b = try circle(z: 0, radius: 2)
        let annulus = Double.pi * (4 * 4 - 2 * 2)
        for shell in [
            Shape.loft(profiles: [a, b], solid: false),
            Shape.loft(profiles: [a, b], solid: false, ruled: true),
        ] {
            let shape = try #require(shell)
            let area = try #require(shape.surfaceArea)
            #expect(abs(area - annulus) < 1e-6)
            #expect(shape.shapeType != .solid)
        }
    }

    // The refusal is on the mean thickness (volume over area) being within the kernel's confusion
    // tolerance, not on the volume being small: a thin solid is still a solid.
    @Test("A thin solid is still built")
    func thinSolidStillBuilt() throws {
        let a = try circle(z: 0, radius: 4)
        for gap in [1e-3, 1e-5] {
            let b = try circle(z: gap, radius: 4)
            for ruled in [true, false] {
                let shape = try #require(
                    Shape.loft(profiles: [a, b], solid: true, ruled: ruled), "gap \(gap)")
                let volume = try #require(shape.volume, "gap \(gap)")
                let expected = Double.pi * 16 * gap
                #expect(abs(volume - expected) < 1e-6 * expected, "gap \(gap), ruled: \(ruled)")
            }
        }
    }
}
