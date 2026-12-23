import Foundation
import Testing

@testable import OCCTSwift

// #3675: what BOPAlgo_ArgumentAnalyzer records for lofts that close on their first section, and for
// a loft folded back onto itself. The answers are the kernel's own (Scripts/repro/3675/), so the
// correct ones are written here as known issues: a kernel that starts giving them fails these tests,
// which is the signal to delete the wrapper and the caveat on isSelfIntersecting.
@Suite("Self-intersection of closed and folded lofts")
struct SelfIntersectClosedLofts {

    private func circle(z: Double, radius: Double) throws -> Wire {
        try #require(Wire.circle(origin: SIMD3(0, 0, z), normal: SIMD3(0, 0, 1), radius: radius))
    }

    /// The control: the same three sections left open.
    @Test("an open loft reads clean")
    func openLoftIsClean() throws {
        let solid = try #require(
            Shape.loft(profiles: [
                circle(z: 0, radius: 4), circle(z: 5, radius: 2), circle(z: 10, radius: 3),
            ]))
        #expect(solid.isSelfIntersecting(timeout: 0) == false)
    }

    @Test("a loft closed on its first section reads as self-intersecting (kernel)")
    func ringLoftReadsTrue() throws {
        let first = try circle(z: 0, radius: 4)
        let solid = try #require(
            Shape.loft(profiles: [
                first, circle(z: 5, radius: 2), circle(z: 10, radius: 3), first,
            ]))
        #expect(solid.isValid)
        let answer = solid.isSelfIntersecting(timeout: 0)
        #expect(answer != nil)
        withKnownIssue("#3675: the closing seam is recorded as a self-intersection") {
            #expect(answer == false)
        }
    }

    @Test("a torus lofted through three circles reads as self-intersecting (kernel)")
    func torusLoftReadsTrue() throws {
        let sections = try (0..<3).map { index -> Wire in
            let t = 2 * Double.pi * Double(index) / 3
            return try #require(
                Wire.circle(
                    origin: SIMD3(10 * cos(t), 10 * sin(t), 0),
                    normal: SIMD3(-sin(t), cos(t), 0), radius: 2))
        }
        let solid = try #require(Shape.loft(profiles: sections + [sections[0]]))
        #expect(solid.isValid)
        let answer = solid.isSelfIntersecting(timeout: 0)
        #expect(answer != nil)
        withKnownIssue("#3675: the closing seam is recorded as a self-intersection") {
            #expect(answer == false)
        }
    }

    @Test("a wall folded back onto itself reads clean (kernel)")
    func foldedLoftReadsFalse() throws {
        let solid = try #require(
            Shape.loft(profiles: [
                circle(z: 0, radius: 2), circle(z: 10, radius: 2), circle(z: 5, radius: 2),
            ]))
        #expect(solid.isValid)
        let answer = solid.isSelfIntersecting(timeout: 0)
        #expect(answer != nil)
        withKnownIssue("#3675: coincident sheets of one face are not recorded") {
            #expect(answer == true)
        }
    }
}
