import OCCTPlatform

// MARK: - DXF 2D export (#63)
//
// OCCT ships no DXF reader or writer. This is a pure-Swift implementation of the
// DXF R12 ASCII subset sufficient to round-trip 2D engineering drawings into
// LibreCAD / QCAD / AutoCAD. It covers LINE, CIRCLE, ARC, POLYLINE, SOLID, TEXT, and
// the DIMENSION entity (as exploded LINE/TEXT geometry — most consumers can
// read full DIMENSION entities but composing them correctly across implementations
// is finicky, and the exploded form is universally readable).
//
// Layers/linetypes follow technical-drawing convention:
//   VISIBLE   — solid
//   HIDDEN    — DASHED
//   OUTLINE   — solid
//   CENTER    — CHAIN (short-long pattern)
//   DIMENSION — solid
//   TEXT      — solid
//
// The file is ASCII: R12 has no Unicode encoding, so a character outside ASCII is written as a
// `%%` code or a `\U+XXXX` escape (see `DXFWriter.r12Text(_:)`), and layer names, which take no
// escape, have it replaced.
//
// v1 renders non-line edges as POLYLINEs from `Shape.allEdgePolylines`. Future
// iterations can emit CIRCLE/ARC/ELLIPSE natively once circle-centre/radius is
// wrapped for Edge.

public enum DXFError: Error, LocalizedError {
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .writeFailed(let msg): return "DXF write failed: \(msg)"
        }
    }
}

extension Exporter {
    /// Export a `Drawing` (HLR projection + optional dimensions/annotations) to DXF R12.
    public static func writeDXF(
        drawing: Drawing, to url: URL,
        deflection: Double = 0.1
    ) throws {
        let writer = DXFWriter(deflection: deflection)
        writer.collectFromDrawing(drawing)
        try writer.write(to: url)
    }

    /// Convenience: project the shape along `viewDirection` and export the projection as DXF.
    public static func writeDXF(
        shape: Shape, to url: URL,
        viewDirection: SIMD3<Double> = SIMD3(0, 0, 1),
        deflection: Double = 0.1
    ) throws {
        guard let drawing = Drawing.project(shape, direction: viewDirection) else {
            throw DXFError.writeFailed("projection failed")
        }
        try writeDXF(drawing: drawing, to: url, deflection: deflection)
    }
}

/// Pure-Swift DXF R12 ASCII writer.
///
/// Public so callers can stage entities manually (useful for tests and for scripts that compose DXFs from mixed sources).
public final class DXFWriter: @unchecked Sendable, DrawingPrimitiveSink, DrawingWriter {
    public let deflection: Double
    /// DrawingPrimitiveSink's shared entity storage -- see DrawingDispatch.swift.
    ///
    /// #1227.
    internal var entityBuffer = DrawingEntityBuffer()
    /// DrawingPrimitiveSink.primitiveOps()'s cache -- see DrawingDispatch.swift.
    ///
    internal var cachedPrimitiveOps: DrawingPrimitiveOps?

    public init(deflection: Double = 0.1) {
        self.deflection = deflection
    }

    // MARK: - Entity staging
    //
    // Each method forwards to `DrawingEntityBuffer`'s own staging logic (shared with
    // PDFWriter/SVGWriter, #1227); kept as an explicit per-writer `public func` rather than a
    // `DrawingPrimitiveSink` protocol-extension default for the same reason
    // `collectFromDrawing` below is -- see `DrawingEntityBuffer`'s own doc comment.

    public func addLine(from a: SIMD2<Double>, to b: SIMD2<Double>, layer: String = "VISIBLE") {
        entityBuffer.addLine(from: a, to: b, layer: layer)
    }

    public func addPolyline(
        _ points: [SIMD2<Double>], closed: Bool = false, layer: String = "VISIBLE"
    ) {
        entityBuffer.addPolyline(points, closed: closed, layer: layer)
    }

    public func addCircle(centre: SIMD2<Double>, radius: Double, layer: String = "VISIBLE") {
        entityBuffer.addCircle(centre: centre, radius: radius, layer: layer)
    }

    public func addArc(
        centre: SIMD2<Double>, radius: Double,
        startAngleDeg: Double, endAngleDeg: Double,
        layer: String = "VISIBLE"
    ) {
        entityBuffer.addArc(
            centre: centre, radius: radius,
            startAngleDeg: startAngleDeg, endAngleDeg: endAngleDeg, layer: layer)
    }

    public func addText(
        _ text: String, at position: SIMD2<Double>,
        height: Double = 3.5, rotationDeg: Double = 0,
        layer: String = "TEXT"
    ) {
        entityBuffer.addText(
            text, at: position, height: height, rotationDeg: rotationDeg, layer: layer)
    }

    /// Emit a single pre-built dimension as exploded LINE + TEXT entities.
    ///
    /// Useful for tests and for scripts that compose drawings from dimension values without going through a
    /// `Drawing`. Routes through the shared `DrawingDispatch.swift` dispatcher
    /// (`emitDimension`), the same as `PDFWriter`/`SVGWriter` -- see #795: this used to be a
    /// completely separate, independently hand-written pipeline (`emitLinear`/`emitRadial`/
    /// `emitDiameter`/`emitAngular`/`emitOrdinate`, plus its own `formatTolerance`/
    /// `TolerancedLabel`, byte-for-byte identical to `DrawingDispatch.swift`'s own private
    /// copies), kept apart out of caution that DXF's entities might need a different
    /// intermediate representation. They don't: `DXFWriter` already implements the same five
    /// primitives `PDFWriter`/`SVGWriter` route through `DrawingPrimitiveOps`, so it gets the
    /// identical dispatch for free.
    public func addDimension(_ d: DrawingDimension) {
        emitDimension(d, into: primitiveOps())
    }

    // MARK: - Collection from Drawing
    //
    // Both overloads forward to `DrawingDispatch.swift`'s shared `collectDrawing(...)` --
    // the same body `PDFWriter`/`SVGWriter` call. Annotation collection (centrelines,
    // centermarks, text labels, hatches, cutting-plane lines, balloons) goes through
    // `DrawingDispatch.swift`'s `emitAnnotation`, reached the same way -- previously DXF's
    // own `collectAnnotations`/`emitBalloon`/`emitCuttingPlaneLine`/`emitHatch`, the
    // identical logic calling `self.addX` directly instead of through the shared `ops`
    // bundle. #795.

    /// Collect a Drawing's edges, annotations and dimensions onto this writer.
    ///
    /// Translated and uniformly scaled -- the shared collection pipeline every 2D exporter (PDF, SVG, DXF) uses.
    public func collectFromDrawing(
        _ drawing: Drawing,
        translate: SIMD2<Double> = .zero,
        scale: Double = 1.0
    ) {
        collectDrawing(drawing, translate: translate, scale: scale, into: self)
    }

    /// Collect a `TransformedDrawing` onto this writer -- convenience for multi-view sheet
    /// composition.
    public func collectFromDrawing(_ transformed: TransformedDrawing) {
        collectFromDrawing(
            transformed.source,
            translate: transformed.translate,
            scale: transformed.scale)
    }

    // MARK: - Serialization

    /// Write the staged entities as a DXF R12 ASCII file.
    ///
    /// Throws `DXFError.writeFailed` for a text holding a character above U+FFFF, which R12's
    /// four-digit `\U+XXXX` escape cannot express, and when the file cannot be written.
    public func write(to url: URL) throws {
        try checkEncodable()
        var out = ""
        out.reserveCapacity(8192)
        out += header()
        out += tables()
        out += blocks()
        out += entities()
        out += eof()
        do {
            // `atomically: true` CANNOT BE USED ON WASI, and what follows separates what was
            // measured from what was inferred, because the first draft of this comment did not.
            //
            // MEASURED, by #2793's wasm test run: with `atomically: true` the call throws
            // `Error Domain=NSCocoaErrorDomain Code=3328 "The requested operation is not supported."`
            // and with `atomically: false` it succeeds. That failed five Drawing tests, three of them
            // indirectly, as a `content.contains(...)` assertion against a file never written, and
            // this reported it as a DXF write failure rather than as a platform limitation.
            // `NSCocoaErrorDomain` is not an Apple-only domain: swift-corelibs-foundation uses the
            // same domain string on WASI, which is why the text reads oddly for this platform.
            //
            // NOT MEASURED: which operation underneath is the unsupported one. The atomic path writes
            // a temporary file and renames it over the target, so the rename is the obvious
            // candidate, but nothing here establishes that rather than the temp-file creation, and
            // the fix does not depend on knowing.
            //
            // The atomicity is worth keeping everywhere it works: it is what stops a crash mid-write
            // leaving a half-written DXF that a reader will happily open. On WASI there is one
            // thread and no way to get it, so a direct write is the only option rather than a
            // preference.
            #if os(WASI)
                try out.write(to: url, atomically: false, encoding: .utf8)
            #else
                try out.write(to: url, atomically: true, encoding: .utf8)
            #endif
        } catch {
            throw DXFError.writeFailed(error.exportDescription)
        }
    }

    // MARK: - R12 text

    private func checkEncodable() throws {
        for text in entityBuffer.texts.map(\.text) {
            if let scalar = text.unicodeScalars.first(where: { $0.value > 0xFFFF }) {
                let code = String(scalar.value, radix: 16, uppercase: true)
                throw DXFError.writeFailed("R12 cannot write U+\(code), in \"\(text)\"")
            }
        }
    }

    /// `text` as the value of an R12 `TEXT` string: printable ASCII as it is, the rest escaped.
    ///
    /// The degree, plus-minus and diameter signs become `%%d`, `%%p` and `%%c`; where a literal
    /// `%` precedes one, which would change the code, its `\U+XXXX` form is written instead. Every
    /// other character outside ASCII is written `\U+XXXX`. A control character, which would break
    /// the line structure of the file, becomes a space.
    static func r12Text(_ text: String) -> String {
        var out = ""
        for scalar in text.unicodeScalars {
            let code: String?
            switch scalar.value {
            case 0x00B0: code = "%%d"
            case 0x00B1: code = "%%p"
            case 0x2300: code = "%%c"
            default: code = nil
            }
            if let code, !out.hasSuffix("%") {
                out += code
            } else if scalar.value < 0x20 || scalar.value == 0x7F {
                out += " "
            } else if scalar.value < 0x7F {
                out.unicodeScalars.append(scalar)
            } else {
                let hex = String(scalar.value, radix: 16, uppercase: true)
                out += "\\U+" + String(repeating: "0", count: max(0, 4 - hex.count)) + hex
            }
        }
        return out
    }

    /// `name` as an R12 layer name, which takes no escape.
    ///
    /// A character outside printable ASCII, or one DXF forbids in a name, becomes `_`.
    static func r12LayerName(_ name: String) -> String {
        let forbidden = Set("<>/\\\":;?*|=`".unicodeScalars)
        var out = ""
        for scalar in name.unicodeScalars {
            let kept = (0x20..<0x7F).contains(scalar.value) && !forbidden.contains(scalar)
            out.unicodeScalars.append(kept ? scalar : "_")
        }
        return out
    }

    private func layerPair(_ name: String) -> String {
        pair(8, DXFWriter.r12LayerName(name))
    }

    // MARK: - DXF sections

    private func pair(_ code: Int, _ value: String) -> String {
        "\(code)\n\(value)\n"
    }
    private func pair(_ code: Int, _ value: Double) -> String {
        pair(code, String(cFormat: "%.6f", value))
    }
    private func pair(_ code: Int, _ value: Int) -> String {
        pair(code, "\(value)")
    }

    private func header() -> String {
        pair(0, "SECTION") + pair(2, "HEADER")
            + pair(9, "$ACADVER") + pair(1, "AC1009")
            + pair(9, "$INSUNITS") + pair(70, 4)  // mm
            + pair(0, "ENDSEC")
    }

    private func tables() -> String {
        var s = pair(0, "SECTION") + pair(2, "TABLES")

        // LTYPE
        s += pair(0, "TABLE") + pair(2, "LTYPE") + pair(70, 3)
        s +=
            pair(0, "LTYPE") + pair(2, "CONTINUOUS") + pair(70, 0) + pair(3, "Solid line")
            + pair(72, 65) + pair(73, 0) + pair(40, 0.0)
        s +=
            pair(0, "LTYPE") + pair(2, "DASHED") + pair(70, 0) + pair(3, "Dashed ____ ____ ____")
            + pair(72, 65) + pair(73, 2) + pair(40, 7.5)
            + pair(49, 5.0) + pair(49, -2.5)
        s +=
            pair(0, "LTYPE") + pair(2, "CHAIN") + pair(70, 0) + pair(3, "Chain ____ _ ____ _")
            + pair(72, 65) + pair(73, 4) + pair(40, 15.0)
            + pair(49, 10.0) + pair(49, -2.5) + pair(49, 0.0) + pair(49, -2.5)
        s += pair(0, "ENDTAB")

        // LAYER
        s += pair(0, "TABLE") + pair(2, "LAYER") + pair(70, 11)
        s += layer("0", colour: 7, linetype: "CONTINUOUS")
        s += layer("VISIBLE", colour: 7, linetype: "CONTINUOUS")
        s += layer("HIDDEN", colour: 8, linetype: "DASHED")
        s += layer("OUTLINE", colour: 7, linetype: "CONTINUOUS")
        s += layer("CENTER", colour: 1, linetype: "CHAIN")
        s += layer("DIMENSION", colour: 5, linetype: "CONTINUOUS")
        s += layer("TEXT", colour: 3, linetype: "CONTINUOUS")
        s += layer("HATCH", colour: 9, linetype: "CONTINUOUS")
        s += layer("SECTION", colour: 7, linetype: "CONTINUOUS")
        s += layer("BORDER", colour: 7, linetype: "CONTINUOUS")
        s += layer("TITLE", colour: 7, linetype: "CONTINUOUS")
        s += pair(0, "ENDTAB")

        // Required STYLE table (one default style)
        s += pair(0, "TABLE") + pair(2, "STYLE") + pair(70, 1)
        s +=
            pair(0, "STYLE") + pair(2, "STANDARD") + pair(70, 0) + pair(40, 0.0) + pair(41, 1.0)
            + pair(50, 0.0) + pair(71, 0) + pair(42, 2.5) + pair(3, "txt") + pair(4, "")
        s += pair(0, "ENDTAB")

        s += pair(0, "ENDSEC")
        return s
    }

    private func layer(_ name: String, colour: Int, linetype: String) -> String {
        pair(0, "LAYER") + pair(2, name) + pair(70, 0) + pair(62, colour) + pair(6, linetype)
    }

    private func blocks() -> String {
        // Empty BLOCKS section required by R12.
        pair(0, "SECTION") + pair(2, "BLOCKS") + pair(0, "ENDSEC")
    }

    private func entities() -> String {
        var s = pair(0, "SECTION") + pair(2, "ENTITIES")
        for l in entityBuffer.lines {
            s +=
                pair(0, "LINE") + layerPair(l.layer)
                + pair(10, l.a.x) + pair(20, l.a.y) + pair(30, 0.0)
                + pair(11, l.b.x) + pair(21, l.b.y) + pair(31, 0.0)
        }
        // LWPOLYLINE is R14; R12 spells a polyline POLYLINE, one VERTEX per point, SEQEND.
        for p in entityBuffer.polylines {
            s +=
                pair(0, "POLYLINE") + layerPair(p.layer) + pair(66, 1)
                + pair(10, 0.0) + pair(20, 0.0) + pair(30, 0.0)
                + pair(70, p.closed ? 1 : 0)
            for pt in p.points {
                s +=
                    pair(0, "VERTEX") + layerPair(p.layer)
                    + pair(10, pt.x) + pair(20, pt.y) + pair(30, 0.0)
            }
            s += pair(0, "SEQEND") + layerPair(p.layer)
        }
        for c in entityBuffer.circles {
            s +=
                pair(0, "CIRCLE") + layerPair(c.layer)
                + pair(10, c.centre.x) + pair(20, c.centre.y) + pair(30, 0.0)
                + pair(40, c.radius)
        }
        // R12 has no HATCH, so a fill is SOLID triangles; a triangle repeats its third corner.
        for f in entityBuffer.fills {
            for t in DXFWriter.triangles(of: f.points) {
                s += pair(0, "SOLID") + layerPair(f.layer)
                for (i, p) in [t.0, t.1, t.2, t.2].enumerated() {
                    s += pair(10 + i, p.x) + pair(20 + i, p.y) + pair(30 + i, 0.0)
                }
            }
        }
        for a in entityBuffer.arcs {
            s +=
                pair(0, "ARC") + layerPair(a.layer)
                + pair(10, a.centre.x) + pair(20, a.centre.y) + pair(30, 0.0)
                + pair(40, a.radius)
                + pair(50, a.startAngleDeg) + pair(51, a.endAngleDeg)
        }
        for t in entityBuffer.texts {
            s +=
                pair(0, "TEXT") + layerPair(t.layer)
                + pair(10, t.position.x) + pair(20, t.position.y) + pair(30, 0.0)
                + pair(40, t.height)
                + pair(1, DXFWriter.r12Text(t.text))
                + pair(50, t.rotationDeg)
        }
        s += pair(0, "ENDSEC")
        return s
    }

    /// Ear clipping of a simple polygon into counter-clockwise triangles.
    ///
    /// Repeated and collinear points are dropped on the way. An outline that crosses itself has
    /// no further ear at some stage, and the rest of it is left out.
    static func triangles(
        of polygon: [SIMD2<Double>]
    ) -> [(SIMD2<Double>, SIMD2<Double>, SIMD2<Double>)] {
        func turn(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ c: SIMD2<Double>) -> Double {
            (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
        }
        var twiceArea = 0.0
        for (i, p) in polygon.enumerated() {
            let q = polygon[(i + 1) % polygon.count]
            twiceArea += p.x * q.y - q.x * p.y
        }
        var rest = twiceArea < 0 ? polygon.reversed() : polygon
        var result: [(SIMD2<Double>, SIMD2<Double>, SIMD2<Double>)] = []
        var i = 0
        var passed = 0
        while rest.count >= 3, passed < rest.count {
            let n = rest.count
            let a = rest[(i + n - 1) % n]
            let b = rest[i % n]
            let c = rest[(i + 1) % n]
            let t = turn(a, b, c)
            let blocked = rest.contains { p in
                p != a && p != b && p != c
                    && turn(a, b, p) >= 0 && turn(b, c, p) >= 0 && turn(c, a, p) >= 0
            }
            if t == 0 || (t > 0 && !blocked) {
                if t > 0 { result.append((a, b, c)) }
                rest.remove(at: i % n)
                passed = 0
            } else {
                i += 1
                passed += 1
            }
            i %= max(rest.count, 1)
        }
        return result
    }

    private func eof() -> String {
        pair(0, "EOF")
    }

    // MARK: - Introspection (used by tests)

    /// Stage a solid filled polygon, written as one `SOLID` entity per triangle of it.
    ///
    /// The outline closes itself. It must be a simple polygon; it may be concave. Fewer than
    /// three points stage nothing.
    ///
    /// ```swift
    /// let writer = DXFWriter()
    /// writer.addFilledPolygon(
    ///     [SIMD2(10, 10), SIMD2(13, 9.2), SIMD2(13, 10.8)], layer: "DIMENSION")
    /// ```
    public func addFilledPolygon(_ points: [SIMD2<Double>], layer: String = "VISIBLE") {
        entityBuffer.addFilledPolygon(points, layer: layer)
    }

    public var entityCounts: (lines: Int, polylines: Int, circles: Int, arcs: Int, texts: Int) {
        entityBuffer.entityCounts
    }

    /// The staged arcs' start/end angles, in the order added.
    ///
    /// Lets a test check the actual sweep an annotation drew, not just that some arc was drawn.
    public var arcSweeps: [(startAngleDeg: Double, endAngleDeg: Double)] {
        entityBuffer.arcs.map { ($0.startAngleDeg, $0.endAngleDeg) }
    }
}
