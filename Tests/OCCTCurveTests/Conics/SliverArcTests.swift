import Foundation
import Testing

@testable import OCCTSwift

// BRepBuilderAPI_MakeEdge reads two parameters of a periodic curve closer than
// Precision::PConfusion() (1e-9) as a whole period apart, so an arc trimmed shorter than that was
// built as the whole circle or ellipse. Every builder that takes a curve's own bounds now answers
// nil, and the arc just above the threshold is the control that says the builder still works.
@Suite("An arc shorter than 1e-9 rad is not built as the whole curve")
struct SliverArcEdgeTests {

    private let radius = 1000.0
    private let z = SIMD3<Double>(0, 0, 1)

    private func length(of shape: Shape?) -> Double? {
        shape.map { $0.edges().map(\.length).reduce(0, +) }
    }

    @Test("Wire.arc refuses a sweep OCCT reads as a whole turn")
    func wireArc() throws {
        for sweep in [1.01e-10, 5e-10, 9e-10] {
            #expect(
                Wire.arc(center: .zero, radius: radius, startAngle: 1, endAngle: 1 + sweep) == nil,
                "sweep \(sweep)")
        }
        let short = try #require(
            Wire.arc(center: .zero, radius: radius, startAngle: 1, endAngle: 1 + 2e-9))
        let shortLength = try #require(short.length)
        #expect(abs(shortLength - radius * 2e-9) < 1e-9)
        // A whole turn asked for is still a whole turn.
        let full = try #require(
            Wire.arc(center: .zero, radius: radius, startAngle: 0, endAngle: 2 * .pi))
        let fullLength = try #require(full.length)
        #expect(abs(fullLength - 2 * .pi * radius) < 1e-6)
    }

    @Test("Wire.fromCurve2D refuses a sliver circle or ellipse arc, which is itself a valid curve")
    func fromCurve2D() throws {
        let circle = try #require(
            Curve2D.arcOfCircle(center: .zero, radius: radius, startAngle: 1, endAngle: 1 + 5e-10))
        let circleLength = try #require(circle.length)
        #expect(abs(circleLength - radius * 5e-10) < 1e-9)
        #expect(Wire.fromCurve2D(circle) == nil)

        let ellipse = try #require(
            Curve2D.arcOfEllipse(
                center: .zero, majorRadius: radius, minorRadius: 600,
                startAngle: 1, endAngle: 1 + 5e-10))
        #expect(Wire.fromCurve2D(ellipse) == nil)

        let short = try #require(
            Curve2D.arcOfCircle(center: .zero, radius: radius, startAngle: 1, endAngle: 1 + 2e-9))
        let shortLength = try #require(Wire.fromCurve2D(short)?.length)
        #expect(abs(shortLength - radius * 2e-9) < 1e-9)
    }

    @Test("Shape.edgeFromCurve refuses a sliver ellipse arc or trimmed circle")
    func edgeFromCurve() throws {
        let ellipse = try #require(
            Curve3D.arcOfEllipse(
                center: .zero, normal: z, majorRadius: radius, minorRadius: 600,
                startAngle: 1, endAngle: 1 + 5e-10))
        #expect(Shape.edgeFromCurve(ellipse) == nil)

        let circle = try #require(Curve3D.circle(center: .zero, normal: z, radius: radius))
        let sliver = try #require(circle.trimmed(from: 1, to: 1 + 5e-10))
        #expect(Shape.edgeFromCurve(sliver) == nil)

        let short = try #require(circle.trimmed(from: 1, to: 1 + 2e-9))
        let shortLength = try #require(length(of: Shape.edgeFromCurve(short)))
        #expect(abs(shortLength - radius * 2e-9) < 1e-9)
        // The untrimmed circle is unaffected.
        let fullLength = try #require(length(of: Shape.edgeFromCurve(circle)))
        #expect(abs(fullLength - 2 * .pi * radius) < 1e-6)
    }

    @Test("Shape.edgeOnSurface refuses a sliver pcurve arc")
    func edgeOnSurface() throws {
        let plane = try #require(Surface.plane(origin: .zero, normal: z))
        let sliver = try #require(
            Curve2D.arcOfCircle(center: .zero, radius: radius, startAngle: 1, endAngle: 1 + 5e-10))
        #expect(Shape.edgeOnSurface(pcurve: sliver, surface: plane) == nil)

        let short = try #require(
            Curve2D.arcOfCircle(center: .zero, radius: radius, startAngle: 1, endAngle: 1 + 1e-6))
        let edge = try #require(Shape.edgeOnSurface(pcurve: short, surface: plane))
        #expect(edge.buildCurves3d())
        let shortLength = try #require(length(of: edge))
        #expect(abs(shortLength - radius * 1e-6) < 1e-9)
    }

    // Not a defect: the documented direction of the angle-based factories, pinned so that a change
    // to it is a decision rather than a side effect.
    @Test("An endAngle below startAngle is the rest of the circle, not a clockwise arc")
    func endBelowStart() throws {
        let threeQuarters = 3 * .pi / 2 * 5.0
        let wire = try #require(
            Wire.arc(center: .zero, radius: 5, startAngle: .pi / 2, endAngle: 0))
        let wireLength = try #require(wire.length)
        #expect(abs(wireLength - threeQuarters) < 1e-9)

        let curve = try #require(
            Curve2D.arcOfCircle(center: .zero, radius: 5, startAngle: .pi / 2, endAngle: 0))
        let curveLength = try #require(curve.length)
        #expect(abs(curveLength - threeQuarters) < 1e-9)

        // The documented way to ask for the clockwise quarter.
        let clockwise = try #require(
            Curve2D.arcThrough(
                SIMD2(0, 5), SIMD2(5 * cos(.pi / 4), 5 * sin(.pi / 4)), SIMD2(5, 0)))
        let clockwiseLength = try #require(clockwise.length)
        #expect(abs(clockwiseLength - .pi / 2 * 5) < 1e-9)
        #expect(abs(clockwise.startPoint.y - 5) < 1e-9)
        #expect(abs(clockwise.endPoint.x - 5) < 1e-9)
    }
}
