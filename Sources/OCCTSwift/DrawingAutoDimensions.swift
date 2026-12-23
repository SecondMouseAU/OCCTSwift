import OCCTPlatform

// MARK: - Auto dimensioning (#83, v0.149)
//
// Given a `Drawing` already projected from `shape`, heuristically add the
// dimensions a reader expects on any engineering view: overall width/height of
// the in-view bounding box plus a diameter on every visible hole and boss.
//
// The goal isn't to replace a drafter's judgement, it's to get an agent-driven
// drawing from "unannotated projection" to "readable" in one call. Callers that
// want finer control still reach for `addLinearDimension` / `addDiameterDimension`
// directly.

extension Drawing {
    public struct AutoDimensionResult: Sendable {
        public let added: [DrawingDimension]
        /// Human-readable reasons for edges/features that were skipped,
        /// useful for debugging why a hole didn't get dimensioned.
        public let skipped: [String]
    }

    /// Heuristic dimensions: overall X+Y extent of the shape's projected
    /// bounding box, plus a diameter dimension on every visible circle whose radius is at
    /// least `minRadius`.
    ///
    /// The box is that of the geometry (``Shape/boundingBoxOptimal(useShapeTolerance:useTriangulation:)``
    /// with `useTriangulation: false`), so meshing the shape first does not change the overall
    /// dimensions. A shape that is only a triangulation is measured from the triangulation.
    ///
    /// ```swift
    /// let cylinder = Shape.cylinder(radius: 5, height: 6)!
    /// let top = Drawing.topView(of: cylinder)!
    /// _ = cylinder.mesh(linearDeflection: 0.5)
    /// let result = top.addAutoDimensions(from: cylinder, viewDirection: SIMD3(0, 0, 1))
    /// print(result.added.map(\.value))  // overall extents 10 and 10, and the diameter
    /// ```
    ///
    /// A circle is dimensioned when its edges cover more than half a turn, the rule
    /// ``addAutoCentermarks(from:viewDirection:extent:minRadius:bounds:)`` uses: a circle split
    /// into several arcs counts as one and gets one diameter, and the arc at the end of a fillet
    /// or a round, or the semicircle at the end of a slot, gets no dimension, radius or
    /// diameter, and is not listed in `skipped`. Add those with `addRadialDimension`.
    /// Circles that fall on one another in the view, the two rims of a through hole seen along its
    /// axis, get one diameter: centres and radii within `OCCTPrecision.confusion` (1e-7) on the
    /// page. Concentric circles of different radii each get their own.
    ///
    /// - Parameters:
    ///   - shape: Source 3D shape (the one this drawing was projected from).
    ///   - viewDirection: Same vector passed to `Drawing.project(_:direction:)`;
    ///     assumed unit-length.
    ///   - minRadius: Circles smaller than this are skipped.
    ///   - dimensionOffset: Distance (drawing units) between the view and
    ///     the dimension line for overall extents.
    ///   - bounds: Optional 2D clipping rectangle; when non-nil, circles
    ///     whose projected centre falls outside the rectangle are skipped.
    /// - Returns: The dimensions added, and a reason string for each one skipped. A zero or
    ///   non-finite `viewDirection` adds nothing and says so in `skipped`.
    @discardableResult
    public func addAutoDimensions(
        from shape: Shape,
        viewDirection: SIMD3<Double>,
        minRadius: Double = 0.1,
        dimensionOffset: Double = 10,
        bounds: (min: SIMD2<Double>, max: SIMD2<Double>)? = nil
    ) -> AutoDimensionResult {
        guard vectorLength(viewDirection) > 0, vectorLength(viewDirection).isFinite else {
            return AutoDimensionResult(
                added: [], skipped: ["view direction is zero or not finite"])
        }
        let viewZ = normalizedVector(viewDirection)
        let frame = frame(for: viewZ)
        var added: [DrawingDimension] = []
        var skipped: [String] = []

        // --- 1. Overall extents from shape's 3D bounding box ---
        // A shape with no bounding box (#943) has no overall extents to dimension. Step 2 below
        // does not read the box, so it still runs: this skips the extents, not the whole call.
        //
        // The box of the geometry, not `shape.bounds`, which follows the triangulation and reads a
        // meshed part larger than it is (#3670). A part that is only a triangulation (an OBJ or
        // glTF import) has no geometry to box, so it is boxed from that.
        if let bb3 = shape.boundingBoxOptimal(useTriangulation: false) ?? shape.bounds {
            let corners3D: [SIMD3<Double>] = [
                SIMD3(bb3.min.x, bb3.min.y, bb3.min.z),
                SIMD3(bb3.max.x, bb3.min.y, bb3.min.z),
                SIMD3(bb3.min.x, bb3.max.y, bb3.min.z),
                SIMD3(bb3.max.x, bb3.max.y, bb3.min.z),
                SIMD3(bb3.min.x, bb3.min.y, bb3.max.z),
                SIMD3(bb3.max.x, bb3.min.y, bb3.max.z),
                SIMD3(bb3.min.x, bb3.max.y, bb3.max.z),
                SIMD3(bb3.max.x, bb3.max.y, bb3.max.z),
            ]
            let corners2D = corners3D.map { projectPointToPlane($0, frame: frame) }
            if corners2D.isEmpty {
                skipped.append("empty bounding box")
            } else {
                let xs = corners2D.map(\.x)
                let ys = corners2D.map(\.y)
                let minX = xs.min() ?? 0
                let maxX = xs.max() ?? 0
                let minY = ys.min() ?? 0
                let maxY = ys.max() ?? 0
                let width = maxX - minX
                let height = maxY - minY

                if width > 1e-9 {
                    let dim = addLinearDimension(
                        from: SIMD2(minX, minY),
                        to: SIMD2(maxX, minY),
                        offset: -dimensionOffset,
                        id: "auto-width")
                    added.append(dim)
                } else {
                    skipped.append("zero-width projected extent")
                }

                if height > 1e-9 {
                    let dim = addLinearDimension(
                        from: SIMD2(minX, minY),
                        to: SIMD2(minX, maxY),
                        offset: dimensionOffset,
                        id: "auto-height")
                    added.append(dim)
                } else {
                    skipped.append("zero-height projected extent")
                }
            }
        } else {
            skipped.append("shape has no bounding box")
        }

        // --- 2. Diameter dimensions on visible circular edges ---
        var diameterIndex = 0
        forEachWholeCircle(of: shape, in: frame) { edge in
            guard
                let vis = testCircleVisibility(
                    edge: edge,
                    frame: frame,
                    minRadius: minRadius,
                    bounds: bounds,
                    onSkip: { skipped.append($0) }
                )
            else { return false }
            let dim = addDiameterDimension(
                centre: vis.centre2D,
                radius: vis.radius,
                leaderAngle: .pi / 4,
                id: "auto-dia-\(diameterIndex)")
            added.append(dim)
            diameterIndex += 1
            return true
        }

        return AutoDimensionResult(added: added, skipped: skipped)
    }
}
