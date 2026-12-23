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
        #expect(diaCount == 1)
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

    @Test("A hole through a rounded plate still gets its diameter (#3654)")
    func holeInRoundedPlate() throws {
        let drill = try #require(Shape.cylinder(radius: 4, height: 40))
        let plate = try roundedPlate()
        let holed = try #require(plate.subtracting(drill))
        #expect(try planCounts(holed).diameters == 1)
    }

    @Test("A circle split into several arcs gets one diameter (#3654)")
    func splitHole() throws {
        let block = try #require(Shape.box(width: 40, height: 30, depth: 10))
        let drill = try #require(Shape.cylinder(radius: 4, height: 40))
        let half = try #require(Shape.box(width: 20, height: 20, depth: 60))
        let left = try #require(drill.subtracting(half.translated(by: SIMD3(10, 0, 0))!))
        let right = try #require(drill.subtracting(half.translated(by: SIMD3(-10, 0, 0))!))
        let first = try #require(block.subtracting(left))
        let holed = try #require(first.subtracting(right))
        #expect(holed.edges().filter { $0.curveType == .circle }.count == 6)
        #expect(try planCounts(holed).diameters == 1)
    }

    /// The centre marks and diameters of a view along `direction`.
    private func holeAnnotations(
        _ shape: Shape, direction: SIMD3<Double> = SIMD3(0, 0, 1)
    ) throws -> (marks: [SIMD2<Double>], radii: [Double]) {
        let view = try #require(Drawing.project(shape, direction: direction))
        let marks = view.addAutoCentermarks(from: shape, viewDirection: direction).added
            .compactMap { annotation -> SIMD2<Double>? in
                if case .centermark(let mark) = annotation { return mark.centre }
                return nil
            }
        let radii = view.addAutoDimensions(from: shape, viewDirection: direction).added
            .compactMap { dimension -> Double? in
                if case .diameter(let diameter) = dimension { return diameter.radius }
                return nil
            }
        return (marks, radii.sorted())
    }

    private func drilled(_ holes: [(x: Double, radius: Double)]) throws -> Shape {
        var block = try #require(Shape.box(width: 40, height: 30, depth: 10))
        for hole in holes {
            let drill = try #require(Shape.cylinder(radius: hole.radius, height: 40))
            let moved = try #require(drill.translated(by: SIMD3(hole.x, 0, 0)))
            block = try #require(block.subtracting(moved))
        }
        return block
    }

    @Test("A through hole seen along its axis is annotated once")
    func throughHoleOnce() throws {
        let annotations = try holeAnnotations(drilled([(x: 0, radius: 4)]))
        #expect(annotations.marks.count == 1)
        #expect(annotations.radii.count == 1)
    }

    @Test("Two holes of one radius at different centres each keep their annotations")
    func twoHoles() throws {
        let annotations = try holeAnnotations(drilled([(x: -8, radius: 4), (x: 8, radius: 4)]))
        #expect(annotations.marks.count == 2)
        #expect(annotations.radii.count == 2)
    }

    @Test("A counterbore keeps a mark and a diameter for each of its two radii")
    func counterbore() throws {
        let holed = try drilled([(x: 0, radius: 3)])
        let bore = try #require(Shape.cylinder(radius: 6, height: 20))
        let raised = try #require(bore.translated(by: SIMD3(0, 0, 2)))
        let countered = try #require(holed.subtracting(raised))
        let annotations = try holeAnnotations(countered)
        #expect(annotations.marks.count == 2)
        #expect(annotations.radii.count == 2)
        #expect(abs((annotations.radii.first ?? 0) - 3) < 1e-6)
        #expect(abs((annotations.radii.last ?? 0) - 6) < 1e-6)
    }

    @Test("Rims that a tilted view shows apart are both annotated")
    func tiltedViewKeepsBothRims() throws {
        let annotations = try holeAnnotations(
            drilled([(x: 0, radius: 4)]), direction: SIMD3(0, 0.6, 0.8))
        #expect(annotations.marks.count == 2)
        #expect(annotations.radii.count == 2)
    }

    @Test("Overall extents of a meshed part are its geometry, not its triangulation")
    func meshedPartExtents() throws {
        let cylinder = try #require(Shape.cylinder(radius: 5, height: 6))
        let top = try #require(Drawing.topView(of: cylinder))
        _ = cylinder.mesh(linearDeflection: 0.5)
        let added = top.addAutoDimensions(from: cylinder, viewDirection: SIMD3(0, 0, 1)).added
        var extents: [String: Double] = [:]
        for case .linear(let dimension) in added {
            extents[dimension.id ?? ""] = dimension.value
        }
        let width = try #require(extents["auto-width"])
        let height = try #require(extents["auto-height"])
        #expect(abs(width - 10) < 1e-6, "width \(width)")
        #expect(abs(height - 10) < 1e-6, "height \(height)")
    }

    @Test("A part that is only a triangulation is dimensioned from it")
    func meshOnlyPartExtents() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("auto-dimension-mesh-only-\(UUID()).obj")
        defer { try? FileManager.default.removeItem(at: url) }
        let box = try #require(Shape.box(width: 10, height: 6, depth: 4))
        try box.writeOBJ(to: url)
        let loaded = try #require(Document.loadOBJ(fromPath: url.path)?.allShapes().first)
        let top = try #require(Drawing.topView(of: box))
        let added = top.addAutoDimensions(from: loaded, viewDirection: SIMD3(0, 0, 1)).added
        let values = added.compactMap { dimension -> Double? in
            if case .linear(let linear) = dimension { return linear.value }
            return nil
        }.sorted()
        try #require(values.count == 2)
        #expect(abs(values[0] - 6) < 1e-2, "\(values)")
        #expect(abs(values[1] - 10) < 1e-2, "\(values)")
    }
}
