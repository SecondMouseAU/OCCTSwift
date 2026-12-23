import Foundation
import Testing

@testable import OCCTSwift

// MARK: - #3650: the product name is the name asked for

@Suite("STEP export writes the product name as given (#3650)")
struct STEPProductNameTests {

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("occt-product-name-\(UUID().uuidString).step")
    }

    /// Every `PRODUCT('id','name',` entity in the file, as `id|name`.
    private func products(in url: URL) throws -> [String] {
        let text = try String(contentsOf: url, encoding: .isoLatin1)
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
        return text.matches(of: /=\s*PRODUCT\(\s*'([^']*)'\s*,\s*'([^']*)'/)
            .map { "\($0.output.1)|\($0.output.2)" }
    }

    // One test walking a list, so a failure names the shape kind that lost the name.
    @Test("The PRODUCT id and name are exactly the name given, for each kind of shape")
    func productNameIsExact() throws {
        let box = try #require(Shape.box(width: 1, height: 2, depth: 3))
        let moved = try #require(box.translated(by: SIMD3(10, 0, 0)))
        let wire = try #require(Wire.rectangle(width: 2, height: 3))
        let wireShape = try #require(Shape.fromWire(wire))
        let face = try #require(Shape.face(from: wire))
        let vertex = try #require(Shape.vertex(at: SIMD3(1, 2, 3)))

        let cases: [(String, Shape)] = [
            ("solid", box), ("moved solid", moved), ("wire", wireShape), ("face", face),
            ("vertex", vertex),
        ]
        for (kind, shape) in cases {
            let url = temporaryURL()
            defer { try? FileManager.default.removeItem(at: url) }
            try Exporter.writeSTEP(shape: shape, to: url, name: "ProbeName")
            let found = try products(in: url)
            #expect(found == ["ProbeName|ProbeName"], "\(kind): \(found)")
        }
    }

    // A compound of solids is written as an assembly: the root product takes the name exactly,
    // and OCCT numbers each component after it.
    @Test("A compound's root product takes the name and its components are numbered after it")
    func compoundRootNameIsExact() throws {
        let box = try #require(Shape.box(width: 1, height: 2, depth: 3))
        let moved = try #require(box.translated(by: SIMD3(10, 0, 0)))
        let compound = try #require(Shape.compound([box, moved]))
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try Exporter.writeSTEP(shape: compound, to: url, name: "ProbeName")

        let found = try products(in: url)
        #expect(found.count == 3, "\(found)")
        #expect(found.filter { $0 == "ProbeName|ProbeName" }.count == 1, "\(found)")
        #expect(
            found.filter { $0.wholeMatch(of: /ProbeName \d+\.\d+\|ProbeName \d+\.\d+/) != nil }
                .count == 2, "\(found)")
    }

    @Test("The name reads back without a number appended")
    func nameRoundTrips() throws {
        let box = try #require(Shape.box(width: 1, height: 2, depth: 3))
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try box.writeSTEP(to: url, name: "ProbeName")

        let document = try Document.loadSTEP(from: url)
        let root = try #require(document.rootNodes.first)
        #expect(root.name == "ProbeName")
    }

    @Test("A name does not carry over into a later export without one")
    func nameDoesNotLeak() throws {
        let box = try #require(Shape.box(width: 1, height: 2, depth: 3))
        let named = temporaryURL()
        let unnamed = temporaryURL()
        defer {
            try? FileManager.default.removeItem(at: named)
            try? FileManager.default.removeItem(at: unnamed)
        }
        try Exporter.writeSTEP(shape: box, to: named, name: "LeakProbe")
        try Exporter.writeSTEP(shape: box, to: unnamed)

        // Every other name a test of this suite sets would do as well as this one's, so check for
        // OCCT's own default and not for the absence of one string.
        let found = try products(in: unnamed)
        #expect(found.count == 1, "\(found)")
        #expect(found.first?.hasPrefix("Open CASCADE STEP translator") == true, "\(found)")
    }
}
