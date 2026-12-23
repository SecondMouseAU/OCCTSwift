import Foundation
import Testing

@testable import OCCTSwift

// MARK: - #3652: named values on a part reach the STEP file

@Suite("STEP metadata mode (#3652)")
struct STEPMetadataModeTests {

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("occt-metadata-\(UUID().uuidString).step")
    }

    private func setValues(on node: AssemblyNode) {
        #expect(node.setNamedString("ProbeThread", value: "ProbeM6x1"))
        #expect(node.setNamedInteger("ProbeTeeth", value: 4321))
        #expect(node.setNamedReal("ProbePitch", value: 0.625))
    }

    private func expectValues(on node: AssemblyNode) {
        #expect(node.namedString("ProbeThread") == "ProbeM6x1")
        #expect(node.namedInteger("ProbeTeeth") == 4321)
        #expect(node.namedReal("ProbePitch") == 0.625)
    }

    private func makePartDocument() throws -> Document {
        let document = try #require(Document.create())
        let box = try #require(Shape.box(width: 1, height: 2, depth: 3))
        let label = document.addShape(box, makeAssembly: false)
        setValues(on: try #require(document.node(at: label)))
        return document
    }

    @Test("With the mode on, a part's named values are written and read back")
    func valuesAreWrittenAndReadBack() throws {
        let document = try makePartDocument()
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try #require(document.writeSTEP(to: url, modes: STEPWriterModes(metadata: true)))

        let text = try String(contentsOf: url, encoding: .isoLatin1)
        for expected in ["ProbeThread", "ProbeM6x1", "ProbeTeeth", "4321", "ProbePitch", "0.625"] {
            #expect(text.contains(expected), "\(expected)")
        }
        let back = try Document.loadSTEP(from: url)
        expectValues(on: try #require(back.rootNodes.first))
    }

    @Test("The default writes them, through the plain writeSTEP as well")
    func defaultWritesValues() throws {
        #expect(STEPWriterModes().metadata)
        let document = try makePartDocument()
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try #require(document.writeSTEP(to: url))

        let text = try String(contentsOf: url, encoding: .isoLatin1)
        #expect(text.contains("ProbeM6x1"))
    }

    @Test("With the mode off, none of them reaches the file")
    func modeOffLeavesValuesOut() throws {
        let document = try makePartDocument()
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try #require(document.writeSTEP(to: url, modes: STEPWriterModes(metadata: false)))

        let text = try String(contentsOf: url, encoding: .isoLatin1)
        for absent in ["ProbeThread", "ProbeM6x1", "ProbeTeeth", "ProbePitch"] {
            #expect(!text.contains(absent), "\(absent)")
        }
    }

    @Test("Values on a part used by an assembly are written with that part")
    func assemblyPartValuesAreWritten() throws {
        let document = try #require(Document.create())
        let box = try #require(Shape.box(width: 1, height: 2, depth: 3))
        let part = document.addShape(box, makeAssembly: false)
        setValues(on: try #require(document.node(at: part)))
        let assembly = document.newShapeLabel()
        document.addComponent(
            assemblyLabelId: assembly, shapeLabelId: part, translation: (5, 0, 0))
        document.updateAssemblies()

        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try #require(document.writeSTEP(to: url))

        let back = try Document.loadSTEP(from: url)
        let root = try #require(back.rootNodes.first)
        let component = try #require(root.children.first)
        let referred = try #require(component.referredNode)
        expectValues(on: referred)
    }
}
