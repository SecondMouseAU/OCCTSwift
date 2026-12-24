import OCCTBridge
import OCCTPlatform

/// 2D projection of a 3D shape using Hidden Line Removal (HLR).
///
/// Use `Drawing` to create technical drawings, 2D views, or DXF exports.
///
/// ```swift
/// let box = Shape.box(width: 100, height: 50, depth: 30)!
/// let topView = Drawing.project(box, direction: SIMD3(0, 0, 1))!
/// let visibleEdges = topView.edges(ofType: .visible)
/// ```
///
/// `@unchecked Sendable` reflects that `handle`/`annotationStore` are plain bridge references, not
/// that concurrent use of one instance is safe, it isn't: `addLinearDimension`/`addRadialDimension`/
/// every other `add*` method, `append(_:)`, and `clearAnnotations()` all mutate the shared
/// `annotationStore` in place with no lock, so calling one of those concurrently with each other
/// or with `dimensions`/`annotations` (both of which read `annotationStore`) races.
/// `edges(ofType:)`/`visibleEdges`/`hiddenEdges`/`outlineEdges` read `handle`'s HLR result directly
/// rather than `annotationStore`, so they're unaffected by that specific race, but still share the
/// same general rule: serialize mixed access with `OCCTSerial.withLock { }`.
public final class Drawing: @unchecked Sendable {

    /// Projection type for creating 2D views.
    ///
    /// `Hashable` (which refines `Equatable`), so this keys a dictionary or joins a set. It carries
    /// no raw type, so there is no `.rawValue`: an enum cannot declare one alongside an associated
    /// value, and `.perspective` carries a focal distance (#1059).
    ///
    /// - Warning: `.perspective(focus: .nan)` is not equal to itself, so it breaks the set and
    ///   dictionary contract the way any `Double`-keyed type does. ``Drawing/project(_:direction:type:)``
    ///   refuses a focal distance that is not strictly positive, so such a case never becomes a
    ///   drawing, but nothing stops one being used as a key.
    ///
    /// ```swift
    /// let wanted: [Drawing.ProjectionType] = [.orthographic, .perspective(focus: 50)]
    /// var cache: [Drawing.ProjectionType: Drawing] = [:]
    /// for type in wanted {
    ///     if let d = Drawing.project(box, direction: SIMD3(0, 0, 1), type: type) {
    ///         cache[type] = d
    ///     }
    /// }
    /// ```
    public enum ProjectionType: Sendable, Hashable {
        /// Orthographic projection (parallel lines).
        case orthographic
        /// Perspective projection (converging lines) from an eye point at `focus * direction`,
        /// measured from the **world origin** rather than from the shape. Must be positive, and
        /// must exceed how far the shape reaches along the view direction from that same origin,
        /// or the projection returns `nil` rather than a drawing of the geometry behind the eye.
        case perspective(focus: Double)
    }

    /// Type of edges in a 2D projection.
    public enum EdgeType: UInt32 {
        /// Visible edges (not obscured by other geometry)
        case visible = 0
        /// Hidden edges (behind other geometry)
        case hidden = 1
        /// Outline/silhouette edges
        case outline = 2
    }

    internal let handle: OCCTDrawingRef
    internal let annotationStore = DrawingAnnotationStore()

    /// The view this drawing's edges were projected in, which the annotation helpers must share.
    internal let viewFrame: ViewFrame

    internal init(handle: OCCTDrawingRef, viewFrame: ViewFrame) {
        self.handle = handle
        self.viewFrame = viewFrame
    }

    deinit {
        OCCTDrawingRelease(handle)
    }

    // MARK: - Dimensions and annotations (v0.137, #64)

    /// All dimensions attached to this drawing.
    public var dimensions: [DrawingDimension] { annotationStore.dimensions }

    /// All non-dimensional annotations (centrelines, centremarks, text) attached to this drawing.
    public var annotations: [DrawingAnnotation] { annotationStore.annotations }

    @discardableResult
    public func addLinearDimension(
        from: SIMD2<Double>, to: SIMD2<Double>,
        offset: Double = 10,
        label: String? = nil,
        style: DrawingLineStyle = .solid,
        id: String? = nil
    ) -> DrawingDimension {
        let d = DrawingDimension.linear(
            .init(
                from: from, to: to, offset: offset,
                label: label, style: style, id: id))
        annotationStore.appendDimension(d)
        return d
    }

    /// Shared by `addRadialDimension`/`addDiameterDimension` (#1185): builds the common
    /// `DrawingDimension.Circular` payload and appends it, wrapped in whichever enum
    /// case `wrap` supplies (`DrawingDimension.radial`/`.diameter`, passed as the case's
    /// own function value).
    @discardableResult
    private func addCircularDimension(
        centre: SIMD2<Double>, radius: Double,
        leaderAngle: Double,
        label: String?,
        style: DrawingLineStyle,
        id: String?,
        wrap: (DrawingDimension.Circular) -> DrawingDimension
    ) -> DrawingDimension {
        let d = wrap(
            .init(
                centre: centre, radius: radius,
                leaderAngle: leaderAngle,
                label: label, style: style, id: id))
        annotationStore.appendDimension(d)
        return d
    }

    @discardableResult
    public func addRadialDimension(
        centre: SIMD2<Double>, radius: Double,
        leaderAngle: Double = .pi / 4,
        label: String? = nil,
        style: DrawingLineStyle = .solid,
        id: String? = nil
    ) -> DrawingDimension {
        addCircularDimension(
            centre: centre, radius: radius, leaderAngle: leaderAngle,
            label: label, style: style, id: id, wrap: DrawingDimension.radial)
    }

    @discardableResult
    public func addDiameterDimension(
        centre: SIMD2<Double>, radius: Double,
        leaderAngle: Double = .pi / 4,
        label: String? = nil,
        style: DrawingLineStyle = .solid,
        id: String? = nil
    ) -> DrawingDimension {
        addCircularDimension(
            centre: centre, radius: radius, leaderAngle: leaderAngle,
            label: label, style: style, id: id, wrap: DrawingDimension.diameter)
    }

    @discardableResult
    public func addAngularDimension(
        vertex: SIMD2<Double>,
        ray1: SIMD2<Double>,
        ray2: SIMD2<Double>,
        arcRadius: Double = 20,
        label: String? = nil,
        style: DrawingLineStyle = .solid,
        id: String? = nil
    ) -> DrawingDimension {
        let d = DrawingDimension.angular(
            .init(
                vertex: vertex, ray1: ray1, ray2: ray2,
                arcRadius: arcRadius,
                label: label, style: style, id: id))
        annotationStore.appendDimension(d)
        return d
    }

    /// ISO 129-1 §9.3 ordinate dimensioning: a shared origin plus N features,
    /// each shown as an X and Y offset measured from the origin.
    ///
    /// Features are supplied as tuples of `(position, optional custom label)`;
    /// when the label is nil the writer auto-formats the offset value.
    @discardableResult
    public func addOrdinateDimensions(
        origin: SIMD2<Double>,
        features: [(position: SIMD2<Double>, label: String?)],
        tolerance: DrawingTolerance = .none,
        id: String? = nil
    ) -> DrawingDimension {
        let featureStructs = features.map {
            DrawingDimension.Ordinate.Feature(
                position: $0.position,
                label: $0.label)
        }
        let d = DrawingDimension.ordinate(
            .init(
                origin: origin,
                features: featureStructs,
                tolerance: tolerance,
                id: id))
        annotationStore.appendDimension(d)
        return d
    }

    @discardableResult
    public func addCentreLine(
        from: SIMD2<Double>, to: SIMD2<Double>,
        style: DrawingLineStyle = .chain,
        id: String? = nil
    ) -> DrawingAnnotation {
        let a = DrawingAnnotation.centreline(.init(from: from, to: to, style: style, id: id))
        annotationStore.appendAnnotation(a)
        return a
    }

    @discardableResult
    public func addCentermark(
        centre: SIMD2<Double>, extent: Double = 8,
        style: DrawingLineStyle = .chain,
        id: String? = nil
    ) -> DrawingAnnotation {
        let a = DrawingAnnotation.centermark(
            .init(centre: centre, extent: extent, style: style, id: id))
        annotationStore.appendAnnotation(a)
        return a
    }

    @discardableResult
    public func addTextLabel(
        _ text: String, at position: SIMD2<Double>,
        height: Double = 3.5, rotation: Double = 0,
        id: String? = nil
    ) -> DrawingAnnotation {
        let a = DrawingAnnotation.textLabel(
            .init(
                position: position, text: text,
                height: height, rotation: rotation, id: id))
        annotationStore.appendAnnotation(a)
        return a
    }

    /// Assembly-drawing balloon callout: a numbered circle keyed to a
    /// `BillOfMaterials` row, optionally with a leader line to the part.
    @discardableResult
    public func addBalloon(
        itemNumber: Int,
        at position: SIMD2<Double>,
        leaderTo target: SIMD2<Double>? = nil,
        radius: Double = 5,
        id: String? = nil
    ) -> DrawingAnnotation {
        let a = DrawingAnnotation.balloon(
            .init(
                itemNumber: itemNumber,
                centre: position,
                radius: radius,
                leaderTo: target,
                id: id))
        annotationStore.appendAnnotation(a)
        return a
    }

    /// ISO 128-40 cutting-plane line marking where a section was cut on the
    /// parent view.
    ///
    /// Projects the cutting plane's trace into this drawing's 2D frame and adds a
    /// typed `.cuttingPlaneLine` annotation. `viewDirection` is the direction this
    /// parent drawing was projected along.
    @discardableResult
    public func addCuttingPlaneLine(
        label: String,
        cuttingPlaneOrigin: SIMD3<Double>,
        cuttingPlaneNormal: SIMD3<Double>,
        sectionViewDirection: SIMD3<Double>,
        viewDirection: SIMD3<Double>,
        traceLength: Double = 60
    ) -> DrawingAnnotation? {
        // A zero-length input must be rejected BEFORE normalizing: #1581,
        // normalizedVector(.zero) produces a NaN vector, and IEEE-754 compares
        // NaN as neither `< 1e-9` nor `> 1e-9`, so the degenerate guard below
        // (and the fallback-axis checks further down) would silently never
        // fire for it, returning a non-nil annotation built from arbitrary
        // hardcoded axes instead of the documented nil.
        guard vectorLength(cuttingPlaneNormal) > 1e-9, vectorLength(viewDirection) > 1e-9 else {
            return nil
        }
        // Trace direction in 3D = cross(cuttingPlaneNormal, viewDirection). If
        // the cutting plane is parallel to the view plane, the trace is a
        // single point, return nil.
        let traceDir3D = crossProduct(
            normalizedVector(cuttingPlaneNormal),
            normalizedVector(viewDirection))
        // `!(>=)` and not `<`: a zero normal normalises to NaN, and NaN < 1e-9 is false.
        if !(vectorLength(traceDir3D) >= 1e-9) { return nil }
        let traceDirUnit = normalizedVector(traceDir3D)
        let frame = frame(for: viewDirection)
        let originInView = projectPointToPlane(cuttingPlaneOrigin, frame: frame)
        let traceDir2D = projectDirectionToPlane(traceDirUnit, frame: frame)
        let traceDir2Dn =
            vectorLength(traceDir2D) > 1e-9
            ? normalizedVector(traceDir2D) : SIMD2(1, 0)
        let half = traceLength / 2
        let start = originInView - half * traceDir2Dn
        let end = originInView + half * traceDir2Dn
        // Arrow direction in the view 2D, project section view direction.
        let arrowDir3D = normalizedVector(sectionViewDirection)
        let arrowDir2D = projectDirectionToPlane(arrowDir3D, frame: frame)
        let arrowDir2Dn =
            vectorLength(arrowDir2D) > 1e-9
            ? normalizedVector(arrowDir2D) : SIMD2(0, 1)
        guard
            let cpl = DrawingAnnotation.CuttingPlaneLine(
                label: label,
                traceStart: start,
                traceEnd: end,
                arrowDirection: arrowDir2Dn)
        else { return nil }
        let ann = DrawingAnnotation.cuttingPlaneLine(cpl)
        annotationStore.appendAnnotation(ann)
        return ann
    }

    /// ISO 128-50 section-view hatching over a closed boundary polygon.
    ///
    /// Angle defaults to 45° and spacing to 3 mm per ISO convention. `islands` are
    /// optional inner boundaries excluded from the fill.
    @discardableResult
    public func addHatch(
        boundary: [SIMD2<Double>],
        angle: Double = .pi / 4,
        spacing: Double = 3.0,
        islands: [[SIMD2<Double>]] = [],
        layer: String = "HATCH",
        id: String? = nil
    ) -> DrawingAnnotation {
        let a = DrawingAnnotation.hatch(
            .init(
                boundary: boundary, angle: angle,
                spacing: spacing, islands: islands,
                layer: layer, id: id))
        annotationStore.appendAnnotation(a)
        return a
    }

    /// Remove all dimensions and annotations from this drawing.
    public func clearAnnotations() { annotationStore.clear() }

    // MARK: - Uniform append API (v0.148, #83, #84)

    /// Append a pre-built annotation to this drawing.
    ///
    /// Usually used to install the result of a static factory like
    /// `DrawingAnnotation.surfaceFinish(...)` or
    /// `DrawingAnnotation.featureControlFrame(...)`.
    ///
    /// This dispatcher covers every `DrawingAnnotation` case (centreline,
    /// centermark, textLabel, hatch, cuttingPlaneLine). When new cases are
    /// added to the enum, the compiler will flag this method and consumers
    /// pick them up automatically, no per-case switch in consumer code.
    public func append(_ annotation: DrawingAnnotation) {
        annotationStore.appendAnnotation(annotation)
    }

    /// Append a batch of pre-built annotations, typically the output of a
    /// factory returning `[DrawingAnnotation]` (e.g. `.surfaceFinish(...)`,
    /// `.featureControlFrame(...)`, `.datumFeature(...)`, `.breakLine(...)`,
    /// `.cosmeticThreadSideView(...)`).
    public func append(contentsOf annotations: [DrawingAnnotation]) {
        for annotation in annotations {
            annotationStore.appendAnnotation(annotation)
        }
    }

    /// Append a pre-built dimension.
    ///
    /// Symmetric to `append(_:)` for annotations.
    public func append(_ dimension: DrawingDimension) {
        annotationStore.appendDimension(dimension)
    }

    /// Append a batch of pre-built dimensions.
    public func append(contentsOf dimensions: [DrawingDimension]) {
        for dimension in dimensions {
            annotationStore.appendDimension(dimension)
        }
    }

    // MARK: - Creation

    /// Create a 2D projection of a 3D shape.
    ///
    /// ```swift
    /// let box = Shape.box(width: 100, height: 50, depth: 30)!
    /// let flat = Drawing.project(box, direction: SIMD3(0, 0, 1))
    /// let near = Drawing.project(box, direction: SIMD3(0, 0, 1),
    ///                            type: .perspective(focus: 50))
    /// ```
    ///
    /// **A torus's outline can come out hidden** (#3639). When the torus's seam meridian lies on
    /// the silhouette, OCCT's exact HLR puts the outer half of the outline on that side in the
    /// hidden edges, not the visible ones. A kernel holding the fix for ledger row `F0083`
    /// (``Kernel/hasFix(_:)``) draws it as visible. On a kernel without it, turn the solid so its
    /// seam leaves the silhouette, or use ``projectFast(_:direction:deflection:)``:
    ///
    /// ```swift
    /// let torus = Shape.torus(majorRadius: 30, minorRadius: 8)!  // seam at +X
    /// let along = SIMD3<Double>(0, -1, 0)
    /// let turned = torus.rotated(axis: SIMD3(0, 0, 1), angle: .pi / 6)!
    /// // The view's y axis is model X here.
    /// let exact = Drawing.project(torus, direction: along)!
    /// let clear = Drawing.project(turned, direction: along)!
    /// print(exact.visibleEdges!.bounds!.max.y)  // 38.0... with F0083, else 30.0...
    /// print(clear.visibleEdges!.bounds!.max.y)  // 38.0...
    /// ```
    ///
    /// - Parameters:
    ///   - shape: The 3D shape to project
    ///   - direction: View direction (the direction you're looking from). The view's axes are the
    ///     ones `gp_Ax2` picks for this direction alone, which need not put the model's Z axis up
    ///     the page; ``frontView(of:)`` and ``sideView(of:)`` choose theirs.
    ///   - type: Projection type, carrying the focal distance in the perspective case
    /// - Returns: Drawing containing the projected edges, or nil if projection fails or the
    ///   perspective focal distance is not positive
    public static func project(
        _ shape: Shape,
        direction: SIMD3<Double>,
        type: ProjectionType = .orthographic
    ) -> Drawing? {
        project(shape, frame: ViewFrame(direction: direction), xAxis: nil, type: type)
    }

    /// `project(_:direction:type:)`, with the view's x axis given where `gp_Ax2` should not pick it.
    private static func project(
        _ shape: Shape,
        frame: ViewFrame,
        xAxis: SIMD3<Double>?,
        type: ProjectionType
    ) -> Drawing? {
        let direction = frame.direction
        let rawType: OCCTProjectionType
        let focus: Double
        switch type {
        case .orthographic:
            rawType = OCCTProjectionOrthographic
            focus = 0
        case .perspective(let f):
            rawType = OCCTProjectionPerspective
            focus = f
        }
        let components = xAxis.map { [$0.x, $0.y, $0.z] }
        let handle: OCCTDrawingRef?
        if let components {
            handle = components.withUnsafeBufferPointer {
                OCCTDrawingCreate(
                    shape.handle, direction.x, direction.y, direction.z, rawType, focus,
                    $0.baseAddress)
            }
        } else {
            handle = OCCTDrawingCreate(
                shape.handle, direction.x, direction.y, direction.z, rawType, focus, nil)
        }
        guard let handle else { return nil }
        return Drawing(handle: handle, viewFrame: frame)
    }

    // MARK: - Standard Views

    /// Create a top view, looking from +Z: +X runs across the page and +Y up it.
    public static func topView(of shape: Shape) -> Drawing? {
        project(shape, direction: SIMD3(0, 0, 1))
    }

    /// Create a front view, looking from -Y: +X runs across the page and +Z up it.
    ///
    /// The annotation helpers that take a `viewDirection` use this drawing's own axes, so pass
    /// them `SIMD3(0, -1, 0)`.
    ///
    /// ```swift
    /// let box = Shape.box(width: 40, height: 30, depth: 20)!
    /// let front = Drawing.frontView(of: box)!  // 40 wide, 20 tall
    /// ```
    public static func frontView(of shape: Shape) -> Drawing? {
        standardView(of: shape, from: SIMD3(0, -1, 0), xAxis: SIMD3(1, 0, 0))
    }

    /// Create a right side view, looking from +X: +Y runs across the page and +Z up it.
    ///
    /// ```swift
    /// let box = Shape.box(width: 40, height: 30, depth: 20)!
    /// let side = Drawing.sideView(of: box)!  // 30 wide, 20 tall
    /// ```
    public static func sideView(of shape: Shape) -> Drawing? {
        standardView(of: shape, from: SIMD3(1, 0, 0), xAxis: SIMD3(0, 1, 0))
    }

    /// An orthographic view with a chosen x axis, perpendicular to `direction`.
    private static func standardView(
        of shape: Shape, from direction: SIMD3<Double>, xAxis: SIMD3<Double>
    ) -> Drawing? {
        project(
            shape, frame: ViewFrame(direction: direction, right: xAxis), xAxis: xAxis,
            type: .orthographic)
    }

    /// The direction towards the viewer and the page x axis of the isometric views.
    ///
    /// The direction is OCCT's `V3d_TypeOfOrientation_Zup_AxoRight` (`V3d_XposYnegZpos`); the x
    /// axis is the one `V3d_View::SetProj` gets from that direction with +Z up.
    private static let isometricFrame = ViewFrame(
        direction: SIMD3(1, -1, 1) / sqrt(3.0), right: SIMD3(1, 1, 0) / sqrt(2.0))

    /// Create an isometric view showing the right, front and top of the model, with +Z up the page.
    ///
    /// This is OCCT's right-hand axonometric view for a Z up model, looking from
    /// `SIMD3(1, -1, 1)`. +X runs right and downwards at 30 degrees, +Y right and upwards.
    ///
    /// The annotation helpers that take a `viewDirection` use this drawing's own axes, so pass
    /// them `SIMD3(1, -1, 1)`.
    ///
    /// ```swift
    /// let box = Shape.box(width: 40, height: 30, depth: 20)!
    /// let iso = Drawing.isometricView(of: box)!
    /// ```
    public static func isometricView(of shape: Shape) -> Drawing? {
        project(
            shape, frame: isometricFrame, xAxis: isometricFrame.right, type: .orthographic)
    }

    // MARK: - Fast Polygon-Based Projection (v0.39.0)

    /// Create a fast polygon-based 2D projection of a 3D shape.
    ///
    /// Uses the triangulation mesh rather than exact geometry for significantly faster
    /// HLR computation. The result is approximate but perfectly adequate for interactive
    /// previews and most technical drawing use cases.
    ///
    /// Orthographic only. `HLRBRep_PolyAlgo` ignores a projector's perspective flag, so there is
    /// no `type:` parameter here; use ``project(_:direction:type:)`` for a perspective view.
    ///
    /// ```swift
    /// let preview = Drawing.projectFast(shape, direction: SIMD3(0, 0, 1), deflection: 0.1)
    /// ```
    ///
    /// - Parameters:
    ///   - shape: The 3D shape to project
    ///   - direction: View direction
    ///   - deflection: Mesh deflection (smaller = more accurate, default 0.01). The floor is
    ///     `1e-7`, OCCT's `Precision::Confusion()`; a value below it, a negative one, or NaN
    ///     is refused (#2879).
    /// - Returns: Drawing containing the projected edges, or nil if projection fails or the
    ///   deflection is refused
    public static func projectFast(
        _ shape: Shape,
        direction: SIMD3<Double>,
        deflection: Double = 0.01
    ) -> Drawing? {
        projectFast(
            shape, frame: ViewFrame(direction: direction), xAxis: nil, deflection: deflection)
    }

    /// `projectFast(_:direction:deflection:)`, with the view's x axis given where `gp_Ax2` should
    /// not pick it.
    private static func projectFast(
        _ shape: Shape,
        frame: ViewFrame,
        xAxis: SIMD3<Double>?,
        deflection: Double
    ) -> Drawing? {
        let direction = frame.direction
        let handle: OCCTDrawingRef?
        if let xAxis {
            handle = [xAxis.x, xAxis.y, xAxis.z].withUnsafeBufferPointer {
                OCCTDrawingCreatePoly(
                    shape.handle, direction.x, direction.y, direction.z, deflection,
                    $0.baseAddress)
            }
        } else {
            handle = OCCTDrawingCreatePoly(
                shape.handle, direction.x, direction.y, direction.z, deflection, nil)
        }
        guard let handle else { return nil }
        return Drawing(handle: handle, viewFrame: frame)
    }

    /// Create a fast top view using polygon-based HLR.
    public static func fastTopView(of shape: Shape, deflection: Double = 0.01) -> Drawing? {
        projectFast(shape, direction: SIMD3(0, 0, 1), deflection: deflection)
    }

    /// Create a fast isometric view using polygon-based HLR, framed as ``isometricView(of:)``.
    ///
    /// ```swift
    /// let box = Shape.box(width: 40, height: 30, depth: 20)!
    /// let preview = Drawing.fastIsometricView(of: box)
    /// ```
    public static func fastIsometricView(of shape: Shape, deflection: Double = 0.01) -> Drawing? {
        projectFast(
            shape, frame: isometricFrame, xAxis: isometricFrame.right, deflection: deflection)
    }

    // MARK: - Edge Access

    /// Get projected edges of a specific type as a compound shape.
    ///
    /// - Parameter type: The type of edges to retrieve
    /// - Returns: Shape containing the 2D edges, or nil if no edges of that type
    public func edges(ofType type: EdgeType) -> Shape? {
        guard let shapeHandle = OCCTDrawingGetEdges(handle, OCCTEdgeType(rawValue: type.rawValue))
        else {
            return nil
        }
        return Shape(handle: shapeHandle)
    }

    /// Get visible edges as a shape.
    public var visibleEdges: Shape? {
        edges(ofType: .visible)
    }

    /// Get hidden edges as a shape.
    public var hiddenEdges: Shape? {
        edges(ofType: .hidden)
    }

    /// Get outline/silhouette edges as a shape.
    public var outlineEdges: Shape? {
        edges(ofType: .outline)
    }

}

// MARK: - Errors

/// Errors that can occur when working with 2D drawings.
public enum DrawingError: Error, LocalizedError {
    case projectionFailed

    public var errorDescription: String? {
        switch self {
        case .projectionFailed:
            return "Failed to create 2D projection"
        }
    }
}
