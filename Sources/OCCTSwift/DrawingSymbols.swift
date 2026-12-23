import OCCTPlatform

// MARK: - ISO 1302 surface finish + ISO 1101 GD&T + detail views + break lines (v0.146)

// MARK: - Surface finish (ISO 1302)

/// ISO 1302 surface-texture symbol type.
public enum SurfaceFinishSymbol: String, Sendable, Hashable, Codable {
    /// Any method permitted (basic check-mark V).
    case any
    /// Machining required (V with bar across the top).
    case machiningRequired
    /// Machining prohibited (V with a circle in the apex).
    case machiningProhibited
}

extension DrawingAnnotation {
    /// ISO 1302 surface finish annotation: a check-mark style symbol with Ra
    /// value, a leader line pointing at the feature, and an optional
    /// production-method text block.
    public static func surfaceFinish(
        at position: SIMD2<Double>,
        leaderTo target: SIMD2<Double>,
        ra: Double,
        symbol: SurfaceFinishSymbol = .machiningRequired,
        method: String? = nil
    ) -> [DrawingAnnotation] {
        // Encode as pre-computed primitive annotations:
        //   - two lines forming the check-mark (unequal length, see below)
        //   - optional bar across the top of the long arm for machiningRequired
        //   - optional circle in apex for machiningProhibited
        //   - text label with the Ra value above the horizontal bar
        //   - leader line to target
        //   - optional method text
        //
        // Geometry: apex at `position`, check opens upward. ISO 1302's basic
        // symbol is two legs inclined at ~60° to the surface baseline, of
        // deliberately UNEQUAL length: Annex A tabulates the long leg's
        // minimum height (H2) at ~2.1x the short leg's height (H1) across
        // every standard symbol size (e.g. 7.5/3.5, 10.5/5, 15/7 mm all
        // reduce to ~2.1). The long (right) arm carries the Ra text and, for
        // `.machiningRequired`, the horizontal bar.
        let apex = position
        let longArmHeight = 10.0
        let shortArmHeight = longArmHeight / 2.1
        let legAngle = 60.0 * .pi / 180  // from the horizontal surface baseline
        let leftTop = SIMD2(
            apex.x - shortArmHeight / tan(legAngle), apex.y + shortArmHeight)
        let rightTop = SIMD2(
            apex.x + longArmHeight / tan(legAngle), apex.y + longArmHeight)

        var result: [DrawingAnnotation] = [
            // Long arm of the check
            .centreline(
                .init(
                    from: apex, to: rightTop, style: .solid,
                    id: "surface-finish-right")),
            // Short arm
            .centreline(
                .init(
                    from: apex, to: leftTop, style: .solid,
                    id: "surface-finish-left")),
        ]

        switch symbol {
        case .any: break
        case .machiningRequired:
            // Horizontal bar across the top of the long arm only, extending
            // right to leave room for the Ra text. The two arms no longer
            // share a common top height now that they're genuinely unequal
            // length, so the bar can't connect back to the short arm's top
            // the way a symmetric V could.
            let barLength = 4.0
            result.append(
                .centreline(
                    .init(
                        from: rightTop, to: SIMD2(rightTop.x + barLength, rightTop.y),
                        style: .solid)))
        case .machiningProhibited:
            // Circle in apex
            let r = 2.0
            // Render as a polyline approximation using centreline segments
            let segments = 24
            var pts: [SIMD2<Double>] = []
            for i in 0...segments {
                let t = Double(i) * 2 * .pi / Double(segments)
                pts.append(SIMD2(apex.x + r * cos(t), apex.y + r + r * sin(t)))
            }
            // Emit as connected centreline segments (like datumFeature/breakLine)
            for i in 0..<pts.count - 1 {
                result.append(.centreline(.init(from: pts[i], to: pts[i + 1], style: .solid)))
            }
        }

        // Ra value above the bar
        let raLabel = String(cFormat: "Ra %.2f", ra)
        result.append(
            .textLabel(
                .init(
                    position: SIMD2(rightTop.x + 2, rightTop.y - 1),
                    text: raLabel, height: 3)))

        // Production method below the bar
        if let method = method {
            result.append(
                .textLabel(
                    .init(
                        position: SIMD2(rightTop.x + 2, rightTop.y - 5),
                        text: method, height: 2.5)))
        }

        // Leader line from apex to target
        result.append(
            .centreline(
                .init(
                    from: apex, to: target, style: .solid,
                    id: "surface-finish-leader")))
        return result
    }
}

// MARK: - GD&T symbols (ISO 1101)

/// ISO 1101 geometric characteristic symbol vocabulary for drawing annotations.
///
/// Unrelated to `Document.GeomToleranceType` (Int32-backed, numeric tolerance data from XCAF);
/// the two vocabularies serve different purposes and their case names diverged (e.g.
/// `.circularity` here vs `.circularityOrRoundness` there). No conversion exists.
public enum GDTSymbol: String, Sendable, Hashable, Codable {
    case straightness, flatness, circularity, cylindricity
    case profileOfLine, profileOfSurface
    case perpendicularity, parallelism, angularity
    case position, concentricity, symmetry, coaxiality
    case circularRunout, totalRunout

    /// Unicode glyph or short textual representation — used when emitting to
    /// DXF via plain TEXT.
    ///
    /// (Full Unicode glyphs render in AutoCAD but require a TrueType font;
    /// the textual form is always safe.)
    public var glyph: String {
        switch self {
        case .straightness: return "STR"
        case .flatness: return "FLT"
        case .circularity: return "O"
        case .cylindricity: return "CYL"
        case .profileOfLine: return "⌒"
        case .profileOfSurface: return "⌓"
        case .perpendicularity: return "⊥"
        case .parallelism: return "∥"
        case .angularity: return "∠"
        case .position: return "⌖"
        case .concentricity: return "⊙"
        case .symmetry: return "="
        case .coaxiality: return "◎"
        case .circularRunout: return "↗"
        case .totalRunout: return "↗↗"
        }
    }
}

extension DrawingAnnotation {
    /// Four solid-line `.centreline` segments tracing an axis-aligned
    /// rectangle from two opposite corners, in the same counter-clockwise
    /// winding used throughout this file: bottom (left to right), right
    /// (bottom to top), top (right to left), left (top to bottom).
    ///
    /// Built on the shared `rectanglePoints(min:max:)` corner helper so the
    /// winding stays in one place. `featureControlFrame`'s outer box and
    /// `datumFeature`'s label box both use this rather than hand-rolling the
    /// same four `.centreline` appends (#1188).
    ///
    /// ```swift
    /// let box = DrawingAnnotation.rectangleCentrelines(
    ///     min: SIMD2(0, 0), max: SIMD2(20, 8))
    /// // box.count == 4
    /// ```
    public static func rectangleCentrelines(
        min: SIMD2<Double>,
        max: SIMD2<Double>,
        style: DrawingLineStyle = .solid
    ) -> [DrawingAnnotation] {
        let corners = rectanglePoints(min: min, max: max)
        return (0..<corners.count).map { i in
            .centreline(
                .init(
                    from: corners[i],
                    to: corners[(i + 1) % corners.count],
                    style: style))
        }
    }

    /// ISO 1101 feature control frame — the classic rectangular box with
    /// symbol | tolerance | datum references.
    ///
    /// Example: `[⌖] [0.1 Ⓜ] [A] [B] [C]` — positional tolerance 0.1 at
    /// maximum material condition relative to datums A, B, C.
    public static func featureControlFrame(
        at position: SIMD2<Double>,
        symbol: GDTSymbol,
        tolerance: String,  // e.g. "0.1" or "0.1 M" for MMC
        datums: [String] = [],
        leaderTo target: SIMD2<Double>? = nil
    ) -> [DrawingAnnotation] {
        let cellH = 8.0
        let symbolW = 10.0
        let toleranceW = 20.0
        let datumW = 8.0
        let totalW = symbolW + toleranceW + datumW * Double(datums.count)

        var result: [DrawingAnnotation] = []

        // Outer rectangle
        let bottomLeft = position
        let topRight = SIMD2(position.x + totalW, position.y + cellH)
        result.append(
            contentsOf: DrawingAnnotation.rectangleCentrelines(min: bottomLeft, max: topRight))

        // Vertical dividers
        let divX1 = bottomLeft.x + symbolW
        let divX2 = divX1 + toleranceW
        result.append(
            .centreline(
                .init(
                    from: SIMD2(divX1, bottomLeft.y),
                    to: SIMD2(divX1, topRight.y),
                    style: .solid)))
        result.append(
            .centreline(
                .init(
                    from: SIMD2(divX2, bottomLeft.y),
                    to: SIMD2(divX2, topRight.y),
                    style: .solid)))

        // Symbol glyph in first cell
        result.append(
            .textLabel(
                .init(
                    position: SIMD2(
                        bottomLeft.x + symbolW / 3,
                        bottomLeft.y + cellH / 3),
                    text: symbol.glyph, height: 4)))

        // Tolerance in second cell
        result.append(
            .textLabel(
                .init(
                    position: SIMD2(divX1 + 2, bottomLeft.y + cellH / 3),
                    text: tolerance, height: 3.5)))

        // Datum cells
        for (i, datum) in datums.enumerated() {
            let cellX = divX2 + Double(i) * datumW
            if i > 0 {
                result.append(
                    .centreline(
                        .init(
                            from: SIMD2(cellX, bottomLeft.y),
                            to: SIMD2(cellX, topRight.y),
                            style: .solid)))
            }
            result.append(
                .textLabel(
                    .init(
                        position: SIMD2(
                            cellX + datumW / 3,
                            bottomLeft.y + cellH / 3),
                        text: datum, height: 3.5)))
        }

        // Leader line
        if let target = target {
            let leaderStart = SIMD2(bottomLeft.x, bottomLeft.y + cellH / 2)
            result.append(.centreline(.init(from: leaderStart, to: target, style: .solid)))
        }
        return result
    }

    /// Datum feature symbol: a letter in a square frame, a leader and a filled datum triangle.
    ///
    /// The base of the triangle lies on the feature, centred on `target`, and its apex faces the
    /// frame, as ISO 5459 (figures 17, 20 and 26 of the 1981 edition) and ASME Y14.5 (figures 3-2
    /// and 3-3 of the 2009 edition) draw it. OCCT has no presentation of this symbol to follow.
    ///
    /// Only the direction from the centre of the frame to `target` is known here, so the base is
    /// drawn square to that line. Put the frame straight out from the feature for the base to lie
    /// along its outline or extension line.
    ///
    /// ```swift
    /// let symbol = DrawingAnnotation.datumFeature(
    ///     label: "A", at: SIMD2(-4, 30), pointingTo: SIMD2(0, 0))
    /// ```
    ///
    /// - Parameters:
    ///   - label: Datum identifier, such as `"A"`.
    ///   - position: Bottom-left corner of the 8 by 8 frame.
    ///   - target: Point on the feature outline or its extension line.
    /// - Returns: The frame, the letter, the triangle and the leader. The leader is left out where
    ///   the apex falls inside the frame, and the triangle too where `target` is its centre.
    public static func datumFeature(
        label: String,  // single letter like "A"
        at position: SIMD2<Double>,
        pointingTo target: SIMD2<Double>
    ) -> [DrawingAnnotation] {
        let boxSize = 8.0
        let triangleSize = 6.0

        // Box
        let bl = position
        let tr = SIMD2(position.x + boxSize, position.y + boxSize)
        var result: [DrawingAnnotation] = DrawingAnnotation.rectangleCentrelines(min: bl, max: tr)
        result.append(
            .textLabel(
                .init(
                    position: SIMD2(bl.x + boxSize / 3, bl.y + boxSize / 3),
                    text: label, height: 4)))

        // Triangle standing on the feature
        let boxCentre = SIMD2(position.x + boxSize / 2, position.y + boxSize / 2)
        let dir = target - boxCentre
        let len = vectorLength(dir)
        if len > 1e-6 {
            let u = dir / len
            let apex = target - u * triangleSize
            // Backed off from the apex towards the target, the base is centred on the target
            // (#3685; shares its point computation with `emitCuttingPlaneLine`'s arrowhead).
            let (baseL, baseR) = arrowheadBasePoints(
                apex: apex, direction: -u, backset: triangleSize, halfWidth: triangleSize / 2)
            result.append(.filledPolygon(.init(points: [apex, baseL, baseR])))
            // Leader from the edge of the frame to the apex
            let toApex = apex - boxCentre
            let reach = max(abs(toApex.x), abs(toApex.y))
            if len > triangleSize, reach > boxSize / 2 {
                let boxEdge = boxCentre + toApex * (boxSize / 2 / reach)
                result.append(.centreline(.init(from: boxEdge, to: apex, style: .solid)))
            }
        }
        return result
    }
}

// MARK: - Detail view + break lines (G5)

extension Drawing {
    /// Compose a detail view of a region from this drawing, scaled up and
    /// placed at `placement`.
    ///
    /// Returns a `TransformedDrawing` ready to pass to `DXFWriter.collectFromDrawing`.
    ///
    /// Caller should pair with a `DrawingAnnotation.textLabel` marker on the
    /// parent view indicating the detail bubble + a textLabel on the detail
    /// placement indicating the scale, e.g. "DETAIL A  2:1".
    public func detailView(at placement: SIMD2<Double>, scale: Double) -> TransformedDrawing {
        transformed(translate: placement, scale: scale)
    }
}

extension DrawingAnnotation {
    /// ISO 128-30 break line marking compressed length.
    ///
    /// Renders as a short zigzag at the midpoint of the two endpoints.
    public static func breakLine(
        from: SIMD2<Double>, to: SIMD2<Double>,
        amplitude: Double = 2.0
    ) -> [DrawingAnnotation] {
        // Coincident endpoints have no direction to zigzag across.
        guard vectorLength(to - from) > 0 else { return [] }
        let mid = (from + to) / 2
        let dir = normalizedVector(to - from)
        let perp = leftPerpendicular2D(of: dir)
        let step = 2.0
        let p1 = mid - step * dir
        let p2 = mid - 0.5 * step * dir + amplitude * perp
        let p3 = mid + 0.5 * step * dir - amplitude * perp
        let p4 = mid + step * dir
        return [
            .centreline(.init(from: from, to: p1, style: .solid)),
            .centreline(.init(from: p1, to: p2, style: .solid)),
            .centreline(.init(from: p2, to: p3, style: .solid)),
            .centreline(.init(from: p3, to: p4, style: .solid)),
            .centreline(.init(from: p4, to: to, style: .solid)),
        ]
    }
}
