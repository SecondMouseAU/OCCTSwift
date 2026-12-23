import Foundation
import Testing

@testable import OCCTSwift

// `BRepOffsetAPI_MakePipeShell` reports `IsDone()` and `MakeSolid()` true for solids that
// `BRepCheck_Analyzer` rejects, so the bridge checks before handing one over (#3680).
@Suite("pipeShell invalid solid")
struct PipeShellInvalidSolidTests {
    // The issue's cornered spine and a 4 x 4 profile square to its first leg.
    private func corner() throws -> (spine: Wire, profile: Wire) {
        let spine = try #require(
            Wire.path([SIMD3(0, 0, 0), SIMD3(12, 0, 0), SIMD3(12, 12, 0)], closed: false))
        let profile = try #require(
            Wire.path(
                [SIMD3(0, 2, 2), SIMD3(0, -2, 2), SIMD3(0, -2, -2), SIMD3(0, 2, -2)],
                closed: true))
        return (spine, profile)
    }

    @Test("a cornered spine with the default transition is refused")
    func corneredTransformed() throws {
        let (spine, profile) = try corner()
        #expect(
            Shape.pipeShell(
                spine: spine, profile: profile, mode: .correctedFrenet, transition: .transformed)
                == nil)
    }

    @Test("a cornered spine with a right or round corner transition is a valid solid")
    func corneredOtherTransitions() throws {
        let (spine, profile) = try corner()
        // Mitre: section area 16 times the spine length 24. Round: less by the outside of the bend.
        for (transition, expected) in [
            (PipeTransitionMode.rightCorner, 384.0), (.roundCorner, 380.566),
        ] {
            let solid = try #require(
                Shape.pipeShell(
                    spine: spine, profile: profile, mode: .correctedFrenet,
                    transition: transition))
            #expect(solid.shapeType == .solid)
            #expect(solid.isValid)
            #expect(abs((solid.volume ?? -1) - expected) < 1e-3)
        }
    }

    // The shell is not claimed to be a solid, so the check does not apply to it.
    @Test("the same cornered sweep is still returned as a shell")
    func corneredShell() throws {
        let (spine, profile) = try corner()
        let shell = try #require(
            Shape.pipeShell(
                spine: spine, profile: profile, mode: .correctedFrenet, transition: .transformed,
                solid: false))
        #expect(shell.shapeType == .shell)
    }

    @Test("a multi-section sweep takes the same check")
    func corneredMultiSection() throws {
        let (spine, profile) = try corner()
        #expect(
            Shape.pipeShellMultiSection(
                spine: spine, profiles: [profile], mode: .correctedFrenet) == nil)
    }

    @Test("a profile wider than the bend it turns is refused")
    func widerThanTheBend() throws {
        let arc = try #require(Wire.arc(center: .zero, radius: 1.5, startAngle: 0, endAngle: .pi))
        let profile = try #require(
            Wire.path(
                [SIMD3(-0.5, 0, -2), SIMD3(3.5, 0, -2), SIMD3(3.5, 0, 2), SIMD3(-0.5, 0, 2)],
                closed: true))
        #expect(Shape.pipeShell(spine: arc, profile: profile, mode: .correctedFrenet) == nil)
        #expect(
            Shape.pipeShell(spine: arc, profile: profile, mode: .correctedFrenet, solid: false)
                != nil)
    }

    // An open interpolated spline that returns to its start: MakeSolid() succeeds on a shell
    // with free edges.
    @Test("a spline spine that leaves the shell open is refused")
    func splineWithFreeEdges() throws {
        let spine = try #require(
            Wire.interpolate(
                through: [
                    SIMD3(10, 0, 0), SIMD3(0, 10, 4), SIMD3(-10, 0, 0), SIMD3(0, -10, -4),
                    SIMD3(10, 0, 0),
                ], closed: false))
        let profile = try #require(
            Wire.circle(origin: SIMD3(10, 0, 0), normal: SIMD3(0, 1, 0.4), radius: 1))
        #expect(Shape.pipeShell(spine: spine, profile: profile, mode: .frenet) == nil)
        #expect(Shape.pipeShell(spine: spine, profile: profile, mode: .frenet, solid: false) != nil)
    }
}
