import OCCTPlatform

// MARK: - Shared annotation + dimension dispatch (#85, v0.150; unified onto DXF, #795)
//
// DXFWriter used to carry its own inline dispatch for every annotation and dimension
// case (v0.148 and earlier), duplicated instead of shared when PDFWriter/SVGWriter were
// added in v0.150 out of caution — DXF's test coverage was load-bearing and a refactor
// risked regressions with no user-visible benefit (the original rationale for keeping it
// separate, recorded below until #795). The dispatch lives here as free functions that
// take a `DrawingPrimitiveOps` closure bundle; any writer implementing the five 2D
// primitives (addLine, addPolyline, addCircle, addArc, addText) and addFilledPolygon gets full annotation +
// dimension rendering for free.
//
// #795 found that DXFWriter's inline copy had drifted into being the SAME logic, not a
// different one: `formatTolerance`/`TolerancedLabel` were byte-for-byte identical to this
// file's own (private) copies, and DXF's `emitLinear`/`emitRadial`/`emitDiameter`/
// `emitAngular`/`emitOrdinate`/`collectAnnotations`/`emitBalloon`/`emitCuttingPlaneLine`/
// `emitHatch` were the identical logic as this file's `emitDimension`/`emitAnnotation`
// family, just calling `self.addLine(from:to:layer:)` etc. directly instead of through an
// `ops` closure bundle — DXFWriter already implements the same five primitives PDF/SVG do,
// so the "different intermediate representation" concern that justified keeping DXF
// separate never actually applied. Golden-output tests
// (`Tests/OCCTIOTests/DrawingFormats/ExporterDrawingCollectionGoldenTests.swift`) proved
// the unification byte-identical before it was made permanent.
//
// `DrawingPrimitiveSink` is the shared conformance: any writer holding the five staging
// methods gets `primitiveOps()` for free. `collectFromDrawing` stays an explicit `public`
// declaration on each writer (so it keeps documenting and dispatching exactly where it
// always did) but its body is one call into this file's shared `collectDrawing(...)`,
// removing the need for each writer to hand-roll its own copy of the collection loop.

internal struct DrawingPrimitiveOps {
    let addLine: (SIMD2<Double>, SIMD2<Double>, String) -> Void
    let addPolyline: ([SIMD2<Double>], Bool, String) -> Void
    let addCircle: (SIMD2<Double>, Double, String) -> Void
    let addArc: (SIMD2<Double>, Double, Double, Double, String) -> Void
    let addText: (String, SIMD2<Double>, Double, Double, String) -> Void
    let addFilledPolygon: ([SIMD2<Double>], String) -> Void
}

/// Shared entity storage for the five 2D drawing primitives DXF, PDF and SVG all stage
/// identically. #1227: `DXFWriter`/`PDFWriter`/`SVGWriter` each independently declared these
/// same five stored-property arrays and the same append-only staging logic (`addLine`/
/// `addPolyline`/`addCircle`/`addArc`/`addText`), byte-for-byte identical apart from the arc
/// tuple's field names -- `startAngleDeg`/`endAngleDeg` in DXF, `startDeg`/`endDeg` in PDF and
/// SVG, a cosmetic difference this type resolves by standardizing on the public `addArc(...)`
/// parameter spelling.
///
/// Each writer keeps its own `entityBuffer: DrawingEntityBuffer` (a `DrawingPrimitiveSink`
/// requirement, mirroring `cachedPrimitiveOps` immediately below) and forwards its own public
/// `addLine`/etc. declarations into this type's mutating methods -- the forwarding stays an
/// explicit per-writer declaration rather than a protocol-extension default for the same
/// reason `collectFromDrawing` does (see `DrawingPrimitiveSink` below): an `internal`
/// protocol's extension methods are not reliably part of a conforming `public` type's visible
/// API from outside the module, and these five methods (unlike `primitiveOps()`) ARE public
/// API, documented once per writer in `docs/reference/Export-Vector.md`.
internal struct DrawingEntityBuffer {
    var lines: [(a: SIMD2<Double>, b: SIMD2<Double>, layer: String)] = []
    var polylines: [(points: [SIMD2<Double>], closed: Bool, layer: String)] = []
    var circles: [(centre: SIMD2<Double>, radius: Double, layer: String)] = []
    var arcs:
        [(
            centre: SIMD2<Double>, radius: Double, startAngleDeg: Double, endAngleDeg: Double,
            layer: String
        )] = []
    var texts:
        [(
            position: SIMD2<Double>, text: String, height: Double, rotationDeg: Double,
            layer: String
        )] = []
    var fills: [(points: [SIMD2<Double>], layer: String)] = []

    mutating func addLine(from a: SIMD2<Double>, to b: SIMD2<Double>, layer: String) {
        lines.append((a, b, layer))
    }

    mutating func addPolyline(_ points: [SIMD2<Double>], closed: Bool, layer: String) {
        guard points.count >= 2 else { return }
        polylines.append((points, closed, layer))
    }

    mutating func addCircle(centre: SIMD2<Double>, radius: Double, layer: String) {
        circles.append((centre, radius, layer))
    }

    mutating func addArc(
        centre: SIMD2<Double>, radius: Double,
        startAngleDeg: Double, endAngleDeg: Double,
        layer: String
    ) {
        arcs.append((centre, radius, startAngleDeg, endAngleDeg, layer))
    }

    mutating func addText(
        _ text: String, at position: SIMD2<Double>,
        height: Double, rotationDeg: Double, layer: String
    ) {
        texts.append((position, text, height, rotationDeg, layer))
    }

    mutating func addFilledPolygon(_ points: [SIMD2<Double>], layer: String) {
        guard points.count >= 3 else { return }
        fills.append((points, layer))
    }

    var entityCounts: (lines: Int, polylines: Int, circles: Int, arcs: Int, texts: Int) {
        (lines.count, polylines.count, circles.count, arcs.count, texts.count)
    }
}

/// A writer that can stage the five 2D drawing primitives PDF, SVG and DXF all
/// understand.
///
/// Conforming gets `primitiveOps()` via the default implementation below —
/// each writer keeps its own explicit `public func collectFromDrawing` (so the public
/// declaration a consumer sees, and `docs/reference/Export-Vector.md` documents, still
/// lives in `PDFExporter.swift`/`SVGExporter.swift`/`DXFExporter.swift` exactly as before),
/// but its BODY is one call into this file's shared `collectDrawing(...)`. #795.
internal protocol DrawingPrimitiveSink: AnyObject {
    var deflection: Double { get }
    /// Backing storage for `primitiveOps()`'s cache. `nil` until first use; each writer
    /// declares this as a plain stored `var` starting `nil`. #800 review: without this, every
    /// call to `addDimension`/`collectFromDrawing` allocated a fresh 5-closure
    /// `DrawingPrimitiveOps`, which matters for `addDimension`'s documented loop-of-many-calls
    /// use case (composing a DXF from dimension values without going through a `Drawing`).
    var cachedPrimitiveOps: DrawingPrimitiveOps? { get set }
    /// Shared entity storage backing this sink's `addLine`/`addPolyline`/`addCircle`/`addArc`/
    /// `addText`/`entityCounts`. #1227.
    var entityBuffer: DrawingEntityBuffer { get set }
    func addLine(from a: SIMD2<Double>, to b: SIMD2<Double>, layer: String)
    func addPolyline(_ points: [SIMD2<Double>], closed: Bool, layer: String)
    func addCircle(centre: SIMD2<Double>, radius: Double, layer: String)
    func addArc(
        centre: SIMD2<Double>, radius: Double,
        startAngleDeg: Double, endAngleDeg: Double, layer: String)
    func addText(
        _ text: String, at position: SIMD2<Double>,
        height: Double, rotationDeg: Double, layer: String)
    func addFilledPolygon(_ points: [SIMD2<Double>], layer: String)
}

/// Public protocol for the common 2D drawing writer interface shared by
/// `DXFWriter`, `PDFWriter`, and `SVGWriter`.
///
/// This protocol exposes the subset of `DrawingPrimitiveSink` needed by
/// `Sheet.render(into:)` and `ProjectionSymbol.render(_:at:into:)`, plus
/// the `entityCounts` property for test assertions and `addFilledPolygon(_:layer:)`.
public protocol DrawingWriter: AnyObject {
    var deflection: Double { get }
    var entityCounts: (lines: Int, polylines: Int, circles: Int, arcs: Int, texts: Int) { get }
    func addLine(from a: SIMD2<Double>, to b: SIMD2<Double>, layer: String)
    func addPolyline(_ points: [SIMD2<Double>], closed: Bool, layer: String)
    func addCircle(centre: SIMD2<Double>, radius: Double, layer: String)
    func addArc(
        centre: SIMD2<Double>, radius: Double,
        startAngleDeg: Double, endAngleDeg: Double, layer: String)
    func addText(
        _ text: String, at position: SIMD2<Double>,
        height: Double, rotationDeg: Double, layer: String)
    /// Stage a solid filled polygon, such as an arrowhead or a datum triangle.
    ///
    /// The outline closes itself, so the first point is not repeated. It must be a simple polygon
    /// (no edge crossing another); it may be concave. Fewer than three points stage nothing. Filled
    /// polygons are not counted in `entityCounts`.
    ///
    /// ```swift
    /// let writer: DrawingWriter = PDFWriter()
    /// writer.addFilledPolygon(
    ///     [SIMD2(10, 10), SIMD2(13, 9.2), SIMD2(13, 10.8)], layer: "DIMENSION")
    /// ```
    func addFilledPolygon(_ points: [SIMD2<Double>], layer: String)
}

extension DrawingWriter {
    /// For a conformer outside this package: stroke the outline. `DXFWriter`, `PDFWriter` and
    /// `SVGWriter` fill.
    public func addFilledPolygon(_ points: [SIMD2<Double>], layer: String) {
        guard points.count >= 3 else { return }
        addPolyline(points, closed: true, layer: layer)
    }
}

extension DrawingPrimitiveSink {
    /// Ops closure bundle wrapping this sink's own staging methods, for the shared
    /// annotation/dimension dispatchers below.
    ///
    /// Built once per instance and cached rather than reallocated on every call (#800 review).
    func primitiveOps() -> DrawingPrimitiveOps {
        if let cached = cachedPrimitiveOps { return cached }
        let built = DrawingPrimitiveOps(
            addLine: { [weak self] a, b, layer in self?.addLine(from: a, to: b, layer: layer) },
            addPolyline: { [weak self] pts, closed, layer in
                self?.addPolyline(pts, closed: closed, layer: layer)
            },
            addCircle: { [weak self] c, r, layer in
                self?.addCircle(centre: c, radius: r, layer: layer)
            },
            addArc: { [weak self] c, r, sDeg, eDeg, layer in
                self?.addArc(
                    centre: c, radius: r, startAngleDeg: sDeg, endAngleDeg: eDeg, layer: layer)
            },
            addText: { [weak self] txt, pos, h, rot, layer in
                self?.addText(txt, at: pos, height: h, rotationDeg: rot, layer: layer)
            },
            addFilledPolygon: { [weak self] pts, layer in
                self?.addFilledPolygon(pts, layer: layer)
            }
        )
        cachedPrimitiveOps = built
        return built
    }
}

/// Stage every edge/annotation/dimension from `drawing` onto `sink`, optionally translated
/// and uniformly scaled — the shared collection pipeline every 2D exporter (PDF, SVG, DXF)
/// uses.
///
/// Each writer's own `public func collectFromDrawing` is a one-line call into this;
/// kept as a free function (not a `DrawingPrimitiveSink` default method) precisely so each
/// writer keeps an explicit `public` declaration of its own — an `internal` protocol's
/// extension methods are not reliably part of a conforming `public` type's visible API
/// from outside the module, and `docs/reference/Export-Vector.md` documents this method
/// once per writer, resolved by which `.swift` file declares it. #795.
internal func collectDrawing(
    _ drawing: Drawing,
    translate: SIMD2<Double>,
    scale: Double,
    into sink: DrawingPrimitiveSink
) {
    // Edges are the highest-volume primitive stream (one call per tessellated segment), so
    // they go straight to `sink`'s own methods -- no closure indirection. #800 review.
    collectProjectedEdges(
        drawing.visibleEdges, layer: "VISIBLE",
        translate: translate, scale: scale,
        deflection: sink.deflection, into: sink)
    collectProjectedEdges(
        drawing.hiddenEdges, layer: "HIDDEN",
        translate: translate, scale: scale,
        deflection: sink.deflection, into: sink)
    // No `outlineEdges` pass: `visibleEdges` and `hiddenEdges` already hold the visible and
    // hidden silhouettes, so staging that set too wrote each silhouette twice, and drew a
    // hidden one continuous over its dashed copy. #3638.
    // Annotations/dimensions are comparatively low-volume and their dispatchers need to stay
    // format-agnostic (shared with `addDimension`'s single-value entry point), so they go
    // through the (now-cached) closure bundle.
    let ops = sink.primitiveOps()
    for a in drawing.annotations {
        let t =
            (translate == .zero && scale == 1.0)
            ? a : a.transformed(translate: translate, scale: scale)
        emitAnnotation(t, into: ops)
    }
    for d in drawing.dimensions {
        let t =
            (translate == .zero && scale == 1.0)
            ? d : d.transformed(translate: translate, scale: scale)
        // The text states the size of the part, so it is read from the untransformed `d`. #3637.
        emitDimension(t, measuring: d, into: ops)
    }
}

/// Tessellate edges from a compound and stage each resulting polyline as a line (2-point case) or polyline.
///
/// Translated/scaled on `layer`, calling
/// `sink`'s own `addLine`/`addPolyline` directly (no `DrawingPrimitiveOps` closure
/// indirection: this runs once per tessellated segment, the highest-volume primitive stream
/// in a drawing, #800 review).
///
/// Shared by every `collectDrawing` call for the
/// visible/hidden edge passes: previously three (PDF/SVG/DXF) independently
/// hand-written copies of the identical loop. #795.
private func collectProjectedEdges(
    _ compound: Shape?, layer: String,
    translate: SIMD2<Double>, scale: Double,
    deflection: Double, into sink: DrawingPrimitiveSink
) {
    guard let compound else { return }
    let polys = compound.allEdgePolylines(deflection: deflection)
    // Shares TransformedDrawing's own formula rather than re-deriving it. #1183.
    func t(_ p: SIMD2<Double>) -> SIMD2<Double> {
        TransformedDrawing.apply(p, translate: translate, scale: scale)
    }
    for poly in polys {
        guard poly.count >= 2 else { continue }
        let points2D = poly.map { t(SIMD2($0.x, $0.y)) }
        if points2D.count == 2 {
            sink.addLine(from: points2D[0], to: points2D[1], layer: layer)
        } else {
            sink.addPolyline(points2D, closed: false, layer: layer)
        }
    }
}

/// Per-layer stroke weight (mm) per ISO 128-20, shared by PDF and SVG — the two formats
/// whose stroke widths are specified in the same physical unit their content streams are
/// scaled to (PDF's CTM maps mm -> pt before any `w` operator; SVG's viewBox is 1:1 with
/// the staged mm coordinates).
///
/// DXF has no equivalent concept (colour + linetype per layer, no per-entity line weight),
/// so it is not part of this table. #795.
internal func strokeWidthMM(for layer: String) -> Double {
    switch layer {
    case "VISIBLE", "OUTLINE", "BORDER", "TITLE": return 0.5
    case "HIDDEN", "CENTER", "DIMENSION", "TEXT": return 0.25
    case "HATCH": return 0.18
    default: return 0.25
    }
}

/// Per-layer dash pattern (mm dash/gap lengths), shared by PDF and SVG: the two formats
/// whose dash arrays are specified in the same physical unit `strokeWidthMM` above already
/// shares between them. Values are `Int` because every entry today is a whole mm count and
/// each writer's own syntax (PDF's `[d g] 0` operator, SVG's `stroke-dasharray`) renders them
/// undecorated (`3 2`, `3,2`), not through `formatMM`'s 4-decimal mm formatting; `nil` means
/// solid (no dash array at all).
///
/// HIDDEN: 3 mm dash / 2 mm gap
/// CENTER: 8 mm dash / 2 mm gap / 2 mm dash / 2 mm gap (chain)
///
/// DXF has no equivalent concept (a named linetype per layer, `DASHED`/`CHAIN`, not
/// explicit lengths), so it is not part of this table, matching `strokeWidthMM`'s own DXF
/// exclusion above. #1228.
internal func dashLengths(for layer: String) -> [Int]? {
    switch layer {
    case "HIDDEN": return [3, 2]
    case "CENTER": return [8, 2, 2, 2]
    default: return nil
    }
}

/// Shared PDF/SVG coordinate/length formatting (4 decimal places).
///
/// DXF formats numbers separately (`%.6f`, via its own `pair(_:_:)` helper) so is not
/// part of this. #795.
internal func formatMM(_ v: Double) -> String {
    String(cFormat: "%.4f", v)
}

// MARK: - Annotation dispatch

internal func emitAnnotation(_ a: DrawingAnnotation, into ops: DrawingPrimitiveOps) {
    switch a {
    case .centreline(let c):
        ops.addLine(c.from, c.to, "CENTER")
    case .centermark(let m):
        let h = m.extent / 2
        ops.addLine(
            SIMD2(m.centre.x - h, m.centre.y),
            SIMD2(m.centre.x + h, m.centre.y), "CENTER")
        ops.addLine(
            SIMD2(m.centre.x, m.centre.y - h),
            SIMD2(m.centre.x, m.centre.y + h), "CENTER")
    case .textLabel(let t):
        ops.addText(t.text, t.position, t.height, t.rotation * 180 / .pi, "TEXT")
    case .hatch(let h):
        emitHatch(h, into: ops)
    case .cuttingPlaneLine(let cpl):
        emitCuttingPlaneLine(cpl, into: ops)
    case .balloon(let b):
        emitBalloon(b, into: ops)
    case .arc(let arc):
        ops.addArc(
            arc.centre, arc.radius,
            arc.startAngle * 180 / .pi, arc.endAngle * 180 / .pi,
            arc.layer)
    case .filledPolygon(let fill):
        ops.addFilledPolygon(fill.points, fill.layer)
    }
}

private func emitBalloon(_ b: DrawingAnnotation.Balloon, into ops: DrawingPrimitiveOps) {
    ops.addCircle(b.centre, b.radius, "DIMENSION")
    ops.addText(String(b.itemNumber), b.centre, b.radius * 0.9, 0, "TEXT")
    if let target = b.leaderTo {
        let dir = target - b.centre
        let len = vectorLength(dir)
        if len > 1e-9 {
            let exit = b.centre + (dir / len) * b.radius
            ops.addLine(exit, target, "DIMENSION")
        }
    }
}

private func emitCuttingPlaneLine(
    _ cpl: DrawingAnnotation.CuttingPlaneLine,
    into ops: DrawingPrimitiveOps
) {
    let start = cpl.traceStart
    let end = cpl.traceEnd
    let traceDir = end - start
    let traceLen = vectorLength(traceDir)
    guard traceLen > 1e-6 else { return }
    let u = traceDir / traceLen
    let heavyLen = min(10.0, traceLen * 0.2)
    let heavyEndA = start + u * heavyLen
    let heavyEndB = end - u * heavyLen

    ops.addLine(start, heavyEndA, "CENTER")
    ops.addLine(heavyEndB, end, "CENTER")
    ops.addLine(heavyEndA, heavyEndB, "CENTER")

    let a = cpl.arrowDirection
    let arrowLen = 8.0
    let arrowWidth = 3.0
    func arrow(at p: SIMD2<Double>) {
        let tip = p + a * arrowLen
        // Shouldered arrowhead: base sits 40% of the way back from the tip (#1173, shares its
        // point-computation with `datumFeature`'s triangle pointer via `arrowheadBasePoints`).
        let (base1, base2) = arrowheadBasePoints(
            apex: tip, direction: a, backset: arrowLen * 0.4, halfWidth: arrowWidth / 2)
        ops.addLine(p, tip, "TEXT")
        ops.addLine(tip, base1, "TEXT")
        ops.addLine(tip, base2, "TEXT")
    }
    arrow(at: start)
    arrow(at: end)

    let labelOffset = arrowLen + 4.0
    ops.addText(cpl.label, start + a * labelOffset, 5.0, 0, "TEXT")
    ops.addText(cpl.label, end + a * labelOffset, 5.0, 0, "TEXT")
}

private func emitHatch(_ h: DrawingAnnotation.Hatch, into ops: DrawingPrimitiveOps) {
    guard h.boundary.count >= 3, h.spacing > 0 else { return }
    // #1172: was a hand-rolled rotate/scanline/intersect duplicate of HatchPattern.generate's
    // OCCT-native Hatch_Hatcher call; unified onto it so both callers share one tolerance
    // (Hatch_Hatcher's own 1e-7), one island/hole implementation, and one allocation bound.
    let direction = SIMD2(cos(h.angle), sin(h.angle))
    let segments = HatchPattern.generate(
        boundary: h.boundary,
        direction: direction,
        spacing: h.spacing,
        islands: h.islands)
    for seg in segments {
        ops.addLine(seg.start, seg.end, h.layer)
    }
}

// MARK: - Dimension arrowheads (#3662)

/// Whether a dimension's two arrowheads go outside its extension lines.
///
/// The rule is `PrsDim_Dimension`'s for `Prs3d_DAO_Fit`, OCCT's default: outside when the span
/// between the arrow tips is shorter than the label and two arrowheads. OCCT measures the label
/// in its own font; the writers have no metrics, so this takes Helvetica's digit width, 0.556 of
/// the text height, for every character.
private func arrowsAreExternal(span: Double, label: String) -> Bool {
    let labelWidth = 0.556 * dimensionTextHeight * Double(label.count)
    return span < labelWidth + 2 * DimensionArrow.length
}

/// One filled arrowhead with its tip at `tip`, pointing along the unit vector `direction`.
private func emitArrowhead(
    tip: SIMD2<Double>, direction: SIMD2<Double>, into ops: DrawingPrimitiveOps
) {
    let (left, right) = arrowheadBasePoints(
        apex: tip, direction: direction, backset: DimensionArrow.length,
        halfWidth: DimensionArrow.halfWidth)
    ops.addFilledPolygon([tip, left, right], "DIMENSION")
}

/// The straight dimension line from `a` to `b` with its two arrowheads.
///
/// Inside, the heads point outwards and the line runs between their bases; outside, they point
/// inwards, the line joins the tips and each head gets a tail, as `PrsDim_Dimension` draws them.
private func emitDimensionLine(
    from a: SIMD2<Double>, to b: SIMD2<Double>, external: Bool, into ops: DrawingPrimitiveOps
) {
    let u = normalizedVector(b - a)
    let head = u * DimensionArrow.length
    if external {
        let tail = u * (DimensionArrow.length + DimensionArrow.tail)
        ops.addLine(a, b, "DIMENSION")
        ops.addLine(a - head, a - tail, "DIMENSION")
        ops.addLine(b + head, b + tail, "DIMENSION")
    } else {
        ops.addLine(a + head, b - head, "DIMENSION")
    }
    emitArrowhead(tip: a, direction: external ? u : -u, into: ops)
    emitArrowhead(tip: b, direction: external ? -u : u, into: ops)
}

// MARK: - Dimension dispatch (with tolerance rendering)

private let dimensionTextHeight = 3.5

/// Stage one dimension: its geometry comes from `d`, its measured text from `source`.
///
/// `collectDrawing` passes the placed (translated, scaled) dimension as `d` and the one as
/// authored as `source`, so a view drawn at 2:1 still states the size of the part (#3637).
/// `source` must be the same case as `d`, with the same features; `nil` means `d` itself.
internal func emitDimension(
    _ d: DrawingDimension,
    measuring source: DrawingDimension? = nil,
    into ops: DrawingPrimitiveOps
) {
    let source = source ?? d
    switch d {
    case .linear(let lin): emitLinear(lin, measured: source.value, into: ops)
    case .radial(let rad): emitRadial(rad, measured: source.value, into: ops)
    case .diameter(let dia): emitDiameter(dia, measured: source.value, into: ops)
    // An angle is the same at every uniform scale.
    case .angular(let ang): emitAngular(ang, into: ops)
    case .ordinate(let ord):
        guard case .ordinate(let measured) = source else { return }
        emitOrdinate(ord, measured: measured, into: ops)
    }
}

private struct TolerancedLabel {
    let main: String
    let upper: String?
    let lower: String?
}

private func formatTolerance(base: String, tolerance: DrawingTolerance) -> TolerancedLabel {
    switch tolerance {
    case .none:
        return TolerancedLabel(main: base, upper: nil, lower: nil)
    case .symmetric(let v):
        return TolerancedLabel(
            main: base + " ±" + String(cFormat: "%.3f", v),
            upper: nil, lower: nil)
    case .fitClass(let s):
        return TolerancedLabel(main: base + " " + s, upper: nil, lower: nil)
    case .bilateral(let plus, let minus):
        return TolerancedLabel(
            main: base,
            upper: "+" + String(cFormat: "%.3f", plus),
            lower: "-" + String(cFormat: "%.3f", minus))
    case .unilateral(let v):
        if v >= 0 {
            return TolerancedLabel(
                main: base,
                upper: "+" + String(cFormat: "%.3f", v),
                lower: "0")
        } else {
            return TolerancedLabel(
                main: base,
                upper: "0",
                lower: String(cFormat: "%.3f", v))
        }
    case .limits(let lower, let upper):
        return TolerancedLabel(
            main: base,
            upper: String(cFormat: "%.3f", upper),
            lower: String(cFormat: "%.3f", lower))
    }
}

private func emitTolerancedText(
    _ parts: TolerancedLabel,
    at position: SIMD2<Double>,
    height: Double,
    rotationDeg: Double,
    stackOffset: SIMD2<Double>,
    into ops: DrawingPrimitiveOps
) {
    ops.addText(parts.main, position, height, rotationDeg, "TEXT")
    let small = height * 0.55
    if let u = parts.upper {
        ops.addText(u, position + stackOffset, small, rotationDeg, "TEXT")
    }
    if let l = parts.lower {
        ops.addText(l, position - stackOffset, small, rotationDeg, "TEXT")
    }
}

private func emitLinear(
    _ d: DrawingDimension.Linear, measured: Double, into ops: DrawingPrimitiveOps
) {
    // Coincident endpoints have no direction to offset along; emit nothing rather than NaN lines.
    guard vectorLength(d.to - d.from) > 0 else { return }
    let dir = normalizedVector(d.to - d.from)
    let perp = leftPerpendicular2D(of: dir)
    let from2 = d.from + perp * d.offset
    let to2 = d.to + perp * d.offset
    ops.addLine(d.from, from2, "DIMENSION")
    ops.addLine(d.to, to2, "DIMENSION")
    let mid = (from2 + to2) / 2
    let base = d.label ?? String(cFormat: "%.2f", measured)
    let rotDeg = atan2(dir.y, dir.x) * 180 / .pi
    let parts = formatTolerance(base: base, tolerance: d.tolerance)
    emitDimensionLine(
        from: from2, to: to2,
        external: arrowsAreExternal(span: vectorLength(to2 - from2), label: parts.main),
        into: ops)
    emitTolerancedText(
        parts, at: mid + perp * 2, height: dimensionTextHeight,
        rotationDeg: rotDeg, stackOffset: perp * 2.0, into: ops)
}

private func emitRadial(
    _ d: DrawingDimension.Radial, measured: Double, into ops: DrawingPrimitiveOps
) {
    let endOnCircle = SIMD2(
        d.centre.x + d.radius * cos(d.leaderAngle),
        d.centre.y + d.radius * sin(d.leaderAngle))
    let leaderTip = SIMD2(
        d.centre.x + (d.radius + 10) * cos(d.leaderAngle),
        d.centre.y + (d.radius + 10) * sin(d.leaderAngle))
    ops.addCircle(d.centre, d.radius, "DIMENSION")
    ops.addLine(endOnCircle, leaderTip, "DIMENSION")
    // One arrowhead, outside the circle on the leader, pointing at the centre.
    if d.radius > 0 {
        emitArrowhead(
            tip: endOnCircle, direction: -SIMD2(cos(d.leaderAngle), sin(d.leaderAngle)),
            into: ops)
    }
    // `measured` is `DrawingDimension.value`, which for .radial is the radius.
    let base = d.label ?? String(cFormat: "R%.2f", measured)
    let parts = formatTolerance(base: base, tolerance: d.tolerance)
    let perp = leftPerpendicular2D(of: SIMD2(cos(d.leaderAngle), sin(d.leaderAngle)))
    emitTolerancedText(
        parts, at: leaderTip, height: 3.5, rotationDeg: 0,
        stackOffset: perp * 2.0, into: ops)
}

private func emitDiameter(
    _ d: DrawingDimension.Diameter, measured: Double, into ops: DrawingPrimitiveOps
) {
    let cos = cos(d.leaderAngle)
    let sin = sin(d.leaderAngle)
    let pA = SIMD2(d.centre.x - d.radius * cos, d.centre.y - d.radius * sin)
    let pB = SIMD2(d.centre.x + d.radius * cos, d.centre.y + d.radius * sin)
    // `measured` is `DrawingDimension.value`, which for .diameter is twice the radius.
    let base = d.label ?? String(cFormat: "⌀%.2f", measured)
    let parts = formatTolerance(base: base, tolerance: d.tolerance)
    let external = arrowsAreExternal(span: 2 * d.radius, label: parts.main)
    if d.radius > 0 {
        emitDimensionLine(from: pA, to: pB, external: external, into: ops)
    }
    // Outside arrowheads push the label past the end of the tail.
    let reach = external ? DimensionArrow.length + DimensionArrow.tail + 1 : 5
    let tip = SIMD2(pB.x + reach * cos, pB.y + reach * sin)
    let perp = leftPerpendicular2D(of: SIMD2(cos, sin))
    emitTolerancedText(
        parts, at: tip, height: 3.5, rotationDeg: 0,
        stackOffset: perp * 2.0, into: ops)
}

private func emitAngular(_ d: DrawingDimension.Angular, into ops: DrawingPrimitiveOps) {
    // No arc for geometry OCCT calls invalid (PrsDim_AngleDimension::IsValidPoints).
    guard d.isValid else { return }
    let v1 = normalizedVector(d.ray1 - d.vertex)
    let v2 = normalizedVector(d.ray2 - d.vertex)
    let a1 = atan2(v1.y, v1.x)
    let a2 = atan2(v2.y, v2.x)
    var start = a1
    var end = a2
    if end < start { swap(&start, &end) }
    var sweep = end - start
    if sweep > .pi {
        // Reflex arc (> π) diverges from Angular.value (acos, always ≤ π).
        // Take the shorter counter-clockwise arc (≤ π) by swapping direction.
        let temp = start
        start = end
        end = temp + 2 * .pi
        sweep = 2 * .pi - sweep
    }
    let base = d.label ?? String(cFormat: "%.1f°", d.value * 180 / .pi)
    let parts = formatTolerance(base: base, tolerance: d.tolerance)
    emitDimensionArc(
        centre: d.vertex, radius: d.arcRadius, start: start, end: end,
        external: arrowsAreExternal(span: 2 * d.arcRadius * sin(sweep / 2), label: parts.main),
        into: ops)
    let midAngle = (start + end) / 2
    let textPos = SIMD2(
        d.vertex.x + (d.arcRadius + 3) * cos(midAngle),
        d.vertex.y + (d.arcRadius + 3) * sin(midAngle))
    let radial = SIMD2(cos(midAngle), sin(midAngle))
    emitTolerancedText(
        parts, at: textPos, height: 3.5, rotationDeg: 0,
        stackOffset: radial * 2.0, into: ops)
}

/// The dimension arc from `start` to `end` (radians, counter-clockwise) with its arrowheads,
/// tangent to the arc at its ends and placed as `PrsDim_AngleDimension` places them.
private func emitDimensionArc(
    centre: SIMD2<Double>, radius: Double, start: Double, end: Double, external: Bool,
    into ops: DrawingPrimitiveOps
) {
    func point(_ angle: Double) -> SIMD2<Double> {
        centre + SIMD2(cos(angle), sin(angle)) * radius
    }
    // The counter-clockwise tangent.
    func tangent(_ angle: Double) -> SIMD2<Double> { SIMD2(-sin(angle), cos(angle)) }
    // Inside, the arc runs between the arrow bases, which sit on the end tangents.
    let trim = external || radius <= 0 ? 0 : atan(DimensionArrow.length / radius)
    ops.addArc(
        centre, radius, (start + trim) * 180 / .pi, (end - trim) * 180 / .pi, "DIMENSION")
    guard radius > 0 else { return }
    let sense = external ? 1.0 : -1.0
    let first = tangent(start) * sense
    let second = -tangent(end) * sense
    emitArrowhead(tip: point(start), direction: first, into: ops)
    emitArrowhead(tip: point(end), direction: second, into: ops)
    if external {
        let base = DimensionArrow.length
        let far = DimensionArrow.length + DimensionArrow.tail
        ops.addLine(point(start) - first * base, point(start) - first * far, "DIMENSION")
        ops.addLine(point(end) - second * base, point(end) - second * far, "DIMENSION")
    }
}

/// The leader/tick/tolerance-text recipe `emitOrdinate` draws once per axis per feature: an
/// extension leader from the origin's cross-axis baseline to the feature, a tick crossing that
/// baseline at the feature's along-axis coordinate, and a toleranced text label. `alongIsX`
/// selects which world axis is "along" (`true` for the X/dx case, `false` for Y/dy); `point(_:_:)`
/// then maps (along, across) back to world coordinates, so the two call sites in `emitOrdinate`
/// differ only in which axis they name, not in a second copy of this geometry. #1192: this used
/// to be two independent `if dx != 0`/`if dy != 0` blocks in `emitOrdinate`, an axis-swapped
/// mirror of each other with the four magic constants (`tickLen`, the `-5` label offset, the
/// `2.0` stack offset, `height: 3.5`) each written twice.
///
/// `rotationDeg`/`stackOffset` are passed in rather than derived from `alongIsX`: the rotation
/// asymmetry (dx labels vertical, dy labels horizontal) is deliberate ISO 129-1 §9.3 style, not
/// something the axis swap determines, so it stays an explicit choice at each call site.
private func emitOrdinateAxisFeature(
    origin: SIMD2<Double>,
    featurePosition: SIMD2<Double>,
    offset: Double,
    label: String?,
    tolerance: DrawingTolerance,
    tickLen: Double,
    alongIsX: Bool,
    rotationDeg: Double,
    stackOffset: SIMD2<Double>,
    into ops: DrawingPrimitiveOps
) {
    func point(_ along: Double, _ across: Double) -> SIMD2<Double> {
        alongIsX ? SIMD2(along, across) : SIMD2(across, along)
    }
    let featureAlong = alongIsX ? featurePosition.x : featurePosition.y
    let featureAcross = alongIsX ? featurePosition.y : featurePosition.x
    let originAcross = alongIsX ? origin.y : origin.x

    ops.addLine(
        point(featureAlong, originAcross),
        point(featureAlong, featureAcross), "DIMENSION")
    ops.addLine(
        point(featureAlong, originAcross - tickLen),
        point(featureAlong, originAcross + tickLen), "DIMENSION")

    let base = label ?? String(cFormat: "%.2f", offset)
    let parts = formatTolerance(base: base, tolerance: tolerance)
    emitTolerancedText(
        parts,
        at: point(featureAlong, originAcross - 5),
        height: 3.5, rotationDeg: rotationDeg,
        stackOffset: stackOffset, into: ops)
}

private func emitOrdinate(
    _ d: DrawingDimension.Ordinate, measured: DrawingDimension.Ordinate,
    into ops: DrawingPrimitiveOps
) {
    let crossExtent = 3.0
    ops.addLine(
        SIMD2(d.origin.x - crossExtent, d.origin.y),
        SIMD2(d.origin.x + crossExtent, d.origin.y), "DIMENSION")
    ops.addLine(
        SIMD2(d.origin.x, d.origin.y - crossExtent),
        SIMD2(d.origin.x, d.origin.y + crossExtent), "DIMENSION")

    let tickLen = 2.0
    for (feature, source) in zip(d.features, measured.features) {
        let dx = feature.position.x - d.origin.x
        let dy = feature.position.y - d.origin.y

        if dx != 0 {
            emitOrdinateAxisFeature(
                origin: d.origin, featurePosition: feature.position,
                offset: source.position.x - measured.origin.x,
                label: feature.label, tolerance: d.tolerance, tickLen: tickLen,
                alongIsX: true, rotationDeg: 90, stackOffset: SIMD2(2.0, 0), into: ops)
        }
        if dy != 0 {
            emitOrdinateAxisFeature(
                origin: d.origin, featurePosition: feature.position,
                offset: source.position.y - measured.origin.y,
                label: feature.label, tolerance: d.tolerance, tickLen: tickLen,
                alongIsX: false, rotationDeg: 0, stackOffset: SIMD2(0, 2.0), into: ops)
        }
    }
}
