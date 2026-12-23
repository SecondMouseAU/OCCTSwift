import Foundation
import Testing

@testable import OCCTSwift

// MARK: - #3649: a physical material reaches STEP and comes back

@Suite("Physical material in STEP (#3649)")
struct PhysicalMaterialSTEPTests {

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("occt-material-\(UUID().uuidString).step")
    }

    private func addBox(to document: Document) throws -> AssemblyNode {
        let box = try #require(Shape.box(width: 1, height: 2, depth: 3))
        let label = document.addShape(box, makeAssembly: false)
        return try #require(document.node(at: label))
    }

    @Test("Setting a material records it in the document's material table")
    func materialIsRecorded() throws {
        let document = try #require(Document.create())
        let part = try addBox(to: document)
        #expect(part.setPhysicalMaterial(name: "ProbeSteel", description: "probe", density: 7.85))

        #expect(document.materialCount == 1)
        let material = try #require(document.materials.first)
        #expect(material.name == "ProbeSteel")
        #expect(material.description == "probe")
        #expect(material.density == 7.85)
    }

    @Test("The material is written to STEP and read back with its density")
    func materialRoundTrips() throws {
        let document = try #require(Document.create())
        let part = try addBox(to: document)
        #expect(part.setPhysicalMaterial(name: "ProbeSteel", description: "probe", density: 7.85))
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try #require(document.writeSTEP(to: url))

        let text = try String(contentsOf: url, encoding: .isoLatin1)
        #expect(text.contains("ProbeSteel"))
        let back = try Document.loadSTEP(from: url)
        #expect(back.materialCount == 1)
        let material = try #require(back.materials.first)
        #expect(material.name == "ProbeSteel")
        #expect(material.description == "probe")
        #expect(abs(material.density - 7.85) < 1e-9)
    }

    @Test("A material on a part used by an assembly is written with that part")
    func assemblyPartMaterialRoundTrips() throws {
        let document = try #require(Document.create())
        let part = try addBox(to: document)
        #expect(part.setPhysicalMaterial(name: "ProbeBrass", density: 8.5))
        let assembly = document.newShapeLabel()
        document.addComponent(
            assemblyLabelId: assembly, shapeLabelId: part.labelId, translation: (5, 0, 0))
        document.updateAssemblies()
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try #require(document.writeSTEP(to: url))

        let back = try Document.loadSTEP(from: url)
        let material = try #require(back.materials.first)
        #expect(material.name == "ProbeBrass")
        #expect(abs(material.density - 8.5) < 1e-9)
    }

    @Test("The material mode off leaves the material out of the file")
    func materialModeOff() throws {
        let document = try #require(Document.create())
        let part = try addBox(to: document)
        #expect(part.setPhysicalMaterial(name: "ProbeSteel", density: 7.85))
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try #require(document.writeSTEP(to: url, modes: STEPWriterModes(material: false)))

        let text = try String(contentsOf: url, encoding: .isoLatin1)
        #expect(!text.contains("ProbeSteel"))
    }
}
