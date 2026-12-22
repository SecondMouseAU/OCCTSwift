import Foundation
import Testing

@testable import OCCTSwift

// `clockwise:` on the angle-based arc factories: the arc still starts at `startAngle` and ends at
// `endAngle`, and runs the other way round. OCCT's own `Sense = false` does not give that (it
// keeps the counter-clockwise arc's points and runs them from `endAngle` back to `startAngle`),
// so a bridge that passed `clockwise` straight through as `Sense` would fail every check below
// that looks at which end is the start. Scripts/repro/3612 holds the probe behind the choice.
//
// Each case is checked three ways, since each says something the others do not: the start and end
// points (which angle is which end), the length (which of the two arcs), and the midpoint and
// travel direction (that it runs the other way, not just that the two ends are the right ones).
@Suite("Angle-based arc factories take a clockwise option")
struct ArcClockwiseTests {

    private let tau = 2 * Double.pi
    private let tolerance = 1e-9

    // (startAngle, endAngle) pairs: both orders of a quarter, a general pair, one starting outside
    // the first period, and one whose ends are less than a turn apart only after reduction.
    private let angles: [(Double, Double)] = [
        (.pi / 2, 0), (0, .pi / 2), (0.3, 2.2), (2.2, 0.3), (-1, 4), (7, 0.5),
    ]

    /// `x` reduced into `(0, 2 pi]`: a whole turn is a whole turn, not nothing.
    private func turns(_ x: Double) -> Double {
        var s = x.truncatingRemainder(dividingBy: tau)
        if s <= 0 { s += tau }
        return s
    }

    private func near(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ tol: Double = 1e-9) -> Bool {
        let d = a - b
        return (d * d).sum().squareRoot() < tol
    }

    private func near(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ tol: Double = 1e-9) -> Bool {
        let d = a - b
        return (d * d).sum().squareRoot() < tol
    }

    /// Cosine of the angle between two 2D vectors: 1 when they point the same way.
    private func cosine(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        (a * b).sum() / ((a * a).sum().squareRoot() * (b * b).sum().squareRoot())
    }

    // MARK: - Wire.arc

    /// The frame `gp_Ax2` gives each normal, from the `Wire.arc` doc comment: angle 0 on `x`, and
    /// angle pi / 2 on `y` (the normal crossed with `x`, so counter-clockwise about the normal).
    private let frames: [(normal: SIMD3<Double>, x: SIMD3<Double>, y: SIMD3<Double>)] = [
        (SIMD3(0, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 1, 0)),
        (SIMD3(0, 0, -1), SIMD3(-1, 0, 0), SIMD3(0, 1, 0)),
        (SIMD3(0, 1, 0), SIMD3(0, 0, 1), SIMD3(1, 0, 0)),
    ]

    @Test("Wire.arc: start, end, midpoint, direction and length in both senses")
    func wireArc() throws {
        let radius = 5.0
        let center = SIMD3<Double>(1, -2, 3)
        for frame in frames {
            func point(_ angle: Double) -> SIMD3<Double> {
                center + radius * (cos(angle) * frame.x + sin(angle) * frame.y)
            }
            func tangent(_ angle: Double) -> SIMD3<Double> {
                -sin(angle) * frame.x + cos(angle) * frame.y
            }
            for (start, end) in angles {
                for clockwise in [false, true] {
                    let label = "\(frame.normal) \(start) to \(end) clockwise \(clockwise)"
                    let wire = try #require(
                        Wire.arc(
                            center: center, radius: radius, startAngle: start, endAngle: end,
                            normal: frame.normal, clockwise: clockwise),
                        "\(label)")
                    let sweep = clockwise ? turns(start - end) : turns(end - start)
                    let direction = clockwise ? -1.0 : 1.0

                    let info = try #require(wire.curveInfo)
                    #expect(near(info.startPoint, point(start)), "start, \(label)")
                    #expect(near(info.endPoint, point(end)), "end, \(label)")
                    #expect(abs(info.length - radius * sweep) < 1e-8, "length, \(label)")

                    let mid = try #require(wire.point(at: 0.5))
                    #expect(near(mid, point(start + direction * sweep / 2)), "midpoint, \(label)")
                    let heading = try #require(wire.tangent(at: 0))
                    #expect(near(heading, direction * tangent(start), 1e-7), "heading, \(label)")
                }
            }
        }
    }

    @Test("Wire.arc: the default is counter-clockwise, and the two arcs make up the circle")
    func wireArcDefaultAndComplement() throws {
        for (start, end) in angles {
            let plain = try #require(
                Wire.arc(center: .zero, radius: 5, startAngle: start, endAngle: end))
            let ccw = try #require(
                Wire.arc(
                    center: .zero, radius: 5, startAngle: start, endAngle: end, clockwise: false))
            let cw = try #require(
                Wire.arc(
                    center: .zero, radius: 5, startAngle: start, endAngle: end, clockwise: true))
            let plainInfo = try #require(plain.curveInfo)
            let ccwInfo = try #require(ccw.curveInfo)
            let cwInfo = try #require(cw.curveInfo)
            #expect(near(plainInfo.startPoint, ccwInfo.startPoint))
            #expect(near(plainInfo.endPoint, ccwInfo.endPoint))
            #expect(abs(plainInfo.length - ccwInfo.length) < 1e-12)
            #expect(abs(ccwInfo.length + cwInfo.length - tau * 5) < 1e-8, "\(start) to \(end)")
        }
    }

    @Test("Wire.arc: a whole turn is the full circle either way, equal angles are refused")
    func wireArcWholeTurn() throws {
        for clockwise in [false, true] {
            let full = try #require(
                Wire.arc(
                    center: .zero, radius: 5, startAngle: 1, endAngle: 1 + tau,
                    clockwise: clockwise))
            let info = try #require(full.curveInfo)
            #expect(abs(info.length - tau * 5) < 1e-8)
            #expect(near(info.startPoint, SIMD3(5 * cos(1.0), 5 * sin(1.0), 0)))
            #expect(near(info.endPoint, info.startPoint))
            #expect(
                Wire.arc(center: .zero, radius: 5, startAngle: 1, endAngle: 1, clockwise: clockwise)
                    == nil)
            #expect(
                Wire.arc(center: .zero, radius: 0, startAngle: 0, endAngle: 1, clockwise: clockwise)
                    == nil)
        }
    }

    // The #3609 refusal: a sweep OCCT's edge builder reads as a whole turn is refused, in whichever
    // direction the sweep is measured. Moving `endAngle` away from `startAngle` by the sweep one
    // way is the sliver counter-clockwise and the long arc clockwise, and the other way is the
    // reverse.
    @Test("Wire.arc: a sweep under 1e-9 rad returns nil in both senses")
    func wireArcSliver() throws {
        let radius = 1000.0
        for sweep in [1.01e-10, 5e-10, 9e-10] {
            #expect(
                Wire.arc(center: .zero, radius: radius, startAngle: 1, endAngle: 1 + sweep) == nil,
                "counter-clockwise sweep \(sweep)")
            #expect(
                Wire.arc(
                    center: .zero, radius: radius, startAngle: 1, endAngle: 1 - sweep,
                    clockwise: true) == nil,
                "clockwise sweep \(sweep)")
        }
        // The control just above the threshold builds, at the right place, in both senses.
        for clockwise in [false, true] {
            let end = clockwise ? 1 - 2e-9 : 1 + 2e-9
            let wire = try #require(
                Wire.arc(
                    center: .zero, radius: radius, startAngle: 1, endAngle: end,
                    clockwise: clockwise))
            let info = try #require(wire.curveInfo)
            #expect(abs(info.length - radius * 2e-9) < 1e-9, "clockwise \(clockwise)")
            #expect(near(info.startPoint, SIMD3(radius * cos(1.0), radius * sin(1.0), 0), 1e-6))
            #expect(near(info.endPoint, SIMD3(radius * cos(end), radius * sin(end), 0), 1e-6))
        }
    }

    // MARK: - Curve2D.arcOfCircle

    @Test("Curve2D.arcOfCircle: start, end, midpoint, direction and length in both senses")
    func curve2DArcOfCircle() throws {
        let radius = 5.0
        let center = SIMD2<Double>(1, -2)
        func point(_ angle: Double) -> SIMD2<Double> {
            center + radius * SIMD2(cos(angle), sin(angle))
        }
        for (start, end) in angles {
            for clockwise in [false, true] {
                let label = "\(start) to \(end) clockwise \(clockwise)"
                let arc = try #require(
                    Curve2D.arcOfCircle(
                        center: center, radius: radius, startAngle: start, endAngle: end,
                        clockwise: clockwise),
                    "\(label)")
                let sweep = clockwise ? turns(start - end) : turns(end - start)
                let direction = clockwise ? -1.0 : 1.0

                #expect(near(arc.startPoint, point(start)), "start, \(label)")
                #expect(near(arc.endPoint, point(end)), "end, \(label)")
                let length = try #require(arc.length)
                #expect(abs(length - radius * sweep) < 1e-8, "length, \(label)")

                let mid = arc.point(at: 0.5 * (arc.domain.lowerBound + arc.domain.upperBound))
                #expect(near(mid, point(start + direction * sweep / 2)), "midpoint, \(label)")
                let travel = arc.d1(at: arc.domain.lowerBound).tangent
                let expected = direction * SIMD2(-sin(start), cos(start))
                #expect(cosine(travel, expected) > 1 - 1e-9, "heading, \(label)")
            }
        }
    }

    @Test("Curve2D.arcOfCircle: the default is counter-clockwise, whole turns and equal angles")
    func curve2DArcOfCircleDefaults() throws {
        for (start, end) in angles {
            let plain = try #require(
                Curve2D.arcOfCircle(center: .zero, radius: 5, startAngle: start, endAngle: end))
            let ccw = try #require(
                Curve2D.arcOfCircle(
                    center: .zero, radius: 5, startAngle: start, endAngle: end, clockwise: false))
            let cw = try #require(
                Curve2D.arcOfCircle(
                    center: .zero, radius: 5, startAngle: start, endAngle: end, clockwise: true))
            #expect(near(plain.startPoint, ccw.startPoint))
            #expect(near(plain.endPoint, ccw.endPoint))
            #expect(abs((plain.length ?? 0) - (ccw.length ?? -1)) < 1e-12)
            #expect(abs((ccw.length ?? 0) + (cw.length ?? 0) - tau * 5) < 1e-8)
        }
        for clockwise in [false, true] {
            let full = try #require(
                Curve2D.arcOfCircle(
                    center: .zero, radius: 5, startAngle: 1, endAngle: 1 + tau,
                    clockwise: clockwise))
            #expect(abs((full.length ?? 0) - tau * 5) < 1e-8)
            #expect(
                Curve2D.arcOfCircle(
                    center: .zero, radius: 5, startAngle: 1, endAngle: 1, clockwise: clockwise)
                    == nil)
            #expect(
                Curve2D.arcOfCircle(
                    center: .zero, radius: 0, startAngle: 0, endAngle: 1, clockwise: clockwise)
                    == nil)
        }
    }

    @Test("Curve2D.arcOfCircle: a sliver is a valid curve but builds no wire, in both senses")
    func curve2DArcOfCircleSliver() throws {
        let radius = 1000.0
        for clockwise in [false, true] {
            let sign = clockwise ? -1.0 : 1.0
            for sweep in [1.01e-10, 5e-10, 9e-10] {
                let sliver = try #require(
                    Curve2D.arcOfCircle(
                        center: .zero, radius: radius, startAngle: 1, endAngle: 1 + sign * sweep,
                        clockwise: clockwise))
                let length = try #require(sliver.length)
                #expect(abs(length - radius * sweep) < 1e-9, "curve, clockwise \(clockwise)")
                #expect(Wire.fromCurve2D(sliver) == nil, "wire, clockwise \(clockwise) \(sweep)")
            }
            let short = try #require(
                Curve2D.arcOfCircle(
                    center: .zero, radius: radius, startAngle: 1, endAngle: 1 + sign * 2e-9,
                    clockwise: clockwise))
            let wire = try #require(Wire.fromCurve2D(short))
            let info = try #require(wire.curveInfo)
            #expect(abs(info.length - radius * 2e-9) < 1e-9, "clockwise \(clockwise)")
            #expect(near(info.startPoint, SIMD3(radius * cos(1.0), radius * sin(1.0), 0), 1e-6))
        }
    }

    // MARK: - Curve2D.arcOfEllipse

    /// Length of the ellipse arc between two parameter angles, by Simpson's rule on the speed
    /// `sqrt(a^2 sin^2 t + b^2 cos^2 t)`; 20000 steps is exact to well under 1e-9 here.
    private func ellipseArcLength(_ a: Double, _ b: Double, from t0: Double, to t1: Double)
        -> Double
    {
        func speed(_ t: Double) -> Double {
            sqrt(a * a * sin(t) * sin(t) + b * b * cos(t) * cos(t))
        }
        let n = 20000
        let h = (t1 - t0) / Double(n)
        var sum = speed(t0) + speed(t1)
        for i in 1..<n { sum += speed(t0 + Double(i) * h) * (i % 2 == 1 ? 4 : 2) }
        return abs(sum * h / 3)
    }

    @Test("Curve2D.arcOfEllipse: start, end, midpoint, direction and length in both senses")
    func curve2DArcOfEllipse() throws {
        let major = 10.0
        let minor = 5.0
        let rotation = 0.4
        let center = SIMD2<Double>(1, -2)
        let xAxis = SIMD2(cos(rotation), sin(rotation))
        let yAxis = SIMD2(-sin(rotation), cos(rotation))
        func point(_ angle: Double) -> SIMD2<Double> {
            center + major * cos(angle) * xAxis + minor * sin(angle) * yAxis
        }
        for (start, end) in angles {
            for clockwise in [false, true] {
                let label = "\(start) to \(end) clockwise \(clockwise)"
                let arc = try #require(
                    Curve2D.arcOfEllipse(
                        center: center, majorRadius: major, minorRadius: minor,
                        rotation: rotation, startAngle: start, endAngle: end,
                        clockwise: clockwise),
                    "\(label)")
                let sweep = clockwise ? turns(start - end) : turns(end - start)
                let direction = clockwise ? -1.0 : 1.0

                #expect(near(arc.startPoint, point(start)), "start, \(label)")
                #expect(near(arc.endPoint, point(end)), "end, \(label)")
                let length = try #require(arc.length)
                let expected = ellipseArcLength(
                    major, minor, from: start, to: start + direction * sweep)
                #expect(abs(length - expected) < 1e-7, "length, \(label)")

                let mid = arc.point(at: 0.5 * (arc.domain.lowerBound + arc.domain.upperBound))
                #expect(near(mid, point(start + direction * sweep / 2), 1e-7), "midpoint, \(label)")
                let travel = arc.d1(at: arc.domain.lowerBound).tangent
                let heading =
                    direction
                    * (-major * sin(start) * xAxis + minor * cos(start) * yAxis)
                #expect(cosine(travel, heading) > 1 - 1e-9, "heading, \(label)")
            }
        }
    }

    @Test("Curve2D.arcOfEllipse: the default is counter-clockwise, and the arcs make a perimeter")
    func curve2DArcOfEllipseDefaults() throws {
        let perimeter = ellipseArcLength(10, 5, from: 0, to: tau)
        for (start, end) in angles {
            let plain = try #require(
                Curve2D.arcOfEllipse(
                    center: .zero, majorRadius: 10, minorRadius: 5, startAngle: start,
                    endAngle: end))
            let ccw = try #require(
                Curve2D.arcOfEllipse(
                    center: .zero, majorRadius: 10, minorRadius: 5, startAngle: start,
                    endAngle: end, clockwise: false))
            let cw = try #require(
                Curve2D.arcOfEllipse(
                    center: .zero, majorRadius: 10, minorRadius: 5, startAngle: start,
                    endAngle: end, clockwise: true))
            #expect(near(plain.startPoint, ccw.startPoint))
            #expect(near(plain.endPoint, ccw.endPoint))
            #expect(abs((plain.length ?? 0) - (ccw.length ?? -1)) < 1e-12)
            #expect(abs((ccw.length ?? 0) + (cw.length ?? 0) - perimeter) < 1e-7)
        }
        for clockwise in [false, true] {
            #expect(
                Curve2D.arcOfEllipse(
                    center: .zero, majorRadius: 10, minorRadius: 5, startAngle: 1, endAngle: 1,
                    clockwise: clockwise) == nil)
            #expect(
                Curve2D.arcOfEllipse(
                    center: .zero, majorRadius: 5, minorRadius: 10, startAngle: 0, endAngle: 1,
                    clockwise: clockwise) == nil)
        }
    }

    @Test("Curve2D.arcOfEllipse: a sliver is a valid curve but builds no wire, in both senses")
    func curve2DArcOfEllipseSliver() throws {
        for clockwise in [false, true] {
            let sign = clockwise ? -1.0 : 1.0
            let sliver = try #require(
                Curve2D.arcOfEllipse(
                    center: .zero, majorRadius: 1000, minorRadius: 600, startAngle: 1,
                    endAngle: 1 + sign * 5e-10, clockwise: clockwise))
            #expect(Wire.fromCurve2D(sliver) == nil, "clockwise \(clockwise)")
            let short = try #require(
                Curve2D.arcOfEllipse(
                    center: .zero, majorRadius: 1000, minorRadius: 600, startAngle: 1,
                    endAngle: 1 + sign * 2e-9, clockwise: clockwise))
            #expect(Wire.fromCurve2D(short) != nil, "clockwise \(clockwise)")
        }
    }

    // MARK: - Curve3D.arcOfEllipse(counterclockwise:)

    // Not changed by this option, and the doc comments say what it does: `counterclockwise: false`
    // is OCCT's `Sense = false`, which keeps the counter-clockwise arc's points and runs them from
    // `endAngle` back to `startAngle`. Pinned so that the sentence stays true.
    @Test("Curve3D.arcOfEllipse(counterclockwise: false) runs from endAngle back to startAngle")
    func curve3DArcOfEllipseIsUnchanged() throws {
        let z = SIMD3<Double>(0, 0, 1)
        let ccw = try #require(
            Curve3D.arcOfEllipse(
                center: .zero, normal: z, majorRadius: 10, minorRadius: 5, startAngle: 0,
                endAngle: .pi / 2))
        #expect(near(ccw.startPoint, SIMD3(10, 0, 0)))
        #expect(near(ccw.endPoint, SIMD3(0, 5, 0)))

        let flipped = try #require(
            Curve3D.arcOfEllipse(
                center: .zero, normal: z, majorRadius: 10, minorRadius: 5, startAngle: 0,
                endAngle: .pi / 2, counterclockwise: false))
        // The same short arc, from the end back to the start: not the clockwise arc from the start.
        #expect(near(flipped.startPoint, SIMD3(0, 5, 0)))
        #expect(near(flipped.endPoint, SIMD3(10, 0, 0)))
        let flippedLength = try #require(flipped.length)
        let ccwLength = try #require(ccw.length)
        #expect(abs(flippedLength - ccwLength) < 1e-9)
    }
}
