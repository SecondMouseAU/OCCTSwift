import OCCTPlatform

// MARK: - PDF text encoding (#3645)
//
// A simple PDF font reads one byte as one character. `/F1` is Helvetica declared with
// `/WinAnsiEncoding` (ISO 32000-1, Annex D.2), so text has to reach it as that encoding's bytes,
// not as UTF-8. The drafting symbols this library writes that WinAnsi does not hold (the diameter
// sign, the ISO 1101 characteristic symbols of `GDTSymbol.glyph`, the material condition circles)
// are drawn by `/F2`, a Type 3 font defined in the file itself, with a `/ToUnicode` map so the
// page's text extracts as the characters the caller passed. Anything else is refused:
// `PDFWriter.write(to:)` throws rather than showing a different character.

/// A stretch of one string that one font shows.
internal struct PDFTextRun {
    let isSymbol: Bool
    var codes: [UInt8]

    /// The run as a PDF literal string.
    ///
    /// Bytes outside printable ASCII are written as escapes, so the content stream itself stays
    /// ASCII.
    var literal: String {
        var out = "("
        for code in codes {
            switch code {
            case 0x28, 0x29, 0x5C:
                out += "\\"
                out.unicodeScalars.append(Unicode.Scalar(code))
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            case 0x20...0x7E: out.unicodeScalars.append(Unicode.Scalar(code))
            default: out += String(cFormat: "\\%03o", Int32(code))
            }
        }
        return out + ")"
    }
}

internal enum PDFTextEncoding {
    /// Keyed by `Character`, whose equality is canonical equivalence, so a decomposed "e" plus
    /// combining acute finds the same byte as the precomposed letter.
    private static let winAnsi: [Character: UInt8] = {
        var map: [Character: UInt8] = [:]
        for code in Array(0x20...0x7E) + Array(0xA0...0xFF) {
            map[Character(Unicode.Scalar(UInt8(code)))] = UInt8(code)
        }
        // 0x80-0x9F, where WinAnsi differs from Latin-1. 0x81, 0x8D, 0x8F, 0x90 and 0x9D are unused.
        let high: [(UInt8, Character)] = [
            (0x80, "\u{20AC}"), (0x82, "\u{201A}"), (0x83, "\u{0192}"), (0x84, "\u{201E}"),
            (0x85, "\u{2026}"), (0x86, "\u{2020}"), (0x87, "\u{2021}"), (0x88, "\u{02C6}"),
            (0x89, "\u{2030}"), (0x8A, "\u{0160}"), (0x8B, "\u{2039}"), (0x8C, "\u{0152}"),
            (0x8E, "\u{017D}"), (0x91, "\u{2018}"), (0x92, "\u{2019}"), (0x93, "\u{201C}"),
            (0x94, "\u{201D}"), (0x95, "\u{2022}"), (0x96, "\u{2013}"), (0x97, "\u{2014}"),
            (0x98, "\u{02DC}"), (0x99, "\u{2122}"), (0x9A, "\u{0161}"), (0x9B, "\u{203A}"),
            (0x9C, "\u{0153}"), (0x9E, "\u{017E}"), (0x9F, "\u{0178}"),
        ]
        for (code, character) in high { map[character] = code }
        // Written as PDF string escapes; a viewer shows nothing for them, as before.
        for control: UInt8 in [0x09, 0x0A, 0x0D] {
            map[Character(Unicode.Scalar(control))] = control
        }
        return map
    }()

    /// One glyph of the Type 3 font, in a 1000 unit em with the baseline at y = 0.
    struct Symbol {
        let character: Character
        let width: Int
        /// The path painting operators, after the `d1` metrics and the line style.
        let paint: String
    }

    static let symbols: [Symbol] = {
        func line(_ points: [(Int, Int)], closed: Bool = false) -> String {
            var s = ""
            for (i, p) in points.enumerated() { s += "\(p.0) \(p.1) \(i == 0 ? "m" : "l")\n" }
            return s + (closed ? "h S\n" : "S\n")
        }
        func circle(_ x: Double, _ y: Double, _ r: Double) -> String {
            PDFWriter.circlePath(centre: SIMD2(x, y), radius: r)
        }
        let halfDisc = PDFWriter.arcPath(
            centre: SIMD2(420, 150), radius: 340, startDeg: 0, endDeg: 180)
        let enclosing = circle(420, 350, 340)
        return [
            Symbol(
                character: "\u{2300}", width: 780,
                paint: circle(390, 350, 290) + line([(60, -20), (720, 720)])),
            Symbol(character: "\u{2312}", width: 840, paint: halfDisc),
            Symbol(
                character: "\u{2313}", width: 840,
                paint: halfDisc + line([(80, 150), (760, 150)])),
            Symbol(
                character: "\u{22A5}", width: 800,
                paint: line([(80, 40), (720, 40)]) + line([(400, 40), (400, 680)])),
            Symbol(
                character: "\u{2225}", width: 800,
                paint: line([(150, 20), (400, 700)]) + line([(400, 20), (650, 700)])),
            Symbol(
                character: "\u{2220}", width: 800, paint: line([(720, 60), (80, 60), (600, 600)])),
            Symbol(
                character: "\u{2316}", width: 840,
                paint: circle(420, 350, 220) + line([(40, 350), (800, 350)])
                    + line([(420, -30), (420, 730)])),
            Symbol(
                character: "\u{2299}", width: 840,
                // The inner circle's 60 unit stroke closes it into a dot.
                paint: enclosing + circle(420, 350, 30)),
            Symbol(character: "\u{25CE}", width: 840, paint: enclosing + circle(420, 350, 170)),
            Symbol(
                character: "\u{2197}", width: 760,
                paint: line([(80, 60), (640, 620)]) + line([(390, 560), (640, 620), (580, 370)])),
            Symbol(
                character: "\u{24C2}", width: 840,
                paint: enclosing
                    + line([(270, 190), (270, 510), (420, 310), (570, 510), (570, 190)])),
            Symbol(
                character: "\u{24C1}", width: 840,
                paint: enclosing + line([(320, 510), (320, 190), (540, 190)])),
        ]
    }()

    /// The code of the first glyph in `symbols`; the rest follow in order.
    private static let firstSymbolCode: UInt8 = 0x41

    /// Split `text` into the runs that show it, or throw naming the first character that neither
    /// font holds.
    static func runs(for text: String) throws -> [PDFTextRun] {
        var runs: [PDFTextRun] = []
        func append(_ code: UInt8, symbol: Bool) {
            if let last = runs.indices.last, runs[last].isSymbol == symbol {
                runs[last].codes.append(code)
            } else {
                runs.append(PDFTextRun(isSymbol: symbol, codes: [code]))
            }
        }
        func take(_ character: Character) -> Bool {
            if let code = winAnsi[character] {
                append(code, symbol: false)
            } else if let index = symbols.firstIndex(where: { $0.character == character }) {
                append(firstSymbolCode + UInt8(index), symbol: true)
            } else {
                return false
            }
            return true
        }
        for character in text where !take(character) {
            // A cluster of several scalars that is not one letter ("\r\n", a variation selector).
            for scalar in character.unicodeScalars where !take(Character(scalar)) {
                let hex = String(cFormat: "%04X", Int32(bitPattern: scalar.value))
                throw PDFError.writeFailed(
                    "text \"\(text)\" holds U+\(hex), which neither WinAnsiEncoding nor the "
                        + "writer's symbol font can show")
            }
        }
        return runs.isEmpty ? [PDFTextRun(isSymbol: false, codes: [])] : runs
    }

    /// The Type 3 font's objects: the font dictionary at `firstObject`, its `/ToUnicode` map
    /// after it, then one stream for each glyph.
    static func symbolFontObjects(firstObject: Int) -> [String] {
        func stream(_ body: String) -> String {
            "<< /Length \(body.utf8.count) >>\nstream\n\(body)\nendstream"
        }
        let firstProc = firstObject + 2
        let procs = symbols.indices.map { "/g\($0) \(firstProc + $0) 0 R" }.joined(separator: " ")
        let names = symbols.indices.map { "/g\($0)" }.joined(separator: " ")
        let widths = symbols.map { String($0.width) }.joined(separator: " ")
        let last = Int(firstSymbolCode) + symbols.count - 1
        let font =
            "<< /Type /Font /Subtype /Type3 /FontBBox [0 -200 1000 800] "
            + "/FontMatrix [0.001 0 0 0.001 0 0] /CharProcs << \(procs) >> "
            + "/Encoding << /Type /Encoding /Differences [\(firstSymbolCode) \(names)] >> "
            + "/FirstChar \(firstSymbolCode) /LastChar \(last) /Widths [\(widths)] "
            + "/Resources << >> /ToUnicode \(firstObject + 1) 0 R >>"

        var map = """
            /CIDInit /ProcSet findresource begin
            12 dict begin
            begincmap
            /CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def
            /CMapName /Adobe-Identity-UCS def
            /CMapType 2 def
            1 begincodespacerange
            <00> <FF>
            endcodespacerange
            \(symbols.count) beginbfchar

            """
        for (index, symbol) in symbols.enumerated() {
            let scalar = symbol.character.unicodeScalars.first?.value ?? 0
            map += String(
                cFormat: "<%02X> <%04X>\n", Int32(firstSymbolCode) + Int32(index),
                Int32(bitPattern: scalar))
        }
        map += """
            endbfchar
            endcmap
            CMapName currentdict /CMap defineresource pop
            end
            end
            """

        return [font, stream(map)]
            + symbols.map {
                stream("\($0.width) 0 0 -200 1000 800 d1\n60 w\n1 J\n1 j\n[] 0 d\n\($0.paint)")
            }
    }
}
