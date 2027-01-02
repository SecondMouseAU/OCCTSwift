import Foundation
import Testing

@testable import OCCTSwift

// `.timeLimit` is not applied on WASI: the runner's single-threaded timer reports "Time limit was
// exceeded" for a body that finished in milliseconds. A hang on wasm is caught by the suite's
// wall-clock cap in `Scripts/run-wasm-tests.sh`.
#if os(WASI)
    private let hangLimit: ConditionTrait = .enabled(if: true)
#else
    private let hangLimit: TimeLimitTrait = .timeLimit(.minutes(1))
#endif

// On a closed spine with a closed auxiliary spine, OCCT's guide law can point the section at the
// far side of the guide for a short stretch of the spine (#3684, `Scripts/repro/3684/`). The sweep
// answers `IsDone`, the solid passes `BRepCheck_Analyzer`, and its faces fold back on themselves,
// so a fine mesh of it does not finish. `pipeShell` refuses that result.
//
// The tests mesh at 0.5 / 0.5 only, which is bounded on the folded surface as well: it takes
// about a second and gives 14412 triangles here. The C++ probe of the same sweep gives 7346
// folded and 314 for the surface the sweep should have built. A kernel that builds the right
// surface passes these tests too, so they do not pin the refusal itself.
@Suite("pipeShell guided sweep fold")
struct GuidedSweepFoldTests {
    private struct Fixture {
        let spine: Wire
        let profile: Wire
        let guide: Wire
    }

    // A square of side 4 swept along a closed non-planar spline, steered by a closed spline
    // 3 to the inside of it.
    private func splineRing() throws -> Fixture {
        let points = (0..<8).map { i -> SIMD3<Double> in
            let a = Double(i) / 8 * 2 * .pi
            return SIMD3(12 * cos(a), 12 * sin(a), 3 * sin(2 * a))
        }
        let path = try #require(Wire.interpolate(through: points, closed: true))
        func side(_ u: Double) throws -> SIMD3<Double> {
            normalizedVector(crossProduct(SIMD3(0, 0, 1), try #require(path.tangent(at: u))))
        }
        let x = try side(0)
        let y = crossProduct(normalizedVector(try #require(path.tangent(at: 0))), x)
        let p = try #require(path.point(at: 0))
        let corners: [SIMD3<Double>] = [
            p + 2 * x + 2 * y, p - 2 * x + 2 * y, p - 2 * x - 2 * y, p + 2 * x - 2 * y,
        ]
        var offset: [SIMD3<Double>] = []
        for i in 0..<64 {
            let u = Double(i) / 64
            offset.append(try #require(path.point(at: u)) + 3 * (try side(u)))
        }
        return Fixture(
            spine: path,
            profile: try #require(Wire.path(corners, closed: true)),
            guide: try #require(Wire.interpolate(through: offset, closed: true)))
    }

    @Test("a closed guided sweep is not returned folded", hangLimit)
    func closedGuidedSweepIsNotFolded() throws {
        let ring = try splineRing()
        let swept = Shape.pipeShell(
            spine: ring.spine, profile: ring.profile, mode: .auxiliary(spine: ring.guide))
        if let swept {
            let mesh = try #require(swept.mesh(linearDeflection: 0.5, angularDeflection: 0.5))
            #expect(mesh.triangleCount < 1500, "the swept faces fold back on themselves")
        }
        let shell = Shape.pipeShell(
            spine: ring.spine, profile: ring.profile, mode: .auxiliary(spine: ring.guide),
            solid: false)
        if let shell {
            let mesh = try #require(shell.mesh(linearDeflection: 0.5, angularDeflection: 0.5))
            #expect(mesh.triangleCount < 1500, "the swept faces fold back on themselves")
        }
    }

    // The controls: a guard that refused every guided sweep would pass the test above.
    @Test("sound guided sweeps are still built", hangLimit)
    func soundGuidedSweepsAreBuilt() throws {
        // A closed guide the law follows all the way round: a circle inside a circle.
        let circle = try #require(Wire.circle(radius: 12))
        let inner = try #require(Wire.circle(radius: 9))
        let square = try #require(
            Wire.path(
                [SIMD3(14, 0, 2), SIMD3(10, 0, 2), SIMD3(10, 0, -2), SIMD3(14, 0, -2)],
                closed: true))
        let torus = try #require(
            Shape.pipeShell(spine: circle, profile: square, mode: .auxiliary(spine: inner)))
        #expect(torus.isValid)
        let volume = try #require(torus.volume)
        #expect(abs(volume - 16 * 2 * .pi * 12) < 0.01)
        let mesh = try #require(torus.mesh(linearDeflection: 0.05, angularDeflection: 0.1))
        #expect(mesh.triangleCount < 5000)

        // An open guide beside an open spine.
        let line = try #require(Wire.line(from: .zero, to: SIMD3(0, 0, 20)))
        let beside = try #require(Wire.line(from: SIMD3(5, 0, 0), to: SIMD3(5, 8, 20)))
        let round = try #require(Wire.circle(radius: 2))
        #expect(
            Shape.pipeShell(spine: line, profile: round, mode: .auxiliary(spine: beside)) != nil)
    }
}
