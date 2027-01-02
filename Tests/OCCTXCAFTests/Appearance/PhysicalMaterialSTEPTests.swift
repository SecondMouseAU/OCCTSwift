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

    /// The exponent each unit of the density's `DERIVED_UNIT` carries in a STEP file, keyed by the
    /// kind of unit (`MASS_UNIT`, `LENGTH_UNIT`), read by following the entity references from the
    /// `MEASURE_REPRESENTATION_ITEM` that holds the density.
    private func densityUnitExponents(in text: String) -> [String: Double] {
        // One record per entity: "#12 = NAME(...);", which the writer may break over lines.
        var records: [String: String] = [:]
        for record in text.replacingOccurrences(of: "\r", with: "").components(separatedBy: ";\n") {
            let flat = record.replacingOccurrences(of: "\n", with: "")
            guard flat.hasPrefix("#"), let equals = flat.firstIndex(of: "=") else { continue }
            let id = flat[..<equals].trimmingCharacters(in: .whitespaces)
            records[id] = flat[flat.index(after: equals)...].trimmingCharacters(in: .whitespaces)
        }
        func references(_ body: String) -> [String] {
            body.split(whereSeparator: { "(), ".contains($0) }).filter { $0.hasPrefix("#") }.map(
                String.init)
        }
        guard
            let measure = records.values.first(where: {
                $0.hasPrefix("MEASURE_REPRESENTATION_ITEM") && $0.contains("POSITIVE_RATIO_MEASURE")
            }),
            let unitId = references(measure).last,
            let unit = records[unitId], unit.hasPrefix("DERIVED_UNIT(")
        else { return [:] }

        var exponents: [String: Double] = [:]
        for elementId in references(unit) {
            guard let element = records[elementId], element.hasPrefix("DERIVED_UNIT_ELEMENT("),
                let namedId = references(element).first, let named = records[namedId],
                let comma = element.lastIndex(of: ","), let close = element.lastIndex(of: ")"),
                let exponent = Double(
                    element[element.index(after: comma)..<close].trimmingCharacters(
                        in: .whitespaces))
            else { continue }
            for kind in ["MASS_UNIT", "LENGTH_UNIT"] where named.contains(kind) {
                exponents[kind] = exponent
            }
        }
        return exponents
    }

    /// A mass density is mass to the power 1 over length to the power 3, so the file's unit for
    /// 7.85 g/cm3 is gram^1 centimetre^-3.
    ///
    /// `STEPCAFControl_Writer::writeMaterials` wrote gram^3 centimetre^2 until carried patch `0113`
    /// (kernel-fix ledger row `F0113`). OCCT's own reader ignores the exponents, so the round trip
    /// above cannot see the difference and this test reads the file. **The first branch needs the
    /// patched kernel**: the pinned asset predates `0113`, so until the repin `ci.yml` runs the
    /// second branch, which holds what that kernel writes so the test turns when the kernel does.
    /// Measured on both by `Scripts/repro/3701`.
    @Test("The density is written in gram per cubic centimetre")
    func densityUnitIsMassPerVolume() throws {
        let document = try #require(Document.create())
        let part = try addBox(to: document)
        #expect(part.setPhysicalMaterial(name: "ProbeSteel", density: 7.85))
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try #require(document.writeSTEP(to: url))

        let text = try String(contentsOf: url, encoding: .isoLatin1)
        #expect(text.contains("SI_UNIT($,.GRAM.)"))
        #expect(text.contains("SI_UNIT(.CENTI.,.METRE.)"))
        let exponents = densityUnitExponents(in: text)
        if Kernel.hasFix("F0113") == true {
            #expect(exponents == ["MASS_UNIT": 1, "LENGTH_UNIT": -3])
        } else {
            #expect(exponents == ["MASS_UNIT": 3, "LENGTH_UNIT": 2])
        }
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
