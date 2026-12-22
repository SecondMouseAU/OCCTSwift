import Foundation
import Testing

@testable import OCCTSwift

#if canImport(PDFKit)
    import PDFKit
#endif

/// A token of a PDF object or content stream, as far as the output of `PDFWriter` needs.
private enum PDFToken: Equatable {
    case number(Double)
    case name(String)
    case string([UInt8])
    case word(String)
}

/// The bytes of one written PDF, read back through its own xref table and stream lengths.
private struct PDFFile {
    let bytes: [UInt8]

    init(_ writer: PDFWriter) throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("pdfcontent_\(UUID()).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try writer.write(to: url)
        bytes = [UInt8](try Data(contentsOf: url))
    }

    private func find(_ needle: String, from: Int, backwards: Bool = false) -> Int? {
        let n = [UInt8](needle.utf8)
        guard bytes.count >= n.count else { return nil }
        let starts = from..<(bytes.count - n.count + 1)
        let matches: (Int) -> Bool = { bytes[$0..<($0 + n.count)].elementsEqual(n) }
        return backwards ? starts.reversed().first(where: matches) : starts.first(where: matches)
    }

    /// The byte offset the xref table records for object `number`.
    private func offset(of number: Int) throws -> Int {
        let at = try #require(find("startxref\n", from: 0, backwards: true))
        let xref = try #require(Int(text(from: at + 10).prefix(while: \.isNumber)))
        let lines = text(from: xref).split(separator: "\n")
        // lines: "xref", "0 n", then one 20-byte entry per object starting at object 0.
        return try #require(Int(lines[2 + number].prefix(10)))
    }

    private func text(from: Int, to: Int? = nil) -> String {
        String(bytes[from..<(to ?? bytes.count)].map { Character(UnicodeScalar($0)) })
    }

    /// The dictionary (and anything else before `endobj` or `stream`) of an object.
    func dictionary(of number: Int) throws -> String {
        let start = try offset(of: number)
        let body = try #require(find("obj\n", from: start)) + 4
        let end = try #require(find("endobj", from: body))
        let stream = find("stream\n", from: body) ?? end
        return text(from: body, to: min(end, stream))
    }

    /// The data of a stream object, taken by its declared `/Length`.
    func stream(of number: Int) throws -> [UInt8] {
        let dict = try dictionary(of: number)
        let after = try #require(dict.range(of: "/Length "))
        let length = try #require(Int(dict[after.upperBound...].prefix(while: \.isNumber)))
        let data = try #require(find("stream\n", from: try offset(of: number))) + 7
        return Array(bytes[data..<(data + length)])
    }

    /// The page content stream as `(operands, operator)` pairs.
    func operations() throws -> [(operands: [PDFToken], name: String)] {
        var result: [(operands: [PDFToken], name: String)] = []
        var operands: [PDFToken] = []
        for token in PDFFile.tokens(try stream(of: 4)) {
            if case .word(let w) = token, w != "[", w != "]" {
                result.append((operands, w))
                operands = []
            } else {
                operands.append(token)
            }
        }
        return result
    }

    static func tokens(_ data: [UInt8]) -> [PDFToken] {
        var out: [PDFToken] = []
        var i = 0
        let space: Set<UInt8> = [0x20, 0x0A, 0x0D, 0x09]
        let delimiters = space.union([0x28, 0x29, 0x5B, 0x5D, 0x2F])
        func regular() -> String {
            var w = ""
            while i < data.count, !delimiters.contains(data[i]) {
                w.append(Character(UnicodeScalar(data[i])))
                i += 1
            }
            return w
        }
        while i < data.count {
            let b = data[i]
            if space.contains(b) {
                i += 1
            } else if b == 0x28 {
                i += 1
                var s: [UInt8] = []
                var depth = 0
                while i < data.count, !(data[i] == 0x29 && depth == 0) {
                    if data[i] == 0x5C {
                        i += 1
                        if (0x30...0x37).contains(data[i]) {
                            var value = 0
                            var digits = 0
                            while digits < 3, (0x30...0x37).contains(data[i]) {
                                value = value * 8 + Int(data[i] - 0x30)
                                i += 1
                                digits += 1
                            }
                            s.append(UInt8(value & 0xFF))
                            continue
                        }
                        switch data[i] {
                        case 0x6E: s.append(0x0A)
                        case 0x72: s.append(0x0D)
                        case 0x74: s.append(0x09)
                        default: s.append(data[i])
                        }
                        i += 1
                        continue
                    }
                    if data[i] == 0x28 { depth += 1 }
                    if data[i] == 0x29 { depth -= 1 }
                    s.append(data[i])
                    i += 1
                }
                i += 1
                out.append(.string(s))
            } else if b == 0x5B || b == 0x5D {
                out.append(.word(String(Character(UnicodeScalar(b)))))
                i += 1
            } else if b == 0x2F {
                i += 1
                out.append(.name(regular()))
            } else {
                let w = regular()
                if w.isEmpty {
                    i += 1
                } else if let n = Double(w) {
                    out.append(.number(n))
                } else {
                    out.append(.word(w))
                }
            }
        }
        return out
    }
}

@Suite("PDFWriter page matrix")
struct PDFWriterMatrixTests {
    @Test("The millimetre matrix is 72 / 25.4, not a four-decimal rounding of it")
    func millimetreMatrix() throws {
        let writer = PDFWriter()
        writer.addLine(from: SIMD2(0, 0), to: SIMD2(100, 0), layer: "VISIBLE")
        let ops = try PDFFile(writer).operations()
        let cm = try #require(ops.first { $0.name == "cm" })
        guard cm.operands.count == 6, case .number(let a) = cm.operands[0],
            case .number(let d) = cm.operands[3]
        else {
            Issue.record("cm does not carry six numbers: \(cm.operands)")
            return
        }
        let mmToPt = 72.0 / 25.4
        #expect(abs(a - mmToPt) < 1e-9)
        #expect(abs(d - mmToPt) < 1e-9)
        #expect(cm.operands[1] == .number(0))
        #expect(cm.operands[2] == .number(0))
    }
}

@Suite("PDF and SVG writers keep every layer")
struct VectorWriterLayerTests {
    private func staged(_ writer: some DrawingWriter) {
        writer.addLine(from: SIMD2(1, 2), to: SIMD2(3, 4), layer: "TEXT")
        writer.addLine(from: SIMD2(5, 6), to: SIMD2(7, 8), layer: "SECTION")
        writer.addPolyline(
            [SIMD2(9, 10), SIMD2(11, 12), SIMD2(13, 14)], closed: false, layer: "Mine & <yours>")
        writer.addCircle(centre: SIMD2(20, 20), radius: 2, layer: "SECTION")
        writer.addText("on my layer", at: SIMD2(30, 30), height: 3.5, rotationDeg: 0, layer: "MINE")
    }

    @Test("Geometry and text on TEXT and on unlisted layers reach the PDF content stream")
    func pdfLayers() throws {
        let writer = PDFWriter()
        staged(writer)
        let ops = try PDFFile(writer).operations()
        let starts = ops.filter { $0.name == "m" }.map { $0.operands }
        for start in [[1.0, 2], [5, 6], [9, 10], [22, 20]] {
            #expect(starts.contains(start.map { PDFToken.number($0) }), "no path at \(start)")
        }
        let shown = ops.filter { $0.name == "Tj" }.map { $0.operands }
        #expect(shown == [[.string([UInt8]("on my layer".utf8))]])
        // Default style for a layer the writer does not know: 0.25 mm, solid.
        let section = try #require(
            ops.firstIndex { $0.name == "m" && $0.operands == [.number(5), .number(6)] })
        let width = try #require(ops[..<section].last { $0.name == "w" })
        #expect(width.operands == [.number(0.25)])
        let dash = try #require(ops[..<section].last { $0.name == "d" })
        #expect(dash.operands == [.word("["), .word("]"), .number(0)])
    }

    @Test("The projection symbol, which is staged on TEXT, is drawn")
    func projectionSymbol() throws {
        let writer = PDFWriter()
        ProjectionSymbol.render(.first, at: SIMD2(20, 20), into: writer)
        let ops = try PDFFile(writer).operations()
        // Counted from what was staged, so a change to the symbol's shape does not move it.
        let staged = writer.entityCounts
        #expect(staged.lines + staged.circles > 0)
        #expect(
            ops.filter { $0.name == "S" }.count
                == staged.lines + staged.polylines + staged.circles + staged.arcs)
    }

    @Test("Unlisted layers reach the SVG, with the layer name escaped")
    func svgLayers() throws {
        let writer = SVGWriter()
        staged(writer)
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("layers_\(UUID()).svg")
        defer { try? FileManager.default.removeItem(at: url) }
        try writer.write(to: url)
        let svg = try String(contentsOf: url, encoding: .utf8)
        #expect(svg.contains("<g id=\"SECTION\" "))
        #expect(svg.contains("<g id=\"Mine &amp; &lt;yours&gt;\" "))
        #expect(svg.contains("<g id=\"MINE\" "))
        #expect(svg.contains("<line x1=\"5.0000\" y1=\"6.0000\""))
        #expect(svg.contains("<polyline points=\"9.0000,10.0000 "))
        #expect(svg.contains(">on my layer</text>"))
    }
}

@Suite("PDFWriter text encoding")
struct PDFWriterTextEncodingTests {
    /// The `(font, bytes)` of every string shown.
    private func shown(_ text: String) throws -> [(font: String, bytes: [UInt8])] {
        let writer = PDFWriter()
        writer.addText(text, at: SIMD2(20, 40))
        var font = ""
        var result: [(font: String, bytes: [UInt8])] = []
        for op in try PDFFile(writer).operations() {
            if op.name == "Tf", case .name(let n) = op.operands[0] { font = n }
            if op.name == "Tj", case .string(let s) = op.operands[0] { result.append((font, s)) }
        }
        return result
    }

    @Test("WinAnsi characters are written as their one byte")
    func winAnsiBytes() throws {
        // Degree, multiplication, plus-minus, euro, em dash, a decomposed e acute, and the
        // three characters a literal string escapes.
        let runs = try shown("\u{00B0}\u{00D7}\u{00B1}\u{20AC}\u{2014}e\u{0301}(\\)")
        #expect(runs.map(\.font) == ["F1"])
        #expect(runs.first?.bytes == [0xB0, 0xD7, 0xB1, 0x80, 0x97, 0xE9, 0x28, 0x5C, 0x29])

        let writer = PDFWriter()
        writer.addText("\u{00B0}", at: SIMD2(0, 0))
        let file = try PDFFile(writer)
        #expect(try file.dictionary(of: 5).contains("/Encoding /WinAnsiEncoding"))
        #expect(try file.dictionary(of: 3).contains("/Font << /F1 5 0 R >>"))
    }

    @Test("The diameter sign is shown by the symbol font, the digits after it by Helvetica")
    func diameterSign() throws {
        let runs = try shown("\u{2300}10 \u{00D7} 45\u{00B0}")
        #expect(runs.map(\.font) == ["F2", "F1"])
        #expect(runs.first?.bytes == [0x41])
        #expect(runs.last?.bytes == [0x31, 0x30, 0x20, 0xD7, 0x20, 0x34, 0x35, 0xB0])

        let writer = PDFWriter()
        writer.addText("\u{2300}10", at: SIMD2(0, 0))
        let file = try PDFFile(writer)
        #expect(try file.dictionary(of: 3).contains("/F2 6 0 R"))
        let font = try file.dictionary(of: 6)
        #expect(font.contains("/Subtype /Type3"))
        #expect(font.contains("/Differences [65 /g0 "))
        #expect(font.contains("/ToUnicode 7 0 R"))
        #expect(font.contains("/g0 8 0 R"))
        let unicode = String(decoding: try file.stream(of: 7), as: UTF8.self)
        #expect(unicode.contains("<41> <2300>"))
        let glyph = String(decoding: try file.stream(of: 8), as: UTF8.self)
        #expect(glyph.hasPrefix("780 0 0 -200 1000 800 d1\n"))
    }

    @Test("Every symbol GDTSymbol returns can be written")
    func gdtSymbols() throws {
        let writer = PDFWriter()
        let all: [GDTSymbol] = [
            .straightness, .flatness, .circularity, .cylindricity, .profileOfLine,
            .profileOfSurface, .perpendicularity, .parallelism, .angularity, .position,
            .concentricity, .symmetry, .coaxiality, .circularRunout, .totalRunout,
        ]
        for symbol in all { writer.addText(symbol.glyph + " \u{24C2}\u{24C1}", at: .zero) }
        var font = ""
        var symbolCodes: Set<UInt8> = []
        for op in try PDFFile(writer).operations() {
            if op.name == "Tf", case .name(let n) = op.operands[0] { font = n }
            if op.name == "Tj", font == "F2", case .string(let s) = op.operands[0] {
                symbolCodes.formUnion(s)
            }
        }
        // Every glyph of the symbol font but the diameter sign, its first.
        #expect(symbolCodes == Set(0x42...0x4C))
    }

    @Test("A character neither font holds is refused and no file is written")
    func unencodable() throws {
        let writer = PDFWriter()
        writer.addText("\u{4E2D}", at: .zero)
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("refused_\(UUID()).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            try writer.write(to: url)
            Issue.record("a character the fonts lack was written")
        } catch {
            #expect("\(error)".contains("U+4E2D"))
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    #if canImport(PDFKit)
        @Test("PDFKit reads the text back as it was passed")
        func extraction() throws {
            let text = "\u{2300}10 \u{00D7} 45\u{00B0}"
            let writer = PDFWriter()
            writer.addText(text, at: SIMD2(20, 40))
            let url = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("extract_\(UUID()).pdf")
            defer { try? FileManager.default.removeItem(at: url) }
            try writer.write(to: url)
            let document = try #require(PDFDocument(url: url))
            let page = try #require(document.page(at: 0)?.string)
            #expect(page.trimmingCharacters(in: .whitespacesAndNewlines) == text)
        }
    #endif
}

@Suite("2D writers fill a polygon")
struct VectorWriterFillTests {
    /// A shouldered arrowhead, concave at (3, 0).
    ///
    /// It starts where a fan from the first point would cover the notch.
    private let arrow: [SIMD2<Double>] = [
        SIMD2(0, 3), SIMD2(3, 0), SIMD2(0, -3), SIMD2(10, 0),
    ]

    private func written(_ writer: DrawingWriter, to write: (URL) throws -> Void) throws -> String {
        writer.addFilledPolygon(arrow, layer: "DIMENSION")
        writer.addFilledPolygon([SIMD2(100, 100), SIMD2(101, 100)], layer: "DIMENSION")
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("fill_\(UUID())")
        defer { try? FileManager.default.removeItem(at: url) }
        try write(url)
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test("PDF: a closed path painted with f, not stroked")
    func pdfFill() throws {
        let writer = PDFWriter()
        writer.addFilledPolygon(arrow, layer: "DIMENSION")
        writer.addFilledPolygon([SIMD2(100, 100), SIMD2(101, 100)], layer: "DIMENSION")
        let ops = try PDFFile(writer).operations()
        let path = ops.filter { ["m", "l", "h", "f", "S"].contains($0.name) }
        #expect(path.map(\.name) == ["m", "l", "l", "l", "h", "f"])
        #expect(
            path.prefix(4).map(\.operands)
                == arrow.map { [PDFToken.number($0.x), .number($0.y)] })
        #expect(!ops.contains { $0.name == "rg" || $0.name == "g" })
    }

    @Test("SVG: a polygon with a black fill, inside the computed viewBox")
    func svgFill() throws {
        let writer = SVGWriter()
        let svg = try written(writer) { try writer.write(to: $0) }
        #expect(
            svg.contains(
                "<polygon points=\"0.0000,3.0000 3.0000,0.0000 0.0000,-3.0000 10.0000,0.0000\" "
                    + "fill=\"black\" stroke=\"none\"/>"))
        #expect(svg.contains("viewBox=\"-5.0000 -8.0000 20.0000 16.0000\""))
        #expect(svg.components(separatedBy: "<polygon").count == 2)
    }

    @Test("DXF: SOLID triangles that cover the polygon's area and no more")
    func dxfFill() throws {
        let writer = DXFWriter()
        let dxf = try written(writer) { try writer.write(to: $0) }
        // Empty values are lines too, so they are kept: the pairs must stay in step.
        let lines = dxf.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var solids: [[Int: String]] = []
        var current: [Int: String]?
        for i in stride(from: 0, to: lines.count - 1, by: 2) {
            guard let code = Int(lines[i]) else { continue }
            if code == 0 {
                if let c = current { solids.append(c) }
                current = lines[i + 1] == "SOLID" ? [:] : nil
            } else {
                current?[code] = lines[i + 1]
            }
        }
        #expect(solids.count == 2)
        var area = 0.0
        for solid in solids {
            #expect(solid[8] == "DIMENSION")
            func corner(_ i: Int) -> SIMD2<Double> {
                SIMD2(Double(solid[10 + i] ?? "") ?? .nan, Double(solid[20 + i] ?? "") ?? .nan)
            }
            #expect(corner(2) == corner(3))
            let u = corner(1) - corner(0)
            let v = corner(2) - corner(0)
            let signed = (u.x * v.y - u.y * v.x) / 2
            #expect(signed > 0)
            area += signed
        }
        // The arrowhead's area is 21.
        #expect(abs(area - 21) < 1e-9)
    }

    @Test("Ear clipping handles winding, repeated and collinear points")
    func triangulation() {
        func area(_ points: [SIMD2<Double>]) -> [Double] {
            DXFWriter.triangles(of: points).map { t in
                let u = t.1 - t.0
                let v = t.2 - t.0
                return (u.x * v.y - u.y * v.x) / 2
            }
        }
        // An L of area 3, clockwise, with a repeated point and one in the middle of an edge.
        let ell: [SIMD2<Double>] = [
            SIMD2(0, 0), SIMD2(0, 2), SIMD2(1, 2), SIMD2(1, 2), SIMD2(1, 1), SIMD2(2, 1),
            SIMD2(2, 0), SIMD2(1, 0),
        ]
        let parts = area(ell)
        #expect(parts.allSatisfy { $0 > 0 })
        #expect(abs(parts.reduce(0, +) - 3) < 1e-9)
        #expect(area([SIMD2(0, 0), SIMD2(1, 0), SIMD2(2, 0)]).isEmpty)
    }
}
