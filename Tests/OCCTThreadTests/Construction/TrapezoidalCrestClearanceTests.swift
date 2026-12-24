import Foundation
import Testing

@testable import OCCTSwift

/// ISO 2901's design profile gives a trapezoidal thread a crest clearance `ac`: the nut reaches
/// `D4 = d + 2 ac` and the screw's core is `d3 = d - P - 2 ac`, with the flanks, the pitch diameter,
/// the screw's outer diameter and the nut's bore unchanged.
///
/// Measured on the built solids: the share of one pitch that is groove, at one radius, along the
/// half-plane from the axis through +X. With 15 degree flanks and a pitch diameter `d2 = d - P / 2`
/// that share is `P / 2 -+ 2 (r - d2 / 2) tan 15` over `P`, for the nut and the screw.
@Suite("Trapezoidal threads built with ISO 2901 crest clearance")
struct TrapezoidalCrestClearanceTests {
    private static let up = SIMD3<Double>(0, 0, 1)

    private func spec(_ clearance: Double?) -> ThreadSpec {
        ThreadSpec(
            form: .trapezoidal, nominalDiameter: 16, pitch: 4, crestClearance: clearance)
    }

    /// The share of the pitch starting at `z = 8` that is outside `solid` at radius `r`: 40
    /// classified samples, and each change between two of them bisected to 1e-4 mm.
    private func outsideShare(_ solid: Shape, radius r: Double) -> Double {
        func outside(_ z: Double) -> Bool { solid.classifyPoint(SIMD3(r, 0, z)) == .outside }
        let samples = 40
        let step = 4.0 / Double(samples)
        var total = 0.0
        var a = 8.0
        var wasOutside = outside(a)
        for i in 1...samples {
            let b = 8 + step * Double(i)
            let isOutside = outside(b)
            if isOutside == wasOutside {
                if isOutside { total += b - a }
            } else {
                var (low, high) = (a, b)
                while high - low > 1e-4 {
                    let middle = (low + high) / 2
                    if outside(middle) == wasOutside { low = middle } else { high = middle }
                }
                total += wasOutside ? (low + high) / 2 - a : b - (low + high) / 2
            }
            a = b
            wasOutside = isOutside
        }
        return total / 4
    }

    private func flank(_ r: Double) -> Double {
        2 * (r - 7) * tan(15 * Double.pi / 180) / 4
    }

    @Test("the nut reaches D4 = d + 2 ac on the same flanks and bore")
    func nutHasClearanceAtTheMajorDiameter() throws {
        let cleared = spec(0.25)
        #expect(cleared.minorDiameter == 12)
        let block = try #require(Shape.cylinder(radius: 12, height: 20))
        let bore = try #require(
            Shape.cylinder(radius: 6, height: 22)?.translated(by: SIMD3(0, 0, -1)))
        let body = try #require(block.subtracting(bore))
        let nut = try #require(
            body.threadedHole(axisOrigin: .zero, axisDirection: Self.up, spec: cleared, depth: 20))
        #expect(nut.isValid)
        // At the basic major radius 8, past it, and at the pitch line.
        for r in [7.0, 8.0, 8.2] {
            let got = outsideShare(nut, radius: r)
            #expect(abs(got - (0.5 - flank(r))) < 0.003, "groove share \(got) at radius \(r)")
        }
        #expect(outsideShare(nut, radius: 8.27) == 0, "beyond D4 / 2 = 8.25")
    }

    @Test("the screw's core is d3 = d - P - 2 ac and its outer diameter stays d")
    func screwHasClearanceAtTheRoot() throws {
        let rod = try #require(Shape.cylinder(radius: 8, height: 20))
        let screw = try #require(
            rod.threadedShaft(
                axisOrigin: .zero, axisDirection: Self.up, spec: spec(0.25), length: 20))
        #expect(screw.isValid)
        for r in [5.8, 7.0, 7.9] {
            let got = outsideShare(screw, radius: r)
            #expect(abs(got - (0.5 + flank(r))) < 0.003, "groove share \(got) at radius \(r)")
        }
        #expect(outsideShare(screw, radius: 5.73) == 0, "below d3 / 2 = 5.75")
        let box = try #require(screw.boundingBoxOptimal(useTriangulation: false))
        #expect(abs(box.max.x - 8) < 0.01, "crest at \(box.max.x)")
    }

    @Test("ISO 2901's ac by pitch, and nil off the table")
    func clearanceTable() {
        let cases: [(Double, Double?)] = [
            (1.5, 0.15), (2, 0.25), (5, 0.25), (6, 0.5), (12, 0.5), (14, 1), (44, 1),
            (1, nil), (5.5, nil), (13, nil), (48, nil),
        ]
        for (pitch, ac) in cases {
            #expect(ThreadSpec.isoTrapezoidalCrestClearance(pitch: pitch) == ac, "P \(pitch)")
        }
    }

    @Test("a clearance that cannot be built is refused, not dropped")
    func unusableClearanceIsRefused() throws {
        let rod = try #require(Shape.cylinder(radius: 8, height: 8))
        let unusable = [
            spec(-0.1), spec(.nan), spec(3),
            ThreadSpec(form: .iso68, nominalDiameter: 16, pitch: 4, crestClearance: 0.25),
        ]
        for one in unusable {
            #expect(
                rod.threadedShaft(
                    axisOrigin: .zero, axisDirection: Self.up, spec: one, length: 8) == nil,
                "\(one)")
        }
    }

    @Test("a spec stored without a clearance decodes to the basic profile")
    func storedSpecHasNoClearance() throws {
        let stored = #"{"form":"trapezoidal","nominalDiameter":16,"pitch":4,"leftHanded":false}"#
        let decoded = try JSONDecoder().decode(ThreadSpec.self, from: Data(stored.utf8))
        #expect(decoded.crestClearance == nil)
        #expect(decoded == spec(nil))
    }
}
