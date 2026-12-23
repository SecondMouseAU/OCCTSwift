import Foundation
import Testing

@testable import OCCTSwift

// How OCCT spreads a `pipeShellWithLaw` scale law along the spine (#3682): arc length at each edge
// junction, the edge's curve parameter inside an edge (`BRepFill_Sweep`, `SetDomain` per edge).
//
// The section is centred on the spine, so the volume is the integral of its area over arc length.
// The expected values are that integral, taken numerically from the wire's own points.
@Suite("pipeShellWithLaw law parameter")
struct PipeShellLawParameterTests {
    private func spline() throws -> Wire {
        try #require(
            Wire.interpolate(through: [
                SIMD3(0, 0, 0), SIMD3(2, 0, 6), SIMD3(6, 3, 11), SIMD3(6, 8, 16),
                SIMD3(10, 9, 23),
            ]))
    }

    // A 4 x 4 square square to the spine's start.
    private func square(on spine: Wire) throws -> Wire {
        let tangent = try #require(spine.tangent(at: 0))
        let t = tangent.normalized
        let x = SIMD3<Double>(t.z, 0, -t.x).normalized
        let y = SIMD3<Double>(
            t.y * x.z - t.z * x.y, t.z * x.x - t.x * x.z, t.x * x.y - t.y * x.x)
        let origin = try #require(spine.point(at: 0))
        let corners = [(2.0, 2.0), (-2, 2), (-2, -2), (2, -2)]
        let points = corners.map { origin + x * $0.0 + y * $0.1 }
        return try #require(Wire.path(points, closed: true))
    }

    // Integral of 16 (1 + f)^2 ds along the spine, `f` being given as a function of the wire
    // parameter and of the arc length fraction.
    private func volume(
        of spine: Wire, f: (_ u: Double, _ arcFraction: Double) -> Double
    ) throws -> Double {
        let n = 4000
        var points: [SIMD3<Double>] = []
        for i in 0...n {
            points.append(try #require(spine.point(at: Double(i) / Double(n))))
        }
        var lengths: [Double] = []
        for i in 0..<n {
            let d = points[i + 1] - points[i]
            lengths.append((d.x * d.x + d.y * d.y + d.z * d.z).squareRoot())
        }
        let total = lengths.reduce(0, +)
        var sum = 0.0
        var run = 0.0
        for i in 0..<n {
            let law = 1 + f((Double(i) + 0.5) / Double(n), (run + lengths[i] / 2) / total)
            sum += 16 * law * law * lengths[i]
            run += lengths[i]
        }
        return sum
    }

    @Test("on one spline edge the law is linear in the curve parameter, not in arc length")
    func followsParameter() throws {
        let spine = try spline()
        let law = try #require(LawFunction.linear(from: 1, to: 2))
        let swept = try #require(
            Shape.pipeShellWithLaw(spine: spine, profile: try square(on: spine), law: law))
        let built = try #require(swept.volume)
        let byParameter = try volume(of: spine) { u, _ in u }
        let byArcLength = try volume(of: spine) { _, s in s }
        // The two readings are 1.4 % apart here, so the tolerance separates them.
        #expect(abs(byParameter - byArcLength) / byArcLength > 0.01)
        #expect(abs(built - byParameter) / byParameter < 1e-3)
    }

    @Test("the law's own parameter range does not change the mapping")
    func lawRangeIsRescaled() throws {
        let spine = try spline()
        let profile = try square(on: spine)
        let unit = try #require(LawFunction.linear(from: 1, to: 2))
        let wide = try #require(LawFunction.linear(from: 1, to: 2, parameterRange: 3...40))
        let a = try #require(Shape.pipeShellWithLaw(spine: spine, profile: profile, law: unit))
        let b = try #require(Shape.pipeShellWithLaw(spine: spine, profile: profile, law: wide))
        let first = try #require(a.volume)
        let second = try #require(b.volume)
        #expect(abs(first - second) < 1e-6)
    }

    @Test("a spine reparameterised by arc length makes the law follow arc length")
    func arcLengthSpine() throws {
        let spine = try spline()
        let edge = try #require(Shape.fromWire(spine)?.subShapes(ofType: .edge).first)
        let byLength = try #require(edge.curvilinearParameter())
        let lengthEdge = try #require(Edge(byLength))
        let reparameterised = try #require(Wire.wireFromEdges([lengthEdge]))
        let law = try #require(LawFunction.linear(from: 1, to: 2))
        let swept = try #require(
            Shape.pipeShellWithLaw(
                spine: reparameterised, profile: try square(on: reparameterised), law: law))
        let built = try #require(swept.volume)
        let byArcLength = try volume(of: spine) { _, s in s }
        #expect(abs(built - byArcLength) / byArcLength < 1e-3)
    }
}
