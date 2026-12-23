import OCCTPlatform

// MARK: - SVG export (#86, v0.150)
//
// Pure-Swift SVG 1.1 writer. SVG is the target for the web: browser-viewable,
// Inkscape-editable, vector-clean. One `<g>` group per layer, per-layer stroke
// width and dash pattern per ISO 128-20; a layer the table does not name gets 0.25 mm, solid.
//
// Coordinate handling: drawings use mathematical Y (up), SVG uses screen Y
// (down). The writer wraps all content in a group with `transform="translate(0,
// 2*vb.min.y + vb.size.y) scale(1,-1)"` -- SVG composes `transform="A B"` as
// `p' = A·(B·p)`, so this maps `p.y` to `(2*vb.min.y + vb.size.y) - p.y`, a
// reflection about the declared viewBox's own vertical midline
// `vb.min.y + vb.size.y/2` that keeps the flipped content inside `vb` (#1570;
// the `vb.min.y` term is not optional, it is what keeps a non-zero-origin
// viewBox's content from landing entirely outside it). Text is handled
// specially -- the y-flip would mirror glyphs, so each `<text>` gets its own
// counter-transform.

public enum SVGError: Error, LocalizedError {
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .writeFailed(let msg): return "SVG write failed: \(msg)"
        }
    }
}

extension Exporter {
    public static func writeSVG(
        drawing: Drawing, to url: URL,
        deflection: Double = 0.1
    ) throws {
        let writer = SVGWriter(deflection: deflection)
        writer.collectFromDrawing(drawing)
        try writer.write(to: url)
    }

    public static func writeSVG(
        sheet: Sheet, body: (SVGWriter) -> Void,
        to url: URL,
        deflection: Double = 0.1
    ) throws {
        let dim = sheet.dimensions
        let writer = SVGWriter(
            viewBox: (min: .zero, size: dim),
            deflection: deflection)
        body(writer)
        try writer.write(to: url)
    }
}

public final class SVGWriter: @unchecked Sendable, DrawingPrimitiveSink, DrawingWriter {
    /// Explicit viewBox override.
    ///
    /// When nil, the writer computes the viewBox from the staged content's bounding box at `write(to:)` time.
    public var viewBox: (min: SIMD2<Double>, size: SIMD2<Double>)?
    public let deflection: Double

    /// DrawingPrimitiveSink's shared entity storage -- see DrawingDispatch.swift.
    ///
    /// #1227.
    internal var entityBuffer = DrawingEntityBuffer()
    /// DrawingPrimitiveSink.primitiveOps()'s cache -- see DrawingDispatch.swift.
    ///
    internal var cachedPrimitiveOps: DrawingPrimitiveOps?

    public init(
        viewBox: (min: SIMD2<Double>, size: SIMD2<Double>)? = nil,
        deflection: Double = 0.1
    ) {
        self.viewBox = viewBox
        self.deflection = deflection
    }

    // MARK: - Entity staging
    //
    // Each method forwards to `DrawingEntityBuffer`'s own staging logic (shared with
    // DXFWriter/PDFWriter, #1227); kept as an explicit per-writer `public func` rather than a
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

    public func addDimension(_ d: DrawingDimension) {
        emitDimension(d, into: primitiveOps())
    }

    /// Stage a solid filled polygon, written as a black `<polygon>`.
    ///
    /// The outline closes itself. It must be a simple polygon; it may be concave. Fewer than
    /// three points stage nothing.
    ///
    /// ```swift
    /// let writer = SVGWriter()
    /// writer.addFilledPolygon(
    ///     [SIMD2(10, 10), SIMD2(13, 9.2), SIMD2(13, 10.8)], layer: "DIMENSION")
    /// ```
    public func addFilledPolygon(_ points: [SIMD2<Double>], layer: String = "VISIBLE") {
        entityBuffer.addFilledPolygon(points, layer: layer)
    }

    public var entityCounts: (lines: Int, polylines: Int, circles: Int, arcs: Int, texts: Int) {
        entityBuffer.entityCounts
    }

    // MARK: - Collection from Drawing

    public func collectFromDrawing(
        _ drawing: Drawing,
        translate: SIMD2<Double> = .zero,
        scale: Double = 1.0
    ) {
        collectDrawing(drawing, translate: translate, scale: scale, into: self)
    }

    public func collectFromDrawing(_ transformed: TransformedDrawing) {
        collectFromDrawing(
            transformed.source,
            translate: transformed.translate,
            scale: transformed.scale)
    }

    // MARK: - SVG serialization

    public func write(to url: URL) throws {
        let vb = viewBox ?? computedViewBox()
        var s = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        s += "<svg xmlns=\"http://www.w3.org/2000/svg\" version=\"1.1\" "
        s +=
            "viewBox=\"\(formatMM(vb.min.x)) \(formatMM(vb.min.y)) \(formatMM(vb.size.x)) \(formatMM(vb.size.y))\" "
        s += "width=\"\(formatMM(vb.size.x))mm\" height=\"\(formatMM(vb.size.y))mm\">\n"
        // Flip Y so drawing-space mathematical Y (up) maps to SVG screen Y (down).
        // Reflect about the viewBox's own midline (2*vb.min.y + vb.size.y), not just its
        // height, so content stays inside the declared viewBox when vb.min.y != 0 (#1570).
        s += "<g transform=\"translate(0,\(formatMM(2 * vb.min.y + vb.size.y))) scale(1,-1)\">\n"

        // A layer the writer does not know is drawn in the default style, not dropped (#3644).
        let layerOrder = DrawingEntityBuffer.styledLayers + entityBuffer.unstyledLayers
        for layer in layerOrder {
            let chunks =
                emitLayerGeometry(layer: layer)
                + emitLayerText(layer: layer)
            if !chunks.isEmpty {
                let strokeWidth = strokeWidthMM(for: layer)
                let dash = SVGWriter.dashPattern(for: layer)
                var groupAttrs =
                    "stroke=\"black\" stroke-width=\"\(formatMM(strokeWidth))\" fill=\"none\""
                if !dash.isEmpty { groupAttrs += " stroke-dasharray=\"\(dash)\"" }
                s += "<g id=\"\(SVGWriter.escapeXML(layer))\" \(groupAttrs)>\n\(chunks)</g>\n"
            }
        }
        s += "</g>\n</svg>\n"
        do {
            // `atomically: true` CANNOT BE USED ON WASI, and what follows separates what was
            // measured from what was inferred, because the first draft of this comment did not.
            //
            // MEASURED, by #2793's wasm test run: with `atomically: true` the call throws
            // `Error Domain=NSCocoaErrorDomain Code=3328 "The requested operation is not supported."`
            // and with `atomically: false` it succeeds. That failed five Drawing tests, three of them
            // indirectly, as a `content.contains(...)` assertion against a file never written, and
            // this reported it as a SVG write failure rather than as a platform limitation.
            // `NSCocoaErrorDomain` is not an Apple-only domain: swift-corelibs-foundation uses the
            // same domain string on WASI, which is why the text reads oddly for this platform.
            //
            // NOT MEASURED: which operation underneath is the unsupported one. The atomic path writes
            // a temporary file and renames it over the target, so the rename is the obvious
            // candidate, but nothing here establishes that rather than the temp-file creation, and
            // the fix does not depend on knowing.
            //
            // The atomicity is worth keeping everywhere it works: it is what stops a crash mid-write
            // leaving a half-written SVG that a reader will happily open. On WASI there is one
            // thread and no way to get it, so a direct write is the only option rather than a
            // preference.
            #if os(WASI)
                try s.write(to: url, atomically: false, encoding: .utf8)
            #else
                try s.write(to: url, atomically: true, encoding: .utf8)
            #endif
        } catch {
            throw SVGError.writeFailed(error.exportDescription)
        }
    }

    private func computedViewBox() -> (min: SIMD2<Double>, size: SIMD2<Double>) {
        var minX = Double.infinity
        var minY = Double.infinity
        var maxX = -Double.infinity
        var maxY = -Double.infinity
        func extend(_ p: SIMD2<Double>) {
            minX = min(minX, p.x)
            minY = min(minY, p.y)
            maxX = max(maxX, p.x)
            maxY = max(maxY, p.y)
        }
        for l in entityBuffer.lines {
            extend(l.a)
            extend(l.b)
        }
        for p in entityBuffer.polylines { for pt in p.points { extend(pt) } }
        for c in entityBuffer.circles {
            extend(SIMD2(c.centre.x - c.radius, c.centre.y - c.radius))
            extend(SIMD2(c.centre.x + c.radius, c.centre.y + c.radius))
        }
        for a in entityBuffer.arcs {
            extend(SIMD2(a.centre.x - a.radius, a.centre.y - a.radius))
            extend(SIMD2(a.centre.x + a.radius, a.centre.y + a.radius))
        }
        for t in entityBuffer.texts { extend(t.position) }
        for f in entityBuffer.fills { for pt in f.points { extend(pt) } }
        guard minX.isFinite else { return (min: .zero, size: SIMD2(100, 100)) }
        let pad = 5.0
        return (
            min: SIMD2(minX - pad, minY - pad),
            size: SIMD2((maxX - minX) + 2 * pad, (maxY - minY) + 2 * pad)
        )
    }

    private func emitLayerGeometry(layer: String) -> String {
        var s = ""
        // Each carries its own paint, overriding the layer group's stroke and `fill="none"`.
        for f in entityBuffer.fills where f.layer == layer {
            let pts = f.points.map { "\(formatMM($0.x)),\(formatMM($0.y))" }.joined(separator: " ")
            s += "<polygon points=\"\(pts)\" fill=\"black\" stroke=\"none\"/>\n"
        }
        for l in entityBuffer.lines where l.layer == layer {
            s +=
                "<line x1=\"\(formatMM(l.a.x))\" y1=\"\(formatMM(l.a.y))\" x2=\"\(formatMM(l.b.x))\" y2=\"\(formatMM(l.b.y))\"/>\n"
        }
        for p in entityBuffer.polylines where p.layer == layer {
            let pts = p.points.map { "\(formatMM($0.x)),\(formatMM($0.y))" }.joined(separator: " ")
            if p.closed {
                s += "<polygon points=\"\(pts)\"/>\n"
            } else {
                s += "<polyline points=\"\(pts)\"/>\n"
            }
        }
        for c in entityBuffer.circles where c.layer == layer {
            s +=
                "<circle cx=\"\(formatMM(c.centre.x))\" cy=\"\(formatMM(c.centre.y))\" r=\"\(formatMM(c.radius))\"/>\n"
        }
        for a in entityBuffer.arcs where a.layer == layer {
            s += svgArcPath(
                centre: a.centre, radius: a.radius,
                startDeg: a.startAngleDeg, endDeg: a.endAngleDeg)
        }
        return s
    }

    private func emitLayerText(layer: String) -> String {
        var s = ""
        for t in entityBuffer.texts where t.layer == layer {
            // Counter-flip the group's Y-flip so text reads right-side up.
            let rot = formatMM(-t.rotationDeg)
            let x = formatMM(t.position.x)
            let y = formatMM(t.position.y)
            // Negate the NUMBER, then format -- not the other way around. Prefixing a literal
            // "-" onto an already-formatted string doubles up for a negative coordinate
            // (e.g. y = -10 would print "--10.0000", which is not a valid SVG number: #800 review).
            let negX = formatMM(-t.position.x)
            let negY = formatMM(-t.position.y)
            let escaped = SVGWriter.escapeXML(t.text)
            s += "<text x=\"\(x)\" y=\"\(y)\" font-family=\"Helvetica\" "
            s += "font-size=\"\(formatMM(t.height))\" "
            s +=
                "transform=\"matrix(1,0,0,-1,0,0) translate(\(x),\(negY)) rotate(\(rot)) translate(\(negX),\(y))\" "
            s += "fill=\"black\" stroke=\"none\">\(escaped)</text>\n"
        }
        return s
    }

    private func svgArcPath(
        centre: SIMD2<Double>, radius: Double,
        startDeg: Double, endDeg: Double
    ) -> String {
        let a0 = startDeg * .pi / 180
        let a1 = endDeg * .pi / 180
        let start = SIMD2(centre.x + radius * cos(a0), centre.y + radius * sin(a0))
        let end = SIMD2(centre.x + radius * cos(a1), centre.y + radius * sin(a1))
        let span = a1 - a0
        let largeArc = abs(span) > .pi ? 1 : 0
        // sweep-flag: 1 = positive-angle (CCW) in user coordinate, but the
        // containing group has scale(1,-1), so CCW in math-Y maps to CW in
        // screen-Y. SVG's "positive angle" is CW in screen-Y; setting sweep
        // to `span > 0 ? 1 : 0` gives the expected visual result.
        let sweep = span > 0 ? 1 : 0
        return
            "<path d=\"M \(formatMM(start.x)) \(formatMM(start.y)) A \(formatMM(radius)) \(formatMM(radius)) 0 \(largeArc) \(sweep) \(formatMM(end.x)) \(formatMM(end.y))\"/>\n"
    }

    private static func dashPattern(for layer: String) -> String {
        guard let lengths = dashLengths(for: layer) else { return "" }
        return lengths.map(String.init).joined(separator: ",")
    }

    private static func escapeXML(_ s: String) -> String {
        s.replacingLiteral("&", with: "&amp;")
            .replacingLiteral("<", with: "&lt;")
            .replacingLiteral(">", with: "&gt;")
            .replacingLiteral("\"", with: "&quot;")
            .replacingLiteral("'", with: "&apos;")
    }
}
