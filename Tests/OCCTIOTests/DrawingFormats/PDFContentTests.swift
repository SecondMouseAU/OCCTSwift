import Foundation
import Testing

@testable import OCCTSwift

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
