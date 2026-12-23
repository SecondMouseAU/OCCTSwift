import OCCTPlatform

// MARK: - Sheet auto-composition (#84, v0.149)
//
// `Sheet.standardLayout(of:scale:)` produces a 4-view layout (front / top /
// side / optional isometric) arranged in a 2x2 grid inside the sheet's inner
// frame, placed as ISO 5456-2:1996 clauses 5.1 and 5.2 require:
//
//   First angle                              Third angle
//     the view from above goes below           the view from above goes above
//     the view from the right goes left        the view from the right goes right
//     the view from the left goes right        the view from the left goes left
//
// Which side `sideView` is (the view from the left or from the right) depends on
// which way the front view looks, so it is measured from the projections rather
// than assumed. The front view and the side view share a row, the front view and
// the top view share a column, and the isometric view takes the fourth cell.

/// The direction from the model towards the viewer in an orthographic view, measured by
/// projecting a unit segment along each model axis.
///
/// The page coordinates of the three axes are the rows `u` and `v` of the view's frame, and
/// `u × v` points at the viewer whatever the roll of the page.
internal func standardViewEyeDirection(_ view: (Shape) -> Drawing?) -> SIMD3<Double>? {
    var u = SIMD3<Double>.zero
    var v = SIMD3<Double>.zero
    for axis in 0..<3 {
        var tip = SIMD3<Double>.zero
        tip[axis] = 1
        guard let wire = Wire.line(from: .zero, to: tip), let probe = Shape.fromWire(wire),
            let drawing = view(probe)
        else { return nil }
        // A segment seen end on has no edges and so no bounds: its page image is zero. It
        // starts at the origin, so the image of its tip is `min + max` of the bounds.
        guard let bounds = drawing.bounds(includeAnnotations: false) else { continue }
        let image = bounds.min + bounds.max
        u[axis] = image.x
        v[axis] = image.y
    }
    let eye = crossProduct(u, v)
    let length = (eye * eye).sum().squareRoot()
    return length > 0.5 ? eye / length : nil
}

/// Whether a view looking from `side` is the view from the right of a front view looking
/// from `front`, with model Z up.
internal func isViewFromRight(side: SIMD3<Double>, front: SIMD3<Double>) -> Bool {
    let viewersRight = crossProduct(SIMD3(0, 0, 1), front)
    return (side * viewersRight).sum() > 0
}

/// The (column, row) cell of each view in the 2x2 grid: column 0 is left, row 0 is upper.
internal func standardViewSlots(
    projection: ProjectionAngle, sideIsViewFromRight: Bool
) -> (front: (Int, Int), top: (Int, Int), side: (Int, Int), iso: (Int, Int)) {
    // First angle puts a view on the far side of the front view, third angle on the near side.
    let sideOnRight = (projection == .third) == sideIsViewFromRight
    let frontColumn = sideOnRight ? 0 : 1
    let sideColumn = 1 - frontColumn
    let frontRow = projection == .first ? 0 : 1
    let topRow = 1 - frontRow
    return (
        front: (frontColumn, frontRow), top: (frontColumn, topRow),
        side: (sideColumn, frontRow), iso: (sideColumn, topRow)
    )
}

extension Sheet {
    /// Auto-compose front / top / side / iso views of `shape` onto this sheet
    /// at the supplied scale.
    ///
    /// Views are sized to fit the sheet's inner frame
    /// (less `margin` on each outer edge and `margin/2` between cells).
    ///
    /// If `scale` is smaller than the fit-to-cell scale computed from the
    /// widest view, the caller's value wins (some views may not fill their
    /// cell). Returns nil if any of the front / top / side projections fail.
    ///
    /// The top and side views are placed as ISO 5456-2:1996 requires for the sheet's
    /// ``Sheet/projection``. The side view goes on whichever side of the front view matches
    /// the direction it is seen from, so in one of the two methods the front view is in the
    /// right-hand column.
    ///
    /// ```swift
    /// let sheet = Sheet(size: .a3, projection: .third)
    /// let box = Shape.box(width: 40, height: 30, depth: 20)!
    /// if let layout = sheet.standardLayout(of: box) {
    ///     let writer = DXFWriter()
    ///     layout.render(into: writer)
    /// }
    /// ```
    public func standardLayout(
        of shape: Shape,
        scale: DrawingScale = .one,
        margin: Double = 20,
        includeIso: Bool = true
    ) -> StandardLayout? {
        guard let front = Drawing.frontView(of: shape),
            let top = Drawing.topView(of: shape),
            let side = Drawing.sideView(of: shape),
            let frontEye = standardViewEyeDirection({ Drawing.frontView(of: $0) }),
            let sideEye = standardViewEyeDirection({ Drawing.sideView(of: $0) })
        else {
            return nil
        }
        let iso = includeIso ? Drawing.isometricView(of: shape) : nil

        let views: [(Drawing, (min: SIMD2<Double>, max: SIMD2<Double>)?)] =
            [front, top, side, iso].compactMap { drawing in
                guard let d = drawing else { return nil }
                return (d, d.bounds(includeAnnotations: false))
            }

        // --- Cell sizing ---
        let frame = innerFrame
        let innerW = frame.max.x - frame.min.x - 2 * margin
        let innerH = frame.max.y - frame.min.y - 2 * margin
        let cellW = (innerW - margin / 2) / 2
        let cellH = (innerH - margin / 2) / 2
        guard cellW > 0, cellH > 0 else { return nil }

        // --- Uniform scale: fit the widest/tallest projected view into one cell ---
        var maxViewW = 0.0
        var maxViewH = 0.0
        for (_, bounds) in views {
            guard let b = bounds else { continue }
            maxViewW = max(maxViewW, b.max.x - b.min.x)
            maxViewH = max(maxViewH, b.max.y - b.min.y)
        }
        let fitScale: Double
        if maxViewW > 1e-9 && maxViewH > 1e-9 {
            fitScale = min(cellW / maxViewW, cellH / maxViewH)
        } else {
            fitScale = 1.0
        }
        let appliedScale = min(scale.factor, fitScale)

        // --- Cell centres ---
        // Rows indexed 0 = upper, 1 = lower. Cols indexed 0 = left, 1 = right.
        func cellCentre(col: Int, row: Int) -> SIMD2<Double> {
            let x = frame.min.x + margin + Double(col) * (cellW + margin / 2) + cellW / 2
            // Row 0 (upper) = higher Y; row 1 (lower) = lower Y.
            let topY = frame.max.y - margin - cellH / 2
            let bottomY = frame.min.y + margin + cellH / 2
            return SIMD2(x, row == 0 ? topY : bottomY)
        }

        // --- Slot assignment per ISO 5456-2 ---
        let slots = standardViewSlots(
            projection: projection,
            sideIsViewFromRight: isViewFromRight(side: sideEye, front: frontEye))

        func place(_ drawing: Drawing, at slot: (Int, Int)) -> StandardLayout.PlacedView {
            let centre = cellCentre(col: slot.0, row: slot.1)
            let viewBounds = drawing.bounds(includeAnnotations: false)
            let viewCentre: SIMD2<Double>
            if let b = viewBounds {
                viewCentre = (b.min + b.max) / 2
            } else {
                viewCentre = .zero
            }
            // TransformedDrawing.apply(p) = scale * p + translate; we want
            // apply(viewCentre) = cellCentre.
            let translate = centre - appliedScale * viewCentre
            return StandardLayout.PlacedView(
                drawing: drawing,
                offset: translate,
                scale: appliedScale)
        }

        return StandardLayout(
            front: place(front, at: slots.front),
            top: place(top, at: slots.top),
            side: place(side, at: slots.side),
            iso: iso.map { place($0, at: slots.iso) })
    }
}

/// Result of `Sheet.standardLayout(of:scale:)`.
///
/// Each `PlacedView` holds the original unannotated `Drawing` (so callers can attach additional dimensions
/// or centrelines to a specific view) plus the offset and scale that
/// `render(into:)` will apply when emitting.
public struct StandardLayout: Sendable {
    public let front: PlacedView
    public let top: PlacedView
    public let side: PlacedView
    public let iso: PlacedView?

    public struct PlacedView: Sendable {
        public let drawing: Drawing
        public let offset: SIMD2<Double>
        public let scale: Double
    }

    /// Every placed view, in draw order (front, top, side, iso).
    public var placed: [PlacedView] {
        var all = [front, top, side]
        if let iso = iso { all.append(iso) }
        return all
    }

    /// Emit every view onto a writer via its `TransformedDrawing`.
    public func render(into writer: DXFWriter) {
        for p in placed {
            writer.collectFromDrawing(p.drawing, translate: p.offset, scale: p.scale)
        }
    }

    /// Emit every view onto a writer via its `TransformedDrawing`.
    public func render(into writer: PDFWriter) {
        for p in placed {
            writer.collectFromDrawing(p.drawing, translate: p.offset, scale: p.scale)
        }
    }

    /// Emit every view onto a writer via its `TransformedDrawing`.
    public func render(into writer: SVGWriter) {
        for p in placed {
            writer.collectFromDrawing(p.drawing, translate: p.offset, scale: p.scale)
        }
    }
}
