import Foundation
import Testing

@testable import OCCTSwift

// #3658: isSelfIntersecting says yes or no. selfIntersectionFaults returns what
// BOPAlgo_ArgumentAnalyzer named.
@Suite("Self-intersection faulty sub-shapes")
struct SelfIntersectionFaults {

    private func overlappingBoxes() throws -> Shape {
        let first = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let second = try #require(first.translated(by: SIMD3(5, 5, 5)))
        return try #require(Shape.compound([first, second]))
    }

    @Test("a clean shape has no fault")
    func cleanShapeHasNone() throws {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let faults = try #require(box.selfIntersectionFaults(timeout: 0))
        #expect(faults.isEmpty)
        #expect(box.isSelfIntersecting(timeout: 0) == false)
    }

    /// Every result is returned, and each index resolves to the sub-shape that interferes: the two
    /// named by one fault touch each other, which a wrong index or a wrong type would not.
    @Test("interfering sub-shapes are named by type and index")
    func namedSubShapesInterfere() throws {
        let shape = try overlappingBoxes()
        #expect(shape.isSelfIntersecting(timeout: 0) == true)
        let faults = try #require(shape.selfIntersectionFaults(timeout: 0))
        #expect(faults.count > 1)
        for fault in faults {
            #expect(fault.subShapes.count == 2)
            let named = fault.subShapes.compactMap {
                shape.subShape(type: $0.type, index: $0.index)
            }
            #expect(named.count == fault.subShapes.count)
            if named.count == 2 {
                let gap = try #require(named[0].minDistance(to: named[1]))
                #expect(gap < 1e-6, "\(fault.subShapes) are \(gap) apart")
            }
        }
    }

    /// The seam faults of #3675 name one face each. A kernel that stops recording them turns this
    /// into an empty list, together with the known issues in SelfIntersectClosedLofts.
    @Test("a face named for interfering with itself is one sub-shape")
    func selfInterferingFaceIsNamedAlone() throws {
        let first = try #require(Wire.circle(origin: .zero, normal: SIMD3(0, 0, 1), radius: 4))
        let waist = try #require(
            Wire.circle(origin: SIMD3(0, 0, 5), normal: SIMD3(0, 0, 1), radius: 2))
        let top = try #require(
            Wire.circle(origin: SIMD3(0, 0, 10), normal: SIMD3(0, 0, 1), radius: 3))
        let ring = try #require(Shape.loft(profiles: [first, waist, top, first]))
        let faults = try #require(ring.selfIntersectionFaults(timeout: 0))
        #expect(faults.map(\.subShapes) == [[.init(type: .face, index: 0)]])
    }

    @Test("an argument the analyzer rejects is indeterminate, not clean")
    func rejectedArgumentIsIndeterminate() throws {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let empty = try #require(box.emptied)
        #expect(empty.selfIntersectionFaults(timeout: 0) == nil)
    }

    @Test("an analysis the timeout aborts is indeterminate, not clean")
    func abortedAnalysisIsIndeterminate() throws {
        let shape = try overlappingBoxes()
        #expect(shape.selfIntersectionFaults(timeout: 1e-7) == nil)
    }
}
