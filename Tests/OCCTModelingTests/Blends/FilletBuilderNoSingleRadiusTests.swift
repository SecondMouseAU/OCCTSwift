import Foundation
import OCCTSwift
import Testing

/// `radius(contour:)` on a contour that has no single radius, where OCCT throws
/// "Spine is not constant". `0` would read as a measured radius.
@Suite("Fillet radius of a contour with no single radius")
struct FilletBuilderNoSingleRadiusTests {

    private func builder() throws -> (FilletBuilder, Edge) {
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let edge = try #require(box.edges().first)
        return (try #require(FilletBuilder(shape: box)), edge)
    }

    private func expectNoRadius(_ fb: FilletBuilder, _ label: String) {
        #expect(fb.contourCount == 1, "\(label)")
        #expect(!fb.isConstant(contour: 1), "\(label)")
        #expect(fb.radius(contour: 1) == -1, "\(label): \(fb.radius(contour: 1))")
    }

    @Test("an evolving contour answers -1")
    func evolving() throws {
        let (fb, edge) = try builder()
        #expect(fb.addEdge(edge, radius1: 1, radius2: 3))
        expectNoRadius(fb, "evolving")
        #expect(fb.build() != nil)
        expectNoRadius(fb, "evolving, built")
    }

    @Test("two radii set on an edge of the contour answer -1")
    func twoRadii() throws {
        let (fb, edge) = try builder()
        #expect(fb.addEdge(edge, radius: 1))
        #expect(fb.setTwoRadii(1, 3, contour: 1, edgeInContour: 1))
        expectNoRadius(fb, "two radii")
    }

    @Test("a reset contour answers -1")
    func reset() throws {
        let (fb, edge) = try builder()
        #expect(fb.addEdge(edge, radius: 1))
        #expect(fb.radius(contour: 1) == 1)
        fb.resetContour(1)
        expectNoRadius(fb, "reset")
    }
}
