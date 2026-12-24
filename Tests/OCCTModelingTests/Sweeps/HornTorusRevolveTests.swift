import Foundation
import OCCTSwift
import Testing

/// Revolving an arc whose circle touches the axis, a horn torus.
///
/// Whether OCCT builds a `Geom_ToroidalSurface` for it turns on the last bit of the two radii, so
/// each case is walked round sixteen bearings. The expected area is `angle r^2` times the integral
/// of `1 + cos v` over the arc.
///
/// The expectations hold on every kernel: the bridge repairs the face, and a kernel holding the fix
/// for ledger row F0082 builds it right to begin with.
@Suite("Revolved horn torus")
struct HornTorusRevolveTests {

    private static let r = 3.0
    private static let centre = SIMD3<Double>(10, 5, 0)

    /// The arc from `v0` to `v1` of the meridian circle at `bearing`; `v = pi` is on the axis.
    private static func arc(bearing: Double, from v0: Double, to v1: Double) -> Wire? {
        let n = SIMD3(cos(bearing), sin(bearing), 0)
        func at(_ v: Double) -> SIMD3<Double> {
            centre + n * (r * (1 + cos(v))) + SIMD3(0, 0, r * sin(v))
        }
        return Wire.arc(start: at(v0), midpoint: at((v0 + v1) / 2), end: at(v1))
    }

    @Test("every bearing and angle gives a valid face of the same area")
    func areaDoesNotDependOnTheBearing() throws {
        let pi = Double.pi
        let meridians: [(name: String, from: Double, to: Double)] = [
            ("eighth from the axis", pi, 0.75 * pi),
            ("eighth to the axis", 0.75 * pi, pi),
            ("half from the axis", pi, 2 * pi),
        ]
        var tori = 0
        for meridian in meridians {
            let (v0, v1) = (meridian.from, meridian.to)
            let perRadian = Self.r * Self.r * abs((v1 + sin(v1)) - (v0 + sin(v0)))
            for step in 0..<16 {
                let bearing = Double(step) * pi / 8
                for angle in [pi / 2, 1.5 * pi, 2 * pi, -pi / 2] {
                    let wire = try #require(Self.arc(bearing: bearing, from: v0, to: v1))
                    let face = try #require(
                        Shape.revolve(
                            profile: wire, axisOrigin: Self.centre,
                            axisDirection: SIMD3(0, 0, 1), angle: angle))
                    let edge = try #require(Shape.fromWire(wire))
                    let swept = try #require(
                        edge.revolved(
                            axisOrigin: Self.centre, axisDirection: SIMD3(0, 0, 1), angle: angle))
                    let expected = abs(angle) * perRadian
                    let label = "\(meridian.name), bearing \(step), angle \(angle)"
                    for shape in [face, swept] {
                        let area = shape.faces().reduce(0) { $0 + $1.area() }
                        #expect(abs(area - expected) < 1e-6 * expected, "\(label): \(area)")
                        #expect(shape.isValid, "\(label)")
                    }
                    tori += face.faces().filter { $0.surfaceType == .torus }.count
                }
            }
        }
        // Without a torus surface among them, nothing above exercised the case.
        #expect(tori > 0)
    }
}
