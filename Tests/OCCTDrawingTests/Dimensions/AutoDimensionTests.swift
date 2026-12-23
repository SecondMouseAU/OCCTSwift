import Foundation
import Testing

@testable import OCCTSwift

// MARK: - v0.149 #83: Drawing.addAutoDimensions

@Suite("v0.149 Drawing.addAutoDimensions")
struct AutoDimensionTests {
    @Test("Box front view produces two linear dimensions")
    func boxLinearExtents() {
        guard let box = Shape.box(width: 10, height: 5, depth: 3),
            let front = Drawing.frontView(of: box)
        else {
            Issue.record("setup nil")
            return
        }
        let result = front.addAutoDimensions(from: box, viewDirection: SIMD3(0, 1, 0))
        let linearCount = result.added.filter {
            if case .linear = $0 { return true } else { return false }
        }.count
        #expect(linearCount == 2)
    }

    @Test("Cylinder top view produces diameter + linear extents")
    func cylinderTopViewHasDiameters() {
        guard let cyl = Shape.cylinder(radius: 5, height: 20),
            let top = Drawing.topView(of: cyl)
        else {
            Issue.record("setup nil")
            return
        }
        let result = top.addAutoDimensions(from: cyl, viewDirection: SIMD3(0, 0, 1))
        let diaCount = result.added.filter {
            if case .diameter = $0 { return true } else { return false }
        }.count
        let linearCount = result.added.filter {
            if case .linear = $0 { return true } else { return false }
        }.count
        #expect(diaCount >= 1)
        #expect(linearCount == 2)
    }

    @Test("Cylinder side view skips edge-on circles")
    func cylinderSideViewEdgeOn() {
        guard let cyl = Shape.cylinder(radius: 5, height: 20),
            let front = Drawing.frontView(of: cyl)
        else {
            Issue.record("setup nil")
            return
        }
        let result = front.addAutoDimensions(from: cyl, viewDirection: SIMD3(0, 1, 0))
        let diaCount = result.added.filter {
            if case .diameter = $0 { return true } else { return false }
        }.count
        #expect(diaCount == 0)
    }

    @Test("minRadius filters small circles")
    func minRadiusFilters() {
        guard let cyl = Shape.cylinder(radius: 5, height: 20),
            let top = Drawing.topView(of: cyl)
        else {
            Issue.record("setup nil")
            return
        }
        let result = top.addAutoDimensions(
            from: cyl,
            viewDirection: SIMD3(0, 0, 1),
            minRadius: 100)
        let diaCount = result.added.filter {
            if case .diameter = $0 { return true } else { return false }
        }.count
        #expect(diaCount == 0)
    }

    /// The number of diameters and of all dimensions in a plan view from above.
    private func planCounts(_ shape: Shape) throws -> (diameters: Int, all: Int) {
        let up = SIMD3<Double>(0, 0, 1)
        let plan = try #require(Drawing.project(shape, direction: up))
        let added = plan.addAutoDimensions(from: shape, viewDirection: up).added
        let diameters = added.filter {
            if case .diameter = $0 { return true } else { return false }
        }.count
        return (diameters, added.count)
    }

    private func roundedPlate() throws -> Shape {
        let box = try #require(Shape.box(width: 40, height: 30, depth: 10))
        return try #require(box.filleted(radius: 3))
    }

    @Test("A plate with rounded edges and no hole gets only its two extents (#3654)")
    func filletArcs() throws {
        let plate = try roundedPlate()
        #expect(plate.edges().contains { $0.curveType == .circle })
        let counts = try planCounts(plate)
        #expect(counts.diameters == 0)
        #expect(counts.all == 2)
    }

    @Test("A hole through a rounded plate still gets a diameter per rim (#3654)")
    func holeInRoundedPlate() throws {
        let drill = try #require(Shape.cylinder(radius: 4, height: 40))
        let plate = try roundedPlate()
        let holed = try #require(plate.subtracting(drill))
        #expect(try planCounts(holed).diameters == 2)
    }

    @Test("A circle split into several arcs gets one diameter per rim (#3654)")
    func splitHole() throws {
        let block = try #require(Shape.box(width: 40, height: 30, depth: 10))
        let drill = try #require(Shape.cylinder(radius: 4, height: 40))
        let half = try #require(Shape.box(width: 20, height: 20, depth: 60))
        let left = try #require(drill.subtracting(half.translated(by: SIMD3(10, 0, 0))!))
        let right = try #require(drill.subtracting(half.translated(by: SIMD3(-10, 0, 0))!))
        let first = try #require(block.subtracting(left))
        let holed = try #require(first.subtracting(right))
        #expect(holed.edges().filter { $0.curveType == .circle }.count == 6)
        #expect(try planCounts(holed).diameters == 2)
    }
}
