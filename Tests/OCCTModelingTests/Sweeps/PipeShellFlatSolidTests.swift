import Testing

@testable import OCCTSwift

// A profile whose plane holds the spine's tangent sweeps out no volume, and
// `BRepCheck_Analyzer` passes the flat solid `BRepOffsetAPI_MakePipeShell` closes around it. The
// three `pipeShell` sweeps refuse it on the measure "Loft Flat Solid" uses.
@Suite("pipeShell flat solid")
struct PipeShellFlatSolidTests {
    private func line() throws -> Wire {
        try #require(Wire.line(from: .zero, to: SIMD3(100, 0, 0)))
    }

    // A circle in the XY plane, and one in the XZ plane: both hold +X.
    private func edgeOnProfiles() throws -> [Wire] {
        [
            try #require(Wire.circle(radius: 2)),
            try #require(Wire.circle(origin: .zero, normal: SIMD3(0, 1, 0), radius: 2)),
        ]
    }

    @Test("an edge-on profile gives no solid")
    func edgeOnRefused() throws {
        let spine = try line()
        let law = try #require(LawFunction.linear(from: 1, to: 2, parameterRange: 0...1))
        for profile in try edgeOnProfiles() {
            for mode in [PipeSweepMode.frenet, .correctedFrenet] {
                #expect(Shape.pipeShell(spine: spine, profile: profile, mode: mode) == nil)
            }
            #expect(
                Shape.pipeShellMultiSection(spine: spine, profiles: [profile, profile]) == nil)
            #expect(Shape.pipeShellWithLaw(spine: spine, profile: profile, law: law) == nil)
        }
    }

    @Test("the edge-on sweep is still returned as a shell")
    func edgeOnShell() throws {
        let spine = try line()
        for profile in try edgeOnProfiles() {
            let shell = try #require(
                Shape.pipeShell(spine: spine, profile: profile, solid: false))
            #expect(shell.shapeType != .solid)
        }
    }

    // The refusal is on mean thickness within the kernel's confusion tolerance, not on a small
    // volume: a profile leaning 1e-4 rad off edge-on, or a tiny one, still encloses something.
    @Test("a nearly edge-on and a very small profile are still solids")
    func thinSolidsStillBuilt() throws {
        let spine = try line()
        let tilt = 1e-4
        let leaning = try #require(
            Wire.circle(origin: .zero, normal: SIMD3(tilt, 0, 1), radius: 2))
        let small = try #require(
            Wire.circle(origin: .zero, normal: SIMD3(1, 0, 0), radius: 1e-3))
        for (profile, expected) in [
            (leaning, Double.pi * 4 * 100 * tilt), (small, Double.pi * 1e-6 * 100),
        ] {
            let solid = try #require(
                Shape.pipeShell(spine: spine, profile: profile), "expected volume \(expected)")
            #expect(solid.shapeType == .solid)
            let volume = try #require(solid.volume)
            #expect(abs(volume - expected) < 1e-3 * expected)
        }
    }
}
