import OCCTPlatform

// MARK: - Auto-centreline generation from #65 revolution axes
//
// Given a Drawing produced by projecting a Shape, extend the drawing with
// centrelines corresponding to the shape's axes of revolution. The axis is
// projected into the view plane and clipped to the drawing's 2D bounding box
// with a configurable overshoot.

extension Drawing {
    /// Result of auto-centreline generation, returned separately so callers can
    /// inspect what was added without re-querying `annotations`.
    public struct AutoCentrelineResult: Sendable {
        public let added: [DrawingAnnotation]
        public let skipped: [ShapeAxis]  // axes that projected to a point in view
    }

    /// Project the shape's axes of revolution into this drawing's view plane and
    /// add them as `.chain` centrelines.
    ///
    /// - Parameters:
    ///   - shape: The source 3D shape (typically the one this drawing was projected from).
    ///   - viewDirection: The projection direction used to create this drawing. Pass the same
    ///     vector you used for `Drawing.project(_:direction:)`, `(0, -1, 0)` for `frontView` or
    ///     `(1, 0, 0)` for `sideView`; assumed unit-length.
    ///   - overshoot: Extra length (drawing units) added past the drawing bounding box on
    ///     both ends of the projected axis. Default 5.
    ///   - tolerance: Axis-deduplication tolerance passed to `Shape.revolutionAxes`.
    ///   - bounds: Optional override for the 2D bounding box used for clipping. When nil,
    ///     falls back to a sensible default (±1000 square centred at origin), the caller
    ///     should pass the drawing's actual bbox when it's known.
    /// - Returns: The added centrelines plus any axes skipped because they projected to a point.
    ///   A zero or non-finite `viewDirection` returns an empty result.
    @discardableResult
    public func addAutoCentrelines(
        from shape: Shape,
        viewDirection: SIMD3<Double>,
        overshoot: Double = 5,
        tolerance: Double = 1e-6,
        bounds: (min: SIMD2<Double>, max: SIMD2<Double>)? = nil
    ) -> AutoCentrelineResult {
        // A zero or non-finite view direction normalises to NaNs, which every projection below
        // would carry silently into the drawing; there is no view to centre-line.
        guard vectorLength(viewDirection) > 0, vectorLength(viewDirection).isFinite else {
            return AutoCentrelineResult(added: [], skipped: [])
        }
        let axes = shape.revolutionAxes(tolerance: tolerance)
        let bb = bounds ?? (min: SIMD2(-1000, -1000), max: SIMD2(1000, 1000))
        var added: [DrawingAnnotation] = []
        var skipped: [ShapeAxis] = []
        let viewZ = normalizedVector(viewDirection)
        let frame = frame(for: viewZ)

        for axis in axes {
            guard
                let (p1, p2) = projectAxisToPlane(
                    origin: axis.origin,
                    direction: axis.direction,
                    frame: frame,
                    bounds: bb,
                    overshoot: overshoot)
            else {
                skipped.append(axis)
                continue
            }
            let ann = addCentreLine(from: p1, to: p2, id: "auto-\(axis.kind)-\(added.count)")
            added.append(ann)
        }
        return AutoCentrelineResult(added: added, skipped: skipped)
    }
}

// MARK: - Auto centermark generation (#79, v0.147)

extension Drawing {
    public struct AutoCentermarkResult: Sendable {
        public let added: [DrawingAnnotation]
        public let skipped: [Edge]  // edges whose circle projects edge-on
    }

    /// Walk the circular edges of `shape` and add a `.centermark` at each visible circle's
    /// projected centre.
    ///
    /// A circle is visible when its plane normal is roughly parallel to the view direction
    /// (the circle faces the viewer). A circle whose normal is roughly perpendicular to the
    /// view direction projects edge-on, to a line segment rather than a circle, and is skipped.
    /// Complements `addAutoCentrelines`, which handles revolution axes.
    @discardableResult
    public func addAutoCentermarks(
        from shape: Shape,
        viewDirection: SIMD3<Double>,
        extent: Double = 8,
        minRadius: Double = 0,
        bounds: (min: SIMD2<Double>, max: SIMD2<Double>)? = nil
    ) -> AutoCentermarkResult {
        guard vectorLength(viewDirection) > 0, vectorLength(viewDirection).isFinite else {
            return AutoCentermarkResult(added: [], skipped: [])
        }
        let viewZ = normalizedVector(viewDirection)
        var added: [DrawingAnnotation] = []
        var skipped: [Edge] = []
        for edge in shape.edges() where edge.curveType == .circle {
            if let vis = testCircleVisibility(
                edge: edge,
                frame: frame(for: viewZ),
                minRadius: minRadius,
                bounds: bounds,
                onSkip: { reason in
                    // Only record edge-on skips to match existing behavior
                    if reason == "circle edge-on in view" {
                        skipped.append(edge)
                    }
                }
            ) {
                let ann = addCentermark(
                    centre: vis.centre2D, extent: extent,
                    id: "auto-mark-\(added.count)")
                added.append(ann)
            }
        }
        return AutoCentermarkResult(added: added, skipped: skipped)
    }
}

// perpendicularBasis(to:) moved to PerpendicularBasis.swift (#914 review, second round),
// module-wide, not drawing-specific: 3 of its 5 call sites are geometry/construction code, the
// same misplacement finding 11 fixed for the bridge-unwrap helpers this file never had.

/// The 3D directions that run across (`right`) and up (`up`) the page of a view.
internal struct ViewFrame: Sendable {
    let direction: SIMD3<Double>
    let right: SIMD3<Double>
    let up: SIMD3<Double>

    /// The axes `gp_Ax2` picks from the direction alone, which `Drawing.project` uses.
    init(direction: SIMD3<Double>) {
        self.direction = direction
        (right, up) = perpendicularBasis(to: direction)
    }

    /// A view with a chosen x axis. `right` must be a unit vector perpendicular to `direction`.
    init(direction: SIMD3<Double>, right: SIMD3<Double>) {
        self.direction = direction
        self.right = right
        up = normalizedVector(crossProduct(direction, right))
    }
}

extension Drawing {
    /// The frame in which to place an annotation on this drawing.
    ///
    /// Where `viewDirection` runs along the line this drawing was projected along, either way,
    /// the drawing's own frame is the only one that agrees with its edges. Any other direction
    /// gets the frame `project(_:direction:)` would give it.
    internal func frame(for viewDirection: SIMD3<Double>) -> ViewFrame {
        let along = dotProduct(
            normalizedVector(viewDirection), normalizedVector(viewFrame.direction))
        return abs(along) > 1 - 1e-9 ? viewFrame : ViewFrame(direction: viewDirection)
    }
}

/// Project a 3D point onto the page of `frame`.
internal func projectPointToPlane(
    _ p: SIMD3<Double>,
    frame: ViewFrame
) -> SIMD2<Double> {
    SIMD2(dotProduct(p, frame.right), dotProduct(p, frame.up))
}

/// `projectPointToPlane(_:frame:)` in the frame `Drawing.project` gives `viewDirection`, the same
/// perpendicular-axis algorithm `gp_Ax2` uses to build the `HLRAlgo_Projector`.
internal func projectPointToPlane(
    _ p: SIMD3<Double>,
    viewDirection: SIMD3<Double>
) -> SIMD2<Double> {
    projectPointToPlane(p, frame: ViewFrame(direction: viewDirection))
}

/// Project a 3D *direction* (not a point) onto the page of `frame`.
///
/// A direction has no position to translate, so this is a plain `dotProduct` against `(right, up)`,
/// never `projectPointToPlane(direction, ...) - projectPointToPlane(.zero, ...)`: that roundabout
/// point-difference idiom only produces the right answer today because `projectPointToPlane` has
/// no translation term of its own, and would silently start leaking an origin term into every
/// caller if it ever grew one (#1193). Shared by every OCCTSwift site that needs "project a
/// direction into the view plane": `projectAxisToPlane` below and `Drawing.addCuttingPlaneLine`'s
/// trace/arrow directions.
internal func projectDirectionToPlane(
    _ direction: SIMD3<Double>,
    frame: ViewFrame
) -> SIMD2<Double> {
    SIMD2(dotProduct(direction, frame.right), dotProduct(direction, frame.up))
}

/// `projectDirectionToPlane(_:frame:)` in the frame `Drawing.project` gives `viewDirection`.
internal func projectDirectionToPlane(
    _ direction: SIMD3<Double>,
    viewDirection: SIMD3<Double>
) -> SIMD2<Double> {
    projectDirectionToPlane(direction, frame: ViewFrame(direction: viewDirection))
}

// MARK: - Shared circle-visibility test

/// Result of the shared circle-visibility test used by both `addAutoDimensions`
/// and `addAutoCentermarks`.
internal struct CircleVisibilityResult {
    let centre2D: SIMD2<Double>
    let radius: Double
}

/// Shared circle-visibility test: edge-on cutoff + bounds clip.
///
/// Returns `nil` if the circle should be skipped (no curve3D, below minRadius,
/// edge-on, or outside bounds). The `onSkip` closure is called with a reason
/// string for each skip path, allowing callers to record skipped reasons differently.
internal func testCircleVisibility(
    edge: Edge,
    frame: ViewFrame,
    minRadius: Double,
    bounds: (min: SIMD2<Double>, max: SIMD2<Double>)?,
    onSkip: (String) -> Void
) -> CircleVisibilityResult? {
    guard let curve = edge.curve3D else {
        onSkip("circle edge has no curve3D")
        return nil
    }
    let props = curve.circleProperties
    guard props.radius >= minRadius else {
        onSkip("circle radius \(props.radius) < minRadius")
        return nil
    }
    // Edge-on test: if the circle's plane normal is perpendicular to
    // the view direction (dot ≈ 0), the circle projects to a line
    // segment, not a circle. Skip.
    let normal = crossProduct(props.xAxis.direction, props.yAxis.direction)
    let dotAxis = abs(
        dotProduct(normalizedVector(normal), normalizedVector(frame.direction)))
    if dotAxis < 0.1 {
        onSkip("circle edge-on in view")
        return nil
    }
    let centre2D = projectPointToPlane(props.center, frame: frame)
    if let bb = bounds,
        centre2D.x < bb.min.x || centre2D.x > bb.max.x || centre2D.y < bb.min.y
            || centre2D.y > bb.max.y
    {
        onSkip("circle outside bounds")
        return nil
    }
    return CircleVisibilityResult(centre2D: centre2D, radius: props.radius)
}

/// Project a 3D axis (origin + direction) onto the page of `frame` and clip to the given bounds.
///
/// Returns nil if the axis projects to a point (i.e. it is parallel to the view direction). The
/// 2D coordinate frame matches `projectPointToPlane`'s: X along the frame's `right`, Y along its
/// `up`.
internal func projectAxisToPlane(
    origin: SIMD3<Double>,
    direction: SIMD3<Double>,
    frame: ViewFrame,
    bounds: (min: SIMD2<Double>, max: SIMD2<Double>),
    overshoot: Double
) -> (SIMD2<Double>, SIMD2<Double>)? {
    // Project axis direction onto view plane. If it collapses to a point, skip.
    let dir2 = projectDirectionToPlane(direction, frame: frame)
    if vectorLength(dir2) < 1e-9 { return nil }
    let dir2n = normalizedVector(dir2)
    let origin2 = projectPointToPlane(origin, frame: frame)

    // Parameterise the line as origin2 + t * dir2n and clip to bounds.
    var tMin = -Double.infinity
    var tMax = Double.infinity
    // X slab
    if abs(dir2n.x) > 1e-12 {
        let t1 = (bounds.min.x - origin2.x) / dir2n.x
        let t2 = (bounds.max.x - origin2.x) / dir2n.x
        tMin = max(tMin, min(t1, t2))
        tMax = min(tMax, max(t1, t2))
    } else if origin2.x < bounds.min.x || origin2.x > bounds.max.x {
        return nil
    }
    // Y slab
    if abs(dir2n.y) > 1e-12 {
        let t1 = (bounds.min.y - origin2.y) / dir2n.y
        let t2 = (bounds.max.y - origin2.y) / dir2n.y
        tMin = max(tMin, min(t1, t2))
        tMax = min(tMax, max(t1, t2))
    } else if origin2.y < bounds.min.y || origin2.y > bounds.max.y {
        return nil
    }
    if tMin >= tMax { return nil }
    let p1 = origin2 + (tMin - overshoot) * dir2n
    let p2 = origin2 + (tMax + overshoot) * dir2n
    return (p1, p2)
}
