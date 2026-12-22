import OCCTPlatform

// MARK: - Exact sketch profiles (#3598)
//
// `Sketch.buildProfile` returns one polygon, with arcs and circles cut into chords. The code here
// keeps them as circle edges and sorts the sketch's loops into an outer boundary and its holes.
//
// The loops are found in the host plane's 2D coordinates and lifted onto the plane edge by edge.

/// A closed planar profile of exact edges: one outer loop and the holes inside it.
///
/// ``Sketch/buildExactProfile(in:graph:)`` builds one.
///
/// ```swift
/// let ctx = ConstructionContext()
/// let plane = ctx.add(.absolute(origin: .zero, normal: SIMD3(0, 0, 1)))
/// var sketch = Sketch(hostPlane: plane)
/// sketch.add(SketchElement(curve: .circle(center: .zero, radius: 10)))
/// sketch.add(SketchElement(curve: .circle(center: .zero, radius: 4)))
/// let graph = BRepGraph(shape: Shape.box(width: 1, height: 1, depth: 1)!)!
///
/// let profile = sketch.buildExactProfile(in: ctx, graph: graph)!
/// let tube = profile.face()!.extruded(by: SIMD3(0, 0, 5))!  // two cylindrical walls
/// print(profile.holes.count)  // 1
/// ```
public struct SketchProfile: Sendable {
    /// The outer boundary, running counter-clockwise about the host plane's normal.
    public let outer: Wire

    /// The holes, each running clockwise about the host plane's normal.
    ///
    /// Empty when there are none.
    public let holes: [Wire]

    /// The planar face inside ``outer`` with every hole removed.
    ///
    /// The face's normal is the host plane's normal.
    ///
    /// - Returns: The face, built by ``Shape/face(outer:holes:)``, or `nil` if that fails.
    public func face() -> Shape? {
        Shape.face(outer: outer, holes: holes)
    }
}

extension Sketch {
    /// Build the sketch's profile from exact lines, arcs and circles, with its holes.
    ///
    /// Lines and polylines become straight edges, and arcs and circles become circle edges, so
    /// that extruding the profile's face gives flat and cylindrical faces.
    /// ``buildProfile(in:graph:)`` instead cuts every curve into chords and returns one polygon.
    ///
    /// Elements are joined where their ends meet, within `1e-7`. They may be listed in any order
    /// and drawn in either direction. An arc runs from `startAngle` to `endAngle`, so it is
    /// clockwise when `endAngle` is the smaller, the same way
    /// ``SketchElement/CurveKind/tessellate2D(segmentsPerRadian:)`` reads it. The largest loop is
    /// the outer boundary and every other loop must be a hole inside it. Construction elements
    /// are left out.
    ///
    /// Nothing is closed for you: a gap is refused, where ``buildProfile(in:graph:)`` would bridge
    /// it with a straight line.
    ///
    /// - Parameters:
    ///   - context: The construction context that registered `hostPlane`.
    ///   - graph: A BRepGraph against which to resolve the host plane's recipe.
    /// - Returns: The profile, or `nil` if the host plane fails to resolve, there are no profile
    ///   elements, or they do not make one planar face. That covers an open or branching chain; a
    ///   loop enclosing no area, or one outside the outer boundary, inside another hole or
    ///   crossing another loop; an element with no length or radius, or with a value that is not
    ///   finite; and an arc of more than a full turn or less than `1e-9` radians.
    ///
    /// ```swift
    /// let ctx = ConstructionContext()
    /// let plane = ctx.add(.absolute(origin: .zero, normal: SIMD3(0, 0, 1)))
    /// var sketch = Sketch(hostPlane: plane)
    /// sketch.add(SketchElement(curve: .line(from: SIMD2(0, 0), to: SIMD2(10, 0))))
    /// sketch.add(SketchElement(curve: .arc(center: SIMD2(5, 0), radius: 5,
    ///                                      startAngle: 0, endAngle: .pi)))
    /// let graph = BRepGraph(shape: Shape.box(width: 1, height: 1, depth: 1)!)!
    ///
    /// let profile = sketch.buildExactProfile(in: ctx, graph: graph)!
    /// print(profile.outer.orderedEdgeCount)  // 2: the line and the semicircle
    /// ```
    public func buildExactProfile(
        in context: ConstructionContext,
        graph: BRepGraph
    ) -> SketchProfile? {
        let profileElements = elements.filter { !$0.isConstruction }
        guard !profileElements.isEmpty else { return nil }

        let placement: Placement
        switch context.resolve(hostPlane, in: graph) {
        case .success(let p): placement = p
        case .failure: return nil
        }

        var segments: [ProfileSegment] = []
        for element in profileElements {
            guard let pieces = ProfileSegment.segments(of: element.curve) else { return nil }
            segments += pieces
        }
        guard
            let chains = ProfileSegment.closedLoops(of: segments.filter { !$0.isFullCircle })
        else { return nil }
        let loops = segments.filter(\.isFullCircle).map { [$0] } + chains

        let areas = loops.map(ProfileSegment.signedArea(of:))
        // `isValid` accepts some loops that enclose nothing, such as two arcs drawn over each
        // other as a hole. A loop whose mean width, twice its area over its length, is within the
        // joining tolerance is refused here.
        for (loop, area) in zip(loops, areas) {
            let length = loop.reduce(0) { $0 + $1.length }
            guard 2 * abs(area) > ProfileSegment.tolerance * length else { return nil }
        }
        // The loop enclosing the most area is the only one that can hold all the others. Whether
        // it does hold them is checked on the finished face.
        guard let outerIndex = areas.indices.max(by: { abs(areas[$0]) < abs(areas[$1]) }) else {
            return nil
        }

        var outer: Wire?
        var holes: [Wire] = []
        for (index, loop) in loops.enumerated() {
            let isOuter = index == outerIndex
            // Counter-clockwise (positive area) for the outer boundary, clockwise for a hole.
            let turned =
                (areas[index] > 0) == isOuter ? loop : loop.reversed().map { $0.reversed }
            let edges = turned.compactMap { $0.wire(on: placement) }
            guard edges.count == turned.count, let wire = Wire.join(edges) else { return nil }
            if isOuter { outer = wire } else { holes.append(wire) }
        }
        guard let outer else { return nil }

        let profile = SketchProfile(outer: outer, holes: holes)
        guard let face = profile.face(), face.isValid else { return nil }
        return profile
    }
}

/// One directed line or circular arc of a sketch loop, in the host plane's 2D coordinates.
enum ProfileSegment {
    case line(from: SIMD2<Double>, to: SIMD2<Double>)
    /// Runs from the angle `start` to the angle `end`, clockwise when `end < start`.
    case arc(center: SIMD2<Double>, radius: Double, start: Double, end: Double)

    /// How close two ends must be to join, and how short an element is refused.
    ///
    /// OCCT's `Precision::Confusion`, the tolerance of the vertices the edges are built with.
    static let tolerance = 1e-7

    /// The smallest sweep an arc may have, in radians.
    ///
    /// OCCT's `Precision::PConfusion`. Below it `Geom2d_TrimmedCurve` reads the two angles as one
    /// and builds the whole circle.
    static let angularTolerance = 1e-9

    /// The segments one sketch element contributes, or `nil` if the element is refused.
    static func segments(of curve: SketchElement.CurveKind) -> [ProfileSegment]? {
        func isFinite(_ p: SIMD2<Double>) -> Bool { p.x.isFinite && p.y.isFinite }
        func areApart(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Bool {
            vectorDistance(a, b) > tolerance
        }
        switch curve {
        case .line(let from, let to):
            guard isFinite(from), isFinite(to), areApart(from, to) else { return nil }
            return [.line(from: from, to: to)]
        case .polyline(let points):
            guard points.allSatisfy(isFinite) else { return nil }
            // A repeated point adds no edge.
            var kept: [SIMD2<Double>] = []
            for point in points where kept.last.map({ areApart($0, point) }) ?? true {
                kept.append(point)
            }
            guard kept.count >= 2 else { return nil }
            return zip(kept, kept.dropFirst()).map { .line(from: $0, to: $1) }
        case .circle(let center, let radius):
            guard isFinite(center), radius.isFinite, radius > tolerance else { return nil }
            return [.arc(center: center, radius: radius, start: 0, end: 2 * .pi)]
        case .arc(let center, let radius, let start, let end):
            let sweep = abs(end - start)
            // `excess` is the arc length beyond one full turn, negative short of it.
            let excess = radius * (sweep - 2 * .pi)
            guard isFinite(center), radius.isFinite, radius > tolerance, sweep.isFinite,
                sweep > angularTolerance, radius * sweep > tolerance, excess <= tolerance
            else { return nil }
            if excess >= -tolerance {
                return [.arc(center: center, radius: radius, start: 0, end: 2 * .pi)]
            }
            return [.arc(center: center, radius: radius, start: start, end: end)]
        }
    }

    /// Whether this segment is a loop by itself. `segments(of:)` writes every full turn as
    /// `0` to `2 * .pi`, and `reversed` swaps the two.
    var isFullCircle: Bool {
        guard case .arc(_, _, let start, let end) = self else { return false }
        return abs(end - start) == 2 * .pi
    }

    var length: Double {
        switch self {
        case .line(let from, let to): return vectorDistance(from, to)
        case .arc(_, let radius, let start, let end): return radius * abs(end - start)
        }
    }

    var startPoint: SIMD2<Double> {
        switch self {
        case .line(let from, _): return from
        case .arc(let center, let radius, let start, _):
            return center + radius * SIMD2(cos(start), sin(start))
        }
    }

    var endPoint: SIMD2<Double> {
        reversed.startPoint
    }

    var reversed: ProfileSegment {
        switch self {
        case .line(let from, let to): return .line(from: to, to: from)
        case .arc(let center, let radius, let start, let end):
            return .arc(center: center, radius: radius, start: end, end: start)
        }
    }

    /// Chain segments end to end into closed loops, turning segments around as needed.
    ///
    /// Returns `nil` when an end meets no other end (an open chain) or more than one (a branch).
    static func closedLoops(of segments: [ProfileSegment]) -> [[ProfileSegment]]? {
        // Ends `2 * i` and `2 * i + 1` are the start and the end of segment `i`.
        let ends = segments.flatMap { [$0.startPoint, $0.endPoint] }
        // Taken in order of x, an end need only be compared with those that follow it within
        // `tolerance`. Comparing every pair takes seconds on a polyline of a thousand points.
        let order = ends.indices.sorted { ends[$0].x < ends[$1].x }
        var partner = [Int](repeating: 0, count: ends.count)
        var meetings = [Int](repeating: 0, count: ends.count)
        for (position, a) in order.enumerated() {
            for b in order[(position + 1)...] {
                guard ends[b].x - ends[a].x <= tolerance else { break }
                if vectorDistance(ends[a], ends[b]) <= tolerance {
                    (partner[a], partner[b]) = (b, a)
                    meetings[a] += 1
                    meetings[b] += 1
                }
            }
        }
        guard meetings.allSatisfy({ $0 == 1 }) else { return nil }

        var used = [Bool](repeating: false, count: segments.count)
        var loops: [[ProfileSegment]] = []
        for first in segments.indices where !used[first] {
            var loop: [ProfileSegment] = []
            var entry = 2 * first
            repeat {
                let index = entry / 2
                used[index] = true
                loop.append(entry.isMultiple(of: 2) ? segments[index] : segments[index].reversed)
                entry = partner[entry ^ 1]
            } while entry != 2 * first
            loops.append(loop)
        }
        return loops
    }

    /// The area a closed loop encloses, positive when it runs counter-clockwise.
    ///
    /// Green's theorem, taken about the loop's first point so that a sketch far from the origin
    /// loses no precision.
    static func signedArea(of loop: [ProfileSegment]) -> Double {
        guard let base = loop.first?.startPoint else { return 0 }
        var twiceArea = 0.0
        for segment in loop {
            switch segment {
            case .line(let from, let to):
                let a = from - base
                let b = to - base
                twiceArea += a.x * b.y - b.x * a.y
            case .arc(let center, let radius, let start, let end):
                let c = center - base
                twiceArea +=
                    radius * radius * (end - start) + radius * c.x * (sin(end) - sin(start))
                    - radius * c.y * (cos(end) - cos(start))
            }
        }
        return twiceArea / 2
    }

    /// The segment as a one-edge wire on `placement`, running in the segment's direction.
    func wire(on placement: Placement) -> Wire? {
        switch self {
        case .line(let from, let to):
            return Wire.line(from: placement.lift(from), to: placement.lift(to))
        case .arc(let center, let radius, let start, let end):
            // A 2D circle runs counter-clockwise. A clockwise arc is therefore built on the plane
            // seen from behind (normal reversed, same X axis), where `y` and every angle change
            // sign and the same arc runs counter-clockwise.
            let side = end < start ? -1.0 : 1.0
            let mirrored = SIMD2(center.x, side * center.y)
            let curve =
                isFullCircle
                ? Curve2D.circle(center: mirrored, radius: radius)
                : Curve2D.arcOfCircle(
                    center: mirrored, radius: radius,
                    startAngle: side * start, endAngle: side * end)
            guard let curve else { return nil }
            return Wire.fromCurve2D(
                curve, origin: placement.origin, normal: side * placement.zAxis,
                xAxis: placement.xAxis)
        }
    }
}
