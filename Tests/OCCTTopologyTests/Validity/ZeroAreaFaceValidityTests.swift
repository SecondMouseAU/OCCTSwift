import Foundation
import Testing

@testable import OCCTSwift

// What `Shape.isValid` documents as not checked. These are OCCT's answers, not ours:
// BRepCheck_Wire::SelfIntersect tests an overlap for coincidence only between two lines, and its
// parameter-order test passes lines run opposite ways. A kernel that starts refusing one of these
// fails here, which is the signal to correct the documentation.
@Suite("isValid does not measure area; isSelfIntersecting catches coincident edges")
struct ZeroAreaFaceValidityTests {

    private let a = SIMD3<Double>(0, 0, 0)
    private let b = SIMD3<Double>(10, 0, 0)
    private let mid = SIMD3<Double>(5, 5, 0)

    private func checkAccepted(_ face: Shape, _ name: String) {
        #expect(face.isValid, "\(name)")
        #expect(face.isSelfIntersecting() == true, "\(name)")
        #expect(!face.isValidForBoolean, "\(name)")
    }

    // The same semicircle twice, run out and back.
    private func coincidentArcs() throws -> Wire {
        let out = try #require(Wire.arc(start: a, midpoint: mid, end: b))
        let back = try #require(Wire.arc(start: b, midpoint: mid, end: a))
        return try #require(Wire.join([out, back]))
    }

    @Test("A face bounded by two coincident edges passes")
    func coincidentEdges() throws {
        let out = try #require(Wire.line(from: a, to: b))
        let back = try #require(Wire.line(from: b, to: a))
        let lines = try #require(Wire.join([out, back]))

        for (name, wire) in [("two lines", lines), ("two arcs", try coincidentArcs())] {
            let face = try #require(Shape.face(outer: wire, holes: []), "\(name)")
            let area = try #require(face.surfaceArea, "\(name)")
            #expect(abs(area) < 1e-9, "\(name)")
            checkAccepted(face, name)
        }

        // Control: two different arcs enclose an area, and pass all three checks.
        let arc = try #require(Wire.arc(start: a, midpoint: mid, end: b))
        let other = try #require(Wire.arc(start: b, midpoint: SIMD3(5, 3, 0), end: a))
        let lens = try #require(Wire.join([arc, other]))
        let face = try #require(Shape.face(outer: lens, holes: []))
        #expect(face.isValid)
        #expect(face.isSelfIntersecting() == false)
        #expect(face.isValidForBoolean)
    }

    // Its own test because it is the one arrangement that differs between platforms: on
    // wasm32-unknown-wasip1 `isValid` is false for it (#3619), so this test is listed in
    // Scripts/wasm-test-known-failures.txt and the arrangements above stay asserted there.
    @Test("A face holed by two coincident arcs passes")
    func coincidentArcsAsHole() throws {
        let around = try #require(
            Wire.polygon([SIMD2(-5, -5), SIMD2(15, -5), SIMD2(15, 15), SIMD2(-5, 15)]))
        let face = try #require(Shape.face(outer: around, holes: [try coincidentArcs()]))
        checkAccepted(face, "two arcs as a hole")
    }
}
