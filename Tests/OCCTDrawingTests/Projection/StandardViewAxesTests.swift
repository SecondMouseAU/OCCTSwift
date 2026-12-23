import Foundation
import Testing

@testable import OCCTSwift

@Suite("Standard views are Z up and share axes (#3641, #3655)")
struct StandardViewAxesTests {
    /// The corner of a view's edges farthest from the origin, which gives the signed directions.
    private func reach(_ drawing: Drawing?) throws -> (min: SIMD2<Double>, max: SIMD2<Double>) {
        let bounds = try #require(drawing?.bounds(includeAnnotations: false))
        return (bounds.min, bounds.max)
    }

    /// A box from the origin to (40, 30, 20), so that a mirrored axis changes the sign.
    private func cornerBox() throws -> Shape {
        let box = try #require(Shape.box(width: 40, height: 30, depth: 20))
        return try #require(box.translated(by: SIMD3(20, 15, 10)))
    }

    private func expect(
        _ drawing: Drawing?, from low: SIMD2<Double>, to high: SIMD2<Double>, _ name: Comment
    ) throws {
        let got = try reach(drawing)
        #expect(vectorLength(got.min - low) < 1e-5, name)
        #expect(vectorLength(got.max - high) < 1e-5, name)
    }

    @Test("Each view puts the expected model axes across and up the page")
    func modelAxes() throws {
        let box = try cornerBox()
        try expect(Drawing.topView(of: box), from: SIMD2(0, 0), to: SIMD2(40, 30), "top: +X, +Y")
        try expect(
            Drawing.frontView(of: box), from: SIMD2(0, 0), to: SIMD2(40, 20), "front: +X, +Z")
        try expect(
            Drawing.sideView(of: box), from: SIMD2(0, 0), to: SIMD2(30, 20), "side: +Y, +Z")
    }

    /// The page image of each model unit vector, from a segment starting at the origin.
    private func axisImages(_ view: (Shape) -> Drawing?) throws -> [SIMD2<Double>] {
        try (0..<3).map { axis in
            var tip = SIMD3<Double>.zero
            tip[axis] = 1
            let wire = try #require(Wire.line(from: .zero, to: tip))
            let probe = try #require(Shape.fromWire(wire))
            let got = try reach(view(probe))
            return got.min + got.max
        }
    }

    // OCCT's `V3d_TypeOfOrientation_Zup_AxoRight` is `V3d_XposYnegZpos`, with +Z up (#3655).
    @Test("The isometric view is OCCT's Z up right axonometric")
    func isometricAxes() throws {
        let images = try axisImages { Drawing.isometricView(of: $0) }
        let a = 1 / 2.0.squareRoot()
        let b = 1 / 6.0.squareRoot()
        #expect(vectorLength(images[0] - SIMD2(a, -b)) < 1e-5, "+X right and down")
        #expect(vectorLength(images[1] - SIMD2(a, b)) < 1e-5, "+Y right and up")
        #expect(vectorLength(images[2] - SIMD2(0, 2 * b)) < 1e-5, "+Z straight up")
        let eye = try #require(standardViewEyeDirection({ Drawing.isometricView(of: $0) }))
        #expect(vectorLength(eye - SIMD3(1, -1, 1) / 3.0.squareRoot()) < 1e-6)
    }

    @Test("The fast isometric view has the same frame as the exact one")
    func fastIsometricAxes() throws {
        // Polygon HLR draws faces only, so a box from the origin stands in for the unit axes.
        let drawing = try #require(Drawing.fastIsometricView(of: try cornerBox()))
        let a = 1 / 2.0.squareRoot()
        let b = 1 / 6.0.squareRoot()
        try expect(
            drawing, from: SIMD2(0, -40 * b), to: SIMD2(70 * a, 70 * b), "fast isometric")
    }

    /// A cube of side 20 with a hole along `axis` that is off centre in the other two directions.
    private func drilled(along axis: SIMD3<Double>) throws -> Shape {
        let box = try #require(Shape.box(width: 20, height: 20, depth: 20))
        let offset = SIMD3<Double>(3, 4, 5) * (SIMD3<Double>(1, 1, 1) - axis)
        let drill = try #require(
            Shape.cylinder(at: offset - 20 * axis, direction: axis, radius: 2, height: 40))
        return try #require(box.subtracting(drill))
    }

    private func markCentres(_ result: Drawing.AutoCentermarkResult) -> [SIMD2<Double>] {
        result.added.compactMap {
            if case .centermark(let mark) = $0 { return mark.centre }
            return nil
        }
    }

    @Test("Centre marks land on the hole in the front and side views, from either direction")
    func centremarks() throws {
        let front = try drilled(along: SIMD3(0, 1, 0))
        for direction in [SIMD3<Double>(0, -1, 0), SIMD3(0, 1, 0)] {
            let view = try #require(Drawing.frontView(of: front))
            let centres = markCentres(
                view.addAutoCentermarks(from: front, viewDirection: direction))
            #expect(centres.count == 2)
            for centre in centres { #expect(vectorLength(centre - SIMD2(3, 5)) < 1e-9) }
        }
        let side = try drilled(along: SIMD3(1, 0, 0))
        let view = try #require(Drawing.sideView(of: side))
        let centres = markCentres(
            view.addAutoCentermarks(from: side, viewDirection: SIMD3(1, 0, 0)))
        #expect(centres.count == 2)
        for centre in centres { #expect(vectorLength(centre - SIMD2(4, 5)) < 1e-9) }
    }

    @Test("A centre mark on the isometric view uses the view's own axes")
    func isometricAnnotationFrame() throws {
        let box = try cornerBox()
        let view = try #require(Drawing.isometricView(of: box))
        let frame = view.frame(for: SIMD3(1, -1, 1))
        #expect(vectorLength(frame.right - SIMD3(1, 1, 0) / 2.0.squareRoot()) < 1e-9)
        #expect(vectorLength(frame.up - SIMD3(-1, 1, 2) / 6.0.squareRoot()) < 1e-9)
    }

    @Test("Centre lines, overall dimensions and cutting planes use the front view's axes")
    func otherAnnotations() throws {
        let box = try cornerBox()
        let rod = try #require(
            Shape.cylinder(at: SIMD3(7, 0, 0), direction: SIMD3(0, 0, 1), radius: 2, height: 20))
        let view = try #require(Drawing.frontView(of: box))
        let up = SIMD3<Double>(0, -1, 0)

        let lines = view.addAutoCentrelines(from: rod, viewDirection: up)
        guard case .centreline(let line)? = lines.added.first else {
            Issue.record("expected a centreline")
            return
        }
        #expect(abs(line.from.x - 7) < 1e-9)
        #expect(abs(line.to.x - 7) < 1e-9)

        let dimensions = view.addAutoDimensions(from: box, viewDirection: up).added
        guard case .linear(let width)? = dimensions.first else {
            Issue.record("expected the width dimension")
            return
        }
        #expect(vectorLength(width.from - SIMD2(0, 0)) < 1e-6)
        #expect(vectorLength(width.to - SIMD2(40, 0)) < 1e-6)

        let cut = view.addCuttingPlaneLine(
            label: "A", cuttingPlaneOrigin: SIMD3(0, 0, 8), cuttingPlaneNormal: SIMD3(0, 0, 1),
            sectionViewDirection: SIMD3(0, 0, -1), viewDirection: up, traceLength: 60)
        guard case .cuttingPlaneLine(let trace)? = cut else {
            Issue.record("expected a cutting plane line")
            return
        }
        #expect(abs(trace.traceStart.y - 8) < 1e-9)
        #expect(abs(trace.traceEnd.y - 8) < 1e-9)
        #expect(vectorLength(trace.arrowDirection - SIMD2(0, -1)) < 1e-9)
    }
}
