import Foundation
import Testing

@testable import OCCTSwift

// `BRepOffsetAPI_MakePipe` sweeps a wire into a shell and a face into a solid (#3679). The volumes
// below are Pappus: section area times the length of the path its centroid follows.
@Suite("sweep(profile:along:) solid")
struct PipeSweepSolidTests {
    private func square(half: Double) throws -> Wire {
        try #require(
            Wire.path(
                [
                    SIMD3(half, half, 0), SIMD3(-half, half, 0), SIMD3(-half, -half, 0),
                    SIMD3(half, -half, 0),
                ], closed: true))
    }

    @Test("a closed planar profile along a line is a solid")
    func squareAlongLine() throws {
        let path = try #require(Wire.line(from: .zero, to: SIMD3(0, 0, 20)))
        let swept = try #require(Shape.sweep(profile: try square(half: 2), along: path))
        #expect(swept.shapeType == .solid)
        #expect(swept.isValid)
        #expect(swept.faceCount == 6)
        #expect(abs((swept.volume ?? -1) - 320) < 1e-6)
    }

    @Test("a profile wound against the path tangent still has positive volume")
    func reversedProfile() throws {
        let forward = try square(half: 2)
        let backward = try #require(
            Wire.path(
                [SIMD3(2, -2, 0), SIMD3(-2, -2, 0), SIMD3(-2, 2, 0), SIMD3(2, 2, 0)],
                closed: true))
        let path = try #require(Wire.line(from: .zero, to: SIMD3(0, 0, 20)))
        for profile in [forward, backward] {
            let swept = try #require(Shape.sweep(profile: profile, along: path))
            #expect(swept.shapeType == .solid)
            #expect(abs(swept.signedVolume - 320) < 1e-6)
        }
    }

    @Test("a circle along an arc is a solid of the Pappus volume")
    func circleAlongArc() throws {
        let profile = try #require(
            Wire.circle(origin: SIMD3(50, 0, 0), normal: SIMD3(0, 1, 0), radius: 1))
        let path = try #require(
            Wire.arc(center: .zero, radius: 50, startAngle: 0, endAngle: .pi / 2))
        let swept = try #require(Shape.sweep(profile: profile, along: path))
        #expect(swept.shapeType == .solid)
        #expect(swept.isValid)
        #expect(abs((swept.volume ?? -1) - .pi * 50 * .pi / 2) < 1e-6)
    }

    @Test("a closed path gives a solid with no end caps")
    func closedPath() throws {
        let path = try #require(Wire.circle(origin: .zero, normal: SIMD3(0, 0, 1), radius: 10))
        let profile = try #require(
            Wire.circle(origin: SIMD3(10, 0, 0), normal: SIMD3(0, 1, 0), radius: 2))
        let swept = try #require(Shape.sweep(profile: profile, along: path))
        #expect(swept.shapeType == .solid)
        #expect(swept.isValid)
        #expect(swept.faceCount == 1)
        #expect(abs((swept.volume ?? -1) - 2 * .pi * .pi * 10 * 4) < 1e-6)
    }

    @Test("an open profile can only be a shell")
    func openProfile() throws {
        let profile = try #require(Wire.line(from: SIMD3(-2, 0, 0), to: SIMD3(2, 0, 0)))
        let path = try #require(Wire.line(from: .zero, to: SIMD3(0, 0, 20)))
        let swept = try #require(Shape.sweep(profile: profile, along: path))
        #expect(swept.shapeType == .shell)
        #expect(swept.solidCount == 0)
        #expect(abs((swept.surfaceArea ?? -1) - 80) < 1e-6)
    }

    @Test("a closed non-planar profile has no plane face, so it is a shell")
    func nonPlanarProfile() throws {
        let profile = try #require(
            Wire.path(
                [SIMD3(2, 2, 0), SIMD3(-2, 2, 1), SIMD3(-2, -2, 0), SIMD3(2, -2, 1)],
                closed: true))
        let path = try #require(Wire.line(from: .zero, to: SIMD3(0, 0, 20)))
        let swept = try #require(Shape.sweep(profile: profile, along: path))
        #expect(swept.shapeType == .shell)
        #expect(swept.solidCount == 0)
    }

    @Test("a self-intersecting closed profile is refused")
    func bowtieProfile() throws {
        let profile = try #require(
            Wire.path(
                [SIMD3(-2, -2, 0), SIMD3(2, 2, 0), SIMD3(2, -2, 0), SIMD3(-2, 2, 0)],
                closed: true))
        let path = try #require(Wire.line(from: .zero, to: SIMD3(0, 0, 20)))
        #expect(Shape.sweep(profile: profile, along: path) == nil)
    }

    // MakePipe documents a G1 spine and builds anyway on a corner, with a self-intersecting result.
    @Test("a cornered path is refused rather than returned as an invalid solid")
    func corneredPath() throws {
        let path = try #require(
            Wire.path([SIMD3(0, 0, 0), SIMD3(12, 0, 0), SIMD3(12, 12, 0)], closed: false))
        let profile = try #require(
            Wire.path(
                [SIMD3(0, 2, 2), SIMD3(0, -2, 2), SIMD3(0, -2, -2), SIMD3(0, 2, -2)],
                closed: true))
        #expect(Shape.sweep(profile: profile, along: path) == nil)
    }

    @Test("a profile whose plane holds the path tangent sweeps no volume and is refused")
    func edgeOnProfile() throws {
        let path = try #require(Wire.line(from: .zero, to: SIMD3(100, 0, 0)))
        let profile = try #require(Wire.circle(radius: 2))  // in the XY plane, which holds +x
        #expect(Shape.sweep(profile: profile, along: path) == nil)
    }
}
