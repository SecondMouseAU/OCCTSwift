import OCCTBridge
import OCCTPlatform

// MARK: - Thread feature API (#66, v0.139 Thread Form v2)
//
// Produces real helical V-form geometry following ISO-68 / Unified thread standards.
// OCCT ships no "thread feature". Two strategies, in order of preference:
//
//   v1.5+ (#213), `threadedShaft` BUILDS the threaded rod DIRECTLY with NO boolean when the
//     target is a plain cylinder coaxial with the axis (the common case): it lofts the thread's
//     true cross-section ("cam": root arc → flank spiral → crest arc → flank spiral) at z-slices
//     rotated by the helix with `ruled=false`, giving one BSpline face per cam edge (a handful of
//     faces, not hundreds of facets), flat caps, solid-to-axis, and any unthreaded margin closed
//     by pure SEWING (shoulder + cylinder + disk). Because the boolean engine is never invoked,
//     the result is orientation-robust AND BRepCheck-valid, where the cut path is faceted or
//     fails. All the thread-specific geometry is composed in Swift from already-wrapped OCCT
//     primitives (`Shape.loft`, `Wire.arc`/`.interpolate`, `Shape.face(from:)`, `Shape.sew`), so
//     the kernel bridge stays a thin wrapper. See `buildThreadedRodDirect` / `threadedRodSolid`.
//
//   The direct build also covers MULTI-START threads (#257): N teeth tile the turn at lead = N·pitch.
//
//   FALLBACK cut path (`applyThreadCut`), for non-cylinder targets, internal threads
//     (`threadedHole`), rounded/tapered forms, or if the direct build isn't sound: a V-groove cutter swept
//     along the helix and subtracted. Its cutter evolved v0.139 pipe-shell (bulged, #181-C/#185)
//     → v1.4.0 screw-motion ruled loft (in-envelope, robust, faceted) → v1.4.1 smooth analytic
//     helicoid (O(1) faces; falls back to the screw-loft when OCCT's boolean chokes on a tightly-
//     wound fine-pitch cutter, which the correct wide-V #213 profile reliably triggers).
//
// Out of scope for v1: ACME / BSP / NPT forms (enum is open for future cases);
// full ISO-68 tolerance classes (2B, 3A, etc.), those are fit-allowance tables,
// not form geometry.

public enum ThreadForm: String, Sendable, Codable, CaseIterable {
    case iso68  // Metric M-series, 60° V
    case unified  // Unified (UNC / UNF / metric-fine / SAE all live here, just a pitch), 60° V
    case whitworth  // BSW Whitworth, 55° (crest/root rounding approximated by truncation)
    case bspParallel  // BSP parallel "G", Whitworth 55° form
    case acme  // ACME general-purpose, 29° trapezoidal
    case trapezoidal  // ISO metric trapezoidal "Tr", 30°
    case square  // square / 0° walls
    case buttress  // asymmetric buttress, DIN 513: 3° load / 30° clearance flank
    case knuckle  // rounded / sinusoidal (DIN 405)
    case nptTapered  // NPT, 60° V on a 1:16 taper
    case bsptTapered  // BSPT, 55° on a 1:16 taper
    case custom  // arbitrary cross-section (see ThreadSpec.customProfile)
}

/// A thread's tooth cross-section over ONE pitch, normalized, the general representation behind
/// every standard form and the entry point for threading with a custom shape.
///
/// `axial` runs 0…1 along the pitch; `depth` runs 0 (crest, at the major radius) … 1 (root, at the
/// minor radius). Vertices are ordered by increasing `axial`; the profile is periodic
/// (`first.axial == 0`, `last.axial == 1`, `first.depth == last.depth`) so consecutive teeth tile.
/// The modeler maps a vertex to 3D as radius `rMajor − depth·cutDepth`, axial position `axial·pitch`,
/// helix angle `θ(z) + handed·axial·2π`.
public struct ThreadProfile: Sendable, Hashable, Codable {

    public struct Vertex: Sendable, Hashable, Codable {
        public var axial: Double  // 0…1 along the pitch
        public var depth: Double  // 0 = crest (major R), 1 = root (minor R)
        public init(axial: Double, depth: Double) {
            self.axial = axial
            self.depth = depth
        }
    }

    public let vertices: [Vertex]

    /// Validate and create a custom profile.
    ///
    /// Returns nil unless the vertices form a well-ordered, periodic, full-depth-spanning tooth
    /// outline (the contract above).
    public init?(vertices: [Vertex]) {
        let eps = 1e-9
        guard vertices.count >= 3,
            abs(vertices.first!.axial) < eps, abs(vertices.last!.axial - 1) < eps,
            abs(vertices.first!.depth - vertices.last!.depth) < 1e-6
        else { return nil }
        var prevA = -eps
        var minD = 1.0
        var maxD = 0.0
        for v in vertices {
            guard v.axial >= prevA - eps, v.depth >= -eps, v.depth <= 1 + eps else { return nil }
            prevA = v.axial
            minD = min(minD, v.depth)
            maxD = max(maxD, v.depth)
        }
        guard minD < 1e-6, maxD > 1 - 1e-6 else { return nil }  // must span a crest and a root
        self.vertices = vertices
    }

    /// Trusted factory init (skips validation) for the built-in form constants.
    private init(trusted vertices: [Vertex]) { self.vertices = vertices }

    // MARK: Segment classification (consumed by the modeler and the cutter)

    public enum SegmentKind: Sendable, Hashable { case flat, wall, flank }
    public struct Segment: Sendable, Hashable {
        public let a: Vertex, b: Vertex, kind: SegmentKind

        /// Whether this segment is a flat lying at `depth` (0 = crest, 1 = root).
        ///
        /// The one place the crest/root classification is spelled out: the crest lookup the direct
        /// rod build starts from, ``ThreadProfile/hasCrestFlat`` and
        /// ``ThreadProfile/flatWidthFraction(atDepth:)`` all ask through here (#991).
        func isFlat(atDepth depth: Double) -> Bool {
            kind == .flat && abs(a.depth - depth) < 1e-6
        }
    }
    /// One segment per consecutive vertex pair: `flat` (constant depth → an arc), `wall` (constant
    /// axial → a radial line, e.g. square threads), or `flank` (sloped → a sampled spline).
    public var segments: [Segment] {
        var out: [Segment] = []
        out.reserveCapacity(vertices.count - 1)
        for i in 0..<(vertices.count - 1) {
            let a = vertices[i]
            let b = vertices[i + 1]
            let kind: SegmentKind =
                abs(a.depth - b.depth) < 1e-9
                ? .flat
                : abs(a.axial - b.axial) < 1e-9 ? .wall : .flank
            out.append(Segment(a: a, b: b, kind: kind))
        }
        return out
    }
    /// True if the crest (depth ≈ 0) is a real flat of non-zero axial width, not a single point.
    public var hasCrestFlat: Bool {
        segments.contains { $0.isFlat(atDepth: 0) && abs($0.b.axial - $0.a.axial) > 1e-9 }
    }

    /// Total axial width of the flats at `depth` (0 = crest, 1 = root), as a fraction of the pitch.
    ///
    /// Multiply by a spec's pitch for a width in mm. A pointed crest, or any depth the profile has
    /// no flat at, answers 0.
    func flatWidthFraction(atDepth depth: Double) -> Double {
        segments.filter { $0.isFlat(atDepth: depth) }
            .reduce(0) { $0 + ($1.b.axial - $1.a.axial) }
    }

    /// Whether this profile can be built by the smooth, boolean-free direct rod path
    /// (``Shape/threadedRod(customProfile:nominalDiameter:pitch:cutDepth:length:axisOrigin:axisDirection:leftHanded:)``
    /// and the direct branch of `threadedShaft`).
    ///
    /// It requires a real **crest flat** (so the unthreaded margin can attach) and **at most two
    /// flank segments** (piecewise-linear forms: trapezoidal / ACME / square / buttress / worm).
    /// Pointed-crest or many-flank (rounded / knuckle) profiles return `false` and must use the
    /// faceted boolean cut path instead.
    public var supportsSmoothRodBuild: Bool {
        hasCrestFlat && segments.filter { $0.kind == .flank }.count <= 2
    }

    /// Whether this is the symmetric truncated trapezoid every built-in piecewise-linear form
    /// except buttress is: root half-flats at the two ends, a crest flat centred in the pitch, and
    /// a straight flank either side (``trapezoid(crestFlatFraction:rootFlatFraction:crestCentreFraction:)``
    /// with its default centre).
    ///
    /// The cutter builds the groove of such a profile from its two flat widths alone, which is
    /// exact for it. Any other profile needs its real outline (``grooveOutline(internal:)``).
    var isSymmetricTrapezoid: Bool {
        guard vertices.count == 6 else { return false }
        let eps = 1e-9
        let v = vertices
        let depths = v.map(\.depth)
        return abs(depths[0] - 1) < eps && abs(depths[1] - 1) < eps && abs(depths[2]) < eps
            && abs(depths[3]) < eps && abs(depths[4] - 1) < eps && abs(depths[5] - 1) < eps
            && abs((v[2].axial + v[3].axial) / 2 - 0.5) < eps
            && abs(v[1].axial - (1 - v[4].axial)) < eps
    }

    /// The outline of the groove a cutter removes to leave this profile, in this profile's own
    /// `(axial, depth)` coordinates, one groove per pitch.
    ///
    /// An **external** thread's groove is the space between two teeth: it opens at the crest line
    /// (`depth` 0), and the outline runs from the end of one crest down the flank, along the root,
    /// and up the next flank to the start of the next crest. An **internal** thread's groove is
    /// the tooth the mating bolt has there: it opens at the root line (`depth` 1), and the outline
    /// runs from the end of one root up the flank, over the crest, and down the other flank. The
    /// first and last vertex lie on that line, and the axial coordinates increase along the
    /// outline, running past 1 when the groove straddles the end of the pitch.
    ///
    /// Returns nil unless the profile has exactly one such groove per pitch.
    func grooveOutline(internal isInternal: Bool) -> [Vertex]? {
        let eps = 1e-6
        let level = isInternal ? 1.0 : 0.0
        // The closing vertex repeats the first one a pitch on, so the ring leaves it out.
        let ring = Array(vertices.dropLast())
        let n = ring.count
        func onLevel(_ i: Int) -> Bool { abs(ring[i].depth - level) < eps }
        let opens = (0..<n).filter { !onLevel($0) && onLevel(($0 + n - 1) % n) }
        guard opens.count == 1, let first = opens.first else { return nil }
        // Start at the last vertex on the line and walk to the next one, unwrapping the axial
        // coordinate across the end of the pitch.
        let before = (first + n - 1) % n
        var outline: [Vertex] = []
        var i = before
        var lap = 0.0
        while true {
            outline.append(Vertex(axial: ring[i].axial + lap, depth: ring[i].depth))
            if outline.count > 1 && onLevel(i) { break }
            i += 1
            if i == n {
                i = 0
                lap += 1
            }
            if outline.count > n + 1 { return nil }
        }
        return outline
    }

    // MARK: Built-in form profiles

    /// Truncated trapezoid: root half-flats at the ends, a crest flat, straight flanks between.
    ///
    /// `cf`/`rf` are the crest/root flat widths as fractions of the pitch, and `centre` is where
    /// the crest flat's midpoint sits along it. The default 0.5 makes the tooth symmetric; moving
    /// it makes one flank steeper than the other, which is what an asymmetric form such as
    /// buttress is. Every built-in piecewise-linear profile on this type comes from here (#988).
    static func trapezoid(
        crestFlatFraction cf: Double, rootFlatFraction rf: Double,
        crestCentreFraction centre: Double = 0.5
    ) -> ThreadProfile {
        ThreadProfile(trusted: [
            .init(axial: 0, depth: 1),
            .init(axial: rf / 2, depth: 1),
            .init(axial: centre - cf / 2, depth: 0),
            .init(axial: centre + cf / 2, depth: 0),
            .init(axial: 1 - rf / 2, depth: 1),
            .init(axial: 1, depth: 1),
        ])
    }

    /// ISO-68 / Unified 60° V.
    ///
    /// Defaults reproduce the shipped geometry exactly: crest flat P/8,
    /// root flat P/4 → 30° flanks at `cutDepth = 5H/8`.
    public static func iso60V(
        crestFlatFraction: Double = 1.0 / 8,
        rootFlatFraction: Double = 1.0 / 4
    ) -> ThreadProfile {
        trapezoid(crestFlatFraction: crestFlatFraction, rootFlatFraction: rootFlatFraction)
    }
    /// A rounded thread: straight `halfFlankDeg` flanks with circular-arc crest & root (radius solved
    /// for tangency), plus a small crest/root land so the smooth direct build can attach a crest. `h`
    /// is the depth as a fraction of pitch (must equal the form's `cutDepth / P`).
    static func rounded(h: Double, halfFlankDeg: Double, flat: Double = 0.05, samples: Int = 4)
        -> ThreadProfile
    {
        let beta = halfFlankDeg * Double.pi / 180
        let phiMax = .pi / 2 - beta  // fillet sweep: flat-tangent → flank
        let s = sin(phiMax)
        let cc = 1 - cos(phiMax)
        // tangent fillet radius (cf = rf = flat)
        let r = (0.5 - flat - h * tan(beta)) / (2 * s - 2 * cc * tan(beta))
        func df(_ depthP: Double) -> Double { depthP / h }  // pitch-unit depth → 0…1 fraction
        // root flat
        var left: [Vertex] = [.init(axial: 0, depth: 1), .init(axial: flat / 2, depth: 1)]
        for i in 1...samples {  // root fillet (concave)
            let psi = phiMax * Double(i) / Double(samples)
            left.append(.init(axial: flat / 2 + r * sin(psi), depth: df(h - r * (1 - cos(psi)))))
        }
        for i in 0...samples {  // flank, then crest fillet (convex)
            let psi = phiMax * Double(samples - i) / Double(samples)
            left.append(
                .init(axial: (0.5 - flat / 2) - r * sin(psi), depth: df(r * (1 - cos(psi)))))
        }
        left.append(.init(axial: 0.5, depth: 0))  // crest flat to centre
        var vs = left
        for i in stride(from: left.count - 2, through: 0, by: -1) {
            vs.append(.init(axial: 1 - left[i].axial, depth: left[i].depth))
        }
        return ThreadProfile(trusted: vs)
    }
    /// Whitworth / BSW / BSP 55°, `cutDepth = 0.640327·P`.
    ///
    /// BS 84 rounds the outer/inner sixth of the tooth; this is the standard flat-truncation of
    /// that form (crest flat = root flat = P/6, the straight 55° flank spanning the middle
    /// two-thirds). A truly *rounded* crest makes the deep tooth's `ruled:false` loft spike past
    /// the nominal radius (OCCTSwift #213), so the truncation is what builds smooth.
    public static let whitworth55 = trapezoid(crestFlatFraction: 1.0 / 6, rootFlatFraction: 1.0 / 6)
    /// ACME 29° general-purpose (crest flat = root flat = 0.3707·P at `cutDepth = P/2`).
    public static let acme29 = trapezoid(crestFlatFraction: 0.3707, rootFlatFraction: 0.3707)
    /// ISO metric trapezoidal "Tr" 30° (crest flat = root flat = 0.366·P at `cutDepth = P/2`).
    public static let trapezoidalMetric30 = trapezoid(
        crestFlatFraction: 0.366, rootFlatFraction: 0.366)
    /// Square, 0° radial walls, equal land and groove (`cutDepth = P/2`).
    ///
    /// The limiting trapezoid: crest and root flats each half the pitch leave the flanks no axial
    /// run at all, so they classify as `wall` rather than `flank`. The six vertices are bit-for-bit
    /// the ones this constant used to spell out as a literal list.
    public static let square = trapezoid(crestFlatFraction: 0.5, rootFlatFraction: 0.5)
    /// Buttress (DIN 513), asymmetric 3° load / 30° clearance flank (33° total), `cutDepth = 0.86777·P`.
    ///
    /// (Bolt core d3 = d − 2·0.86777·P, verified against the DIN 513 table, e.g. S 10×2 → d3 = 6.528.)
    /// The near-radial load flank rises steeply to the crest; the 30° clearance flank falls back to the root.
    ///
    /// The pitch diameter is DIN 513's `d2 = d − 0.75·P`: the tooth is `P/2` wide 0.375·P below the
    /// crest (#3734). With both flank angles exact that fixes the crest flat at
    /// `0.5 − 0.375·(tan 3° + tan 30°) = 0.26384·P`, and the root flat takes what the pitch has left,
    /// 0.18967·P. The off-centre crest is what makes the two flanks differ.
    public static let buttress: ThreadProfile = {
        let load = tan(3 * Double.pi / 180)
        let clearance = tan(30 * Double.pi / 180)
        let depth = ThreadSpec.buttressDepthPerPitch
        let crest = 0.5 - 0.375 * (load + clearance)  // P/2 wide at d2, 0.375 P below the crest
        let root = 1 - crest - depth * (load + clearance)
        return trapezoid(
            crestFlatFraction: crest, rootFlatFraction: root,
            crestCentreFraction: root / 2 + depth * load + crest / 2)
    }()
    /// Knuckle / round thread (DIN 405): 30°-included (15° per side) flanks with circular-arc rounded
    /// crest and root, at the standard depth `0.55·P` (bolt minor d3 = d − 1.1·P, verified against the
    /// DIN 405 dimension table).
    ///
    /// Small crest/root lands are kept so the smooth direct build can attach a crest.
    public static let knuckle = rounded(h: 0.55, halfFlankDeg: 15, flat: 0.06)
}

/// How a thread terminates at its ends.
///
/// A style that cannot be built is refused, never replaced by another: the thread builders answer
/// `nil` for a `.filleted` radius the kernel cannot fillet and for a `.tapered` turn count that is
/// not a positive number, where they used to return the plain thread with no runout and no sign
/// that the style had been dropped (#3623).
public enum RunoutStyle: Sendable, Hashable {
    /// Hard-stop at each end (no runout). Cheap and exact but manufacturing-unrealistic.
    case none
    /// Round every edge of the finished threaded solid with a fillet of the given radius.
    ///
    /// This is a post-build fillet pass over the solid, not a blend of the helix into the shank.
    /// It builds only while the radius is small against the thread's own faces (on M10, whose root
    /// flat is 0.19 mm wide, it builds at 0.1 mm and is refused at 0.15 mm), and answers `nil` when
    /// the kernel cannot, or when the result is invalid. For a runout that makes the thread shallower
    /// use ``tapered(turns:)``.
    case filleted(radius: Double)
    /// Taper the thread's depth linearly to nearly zero over the last `turns` revolutions of the
    /// helix, ending at the far end of the thread (the end the helix runs towards, `length` or
    /// `depth` along the axis). The start end keeps its hard stop.
    ///
    /// This is the lead-out of a thread whose tool leaves the work gradually: the groove becomes
    /// shallower at a steady rate and reaches 2 per cent of its full depth at the end, which is
    /// kept above zero so the cross-section stays a valid outline. The axial length of the runout
    /// is `turns` times the lead (`starts * pitch`). A `turns` larger than the thread has makes the
    /// groove shallow from its first section; one that is not a positive finite number is refused
    /// with `nil`.
    ///
    /// ```swift
    /// let spec = ThreadSpec.parse("M10")!
    /// let blank = Shape.cylinder(radius: 5, height: 20)!
    /// // 20 mm of thread whose last two turns fade out.
    /// let bolt = blank.threadedShaft(
    ///     axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1), spec: spec, length: 20,
    ///     runout: .tapered(turns: 2))
    /// ```
    case tapered(turns: Double)
}

/// Which construction path ``Shape/threadedShaft(axisOrigin:axisDirection:spec:length:starts:runout:build:)``
/// uses to build an external thread.
///
/// For a thread on a plain coaxial cylinder (the overwhelmingly common case) both modes now
/// produce the same smooth, BRepCheck-valid **direct** build (#213, multi-start #257), so there is
/// no longer a reason to choose between them. The boolean cut path remains only for the cases the
/// direct build cannot handle (non-cylinder targets, rounded/tapered forms), where it is **faceted
/// and unreliable**. A third case, `.boolean`, which forced the cut path even where direct worked,
/// was deprecated in v1.8.1 and its *case* removed in v2.0.0 (#254, #784).
///
/// - Important: This type shipped `Codable` in v1.8.1 with three cases, so a value persisted by a
///   host app while `.boolean` still existed decodes correctly today: `init(from:)` recognises the
///   legacy `"boolean"` key and maps it to ``direct``, matching what every buildable thread already
///   resolved `.boolean` to before the case was removed. `.boolean` cannot be *encoded* again (the
///   case no longer exists to construct), so this is one-directional, decode-only compatibility,
///   not a live third case. #784's own migration guide names this as the one removal in that PR
///   that is a persisted-data concern rather than a source-compatibility one.
public enum ThreadBuild: Sendable, Hashable, Codable {
    /// Smooth, boolean-free direct rod build (#213; multi-start #257) for single- and multi-start
    /// threads on a plain coaxial cylinder; the boolean cut path otherwise (non-cylinder / rounded /
    /// tapered). The recommended default. The earlier crest-overshoot concern (#222) was shown by
    /// #232 to be a `Bnd_Box` control-hull over-report, not real geometry: the direct crest is
    /// in-envelope.
    case auto
    /// Prefer the smooth direct build, falling back to the boolean cut only when the direct build is
    /// unavailable (non-cylinder target, rounded/tapered form, or a construction failure). For a
    /// coaxial cylinder this is identical to ``auto``.
    case direct

    /// Matches the case names Swift's synthesized `Codable` used for this enum's three cases before
    /// v2.0.0 (`{"auto":{}}`, `{"direct":{}}`, `{"boolean":{}}`), plus the retired `boolean` key kept
    /// here for decoding only.
    private enum CodingKeys: String, CodingKey {
        case auto, direct, boolean
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if container.contains(.boolean) {
            // Every buildable thread already resolved `.boolean` to `.direct` before the case was
            // removed (see the doc comment above), so this is not a guess at the closest surviving
            // case: it is the value this decode would have produced under the last release that
            // still had `.boolean`.
            self = .direct
        } else if container.contains(.auto) {
            self = .auto
        } else if container.contains(.direct) {
            self = .direct
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription:
                        "ThreadBuild: expected one of \"auto\", \"direct\" or the retired \"boolean\""
                ))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .auto: try container.encode([String: Int](), forKey: .auto)
        case .direct: try container.encode([String: Int](), forKey: .direct)
        }
    }
}

public struct ThreadSpec: Sendable, Hashable, Codable {
    public let form: ThreadForm
    /// Nominal outer diameter in mm.
    public let nominalDiameter: Double
    /// Axial advance per revolution in mm.
    public let pitch: Double
    public let leftHanded: Bool
    /// Cross-section for `form == .custom` (ignored otherwise).
    ///
    /// Set via the custom initializer.
    public let customProfile: ThreadProfile?
    /// Overrides the form's default radial depth (mm).
    ///
    /// Required for `.custom`; optional elsewhere.
    public let customCutDepth: Double?
    /// The crest clearance `ac` (mm) of a trapezoidal thread built to the ISO 2901 design profile,
    /// or nil (the default) for the basic profile, which has none.
    ///
    /// Only `.trapezoidal` takes it. ``Shape/threadedHole(axisOrigin:axisDirection:spec:depth:starts:runout:)``
    /// then cuts the nut out to `D4 = d + 2 ac`, and
    /// ``Shape/threadedShaft(axisOrigin:axisDirection:spec:length:starts:runout:build:)`` cuts the
    /// screw down to `d3 = d - P - 2 ac`, both by carrying the 15 degree flanks on past the basic
    /// profile, so the pitch diameter does not move. The screw's outer diameter stays `d` and the
    /// nut's bore stays `D1 = d - P`, which is ``minorDiameter``: that and ``cutDepth`` describe the
    /// basic profile whatever this holds. A value on any other form, a negative or non-finite one,
    /// and one so large that the flanks meet, make both builders answer nil.
    ///
    /// ``isoTrapezoidalCrestClearance(pitch:)`` gives the standard's value for a pitch.
    ///
    /// ```swift
    /// let spec = ThreadSpec(
    ///     form: .trapezoidal, nominalDiameter: 16, pitch: 4,
    ///     crestClearance: ThreadSpec.isoTrapezoidalCrestClearance(pitch: 4))
    /// let rod = Shape.cylinder(radius: 8, height: 20)!
    /// // Core diameter 11.5 mm, against 12 mm for the basic profile.
    /// let screw = rod.threadedShaft(
    ///     axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1), spec: spec, length: 20)
    /// ```
    public let crestClearance: Double?

    public init(
        form: ThreadForm, nominalDiameter: Double, pitch: Double, leftHanded: Bool = false,
        customProfile: ThreadProfile? = nil, customCutDepth: Double? = nil,
        crestClearance: Double? = nil
    ) {
        self.form = form
        self.nominalDiameter = nominalDiameter
        self.pitch = pitch
        self.leftHanded = leftHanded
        self.customProfile = customProfile
        self.customCutDepth = customCutDepth
        self.crestClearance = crestClearance
    }

    /// ISO 2901's crest clearance `ac` in mm for a metric trapezoidal thread of the given pitch.
    ///
    /// 0.15 at P = 1.5, 0.25 for P 2 to 5, 0.5 for P 6 to 12, 1 for P 14 to 44. Any other pitch is
    /// outside the standard's table and answers nil.
    ///
    /// ```swift
    /// ThreadSpec.isoTrapezoidalCrestClearance(pitch: 4)     // 0.25
    /// ThreadSpec.isoTrapezoidalCrestClearance(pitch: 1)     // nil
    /// ```
    public static func isoTrapezoidalCrestClearance(pitch: Double) -> Double? {
        let eps = 1e-9
        func within(_ low: Double, _ high: Double) -> Bool {
            pitch >= low - eps && pitch <= high + eps
        }
        if within(1.5, 1.5) { return 0.15 }
        if within(2, 5) { return 0.25 }
        if within(6, 12) { return 0.5 }
        if within(14, 44) { return 1 }
        return nil
    }

    /// The spec the builders cut for one side of the thread: `self` without a ``crestClearance``,
    /// and otherwise a custom spec with the groove `ac` deeper along its own flanks.
    ///
    /// The depth grows at the root for an external thread and at the major diameter for an internal
    /// one, so the groove's flat there narrows by `ac` times the flanks' slope on each side. The
    /// radius the builders measure from (`d / 2` outside, `D1 / 2` inside) is the caller's and does
    /// not change. Nil when the clearance cannot be applied.
    func applyingCrestClearance(internal isInternal: Bool) -> ThreadSpec? {
        guard let ac = crestClearance else { return self }
        guard form == .trapezoidal, ac.isFinite, ac >= 0, pitch > 0, cutDepth > 0 else {
            return nil
        }
        guard ac > 0 else { return self }
        var crest = profile.flatWidthFraction(atDepth: 0)
        var root = profile.flatWidthFraction(atDepth: 1)
        // Both flats' loss together, in pitches: one flank runs `(1 - crest - root) / 2` pitches
        // over `cutDepth`, and there is one flank on each side.
        let narrowing = ac * (1 - crest - root) / cutDepth
        if isInternal { crest -= narrowing } else { root -= narrowing }
        guard crest > 0, root > 0 else { return nil }
        return ThreadSpec(
            customProfile: .trapezoid(crestFlatFraction: crest, rootFlatFraction: root),
            nominalDiameter: nominalDiameter, pitch: pitch, cutDepth: cutDepth + ac,
            leftHanded: leftHanded)
    }

    /// Thread a cylinder with an arbitrary cross-section (`ThreadProfile`), "any valid shape".
    public init(
        customProfile: ThreadProfile, nominalDiameter: Double, pitch: Double,
        cutDepth: Double, leftHanded: Bool = false
    ) {
        self.init(
            form: .custom, nominalDiameter: nominalDiameter, pitch: pitch,
            leftHanded: leftHanded, customProfile: customProfile, customCutDepth: cutDepth)
    }

    /// The tooth cross-section for this spec's form (or the custom profile).
    public var profile: ThreadProfile {
        switch form {
        case .iso68, .unified, .nptTapered: return .iso60V()
        case .whitworth, .bspParallel, .bsptTapered: return .whitworth55
        case .acme: return .acme29
        case .trapezoidal: return .trapezoidalMetric30
        case .square: return .square
        case .buttress: return .buttress
        case .knuckle: return .knuckle
        case .custom: return customProfile ?? .iso60V()
        }
    }

    /// DIN 513's external thread depth `h3` as a fraction of the pitch, shared with
    /// ``ThreadProfile/buttress``, whose flank runs are measured over it.
    static let buttressDepthPerPitch = 0.86777

    /// Practical radial thread depth (crest → root), form-dependent. `customCutDepth` overrides.
    public var cutDepth: Double {
        if let c = customCutDepth { return c }
        switch form {
        case .iso68, .unified, .nptTapered: return theoreticalDepth * 5 / 8  // 5H/8
        case .whitworth, .bspParallel, .bsptTapered: return 0.640327 * pitch
        case .acme, .trapezoidal, .square: return 0.5 * pitch
        case .knuckle: return 0.55 * pitch  // DIN 405: d3 = d − 1.1·P
        case .buttress: return Self.buttressDepthPerPitch * pitch  // DIN 513: d3 = d − 2·h3
        case .custom: return 0.5 * pitch
        }
    }

    /// Diametral taper (NPT/BSPT are 1:16; parallel forms are 0).
    ///
    /// The radius changes by `taperRatio / 2` per unit of axial length.
    public var taperRatio: Double {
        switch form {
        case .nptTapered, .bsptTapered: return 1.0 / 16
        default: return 0
        }
    }

    // The following describe the ISO-68 60° V only; the general builder uses `profile` + `cutDepth`.

    /// Half of the 60° included angle (ISO-68 / Unified).
    public var halfFlankAngle: Double { .pi / 6 }

    /// Theoretical (untruncated) 60° V thread depth.
    ///
    /// H = pitch * √3 / 2 per ISO-68.
    public var theoreticalDepth: Double { pitch * sqrt(3) / 2 }

    /// Axial width of the truncated crest flat (ISO-68).
    ///
    /// P/8.
    public var crestFlat: Double { pitch / 8 }

    /// Axial width of the truncated root flat (ISO-68 external).
    ///
    /// P/4.
    public var rootFlat: Double { pitch / 4 }

    /// Minor diameter (inner diameter of the threaded feature, where thread roots sit
    /// for external threads, where thread crests sit for internal threads).
    ///
    /// Form-dependent via `cutDepth`.
    public var minorDiameter: Double { nominalDiameter - 2 * cutDepth }

    /// Parse a thread designation.
    ///
    /// Recognises:
    /// metric `M5x0.8` / `M10`; Unified/UNC/UNF/SAE `1/4-20 UNC`, `3/8-16`; trapezoidal `Tr40x7[LH]`;
    /// ACME `1.5-4 ACME`; Whitworth `W1/2` / `1/2 BSW`; BSP parallel `G1/2`; BSP taper `R1/2`/`Rc1/2`;
    /// NPT `1/2-14 NPT`. Returns nil on unrecognised input.
    public static func parse(_ text: String) -> ThreadSpec? {
        let trimmed = text.trimmingWhitespace()
        if let m = parseMetric(trimmed) { return m }
        if let t = parseTrapezoidal(trimmed) { return t }
        if let a = parseAcme(trimmed) { return a }
        if let p = parsePipeOrWhitworth(trimmed) { return p }
        if let u = parseUnified(trimmed) { return u }
        return nil
    }

    /// Millimetres per inch.
    ///
    /// Every imperial designation and size table on this type converts through it.
    private static let mmPerInch = 25.4

    private static func parseTrapezoidal(_ text: String) -> ThreadSpec? {
        guard text.uppercased().hasPrefix("TR") else { return nil }
        var body = String(text.dropFirst(2))
        let lh = body.uppercased().hasSuffix("LH")
        if lh { body = String(body.dropLast(2)) }
        let parts = body.lowercased().split(separator: "x")
        guard parts.count == 2, let d = Double(parts[0]), let p = Double(parts[1]) else {
            return nil
        }
        return ThreadSpec(form: .trapezoidal, nominalDiameter: d, pitch: p, leftHanded: lh)
    }

    private static func parseAcme(_ text: String) -> ThreadSpec? {
        let upper = text.uppercased()
        guard upper.hasSuffix("ACME") else { return nil }
        return parseInchDesignation(
            upper.dropLast(4).trimmingWhitespace(), form: .acme)
    }

    // BSP (G parallel / R-Rc taper) and Whitworth/NPT share fraction → (OD mm, TPI) tables.
    private static func parsePipeOrWhitworth(_ text: String) -> ThreadSpec? {
        // Every one of these three is a size key to (outside diameter in mm, threads per inch).
        typealias SizeTable = [String: (od: Double, tpi: Double)]
        let bsp: SizeTable = [  // BS 2779 / EN 10226
            "1/8": (9.728, 28), "1/4": (13.157, 19), "3/8": (16.662, 19), "1/2": (20.955, 14),
            "5/8": (22.911, 14), "3/4": (26.441, 14), "1": (33.249, 11),
        ]
        let bsw: SizeTable = [  // BS 84 Whitworth (OD = fraction·25.4)
            "1/4": (6.35, 20), "5/16": (7.938, 18), "3/8": (9.525, 16), "1/2": (12.7, 12),
            "5/8": (15.875, 11), "3/4": (19.05, 10), "1": (25.4, 8),
        ]
        let npt: SizeTable = [  // ANSI B1.20.1 (nominal OD at large end)
            "1/8": (10.272, 27), "1/4": (13.716, 18), "3/8": (17.145, 18), "1/2": (21.336, 14),
            "3/4": (26.670, 14), "1": (33.401, 11.5),
        ]
        func spec(_ tbl: SizeTable, _ key: String, _ form: ThreadForm) -> ThreadSpec? {
            guard let e = tbl[key] else { return nil }
            return ThreadSpec(form: form, nominalDiameter: e.od, pitch: mmPerInch / e.tpi)
        }
        let u = text.uppercased()
        // Order matters: "RC" has to be tried before "R", or an Rc designation reads as an R one
        // with a size key of "c3/4" that no table has (#989).
        let prefixed: [(prefix: String, table: SizeTable, form: ThreadForm)] = [
            ("G", bsp, .bspParallel), ("RC", bsp, .bsptTapered), ("R", bsp, .bsptTapered),
            ("W", bsw, .whitworth),
        ]
        for entry in prefixed where u.hasPrefix(entry.prefix) {
            return spec(
                entry.table,
                String(text.dropFirst(entry.prefix.count)).trimmingWhitespace(),
                entry.form)
        }
        if u.hasSuffix("BSW") {
            return spec(bsw, u.dropLast(3).trimmingWhitespace(), .whitworth)
        }
        if u.hasSuffix("NPT") {
            let core = u.dropLast(3).trimmingWhitespace()
            let key =
                core.split(separator: "-").first.map { $0.trimmingWhitespace() }
                ?? core
            return spec(npt, key, .nptTapered)
        }
        return nil
    }

    private static func parseMetric(_ text: String) -> ThreadSpec? {
        guard text.first == "M" || text.first == "m" else { return nil }
        let body = String(text.dropFirst())
        let parts = body.split(separator: "x", omittingEmptySubsequences: true)
        guard let d = parts.first.flatMap({ Double($0) }) else { return nil }
        let p: Double
        if parts.count >= 2, let parsed = Double(parts[1]) {
            p = parsed
        } else if let coarse = metricCoarsePitch(forDiameter: d) {
            p = coarse
        } else {
            return nil
        }
        return ThreadSpec(form: .iso68, nominalDiameter: d, pitch: p)
    }

    private static func parseUnified(_ text: String) -> ThreadSpec? {
        parseInchDesignation(text, form: .unified)
    }

    /// An imperial `"<diameter>-<threads per inch>"` designation, converted to millimetres.
    ///
    /// The Unified and ACME designations differ only in the suffix their own parse method has
    /// already stripped, so both come through here (#989). The diameter may be a fraction
    /// (`1/4`) or a decimal (`1.5`); the thread count runs to the first space, so a trailing
    /// series name (`1/4-20 UNC`) is ignored rather than rejected.
    private static func parseInchDesignation(_ text: String, form: ThreadForm) -> ThreadSpec? {
        let sep = text.split(separator: "-", maxSplits: 1)
        guard sep.count == 2 else { return nil }
        let raw = String(sep[1])
        let countPart = (raw.whitespaceSeparatedFields().first ?? raw)
            .trimmingWhitespace()
        guard let threadsPerInch = Double(countPart), threadsPerInch > 0,
            let inches = parseFractionOrDecimal(sep[0].trimmingWhitespace())
        else { return nil }
        return ThreadSpec(
            form: form, nominalDiameter: inches * mmPerInch, pitch: mmPerInch / threadsPerInch)
    }

    private static func parseFractionOrDecimal(_ text: String) -> Double? {
        if let direct = Double(text) { return direct }
        let parts = text.split(separator: "/")
        guard parts.count == 2,
            let num = Double(parts[0]),
            let den = Double(parts[1]), den != 0
        else { return nil }
        return num / den
    }

    private static func metricCoarsePitch(forDiameter d: Double) -> Double? {
        let table: [(Double, Double)] = [
            (2, 0.4), (2.5, 0.45), (3, 0.5), (4, 0.7), (5, 0.8), (6, 1.0),
            (8, 1.25), (10, 1.5), (12, 1.75), (14, 2.0), (16, 2.0), (18, 2.5),
            (20, 2.5), (22, 2.5), (24, 3.0), (27, 3.0), (30, 3.5), (36, 4.0),
            (42, 4.5), (48, 5.0),
        ]
        return table.first(where: { abs($0.0 - d) < 1e-6 }).map(\.1)
    }
}

// MARK: - V-profile construction
//
// The ISO-68 truncated-trapezoid V-profile is now generated directly per screw section in
// `Shape.screwSweptThreadCutter`; the earlier `ThreadCutterProfile` (a single profile in the
// helix tangent-normal plane, for a pipe-shell sweep) was removed in #187 because that sweep
// bulged the section with the helix lead.

/// The thread's angular datum: the unit vector perpendicular to the axis that the tooth's root
/// sits on where the helix starts.
///
/// Delegates to the module-wide `perpendicularBasis(to:)` rather than constructing a second
/// perpendicular of its own (#990). Kept as a named wrapper because *which* of that function's two
/// elements is taken is a decision both call sites have to make the same way: the second one,
/// which reproduces the clocking this file shipped for the +Z, +X and +Y axes, where the first is
/// 90 degrees away. See `Scripts/repro/990-orthonormal-radial-basis/`.
private func orthonormalRadial(axis: SIMD3<Double>) -> SIMD3<Double> {
    perpendicularBasis(to: axis).1
}

/// The number of runout turns a `RunoutStyle` asks the builders to taper over: 0 for the styles that
/// do not taper, and `nil` for a `.tapered` count that is not a positive finite number, which is
/// refused rather than read as "no runout" (#3623).
private func runoutTaperTurns(_ runout: RunoutStyle) -> Double? {
    switch runout {
    case .none, .filleted: return 0
    case .tapered(let turns): return turns.isFinite && turns > 0 ? turns : nil
    }
}

// MARK: - Shape.threadedHole / threadedShaft (V-form)

extension Shape {
    /// The fraction of its full depth a tapered runout leaves the groove at its last section.
    ///
    /// Not zero: at no depth the wall segments of a section collapse to zero-length lines and the
    /// groove's flanks onto the crest circle, and a cutter whose apex lies on the blank's surface
    /// meets it tangentially. A loft section and a boolean both handle those badly, and 2 per cent
    /// of the depth (0.016 mm on M10) is already a flat surface to a tool.
    fileprivate static let runoutFloor = 0.02

    /// Cut a helical V-profile thread into an existing bore.
    ///
    /// The groove is the tooth the mating bolt has, which is the space between the teeth of an
    /// external thread turned inside out. For ISO 68-1 and Unified forms (ISO 724, ASME B1.1) it is
    /// `3P/4` wide at the minor diameter `D1`, where the bore is pre-drilled, and `P/8` wide at the
    /// major diameter `D`, with 30 degree flanks, so the hole's pitch diameter is
    /// `D2 = D - 0.649519 P`, the same as the shaft's (#3620).
    ///
    /// A hole is cut by a boolean and checked by its volume, so it takes seconds, longer for a long
    /// or fine-pitch thread (#3626).
    ///
    /// - Parameters:
    ///   - axisOrigin: Point on the bore's axis (typically the centre of the hole's entry face).
    ///   - axisDirection: Unit vector along the bore, pointing INTO the solid material.
    ///   - spec: Thread specification.
    ///   - depth: Axial length of the threaded region (nil → 2 * nominal diameter).
    ///   - starts: Number of thread starts (1 for standard fasteners; >1 for multi-start / lead screws).
    ///     The lead is `starts * spec.pitch` and the starts are spaced `360 / starts` degrees apart
    ///     about the axis, so the groove profile, and the volume removed per mm of depth, are those
    ///     of a single-start thread of the same pitch; only the helix is steeper.
    ///   - runout: How the thread terminates at its ends.
    /// - Returns: Shape with the V-thread cut, or nil on sweep / boolean failure, for a result with
    ///   no readable ``volume`` (which includes any shape that encloses none, such as loose faces),
    ///   and for a custom profile with more than one tooth per pitch, which the cutter cannot describe (#3669). A
    ///   tooth here is an excursion of the profile from the root line (depth 1), so a bump on the
    ///   root floor counts as one.
    public func threadedHole(
        axisOrigin: SIMD3<Double>,
        axisDirection: SIMD3<Double>,
        spec: ThreadSpec,
        depth: Double? = nil,
        starts: Int = 1,
        runout: RunoutStyle = .none
    ) -> Shape? {
        applyThreadCut(
            axisOrigin: axisOrigin,
            axisDirection: axisDirection,
            spec: spec,
            length: depth ?? (2 * spec.nominalDiameter),
            starts: starts,
            runout: runout,
            apexSign: +1,
            helixRadius: spec.minorDiameter / 2)
    }

    /// Cut a helical V-profile thread into a cylindrical shaft.
    ///
    /// - Parameters: as `threadedHole`, but `length` replaces `depth`.
    ///
    /// When `self` is a plain cylinder coaxial with the axis (the overwhelmingly common case),
    /// this builds the threaded rod *directly* as a smooth, BRepCheck-valid solid (no boolean),
    /// see ``buildThreadedRodDirect`` and OCCTSwift #213. **Multi-start** threads (`starts > 1`)
    /// build directly too (#257): N teeth tile the turn at lead = N·pitch, giving a continuous
    /// interleaved multi-helix. For non-cylinder targets, rounded/tapered forms, or if the direct
    /// build fails, it falls back to the boolean cut path (``applyThreadCut``).
    ///
    /// The direct build's time grows roughly with the square of the number of turns. An M10x1.5
    /// shaft took about 0.3 s at 10 mm and 20 s at 100 mm on an Apple silicon Mac, and meshing or
    /// exporting a long thread costs more than building it (#3626).
    ///
    /// - Parameters:
    ///   - axisOrigin: A point on the thread axis.
    ///   - axisDirection: The thread axis direction; normalized internally.
    ///   - spec: The thread form, diameter and pitch to cut.
    ///   - length: Threaded length along the axis. Defaults to twice the nominal diameter.
    ///   - starts: Number of thread starts; the lead is `starts * pitch`.
    ///   - runout: How the thread terminates at each end.
    ///   - build: chooses the construction path. `.auto` (default) and `.direct` use the
    ///     smooth, boolean-free direct build for single- and multi-start coaxial cylinders,
    ///     falling back to the faceted cut path only for non-cylinder / rounded / tapered cases.
    ///     See ``ThreadBuild``.
    /// - Returns: The threaded solid, or nil when the sweep or the boolean cut fails. The cut path
    ///   returns nil for a result with no readable ``volume``, and it
    ///   also returns nil for a custom profile with more than one groove per pitch (an excursion
    ///   from the crest line, depth 0), which it cannot describe (#3669). The direct build, which
    ///   follows the profile segment by segment, is not affected.
    public func threadedShaft(
        axisOrigin: SIMD3<Double>,
        axisDirection: SIMD3<Double>,
        spec: ThreadSpec,
        length: Double? = nil,
        starts: Int = 1,
        runout: RunoutStyle = .none,
        build: ThreadBuild = .auto
    ) -> Shape? {
        let len = length ?? (2 * spec.nominalDiameter)
        // Coaxial cylinders take the smooth direct build, regardless of `build` (#254): the cut path's
        // only historical advantage, an "in-envelope" crest, was disproved by #232, and it otherwise
        // yields a faceted/disconnected thread. The direct build now also covers multi-start threads
        // (#257); it returns nil for the cases it can't do (rounded forms, non-cylinder, taper) →
        // faceted cut fallback.
        guard let taperTurns = runoutTaperTurns(runout) else { return nil }
        if starts >= 1,
            let direct = buildThreadedRodDirect(
                axisOrigin: axisOrigin, axisDirection: axisDirection,
                spec: spec, length: len, starts: starts, runoutTurns: taperTurns)
        {
            switch runout {
            case .none, .tapered: return direct
            // The kernel's own answer: nil when it cannot fillet, or fillets to an invalid solid.
            case .filleted(let r): return direct.filleted(radius: r)
            }
        }
        return applyThreadCut(
            axisOrigin: axisOrigin,
            axisDirection: axisDirection,
            spec: spec,
            length: len,
            starts: starts,
            runout: runout,
            apexSign: -1,
            helixRadius: spec.nominalDiameter / 2)
    }

    /// Build a smooth worm / screw thread from a **custom radial cross-section**, directly and with
    /// **no boolean**, the discoverable entry point for the #225 use case.
    ///
    /// This is the right way to turn a custom tooth profile into a solid thread. The tempting
    /// alternative, `helicalSweep` the profile, then `union`/`subtract` it with a coaxial cylinder,
    /// produces a BRepCheck-invalid (union) or collapsed (subtract) result that no fuzzy value or
    /// heal pass recovers, because OCCT's BOP can't resolve the coincident/tangent helicoid faces
    /// (OCCTSwift #225, #213, #181). Instead this composes the thread region (a `ruled:false`
    /// cam-slice loft of the profile, swept along the exact helix) with the core cylinder by pure
    /// sewing, so the result is BRepCheck-valid and analytic (a handful of B-spline faces → a small
    /// STEP, not a faceted multi-MB one).
    ///
    /// The cross-section is a ``ThreadProfile`` in normalized `(axial, depth)` coordinates: `axial`
    /// 0…1 spans one pitch, `depth` 0 = crest (at `nominalDiameter / 2`) … 1 = root (at
    /// `nominalDiameter / 2 − cutDepth`). The profile must satisfy ``ThreadProfile/supportsSmoothRodBuild``
    /// (a real crest flat, ≤ 2 flanks). For the standard named forms, prefer
    /// ``threadedShaft(axisOrigin:axisDirection:spec:length:starts:runout:build:)`` with a
    /// `ThreadForm` spec.
    ///
    /// The build time grows roughly with the square of the number of turns, as for
    /// ``threadedShaft(axisOrigin:axisDirection:spec:length:starts:runout:build:)`` (#3626).
    ///
    /// - Parameters:
    ///   - customProfile: The tooth cross-section (must be ``ThreadProfile/supportsSmoothRodBuild``).
    ///   - nominalDiameter: Outer (crest) diameter in mm.
    ///   - pitch: Axial advance per turn in mm.
    ///   - cutDepth: Radial depth crest → root in mm (`< nominalDiameter / 2`).
    ///   - length: Threaded length along the axis in mm.
    ///   - axisOrigin: A point on the rod axis (the thread start).
    ///   - axisDirection: The rod axis direction.
    ///   - leftHanded: Helix handedness.
    /// - Returns: A valid, smooth threaded rod, or `nil` if the inputs are degenerate, the profile
    ///   isn't smooth-rod-buildable, or the direct build can't produce a valid solid (it never
    ///   silently falls back to an invalid boolean result).
    public static func threadedRod(
        customProfile: ThreadProfile,
        nominalDiameter: Double,
        pitch: Double,
        cutDepth: Double,
        length: Double,
        axisOrigin: SIMD3<Double> = .zero,
        axisDirection: SIMD3<Double> = SIMD3(0, 0, 1),
        leftHanded: Bool = false
    ) -> Shape? {
        guard length > 0, pitch > 0, nominalDiameter > 0,
            cutDepth > 0, cutDepth < nominalDiameter / 2,
            customProfile.supportsSmoothRodBuild
        else { return nil }
        guard let axis = normalizedVectorOrNil(axisDirection) else { return nil }
        guard
            let stock = Shape.cylinder(
                at: axisOrigin, direction: axis,
                radius: nominalDiameter / 2, height: length)
        else { return nil }
        let spec = ThreadSpec(
            customProfile: customProfile, nominalDiameter: nominalDiameter,
            pitch: pitch, cutDepth: cutDepth, leftHanded: leftHanded)
        guard
            let rod = stock.threadedShaft(
                axisOrigin: axisOrigin, axisDirection: axis,
                spec: spec, length: length, build: .direct),
            rod.isValidSolid
        else { return nil }
        return rod
    }

    /// Build a smooth external threaded rod directly (no boolean) when `self` is a plain cylinder
    /// of radius ≈ `spec.nominalDiameter / 2` coaxial with the axis (#213).
    ///
    /// Returns nil, so the caller falls back to the boolean cut, when `self` is not such a
    /// cylinder, or the build isn't a sound thread. `threadedRodSolid` lofts the thread's
    /// cross-section (`ruled=false`, smooth, solid-to-axis, flat caps) and sews on any unthreaded
    /// margin; the boolean engine is never invoked, so the result is orientation-robust and valid
    /// where the cut path is faceted.
    private func buildThreadedRodDirect(
        axisOrigin: SIMD3<Double>,
        axisDirection: SIMD3<Double>,
        spec: ThreadSpec,
        length: Double,
        starts: Int = 1,
        runoutTurns: Double = 0
    ) -> Shape? {
        guard length > 0, spec.pitch > 0, starts >= 1,
            let spec = spec.applyingCrestClearance(internal: false),
            spec.cutDepth < spec.nominalDiameter / 2
        else { return nil }
        guard let axis = normalizedVectorOrNil(axisDirection) else { return nil }
        let radial0 = orthonormalRadial(axis: axis)
        let majorR = spec.nominalDiameter / 2

        // self's extent along the axis (project the 8 AABB corners; exact for an axis-aligned
        // cylinder, and the cylinder volume check below rejects anything else).
        //
        // A shape with no bounding box (#943) has no axial extent to project, which is a
        // malformed input to this private helper like any other: nil, same as the guards above.
        // The box is taken from the geometry alone: `bounds` follows a triangulation the blank may
        // carry, growing by the mesh deflection, and would build another thread (#3633).
        guard let b = self.boundingBoxOptimal(useTriangulation: false) else { return nil }
        var lo = Double.greatestFiniteMagnitude
        var hi = -Double.greatestFiniteMagnitude
        for cx in [b.min.x, b.max.x] {
            for cy in [b.min.y, b.max.y] {
                for cz in [b.min.z, b.max.z] {
                    let proj = dotProduct(SIMD3(cx, cy, cz) - axisOrigin, axis)
                    lo = min(lo, proj)
                    hi = max(hi, proj)
                }
            }
        }
        guard hi > lo else { return nil }

        // Only build directly when `self` really is a cylinder of radius majorR over [lo,hi].
        let expectedVol = Double.pi * majorR * majorR * (hi - lo)
        guard let v0 = self.volume, expectedVol > 0,
            abs(v0 - expectedVol) / expectedVol < 0.02
        else { return nil }

        let threadLo = max(0.0, lo)
        let threadHi = min(length, hi)
        guard threadHi > threadLo + 1e-6 else { return nil }
        let handed: Double = spec.leftHanded ? -1 : 1

        guard
            let result = Shape.threadedRodSolid(
                origin: axisOrigin, axis: axis, radial0: radial0,
                rodLo: lo, rodHi: hi, threadLo: threadLo, threadHi: threadHi,
                pitch: spec.pitch, majorRadius: majorR, cutDepth: spec.cutDepth,
                profile: spec.profile, taperRatio: spec.taperRatio, handed: handed,
                starts: starts, perTurn: 16, runoutTurns: runoutTurns)
        else { return nil }
        // Sound thread: valid, in-envelope, removed some material but not collapsed. Deep forms
        // (square/buttress/Whitworth) remove much more than a 60° V, so the floor is generous.
        guard result.isValid, let v1 = result.volume,
            v1 < v0 * 1.001, v1 > v0 * 0.25
        else { return nil }
        return result
    }

    /// Build the smooth external threaded rod by composing already-wrapped OCCT primitives,
    /// NO boolean, so the result is orientation-robust AND BRepCheck-valid (#213).
    ///
    /// The kernel bridge stays a thin wrapper; all the thread-specific geometry lives here in
    /// Swift.
    ///
    /// The thread region is a `ruled=false` ThruSections loft of the thread's true cross-section
    /// (a "cam": root arc → flank spiral → crest arc → flank spiral, rotated by the helix per
    /// z-slice), one BSpline face per cam edge (a handful of faces, flat caps, solid-to-axis).
    /// Any unthreaded margin is closed by pure SEWING: a single-loop "shoulder" face (the circle's
    /// non-crest arc + the cam's non-crest edges; the crest arc joins the thread crest band
    /// straight to the cylinder) + the plain cylinder lateral + a flat end disk. Returns nil on
    /// any construction failure (the caller then falls back to the boolean cut path).
    fileprivate static func threadedRodSolid(
        origin: SIMD3<Double>, axis: SIMD3<Double>, radial0: SIMD3<Double>,
        rodLo: Double, rodHi: Double, threadLo: Double, threadHi: Double,
        pitch: Double, majorRadius: Double, cutDepth: Double,
        profile: ThreadProfile, taperRatio: Double, handed: Double,
        starts: Int = 1, perTurn: Int, runoutTurns: Double = 0
    ) -> Shape? {
        // Taper (NPT/BSPT) is handled by the cut path for now; the smooth direct build is parallel-only.
        guard taperRatio == 0 else { return nil }
        // The single-loop shoulder needs a crest flat to attach the margin cylinder to. Crest-less
        // profiles (a pointed crest) fall back to the boolean cut path.
        let segs = profile.segments
        guard let crestIndex = segs.firstIndex(where: { $0.isFlat(atDepth: 0) })
        else { return nil }
        // Rounded profiles (knuckle/Whitworth-rounded) decompose into many small fillet chords. A
        // `ruled:false` loft of those over a helix balloons radially past the nominal crest (a thin
        // outward flap. OCCTSwift #213) and is slow, so route piecewise-curved profiles to the faceted
        // cut path. Piecewise-linear forms (iso/acme/trapezoidal/square/buttress) have ≤2 straight flanks.
        guard segs.filter({ $0.kind == .flank }).count <= 2 else { return nil }

        let a = normalizedVector(axis)
        let x = normalizedVector(radial0)
        let y = crossProduct(a, x)
        let rMaj = majorRadius
        let p = pitch
        let twoPi = 2 * Double.pi
        let nStart = max(1, starts)
        let lead = Double(nStart) * p  // axial advance per full turn (lead = N·pitch)

        // helix angle from axial length
        func ang(_ s: Double) -> Double { handed * s * twoPi / lead }
        // Angle of profile axial-fraction `af` within thread-start `k` (0…N−1). Each start's one-pitch
        // profile occupies a 2π/N angular slot; the N slots tile the full turn (single-start: k=0 →
        // af·2π, unchanged).
        func angN(_ k: Int, _ af: Double) -> Double {
            handed * (Double(k) + af) * twoPi / Double(nStart)
        }
        // Runout (#3623): the groove depth falls linearly to `Shape.runoutFloor` of its full value
        // over the last `runoutTurns` turns, ending at `threadHi`. 1 everywhere without a runout.
        let runoutLength = runoutTurns * lead
        func depthScale(_ z: Double) -> Double {
            guard runoutLength > 0 else { return 1 }
            return min(1, max(Shape.runoutFloor, (threadHi - z) / runoutLength))
        }
        func rOf(_ depth: Double, _ z: Double) -> Double {
            rMaj - depth * cutDepth * depthScale(z)
        }
        func pt(_ r: Double, _ aAng: Double, _ z: Double) -> SIMD3<Double> {
            origin + a * z + (x * cos(aAng) + y * sin(aAng)) * r
        }
        func arcW(_ r: Double, _ a0: Double, _ a1: Double, _ z: Double) -> Wire? {
            Wire.arc(start: pt(r, a0, z), midpoint: pt(r, (a0 + a1) / 2, z), end: pt(r, a1, z))
        }
        // One cam edge per profile segment of start `k`, at slice z: flat→arc, wall→radial line, flank→spline.
        func camEdge(_ seg: ThreadProfile.Segment, start k: Int, _ z: Double) -> Wire? {
            let al = ang(z)
            let ra = rOf(seg.a.depth, z)
            let rb = rOf(seg.b.depth, z)
            let angA = al + angN(k, seg.a.axial)
            let angB = al + angN(k, seg.b.axial)
            switch seg.kind {
            case .flat: return arcW(ra, angA, angB, z)
            case .wall: return Wire.line(from: pt(ra, angA, z), to: pt(rb, angB, z))
            case .flank:
                var pts: [SIMD3<Double>] = []
                let nS = 8
                for i in 0...nS {
                    let f = Double(i) / Double(nS)
                    let af = seg.a.axial + (seg.b.axial - seg.a.axial) * f
                    let df = seg.a.depth + (seg.b.depth - seg.a.depth) * f
                    pts.append(pt(rOf(df, z), al + angN(k, af), z))
                }
                return Wire.interpolate(through: pts)
            }
        }
        // The cross-section wire: N teeth tiling the full turn (single-start → one tooth, unchanged).
        func camWire(_ z: Double) -> Wire? {
            var ws: [Wire] = []
            for k in 0..<nStart {
                for seg in segs {
                    guard let e = camEdge(seg, start: k, z) else { return nil }
                    ws.append(e)
                }
            }
            return Wire.join(ws)
        }
        func circleWire(_ z: Double) -> Wire? {
            var ws: [Wire] = []
            for k in 0..<4 {
                guard let w = arcW(rMaj, Double(k) * .pi / 2, Double(k + 1) * .pi / 2, z) else {
                    return nil
                }
                ws.append(w)
            }
            return Wire.join(ws)
        }
        func planarFace(_ wire: Wire?) -> Shape? {
            wire.flatMap { Shape.face(from: $0, planar: true) }
        }
        // Shoulder faces (partial-length thread): one planar face per start, each closing that start's
        // groove to the major-radius arc spanning its groove mouth. The crest flat joins the margin
        // cylinder straight (both at rMaj), so it's excluded, the arc runs from start k's crest end to
        // the next start's crest start (single-start → the long ~2π−crest arc, unchanged).
        func shoulderFaces(_ z: Double) -> [Shape]? {
            let al = ang(z)
            let crest = segs[crestIndex]
            var faces: [Shape] = []
            for k in 0..<nStart {
                // The groove between start k's crest and start k+1's crest spans the TRAILING segments
                // of start k (crest.b → af 1) and the LEADING segments of start k+1 (af 0 → crest.a),
                // crossing the slot boundary (af 1 of k ≡ af 0 of k+1). Using `start: k+1` (not mod N)
                // gives the correct +2π wrap so the leading segments land in the next slot, for N=1
                // this reduces to the single tooth's groove with the +2π wrap (unchanged behaviour).
                let aEnd = al + angN(k, crest.b.axial)  // end of start k's crest flat
                let aNext = al + angN(k + 1, crest.a.axial)  // start of the next start's crest flat
                // closes the groove mouth
                guard let arc = arcW(rMaj, aNext, aEnd, z) else { return nil }
                var ws: [Wire] = [arc]
                for j in (crestIndex + 1)..<segs.count {  // trailing non-crest segments of start k
                    guard let e = camEdge(segs[j], start: k, z) else { return nil }
                    ws.append(e)
                }
                for j in 0..<crestIndex {  // leading non-crest segments of start k+1
                    guard let e = camEdge(segs[j], start: k + 1, z) else { return nil }
                    ws.append(e)
                }
                guard let f = Wire.join(ws).flatMap({ Shape.face(from: $0, planar: true) }) else {
                    return nil
                }
                faces.append(f)
            }
            return faces
        }
        func cylinderLateral(_ zLo: Double, _ zHi: Double) -> Shape? {
            Shape.faceFromCylinder(
                origin: pt(0, 0, zLo), axis: a, radius: rMaj,
                uRange: 0...twoPi, vRange: 0...(zHi - zLo))
        }

        let bottomEnd = threadLo <= rodLo + 1e-7  // thread runs off the rod's bottom face
        let topEnd = threadHi >= rodHi - 1e-7  // thread runs off the rod's top face
        let fullSolid = bottomEnd && topEnd

        // Sample per PITCH (not per lead): perTurn sections per pitch keeps the ruled:false loft
        // well-conditioned for any start count, sampling per turn (lead/perTurn) under-samples each
        // tooth at N>1 and the loft balloons the crest radially past nominal (#257).
        let dz = p / Double(perTurn)
        let nSec = max(2, Int(ceil((threadHi - threadLo) / dz)))
        var profiles: [Wire] = []
        profiles.reserveCapacity(nSec + 1)
        for i in 0...nSec {
            let z = threadLo + (threadHi - threadLo) * Double(i) / Double(nSec)
            guard let w = camWire(z) else { return nil }
            profiles.append(w)
        }
        guard let skin = Shape.loft(profiles: profiles, solid: fullSolid, ruled: false) else {
            return nil
        }
        if fullSolid { return skin }

        var faces: [Shape] = [skin]
        if bottomEnd {
            guard let cap = planarFace(camWire(threadLo)) else { return nil }
            faces.append(cap)
        } else {
            guard let sh = shoulderFaces(threadLo),
                let lat = cylinderLateral(rodLo, threadLo),
                let disk = planarFace(circleWire(rodLo))
            else { return nil }
            faces.append(contentsOf: sh)
            faces.append(contentsOf: [lat, disk])
        }
        if topEnd {
            guard let cap = planarFace(camWire(threadHi)) else { return nil }
            faces.append(cap)
        } else {
            guard let sh = shoulderFaces(threadHi),
                let lat = cylinderLateral(threadHi, rodHi),
                let disk = planarFace(circleWire(rodHi))
            else { return nil }
            faces.append(contentsOf: sh)
            faces.append(contentsOf: [lat, disk])
        }
        guard let shell = Shape.sew(shapes: faces, tolerance: 1e-6) else { return nil }
        let solid = Shape.solidFromShell(shell) ?? shell
        solid.orientClosedSolid()
        return solid
    }

    /// The boolean cut path behind `threadedShaft` and `threadedHole`.
    ///
    /// `candidateTimeout` bounds, in wall-clock seconds, only the booleans of a candidate that has
    /// another to fall back to (the analytic and smooth cutters). The faceted cutter is the last
    /// one, and its booleans are not bounded: a bound there can only turn a cut that would have
    /// finished into `nil`, and whether it does depends on how busy the machine is, not on the
    /// input (#3687). Internal, not private, so a test can pass a bound that has already passed.
    func applyThreadCut(
        axisOrigin: SIMD3<Double>,
        axisDirection: SIMD3<Double>,
        spec: ThreadSpec,
        length: Double,
        starts: Int,
        runout: RunoutStyle,
        apexSign: Double,
        helixRadius: Double,
        candidateTimeout: Double = Shape.defaultBooleanTimeout
    ) -> Shape? {
        guard starts >= 1, length > 0,
            let spec = spec.applyingCrestClearance(internal: apexSign > 0)
        else { return nil }
        guard let runoutTurns = runoutTaperTurns(runout) else { return nil }
        // An N-start thread advances `lead = N * pitch` per turn (the lead of a multi-start thread
        // is the starts times the pitch, the same relation the direct rod build uses), and its N
        // helices sit 2 pi / N apart about the axis. Each groove keeps the profile's own pitch for
        // its WIDTH; only the helix, and so the turn count, follows the lead. Using `pitch` here
        // built N single-start helices offset by pitch / N, which overlap into one wide groove
        // (#3622).
        let lead = Double(starts) * spec.pitch
        let turns = length / lead
        guard turns > 0 else { return nil }

        guard let axis = normalizedVectorOrNil(axisDirection) else { return nil }
        let radial0 = orthonormalRadial(axis: axis)
        let tangential0 = normalizedVector(crossProduct(axis, radial0))
        let handed: Double = spec.leftHanded ? -1 : 1
        let bleed = max(spec.cutDepth * 0.05, 1e-3)
        // ISO-68 V-groove cutter cross-section (radial depth = cutDepth). #213:
        //   - apex (the deep end of the cut): the flat the thread has at the apex's radius
        //   - outer end (at the blank surface, +bleed): widened by the true 30° flank over the
        //     whole depth. Previously the corner offsets were the crest/root *truncation* flats
        //     (P/16, P/8), which omits the cutDepth·tan(30°) flank term, the flanks came out
        //     ~6.6° (a square groove) instead of 30° (a V).
        // The apex flat depends on which side of the wall is cut (#3620). An external groove is
        // the space between two teeth, so its apex is the thread ROOT (P/4). An internal groove
        // is the tooth a mating bolt would have there, so its apex is the internal root at the
        // major diameter, where the basic profile has a P/8 flat; the P/4 flat belongs to the
        // internal crest at the minor diameter, which is the groove's mouth.
        // (`crestFlat` and `rootFlat` are the ISO-68 P/8 and P/4, which is right here because the
        // analytic helicoid is only attempted for the ISO and Unified forms.)
        let apexHalf = (apexSign > 0 ? spec.crestFlat : spec.rootFlat) / 2
        let outerHalf = apexHalf + (spec.cutDepth + bleed) * tan(spec.halfFlankAngle)
        func phase(_ s: Int) -> Double { 2 * Double.pi * Double(s) / Double(starts) }

        // Two ways to build a thread-start cutter:
        //  (A) SMOOTH analytic helicoid (#187): the four ISO-68 V-corners each trace a BSpline
        //      helix; the cutter is the solid bounded by ruled faces between consecutive
        //      corner-helices. O(1) faces, no faceting, in-envelope. Preferred, but OCCT's
        //      boolean chokes on the tightly-wound cutter of small fine-pitch threads.
        //  (B) Robust screw-motion ruled loft (v1.4.0): faceted but the boolean is well-behaved.
        // Build with (A); validate; fall back to (B) if (A)'s result is not a sound cut.
        let nAnalytic = Int32(min(400, max(64, Int((turns * 24).rounded()))))
        func analyticCutter(_ s: Int) -> Shape? {
            OCCTShapeBuildThreadCutter(
                axisOrigin.x, axisOrigin.y, axisOrigin.z,
                axis.x, axis.y, axis.z, radial0.x, radial0.y, radial0.z,
                lead, turns, apexSign, helixRadius,
                spec.cutDepth, outerHalf, apexHalf, bleed,
                phase(s), handed, nAnalytic
            ).map { Shape(handle: $0) }
        }
        // Faceted fallback density (~20 sections/turn, capped so a long thread's boolean does not
        // slow to a crawl). A ruled loft joins the sections by chords, which sag by
        // `r (1 - cos(pi / n))` for `n` sections a turn, 2.5% of the radius at 14 and 8% at the 7.6
        // a long thread gets from a cap of 220; the cutter shares what is left over (#3621).
        let nScrew = min(300, max(20, Int((turns * 20).rounded())))
        // Smooth internal density (#219): the `ruled:false` loft self-intersects in a degenerate
        // band around ~14 sections/turn (axial step per section ≪ the groove's axial half-width, so
        // consecutive sections overlap many-deep and the BSpline pinches → a no-op boolean → faceted
        // fallback). A denser loft (~24+/turn) conditions cleanly; the volume converges by 24.
        func nSmooth(_ mult: Int) -> Int {
            min(260, max(48, Int((turns * Double(mult)).rounded())))
        }
        func screwLoftCutter(_ s: Int, ruled: Bool, nSections: Int) -> Shape? {
            Shape.screwSweptThreadCutter(
                axisOrigin: axisOrigin, axis: axis,
                radial0: radial0, tangential0: tangential0,
                spec: spec, lead: lead, turns: turns, apexSign: apexSign,
                helixRadius: helixRadius, phase: phase(s),
                handed: handed, nSections: nSections, ruled: ruled,
                rampFraction: runoutTurns * lead / length)
        }

        // Fuse the per-start cutters and subtract from the blank. `timeout` 0 is unbounded.
        func threadResult(timeout: Double, _ cutterFor: (Int) -> Shape?) -> Shape? {
            var cutters: [Shape] = []
            for s in 0..<starts {
                guard let c = cutterFor(s) else { return nil }
                cutters.append(c)
            }
            var combined = cutters[0]
            for c in cutters.dropFirst() {
                guard let f = combined.union(c, timeout: timeout) else { return nil }
                combined = f
            }
            guard let result = self.subtracting(combined, timeout: timeout) else { return nil }
            return (0..<starts).allSatisfy { startIsCut($0, in: result) } ? result : nil
        }

        // The boolean can ignore ONE of N disjoint cutters and still report success: the result is
        // a thread with N - 1 grooves, and `isSoundCut` accepts it because the volume still drops
        // (measured on Tr16x4, two starts: the removed volume was exactly one groove's worth, and
        // `subtracting` that cutter alone left the volume unchanged; recutting it from the grooved
        // blank, and nudging the cutter or the blank, did not help, #3622). So a multi-start
        // thread is checked start by start: a point on that start's helix, at half the groove's
        // depth and at 35% and 65% of the thread's length (clear of both ends), must be void in
        // the result wherever the blank is solid. A candidate with a missing start is rejected,
        // and the next one (smooth loft, then faceted loft) is tried. `.inside` is the only
        // answer taken as proof of a missing groove; a classifier that cannot decide is not read
        // as one, so a start that cannot be probed passes as it did before this check.
        func startIsCut(_ s: Int, in result: Shape) -> Bool {
            guard starts > 1 else { return true }
            let rMid = helixRadius + apexSign * spec.cutDepth / 2
            for f in [0.35, 0.65] {
                let theta = handed * (phase(s) + 2 * Double.pi * turns * f)
                let z = lead * turns * f
                let radius = rMid - spec.taperRatio / 2 * z
                let probe =
                    axisOrigin + z * axis
                    + radius * (cos(theta) * radial0 + sin(theta) * tangential0)
                guard self.classify(point: probe) == .inside else { continue }
                if result.classify(point: probe) == .inside { return false }
            }
            return true
        }

        // A sound thread cut stays within the blank (a cut only removes material) and removes
        // *some* but not *most* of it. These two geometric checks, envelope + volume delta,
        // are the substantive ones; a botched boolean fails one of them (e.g. the tightly-wound
        // M5×0.8 analytic cutter comes back BRepCheck-"valid" yet *adds* volume; a long analytic
        // cutter subtracts to a near-no-op leaving ~full blank volume, both caught here).
        //
        // We deliberately do NOT gate on `r.isValid`. A long faceted screw-loft thread (tens of
        // turns) can trip BRepCheck on a benign facet self-intersection yet remain dimensionally
        // correct and STEP-exportable (#193); gating on validity would reject it and return nil
        // for full-length bolt threads. The smooth analytic path stays valid where it applies; the
        // faceted fallback is allowed to be invalid-but-usable.
        //
        // Envelope is the *optimal* (tight) box, never the default Bnd_Box: the smooth analytic
        // helicoid's default box is its BSpline convex hull, which overshoots the real surface by
        // ~0.1–0.35 mm (control-pole artifact, AddOptimal returns the blank's exact extent).
        //
        // A thread's volume takes seconds to integrate (#3625), so each candidate is judged exactly
        // once, and the blank's box and volume are read once however many candidates there are
        // (#3626).
        lazy var blankBox = self.boundingBoxOptimal(useTriangulation: false)
        lazy var blankVolume = self.volume
        func isSoundCut(_ result: Shape?) -> Bool {
            guard let r = result, let blank = blankBox,
                let cut = r.boundingBoxOptimal(useTriangulation: false)
            else { return false }
            let tol = 1e-2
            guard cut.min.x >= blank.min.x - tol, cut.min.y >= blank.min.y - tol,
                cut.min.z >= blank.min.z - tol, cut.max.x <= blank.max.x + tol,
                cut.max.y <= blank.max.y + tol, cut.max.z <= blank.max.z + tol
            else { return false }
            // No volume to read (an open or inside-out result) is no evidence of a cut, so the
            // candidate is unsound and the next one is tried (#3735). A blank with no volume of its
            // own yields such results only.
            guard let vb = blankVolume, let vt = r.volume else { return false }
            // removed some, not garbage (deep forms remove more)
            return vt < vb * 0.999 && vt > vb * 0.3
        }

        // The analytic (smooth helicoid) bridge cutter is hardcoded to the 60° V, only attempt it
        // for ISO/Unified parallel forms; every other form goes straight to the robust screw loft,
        // which builds its cutter from the form's actual profile (no bridge change).
        // A tapered runout scales the cutter's depth along the helix, which the bridge's fixed-depth
        // helicoid cannot, so it goes to the loft cutter too (#3623).
        let useAnalytic =
            (spec.form == .iso68 || spec.form == .unified) && spec.taperRatio == 0
            && runoutTurns == 0
        let analytic =
            useAnalytic ? threadResult(timeout: candidateTimeout, analyticCutter) : nil
        // Internal threads (apexSign +1) cut into a thick wall, where a SMOOTH (ruled=false) helical
        // cutter subtracts cleanly → a smooth internal thread. The default ~14 sections/turn lands in
        // a degenerate band for fine pitch (the loft pinches → no-op boolean → faceted), so escalate
        // the section density past it and take the first sound cut (#219); any remaining failure (a
        // genuinely awkward composite body) still falls through to the faceted cutter below.
        func smoothInternalCut() -> Shape? {
            guard apexSign > 0 else { return nil }
            for mult in [24, 36] {
                let c = threadResult(timeout: candidateTimeout) {
                    screwLoftCutter($0, ruled: false, nSections: nSmooth(mult))
                }
                if isSoundCut(c) { return c }
            }
            return nil
        }
        // The faceted fallback. An external one is also checked for a covered groove: the volume
        // gate cannot see a skin across the mouth, which leaves the volume right to 0.01%, so
        // `threadGrooveMouthIsOpen` probes the mouth, and a denser cutter is tried once if it is not.
        func facetedCut() -> Shape? {
            for n in [nScrew, min(600, nScrew * 3 / 2)] {
                // Unbounded: nothing comes after this cut (#3687).
                guard
                    let c = threadResult(
                        timeout: 0, { screwLoftCutter($0, ruled: true, nSections: n) }),
                    isSoundCut(c)
                else {
                    return nil
                }
                if Shape.threadGrooveMouthIsOpen(
                    in: c, axisOrigin: axisOrigin, axisDirection: axis, spec: spec,
                    length: length, starts: starts, apexSign: apexSign,
                    helixRadius: helixRadius, nSections: n)
                {
                    return c
                }
            }
            return nil
        }
        // Every one of these returns only a candidate that `isSoundCut` has accepted.
        let candidate =
            isSoundCut(analytic)
            ? analytic
            : smoothInternalCut() ?? facetedCut()
        guard let threaded = candidate else { return nil }

        switch runout {
        case .none, .tapered:
            // A taper is part of the cutter (`screwSweptThreadCutter`), so there is nothing left to do.
            return threaded
        case .filleted(let r):
            // The kernel's own answer: nil when it cannot fillet, or fillets to an invalid solid.
            return threaded.filleted(radius: r)
        }
    }

    /// Whether the groove's mouth is open in an externally threaded `result`: a point just inside
    /// the blank's surface, on the groove's axis half way between two sections of the faceted
    /// cutter, is not material.
    ///
    /// A faceted cutter whose chords dip below the blank surface between sections leaves a skin
    /// across the groove, and a skin removes the same volume as the groove it covers to 0.01%, so
    /// the bounding box and volume checks pass it (#3621). Only `.inside` counts as a skin: a
    /// point the classifier cannot place is not evidence of one. An internal thread has none to
    /// find, its chords sagging into the bore, and answers true.
    ///
    /// - Parameters match the cut: the axis, the spec, the threaded `length`, the `starts`, the
    ///   cutter's `helixRadius` and its `nSections`.
    static func threadGrooveMouthIsOpen(
        in result: Shape, axisOrigin: SIMD3<Double>, axisDirection: SIMD3<Double>,
        spec: ThreadSpec, length: Double, starts: Int, apexSign: Double, helixRadius: Double,
        nSections: Int
    ) -> Bool {
        // The helix advances one lead a turn, `starts` pitches, as the cutter's does (#3622).
        let lead = Double(max(starts, 1)) * spec.pitch
        let turns = length / lead
        // An internal thread, or arguments that describe no cut, answer true: this gate only ever
        // refuses a result, and refusing on bad arguments would reject a cut nothing was wrong with.
        guard apexSign < 0, turns > 0, nSections > 0, starts >= 1,
            let axis = normalizedVectorOrNil(axisDirection)
        else { return true }
        let radial0 = orthonormalRadial(axis: axis)
        let tangential0 = normalizedVector(crossProduct(axis, radial0))
        let handed: Double = spec.leftHanded ? -1 : 1
        let taper = spec.taperRatio / 2
        let inset = 0.1 * spec.cutDepth
        for s in 0..<starts {
            let phase = 2 * Double.pi * Double(s) / Double(starts)
            for fraction in [0.3, 0.5, 0.7] {
                // Half way between two section planes, where the chords sag furthest.
                let f = ((fraction * Double(nSections)).rounded(.down) + 0.5) / Double(nSections)
                let theta = handed * (phase + 2 * Double.pi * turns * f)
                let z = lead * turns * f
                let radius = helixRadius - taper * z - inset
                let radial = cos(theta) * radial0 + sin(theta) * tangential0
                if result.classifyPoint(axisOrigin + z * axis + radius * radial) == .inside {
                    return false
                }
            }
        }
        return true
    }

    /// Screw-motion cutter (the path for internal threads, non-cylinder targets, and any non-60°-V
    /// form): sweep the V-groove cross-section through a pure screw motion (rotate about the axis +
    /// translate along it) and loft the closely-spaced sections.
    ///
    /// Internal cuts (apexSign +1) loft it SMOOTH (`ruled=false`), cutting a smooth helical cutter
    /// into a thick wall is robust, so internal threads come out smooth; external fallbacks
    /// (apexSign −1) loft it faceted, since subtracting a smooth cutter from a thin external
    /// cylinder is the unreliable case (#187/#213).
    ///
    /// For the symmetric trapezoidal forms (ISO/Unified, Whitworth/BSP, ACME, Tr, square) the groove
    /// is a trapezoid from the form's `profile`: its bottom (the thread root) is the root-flat
    /// width, its mouth (at the blank surface) is the inter-crest span (pitch − crest flat), exact
    /// for them. Any other profile (buttress, knuckle, a custom shape) is cut to its own outline,
    /// `ThreadProfile.grooveOutline(internal:)`: the space between two teeth for an external
    /// thread, the tooth itself for an internal one, so flank angles and the rounding of a knuckle
    /// come through (#3624). The external faceted build chords the outline into straight sections
    /// of the loft, so its widths carry the sag of the chord (#3621).
    ///
    /// Returns nil for a profile that is not the symmetric trapezoid and has no single outline,
    /// which is one with more than one groove per pitch on the side being cut (#3669), and when the
    /// loft fails.
    ///
    /// `lead` is the axial advance per turn of the helix (`starts * pitch`); the groove's own width
    /// still comes from `spec.pitch`. The two differ for a multi-start thread, where the N cutters
    /// are this helix rotated by `phase = 2 pi s / N`, which is the same helix shifted by `s * pitch`
    /// along the axis (#3622).
    static func screwSweptThreadCutter(
        axisOrigin: SIMD3<Double>, axis: SIMD3<Double>,
        radial0: SIMD3<Double>, tangential0: SIMD3<Double>,
        spec: ThreadSpec, lead: Double, turns: Double, apexSign: Double, helixRadius: Double,
        phase: Double, handed: Double, nSections: Int, ruled: Bool, rampFraction: Double = 0
    ) -> Shape? {
        let depth = spec.cutDepth
        let bleed = max(depth * 0.05, 1e-3)
        let pitch = spec.pitch
        // Flat widths (mm) from the profile, via the profile's own accessor (#991).
        let rootFlat = spec.profile.flatWidthFraction(atDepth: 1) * pitch
        let crestFlat = spec.profile.flatWidthFraction(atDepth: 0) * pitch
        // The profile is the EXTERNAL tooth. An external groove is the space between two teeth:
        // `rootFlat` wide at its apex (the thread root) and `pitch - crestFlat` wide at its mouth.
        // An internal groove is the tooth itself, so the two flats swap sides: `crestFlat` wide at
        // its apex (the internal root, at the major diameter) and `pitch - rootFlat` at its mouth
        // (the internal crest, at the minor diameter). The two coincide only where the flats are
        // equal (#3620).
        let apexWidth = apexSign > 0 ? crestFlat : rootFlat
        let mouthWidth = apexSign > 0 ? pitch - rootFlat : pitch - crestFlat
        // A pointed apex (a custom profile with no flat there) keeps a 0.0001 mm land, so the
        // section stays a quadrilateral and never has two coincident corners.
        let apexHalf = max(apexWidth / 2, 1e-4)  // half the flat at the groove bottom
        // Half the mouth, at the blank surface.
        let nominalOuterHalf = max(apexHalf + 1e-4, mouthWidth / 2)
        // The mouth corners sit `bleed` beyond the surface, so carry the flanks through to them
        // rather than leave the nominal half-width there: the flank angle is then the profile's
        // own and the groove has the nominal width where it meets the surface (#3620).
        let flankReach = depth > 0 ? (depth + bleed) / depth : 1
        let outerHalf = apexHalf + (nominalOuterHalf - apexHalf) * flankReach
        // A profile that is not a symmetric trapezoid (buttress, knuckle, a custom shape) has a
        // groove the two flats do not describe, so it is cut to the profile's own outline (#3624):
        // the space between two teeth for an external thread, the tooth itself for an internal
        // one. Each corner is an axial offset from the middle of the mouth, in mm, and a depth
        // as a fraction of `cutDepth` (0 at the crest line, 1 at the root line).
        //
        // A profile with more than one groove per pitch has no single outline, and is refused: the
        // two flats would describe one trapezoid of their summed widths where the profile has
        // several grooves (#3669). This is the one place the cut path says so.
        let needsOutline = !spec.profile.isSymmetricTrapezoid
        let outline = needsOutline ? spec.profile.grooveOutline(internal: apexSign > 0) : nil
        if needsOutline && outline == nil { return nil }
        let outlineCorners: [(axial: Double, depth: Double)]? = {
            guard depth > 0, let outline, outline.count >= 3 else { return nil }
            let middle = (outline[0].axial + outline[outline.count - 1].axial) / 2
            var corners = outline.map { (axial: ($0.axial - middle) * pitch, depth: $0.depth) }
            // The outline's two ends lie on the line the groove opens at, the blank's surface.
            let beyond = apexSign > 0 ? 1 + bleed / depth : -bleed / depth
            let last = corners.count - 1
            if apexSign > 0 {
                // An internal cut is a smooth loft whose corners are helices, and a corner on the
                // bore would put a whole helical edge on the surface the boolean cuts. It resolves
                // that unreliably (a no-op subtract at some depths and not at others, #3624), so
                // each end is carried on along its own flank, as the ISO groove's is, to `bleed`
                // past the bore. A flank nearly parallel to the surface would need a long reach,
                // which widens the groove towards its neighbour a pitch away, so the reach is
                // capped at a few hundredths of a pitch and finished with a wall.
                let reach = 0.03 * pitch
                func carried(
                    _ tip: (axial: Double, depth: Double), past next: (axial: Double, depth: Double)
                ) -> [(axial: Double, depth: Double)] {
                    let dx = tip.axial - next.axial
                    let dy = (tip.depth - next.depth) * depth
                    let need = (beyond - tip.depth) * depth
                    guard dy != 0, need / dy > 0 else { return [(tip.axial, beyond)] }
                    var t = need / dy
                    var capped = false
                    if abs(dx) * t > reach {
                        t = reach / abs(dx)
                        capped = true
                    }
                    let end = (axial: tip.axial + t * dx, depth: tip.depth + t * dy / depth)
                    return capped ? [end, (end.axial, beyond)] : [end]
                }
                let head = carried(corners[0], past: corners[1]).reversed()
                let tail = carried(corners[last], past: corners[last - 1])
                corners = Array(head) + Array(corners[1..<last]) + tail
            } else {
                // The faceted external cutter's helical corners are chords that reach the blank
                // only at the section planes, so its mouth stays on the surface and goes on from
                // there to `bleed` past it with straight walls (the skin that leaves is #3621).
                corners.append((axial: corners[last].axial, depth: beyond))
                corners.append((axial: corners[0].axial, depth: beyond))
            }
            // Drop a corner that lies on the straight line between its neighbours: it would only
            // add a loft face.
            var kept: [(axial: Double, depth: Double)] = []
            for (index, corner) in corners.enumerated() {
                guard index > 0, index < corners.count - 1, let previous = kept.last else {
                    kept.append(corner)
                    continue
                }
                let next = corners[index + 1]
                let inX = corner.axial - previous.axial
                let inY = (corner.depth - previous.depth) * depth
                let outX = next.axial - corner.axial
                let outY = (next.depth - corner.depth) * depth
                if abs(inX * outY - inY * outX) < 1e-9, inX * outX + inY * outY > 0 { continue }
                kept.append(corner)
            }
            return kept
        }()
        // Tapered pipe forms (NPT/BSPT): the thread surface lies on a 1:16 cone, so the local
        // radius shrinks by taperRatio/2 per unit of axial length. Parallel forms: taper = 0.
        let taper = spec.taperRatio / 2

        // A ruled loft joins the sections by straight chords, so a corner's helix of radius r
        // becomes a polygon whose chords pass at `r cos(pi / n)` half way between two sections
        // (`n` sections a turn): the groove 2.5% shallow at 14 a turn, 8% at 7.6, and an external
        // mouth that fell short of the blank by more than `bleed` left a skin across the groove
        // (#3621). The apex corners are scaled so the error is shared, `+d` at the section planes
        // and `-d` at mid-chord with `d = (1 - c) / (1 + c)`, `c` the chord factor. An external
        // mouth is scaled by `1 / c` instead, so its chords clear the blank at mid-chord too; an
        // internal mouth is left alone, its chords sag into the bore, where scaling it up would
        // lift it into the wall at the section planes and close the groove off from the bore.
        // The density used here has a floor of 6 a turn: below it the mouth scale runs away (2.0 at
        // 3 a turn), and a loft of fewer chords than that is no helix whatever the corners are
        // scaled to. The 300-section cap bounds the boolean's time, not the geometry's soundness.
        let chord = ruled ? cos(Double.pi / max(6, Double(nSections) / turns)) : 1
        let apexScale = 2 / (1 + chord)
        let mouthScale = apexSign < 0 ? 1 / chord : 1

        var sections: [Wire] = []
        sections.reserveCapacity(nSections + 1)
        for i in 0...nSections {
            let f = Double(i) / Double(nSections)
            let theta = handed * (phase + 2 * Double.pi * turns * f)
            let z = lead * turns * f
            let hr = helixRadius - taper * z
            // Runout (#3623): the apex's depth falls linearly to `runoutFloor` of its full value over
            // the last `rampFraction` of the cutter's length, ending at its far end (f = 1). The
            // ramp is `runoutTurns * lead` long (see `RunoutStyle.tapered`), so it is a fraction of
            // the length however many starts the helix has. The mouth stays at its full width, so
            // the flanks flatten as the groove shallows, as in the direct build.
            let depthHere =
                rampFraction > 0
                ? depth * min(1, max(Shape.runoutFloor, (1 - f) / rampFraction)) : depth
            // apexSign −1 (external): apex inward, mouth bleeds outward past the shaft surface.
            // apexSign +1 (internal): apex outward into the bore wall, mouth bleeds inward.
            let rootR = (hr - apexSign * bleed) * mouthScale
            // The apex moves by at most half the thread depth: on a fine thread of large diameter
            // the radial scale alone would carry an external apex out through the blank's surface.
            let apexR = hr + apexSign * depthHere
            let apexFactor = min(apexScale, 1 + 0.5 * depthHere / abs(apexR))
            let crestR = apexR * apexFactor
            let radial = cos(theta) * radial0 + sin(theta) * tangential0
            let axisPt = axisOrigin + z * axis
            let corners: [SIMD3<Double>]
            if let outline = outlineCorners {
                // External: radius hr at depth 0, hr - cutDepth at depth 1.
                // Internal: radius hr + cutDepth at depth 0, hr at depth 1.
                // A tapered runout shallows the groove (`depthHere`), and the part of the outline
                // carried past the surface keeps its full reach, as the trapezoid's mouth does.
                // The chord scales of the faceted loft apply here as they do to the trapezoid
                // (#3621): a corner at or past the surface takes the mouth's, and one inside the
                // groove takes the apex's in proportion to how far towards the apex it lies.
                corners = outline.map { corner in
                    let inside = min(1, max(0, corner.depth))
                    let r =
                        apexSign > 0
                        ? hr + depthHere * (1 - inside) - depth * (corner.depth - inside)
                        : hr - depthHere * inside - depth * (corner.depth - inside)
                    let towardsApex = apexSign > 0 ? 1 - inside : inside
                    let scale = towardsApex > 0 ? 1 + (apexFactor - 1) * towardsApex : mouthScale
                    return axisPt + r * scale * radial + corner.axial * axis
                }
            } else {
                let p0 = axisPt + rootR * radial - outerHalf * axis  // mouth − (wide, at surface)
                // apex −  (narrow, at depth = root)
                let p1 = axisPt + crestR * radial - apexHalf * axis
                let p2 = axisPt + crestR * radial + apexHalf * axis  // apex +
                let p3 = axisPt + rootR * radial + outerHalf * axis  // mouth +
                corners = [p0, p1, p2, p3]
            }
            guard let w = Wire.polygon3D(corners, closed: true) else { return nil }
            sections.append(w)
        }
        // `ruled: false` lofts a SMOOTH helical cutter (used for internal threads, the caller falls
        // back to a faceted `ruled: true` cutter if the smooth boolean isn't sound).
        return Shape.loft(profiles: sections, solid: true, ruled: ruled)
    }
}
