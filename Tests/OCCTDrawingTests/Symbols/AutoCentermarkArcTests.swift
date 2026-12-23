import Foundation
import Testing

@testable import OCCTSwift

@Suite("Auto centre marks and centrelines leave fillets alone (#3640)")
struct AutoCentermarkArcTests {
    private let up = SIMD3<Double>(0, 0, 1)

    private func annotate(_ shape: Shape) throws -> (marks: Int, lines: Int, skipped: Int) {
        let plan = try #require(Drawing.project(shape, direction: up))
        let marks = plan.addAutoCentermarks(from: shape, viewDirection: up)
        let lines = plan.addAutoCentrelines(from: shape, viewDirection: up)
        return (marks.added.count, lines.added.count, marks.skipped.count + lines.skipped.count)
    }

    @Test("A plate with rounded edges and no hole gets no mark and no line")
    func filletedPlate() throws {
        let box = try #require(Shape.box(width: 40, height: 30, depth: 10))
        let plate = try #require(box.filleted(radius: 3))
        #expect(plate.faces().count > box.faces().count)
        #expect(!plate.revolutionAxes().isEmpty)
        let result = try annotate(plate)
        #expect(result.marks == 0)
        #expect(result.lines == 0)
        #expect(result.skipped == 0)
    }

    @Test("A hole through a rounded plate is still marked, top and bottom")
    func filletedPlateWithHole() throws {
        let box = try #require(Shape.box(width: 40, height: 30, depth: 10))
        let plate = try #require(box.filleted(radius: 3))
        let drill = try #require(Shape.cylinder(radius: 4, height: 40))
        let holed = try #require(plate.subtracting(drill))
        let plan = try #require(Drawing.project(holed, direction: up))
        let marks = plan.addAutoCentermarks(from: holed, viewDirection: up)
        #expect(marks.added.count == 2)
        // The hole's axis is parallel to the view, so it is the one skipped axis, and no
        // fillet axis is drawn or skipped.
        let lines = plan.addAutoCentrelines(from: holed, viewDirection: up)
        #expect(lines.added.isEmpty)
        #expect(lines.skipped.count == 1)
    }

    @Test("A circle split into two halves is one hole with one mark per end")
    func splitHole() throws {
        let block = try #require(Shape.box(width: 40, height: 30, depth: 10))
        let drill = try #require(Shape.cylinder(radius: 4, height: 40))
        // The hole is drilled as two half cylinders, which leaves each rim in three arcs: the two
        // cuts and the drill's own seam.
        let half = try #require(Shape.box(width: 20, height: 20, depth: 60))
        let left = try #require(drill.subtracting(half.translated(by: SIMD3(10, 0, 0))!))
        let right = try #require(drill.subtracting(half.translated(by: SIMD3(-10, 0, 0))!))
        let first = try #require(block.subtracting(left))
        let holed = try #require(first.subtracting(right))
        let arcs = holed.edges().filter { $0.curveType == .circle }
        #expect(arcs.count == 6)
        let result = try annotate(holed)
        #expect(result.marks == 2)
        #expect(result.skipped == 1)
    }

    @Test("A slot's semicircular ends get no mark")
    func slotEnds() throws {
        let box = try #require(Shape.box(width: 40, height: 30, depth: 10))
        let bar = try #require(Shape.box(width: 16, height: 8, depth: 40))
        let end = try #require(Shape.cylinder(radius: 4, height: 40))
        let slotted = try #require(
            box.subtracting(bar)?
                .subtracting(end.translated(by: SIMD3(8, 0, -20))!)?
                .subtracting(end.translated(by: SIMD3(-8, 0, -20))!))
        #expect(slotted.edges().contains { $0.curveType == .circle })
        let result = try annotate(slotted)
        #expect(result.marks == 0)
        #expect(result.lines == 0)
        #expect(result.skipped == 0)
    }

    @Test("A shaft with a flat along its whole length keeps its marks and its axis")
    func shaftWithFlat() throws {
        let shaft = try #require(Shape.cylinder(radius: 10, height: 30))
        let cutter = try #require(Shape.box(width: 20, height: 30, depth: 80))
        let flat = try #require(shaft.subtracting(cutter.translated(by: SIMD3(17, 0, 0))!))
        #expect(flat.faces().count > shaft.faces().count)
        let result = try annotate(flat)
        #expect(result.marks == 2)
        #expect(result.skipped == 1)
    }
}
