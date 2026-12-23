import Foundation
import Testing

@testable import OCCTSwift

// #1173 (Pass 4b duplication audit, #386): `emitCuttingPlaneLine`'s nested `arrow(at:)`
// (`DrawingDispatch.swift`) and `DrawingAnnotation.datumFeature`'s triangle-pointer block
// (`DrawingSymbols.swift`) independently re-derived the same "unit direction, its perpendicular,
// two base points offset by a half-width from a point set back along that direction" vector
// geometry, with unrelated naming and independently-chosen `backset`/`halfWidth` numbers -- a
// future change to either shape's proportions had to be found and re-applied twice, and the two
// were already inconsistent with each other (a 0.4x shouldered arrowhead vs. a 1.0x full wedge).
// No existing test asserted numeric tip/base/apex coordinates for either site: `cuttingPlaneRoundtrip`
// (`OCCTDrawingTests.swift`) only checks the annotation case round-trips, the golden795 tests
// (`OCCTIOTests.swift`) are byte-exact characterization of the current output rather than an
// assertion the constants are correct, and `datumFeature()` (`OCCTSurfaceTests.swift`) only counts
// annotation shapes.
//
// Fixed by extracting `arrowheadBasePoints(apex:direction:backset:halfWidth:)` (`DrawingStyle.swift`),
// a plain vector computation returning the two base points; both sites now call it with their own
// `backset`/`halfWidth` (unreconciled -- these are legitimately different symbols, an ISO 129
// arrowhead vs. an ISO 5459 datum triangle) instead of independently re-deriving the perpendicular
// offset by hand.
//
// (#1299: the split of `OCCTDrawingTests.swift` by `@Suite` moved `cuttingPlaneRoundtrip` onto
// `DrawingAppendTests.swift`, referenced above by its pre-split filename; the same file/suite,
// just relocated.)
//
// Every expected value below is derived independently with plain vector algebra (verified in
// Python before writing this file), never by calling `arrowheadBasePoints` itself except in the
// one test that directly probes it against that ground truth.
@Suite("#1173: arrowhead/triangle-pointer shared geometry")
struct Issue1173ArrowheadTriangleGeometryTests {

    // MARK: - Direct probe of the shared helper

    @Test("arrowheadBasePoints matches a hand-derived diagonal-direction ground truth")
    func arrowheadBasePointsMatchesHandDerivedGeometry() {
        // apex (10, 0), direction a 3-4-5 unit vector (3/5, 4/5), backset 5, halfWidth 2.5.
        // baseMid = apex - direction*backset = (10 - 3, 0 - 4) = (7, -4)
        // perp = (-4/5, 3/5); left = baseMid + perp*2.5 = (5, -2.5); right = baseMid - perp*2.5 = (9, -5.5)
        let (left, right) = arrowheadBasePoints(
            apex: SIMD2(10, 0), direction: SIMD2(3.0 / 5.0, 4.0 / 5.0),
            backset: 5, halfWidth: 2.5)
        #expect(abs(left.x - 5.0) < 1e-9)
        #expect(abs(left.y - (-2.5)) < 1e-9)
        #expect(abs(right.x - 9.0) < 1e-9)
        #expect(abs(right.y - (-5.5)) < 1e-9)
    }

    // MARK: - emitCuttingPlaneLine's arrow(at:), end to end

    /// `arrow(at:)` is `private`, reachable only through `emitCuttingPlaneLine`, itself `private`
    /// and reachable only by emitting a `.cuttingPlaneLine` annotation through a writer -- so this
    /// asserts the exact arrowhead-leg coordinates a real `DXFWriter` emits, rather than calling
    /// either function directly.
    ///
    /// `arrowDirection: SIMD2(0, 1)` is axis-aligned deliberately: `CuttingPlaneLine.init`
    /// normalizes it via `normalizedVector`, and only an already-unit axis-aligned vector survives
    /// that unchanged in binary floating point, which the DXF text comparison below (exact
    /// `%.6f`-formatted coordinates) needs.
    ///
    /// Hand-derived (arrowLen 8, arrowWidth 3, per-arrow backset 8*0.4=3.2, halfWidth 1.5):
    /// - `arrow(at: (0,0))`:   tip (0, 8);   base1 (-1.5, 4.8); base2 (1.5, 4.8)
    /// - `arrow(at: (100,0))`: tip (100, 8); base1 (98.5, 4.8); base2 (101.5, 4.8)
    @Test("emitCuttingPlaneLine's arrowheads match the shared-geometry hand-derived coordinates")
    func cuttingPlaneLineArrowheadsMatchHandDerivedGeometry() throws {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let drawing = try #require(Drawing.frontView(of: box))
        let line = try #require(
            DrawingAnnotation.CuttingPlaneLine(
                label: "T",
                traceStart: SIMD2(0, 0),
                traceEnd: SIMD2(100, 0),
                arrowDirection: SIMD2(0, 1)))
        drawing.append(.cuttingPlaneLine(line))

        let writer = DXFWriter()
        writer.collectFromDrawing(drawing)
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("1173_arrowhead_\(UUID()).dxf")
        defer { try? FileManager.default.removeItem(at: url) }
        try writer.write(to: url)
        let content = try String(contentsOf: url, encoding: .utf8)

        func expectLine(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ label: String) {
            #expect(content.contains(dxfLineBlock(a, b, layer: "TEXT")), "\(label)")
        }
        // start-side arrow: shaft, then both legs from the tip
        expectLine(SIMD2(0, 0), SIMD2(0, 8), "start shaft")
        expectLine(SIMD2(0, 8), SIMD2(-1.5, 4.8), "start tip->base1")
        expectLine(SIMD2(0, 8), SIMD2(1.5, 4.8), "start tip->base2")
        // end-side arrow
        expectLine(SIMD2(100, 0), SIMD2(100, 8), "end shaft")
        expectLine(SIMD2(100, 8), SIMD2(98.5, 4.8), "end tip->base1")
        expectLine(SIMD2(100, 8), SIMD2(101.5, 4.8), "end tip->base2")
    }

    // MARK: - datumFeature's triangle pointer, end to end

    /// The frame's centre is (4, 4) and the target (16, 20), so the direction is the 3-4-5
    /// triangle's (0.6, 0.8), and no axis alignment hides a perpendicular mistake.
    ///
    /// Base centred on the target, half width 3: (18.4, 18.2) and (13.6, 21.8). Apex 6 back towards
    /// the frame: (12.4, 15.2). The leader leaves the frame's top edge at (7, 8).
    @Test("datumFeature's triangle stands with its base on the target")
    func datumFeatureTriangleMatchesHandDerivedGeometry() {
        let annotations = DrawingAnnotation.datumFeature(
            label: "A", at: SIMD2(0, 0), pointingTo: SIMD2(16, 20))

        let fills: [DrawingAnnotation.FilledPolygon] = annotations.compactMap {
            if case .filledPolygon(let fill) = $0 { return fill }
            return nil
        }
        #expect(fills.count == 1)
        let expected = [SIMD2(12.4, 15.2), SIMD2(18.4, 18.2), SIMD2(13.6, 21.8)]
        let points = fills.first?.points ?? []
        #expect(points.count == expected.count)
        for (point, want) in zip(points, expected) {
            #expect(vectorLength(point - want) < 1e-9, "\(point) is not \(want)")
        }

        // The leader is the one line after the four of the frame.
        let lines: [DrawingAnnotation.Centreline] = annotations.compactMap {
            if case .centreline(let line) = $0 { return line }
            return nil
        }
        #expect(lines.count == 5)
        if let leader = lines.last {
            #expect(vectorLength(leader.from - SIMD2(7, 8)) < 1e-9, "\(leader.from)")
            #expect(vectorLength(leader.to - SIMD2(12.4, 15.2)) < 1e-9, "\(leader.to)")
        }
    }

    @Test("datumFeature draws no leader where the triangle reaches the frame")
    func datumFeatureCloseToTarget() {
        let annotations = DrawingAnnotation.datumFeature(
            label: "A", at: SIMD2(0, 0), pointingTo: SIMD2(4, 12))
        let lineCount = annotations.filter {
            if case .centreline = $0 { return true } else { return false }
        }.count
        #expect(lineCount == 4)
        let fillCount = annotations.filter {
            if case .filledPolygon = $0 { return true } else { return false }
        }.count
        #expect(fillCount == 1)
    }
}

/// Builds the exact substring `DXFExporter.entities()` emits for one `LINE` entity, so a test can
/// assert precise coordinates by containment rather than parsing the whole DXF text. Mirrors
/// `DXFExporter.swift`'s own `pair(_:)` helper and `entities()`'s per-`LINE` layout exactly.
/// Now uses the shared `DXFTestFormat.lineEntity` from DrawingTestFixtures.swift.
private func dxfLineBlock(_ a: SIMD2<Double>, _ b: SIMD2<Double>, layer: String) -> String {
    DXFTestFormat.lineEntity(from: a, to: b, layer: layer)
}
