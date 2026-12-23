---
title: Shape. HLR, Intervals, Mesh Props & Geom Primitives
parent: API Reference
---

# Shape. HLR, Intervals, Mesh Props & Geom Primitives

This page documents the v0.73 / v0.76 batch of `Shape`-adjacent APIs covering hidden-line removal, interval arithmetic, curve/surface/ray intersection, mesh properties, geometric inertia, and the standalone `Geom_*` entity wrappers. See the main **Shape** type page for the primary `Shape` class (constructors, transforms, booleans, etc.).

## Topics

- [v0.73.0: TKHlr, Extended HLR, ReflectLines, TopCnx, Intrv](#v0730-tkhlr--extended-hlr-reflectlines-topcnx-intrv) · [Intrv_Interval (Interval with Tolerances)](#intrv_interval-interval-with-tolerances) · [Intrv_Intervals (Sorted Non-Overlapping Interval Sequence)](#intrv_intervals-sorted-non-overlapping-interval-sequence) · [ShapeRayIntersection (BRepIntCurveSurface_Inter)](#shaperayintersection-brepintcurvesurface_inter) · [ShapeConstruct (Triangulation)](#shapeconstruct-triangulation) · [Surface Extensions (ShapeCustom_Surface periodic + gap)](#surface-extensions-shapecustom_surface-periodic--gap) · [MeshCinert (Linear Mass Properties from Mesh)](#meshcinert-linear-mass-properties-from-mesh) · [MeshProps (Surface/Volume Properties from Mesh)](#meshprops-surfacevolume-properties-from-mesh) · [MeshShapeTool (Static Mesh Utilities)](#meshshapetool-static-mesh-utilities) · [ValidateEdge (BRepLib_ValidateEdge)](#validateedge-breplib_validateedge) · [BiTgte_Blend (Rolling-Ball Blend)](#bitgte_blend-rolling-ball-blend) · [GeomConvert_ApproxCurve/Surface](#geomconvert_approxcurvesurface) · [GCPnts_QuasiUniformAbscissa](#gcpnts_quasiuniformabscissa) · [GCPnts_TangentialDeflection](#gcpnts_tangentialdeflection) · [BRepGProp_Cinert (Curve Inertia per Edge)](#brepgprop_cinert-curve-inertia-per-edge) · [BRepGProp_Sinert (Surface Inertia per Face)](#brepgprop_sinert-surface-inertia-per-face) · [BRepGProp_Vinert (Volume Inertia per Face)](#brepgprop_vinert-volume-inertia-per-face) · [ShapeConstruct_ProjectCurveOnSurface](#shapeconstruct_projectcurveonsurface) · [BRepPreviewAPI_MakeBox](#breppreviewapi_makebox) · [GeomPoint3D (Geom_CartesianPoint)](#geompoint3d-geom_cartesianpoint) · [GeomDirection (Geom_Direction)](#geomdirection-geom_direction) · [GeomVector3D (Geom_VectorWithMagnitude)](#geomvector3d-geom_vectorwithmagnitude) · [Axis1Placement (Geom_Axis1Placement)](#axis1placement-geom_axis1placement)

---

## v0.73.0: TKHlr. Extended HLR, ReflectLines, TopCnx, Intrv

### `HLREdgeCategory`

Fine-grained HLR edge categories for exact and polygon-based hidden line removal.

```swift
public enum HLREdgeCategory: Int32, Sendable {
    case visibleSharp = 0
    case visibleSmooth = 1
    case visibleSewn = 2
    case visibleOutline = 3
    case visibleIso = 4
    case visibleOutline3d = 5
    case hiddenSharp = 6
    case hiddenSmooth = 7
    case hiddenSewn = 8
    case hiddenOutline = 9
    case hiddenIso = 10
}
```

Used with `hlrEdges(direction:category:nbIso:)` and `hlrPolyEdges(direction:category:deflection:)` to select which edge class to extract. `.visibleIso`, `.hiddenIso`, and `.visibleOutline3d` are available for exact HLR only, and `.visibleIso`/`.hiddenIso` additionally need a non-zero `nbIso` (default `10`) to return anything (#1500).

| Case | Edge class |
|---|---|
| `.visibleSharp` | Visible C0-continuity (sharp) edges. |
| `.visibleSmooth` | Visible G1-continuity (smooth) edges. |
| `.visibleSewn` | Visible CN-continuity (sewn) edges. |
| `.visibleOutline` | Visible silhouette/outline edges. |
| `.visibleIso` | Visible isoparameter lines (exact HLR only). |
| `.visibleOutline3d` | Visible outline edges in 3D (exact HLR only). |
| `.hiddenSharp` | Hidden C0-continuity (sharp) edges. |
| `.hiddenSmooth` | Hidden G1-continuity (smooth) edges. |
| `.hiddenSewn` | Hidden CN-continuity (sewn) edges. |
| `.hiddenOutline` | Hidden silhouette/outline edges. |
| `.hiddenIso` | Hidden isoparameter lines (exact HLR only). |

#### `HLREdgeCategory.hiddenIso`

---

### `HLREdgeType`

HLR result edge type for the generic `CompoundOfEdges` and `ReflectLines` APIs.

```swift
public enum HLREdgeType: Int32, Sendable {
    case undefined = 0
    case isoLine = 1
    case outLine = 2
    case rg1Line = 3
    case rgNLine = 4
    case sharp = 5
}
```

Used with `hlrCompoundOfEdges(direction:edgeType:visible:in3d:nbIso:)` and the `reflectLinesFiltered` family. Case meanings, from `HLRBRep_TypeOfResultingEdge`:

---

#### `HLREdgeType.isoLine`

An isoparametric line.

#### `HLREdgeType.outLine`

An outline (silhouette) edge.

#### `HLREdgeType.rg1Line`

A smooth edge of G1 continuity between two surfaces.

#### `HLREdgeType.rgNLine`

A sewn edge of CN continuity on one surface.

#### `HLREdgeType.sharp`

A sharp edge, of C0 continuity.

---

### `hlrEdges(direction:category:nbIso:)`

Extracts edges by fine-grained category using exact HLR (hidden line removal).

```swift
public func hlrEdges(direction: SIMD3<Double>, category: HLREdgeCategory, nbIso: Int = 10) -> Shape?
```

- **Parameters:**
  - `direction`: view direction vector.
  - `category`: which class of edges to extract.
  - `nbIso`: number of isoparametric lines `HLRBRep_Algo` computes per face. Only consulted for
    `.visibleIso`/`.hiddenIso`; OCCT gates isoline computation entirely on this count, so `0`
    means those two categories always return `nil` (#1500). Default `10`.
- **Returns:** Compound of extracted edges, or `nil` if none exist for that category.
- **OCCT:** `HLRBRep_Algo` / `HLRBRep_HLRToShape` via `OCCTHLRGetEdgesByCategory`.
- **Example:**
  ```swift
  if let edges = shape.hlrEdges(direction: SIMD3(0, 0, -1), category: .visibleSharp) {
      // edges is a compound of visible sharp edges in the -Z view
  }
  if let iso = shape.hlrEdges(direction: SIMD3(1, 0, 0), category: .visibleIso) {
      // iso is a compound of visible isoparameter lines, 10 per face by default
  }
  ```

---

### `hlrPolyEdges(direction:category:deflection:)`

Extracts edges by fine-grained category using fast polygon-based (poly) HLR.

```swift
public func hlrPolyEdges(direction: SIMD3<Double>, category: HLREdgeCategory,
                         deflection: Double = 0.1) -> Shape?
```

Poly HLR projects the shape's triangulation rather than its exact geometry, making it dramatically faster on curved solids (e.g. ~48× on an analytic helicoid). Prefer this for 2D drawings of threaded or curved parts. `.visibleIso`, `.hiddenIso`, and `.visibleOutline3d` are not available for poly HLR.

- **Parameters:**
  - `direction`: view direction vector.
  - `category`: edge class to extract.
  - `deflection`: linear mesh deflection (mm) for the internal triangulation. Smaller = finer drawing; larger = coarser and faster. Default `0.1`. Meshing is incremental: existing finer triangulations are not coarsened.
- **Returns:** Compound of extracted edges, or `nil` if none exist.
- **OCCT:** `HLRBRep_PolyAlgo` / `HLRBRep_PolyHLRToShape` via `OCCTHLRPolyGetEdgesByCategory`.
- **Example:**
  ```swift
  if let vis = shape.hlrPolyEdges(direction: SIMD3(0, 0, -1),
                                   category: .visibleSharp, deflection: 0.05) {
      // vis contains visible sharp edges, finely meshed
  }
  ```

---

### `hlrCompoundOfEdges(direction:edgeType:visible:in3d:nbIso:)`

Extracts a compound of edges using the generic `CompoundOfEdges` API from exact HLR.

```swift
public func hlrCompoundOfEdges(direction: SIMD3<Double>, edgeType: HLREdgeType,
                                visible: Bool, in3d: Bool, nbIso: Int = 10) -> Shape?
```

- **Parameters:**
  - `direction`: view direction vector.
  - `edgeType`: edge type filter (`HLREdgeType`).
  - `visible`: `true` for visible edges, `false` for hidden.
  - `in3d`: `true` to return 3D edges; `false` for projected 2D edges.
  - `nbIso`: number of isoparametric lines `HLRBRep_Algo` computes per face. Only consulted when
    `edgeType` is `.isoLine`; OCCT gates isoline computation entirely on this count, so `0` means
    `.isoLine` always returns `nil` (#1500). Default `10`.
- **Returns:** Compound of matching edges, or `nil` on failure.
- **OCCT:** `HLRBRep_HLRToShape::CompoundOfEdges` via `OCCTHLRCompoundOfEdges`.
- **Example:**
  ```swift
  if let outlines = shape.hlrCompoundOfEdges(direction: SIMD3(0, 0, -1),
                                              edgeType: .outLine, visible: true, in3d: true) {
      // outlines contains the visible silhouette edges in 3D
  }
  if let isoLines = shape.hlrCompoundOfEdges(direction: SIMD3(1, 0, 0),
                                              edgeType: .isoLine, visible: true, in3d: true) {
      // isoLines contains the visible isoparameter lines, 10 per face by default
  }
  ```

---

### `reflectLines(normal:viewPoint:up:)`

Computes reflect (silhouette) lines on a shape for a given view.

```swift
public func reflectLines(normal: SIMD3<Double>, viewPoint: SIMD3<Double>,
                         up: SIMD3<Double>) -> Shape?
```

- **Parameters:**
  - `normal`: view plane normal direction.
  - `viewPoint`: eye/target position.
  - `up`: up direction for the view frame.
- **Returns:** Compound of reflect line edges in 3D, or `nil` on failure.
- **OCCT:** `HLRAppli_ReflectLines` via `OCCTHLRReflectLines`.
- **Example:**
  ```swift
  if let silhouette = shape.reflectLines(normal: SIMD3(0, 0, 1),
                                          viewPoint: SIMD3(0, 0, 100),
                                          up: SIMD3(0, 1, 0)) {
      // silhouette is a compound of outline curves
  }
  ```

---

### `reflectLinesFiltered(normal:viewPoint:up:edgeType:visible:in3d:)`

Computes reflect lines and filters the result by edge type and visibility.

```swift
public func reflectLinesFiltered(normal: SIMD3<Double>, viewPoint: SIMD3<Double>,
                                  up: SIMD3<Double>, edgeType: HLREdgeType,
                                  visible: Bool, in3d: Bool) -> Shape?
```

- **Parameters:**
  - `normal`: view plane normal direction.
  - `viewPoint`: eye/target position.
  - `up`: up direction.
  - `edgeType`: edge type to extract.
  - `visible`: `true` for visible, `false` for hidden.
  - `in3d`: `true` for 3D edges, `false` for projected.
- **Returns:** Filtered compound of reflect line edges, or `nil` on failure.
- **OCCT:** `HLRAppli_ReflectLines` / `CompoundOfEdges` via `OCCTHLRReflectLinesFiltered`.

---

### `EdgeFaceTransitionResult`

Result of an edge-face transition computation.

```swift
public struct EdgeFaceTransitionResult: Sendable {
    public let transition: Int           // TopAbs_Orientation: 0=FORWARD, 1=REVERSED, 2=INTERNAL, 3=EXTERNAL
    public let boundaryTransition: Int   // TopAbs_Orientation for boundary
}
```

| Field | Meaning |
|---|---|
| `transition` | Cumulated `TopAbs_Orientation` code (0=FORWARD, 1=REVERSED, 2=INTERNAL, 3=EXTERNAL) across all supplied faces. |
| `boundaryTransition` | Cumulated `TopAbs_Orientation` code for the boundary transition across all supplied faces. |

#### `Shape.EdgeFaceTransitionResult.boundaryTransition`

---

### `FaceInterference`

Face interference description passed to `edgeFaceTransition(edgeTangent:edgeNormal:edgeCurvature:faces:)`.

```swift
public struct FaceInterference: Sendable {
    public let tangent: SIMD3<Double>
    public let normal: SIMD3<Double>
    public let curvature: Double
    public let orientation: Int32        // TopAbs_Orientation
    public let transition: Int32         // TopAbs_Orientation
    public let boundaryTransition: Int32 // TopAbs_Orientation
    public let tolerance: Double

    public init(tangent: SIMD3<Double>, normal: SIMD3<Double>, curvature: Double,
                orientation: Int32, transition: Int32, boundaryTransition: Int32,
                tolerance: Double)
}
```

| Field | Meaning |
|---|---|
| `transition` | `TopAbs_Orientation` code for how the edge crosses this face at the interference point. |
| `boundaryTransition` | `TopAbs_Orientation` code for how the edge crosses this face's boundary. |
| `tolerance` | Geometric tolerance for this face's contribution to the interference test. |

#### `Shape.FaceInterference.tolerance`

---

### `Shape.edgeFaceTransition(edgeTangent:edgeNormal:edgeCurvature:faces:)`

Computes the cumulated edge-face transition orientation for multiple face interferences on an edge.

```swift
public static func edgeFaceTransition(edgeTangent: SIMD3<Double>,
                                      edgeNormal: SIMD3<Double>,
                                      edgeCurvature: Double,
                                      faces: [FaceInterference]) -> EdgeFaceTransitionResult
```

- **Parameters:**
  - `edgeTangent`: edge tangent direction.
  - `edgeNormal`: edge normal direction (use `.zero` for linear edges).
  - `edgeCurvature`: edge curvature (0 for linear edges).
  - `faces`: array of `FaceInterference` descriptors.
- **Returns:** `EdgeFaceTransitionResult` with cumulated `transition` and `boundaryTransition` orientations.
- **OCCT:** `TopCnx_EdgeFaceTransition` via `OCCTTopCnxEdgeFaceTransition`.

---

## Intrv_Interval (Interval with Tolerances)

### `Interval`

A real interval `[start, end]` with optional per-endpoint tolerances, wrapping `Intrv_Interval`.

```swift
public final class Interval: @unchecked Sendable
```

---

### `Interval.init(start:end:tolStart:tolEnd:)`

Creates an interval with bounds and optional tolerances.

```swift
public init(start: Double, end: Double, tolStart: Float = 0, tolEnd: Float = 0)
```

- **Parameters:** `start`, lower bound; `end`, upper bound; `tolStart`, tolerance at start; `tolEnd`, tolerance at end.
- **OCCT:** `Intrv_Interval(start, end, tolStart, tolEnd)` via `OCCTIntrvIntervalCreate`.
- **Example:**
  ```swift
  let iv = Interval(start: 0.0, end: 1.0, tolStart: 1e-6, tolEnd: 1e-6)
  ```

---

### `Interval.Bounds`

The bounds and tolerances of an interval.

```swift
public struct Bounds: Sendable {
    public let start: Double
    public let end: Double
    public let tolStart: Float
    public let tolEnd: Float
}
```

---

#### `Interval.Bounds.end`

The interval's end parameter.

#### `Interval.Bounds.tolStart`

Tolerance at the start parameter.

#### `Interval.Bounds.tolEnd`

Tolerance at the end parameter.

---

### `bounds`

Gets the interval bounds and tolerances.

```swift
public var bounds: Bounds { get }
```

- **Returns:** `Bounds` struct with `start`, `end`, `tolStart`, `tolEnd`.
- **OCCT:** `Intrv_Interval::Start`, `End`, `TolStart`, `TolEnd` via `OCCTIntrvIntervalBounds`.

---

### `isProbablyEmpty`

Whether the interval is probably empty.

```swift
public var isProbablyEmpty: Bool { get }
```

- **Returns:** `true` if `start + tolStart > end - tolEnd`.
- **OCCT:** `Intrv_Interval::IsProbablyEmpty` via `OCCTIntrvIntervalIsProbablyEmpty`.

---

### `position(relativeTo:)`

Position of this interval relative to another.

```swift
public func position(relativeTo other: Interval) -> Int
```

- **Parameters:** `other`, the reference interval.
- **Returns:** `Intrv_Position` enum raw value (0 = Before … 12 = After).
- **OCCT:** `Intrv_Interval::Position` via `OCCTIntrvIntervalPosition`.

---

### `isBefore(_:)`

Whether this interval is entirely before another.

```swift
public func isBefore(_ other: Interval) -> Bool
```

- **OCCT:** `Intrv_Interval::IsBefore` via `OCCTIntrvIntervalIsBefore`.

---

### `isAfter(_:)`

Whether this interval is entirely after another.

```swift
public func isAfter(_ other: Interval) -> Bool
```

- **OCCT:** `Intrv_Interval::IsAfter` via `OCCTIntrvIntervalIsAfter`.

---

### `isInside(_:)`

Whether this interval is entirely inside another.

```swift
public func isInside(_ other: Interval) -> Bool
```

- **OCCT:** `Intrv_Interval::IsInside` via `OCCTIntrvIntervalIsInside`.

---

### `isEnclosing(_:)`

Whether this interval entirely encloses another.

```swift
public func isEnclosing(_ other: Interval) -> Bool
```

- **OCCT:** `Intrv_Interval::IsEnclosing` via `OCCTIntrvIntervalIsEnclosing`.

---

### `isSimilar(to:)`

Whether this interval has the same bounds as another (within tolerances).

```swift
public func isSimilar(to other: Interval) -> Bool
```

- **OCCT:** `Intrv_Interval::IsSimilar` via `OCCTIntrvIntervalIsSimilar`.

---

### `setStart(_:tolerance:)`

Sets the start bound.

```swift
public func setStart(_ start: Double, tolerance: Float = 0)
```

- **Parameters:** `start`, new start value; `tolerance`, new start tolerance.
- **OCCT:** `Intrv_Interval::SetStart` via `OCCTIntrvIntervalSetStart`.

---

### `setEnd(_:tolerance:)`

Sets the end bound.

```swift
public func setEnd(_ end: Double, tolerance: Float = 0)
```

- **Parameters:** `end`, new end value; `tolerance`, new end tolerance.
- **OCCT:** `Intrv_Interval::SetEnd` via `OCCTIntrvIntervalSetEnd`.

---

### `fuseAtStart(_:tolerance:)`

Extends the start bound outward (union at start).

```swift
public func fuseAtStart(_ start: Double, tolerance: Float = 0)
```

- **Parameters:** `start`, new start bound (must be ≤ current start to extend); `tolerance`, new tolerance.
- **OCCT:** `Intrv_Interval::FuseAtStart` via `OCCTIntrvIntervalFuseAtStart`.

---

### `fuseAtEnd(_:tolerance:)`

Extends the end bound outward (union at end).

```swift
public func fuseAtEnd(_ end: Double, tolerance: Float = 0)
```

- **OCCT:** `Intrv_Interval::FuseAtEnd` via `OCCTIntrvIntervalFuseAtEnd`.

---

### `cutAtStart(_:tolerance:)`

Trims the start bound inward.

```swift
public func cutAtStart(_ start: Double, tolerance: Float = 0)
```

- **OCCT:** `Intrv_Interval::CutAtStart` via `OCCTIntrvIntervalCutAtStart`.

---

### `cutAtEnd(_:tolerance:)`

Trims the end bound inward.

```swift
public func cutAtEnd(_ end: Double, tolerance: Float = 0)
```

- **OCCT:** `Intrv_Interval::CutAtEnd` via `OCCTIntrvIntervalCutAtEnd`.

---

## Intrv_Intervals (Sorted Non-Overlapping Interval Sequence)

### `IntervalSet`

A sorted sequence of non-overlapping `Intrv_Interval` objects supporting set-theoretic operations.

```swift
public final class IntervalSet: @unchecked Sendable
```

| Member | Kind | Meaning |
|---|---|---|
| `handle` | public stored property | The opaque `OCCTIntrvIntervalsRef` this wrapper owns; released in `deinit`. |

#### `IntervalSet.handle`

---

### `IntervalSet.init(start:end:)`

Creates an interval set containing a single interval.

```swift
public init(start: Double, end: Double)
```

- **OCCT:** `Intrv_Intervals(Intrv_Interval)` via `OCCTIntrvIntervalsCreate`.
- **Example:**
  ```swift
  let set = IntervalSet(start: 0.0, end: 10.0)
  ```

---

### `IntervalSet.init()`

Creates an empty interval set.

```swift
public init()
```

- **OCCT:** `Intrv_Intervals()` via `OCCTIntrvIntervalsCreateEmpty`.

---

### `count`

Number of non-overlapping intervals in the set.

```swift
public var count: Int { get }
```

- **OCCT:** `Intrv_Intervals::NbIntervals` via `OCCTIntrvIntervalsCount`.

---

### `bounds(at:)`

Gets the bounds of the interval at a zero-based index.

```swift
public func bounds(at index: Int) -> Interval.Bounds
```

- **Parameters:** `index`, zero-based interval index (internally maps to 1-based OCCT indexing).
- **Returns:** `Interval.Bounds` for that interval.
- **OCCT:** `Intrv_Intervals::Value` via `OCCTIntrvIntervalsValue`.

---

### `unite(start:end:)`

Adds an interval to the set (union).

```swift
public func unite(start: Double, end: Double)
```

- **OCCT:** `Intrv_Intervals::Unite` via `OCCTIntrvIntervalsUnite`.
- **Example:**
  ```swift
  let set = IntervalSet(start: 0.0, end: 5.0)
  set.unite(start: 7.0, end: 10.0)
  // set now has two intervals: [0,5] and [7,10]
  ```

---

### `subtract(start:end:)`

Subtracts an interval from the set.

```swift
public func subtract(start: Double, end: Double)
```

- **OCCT:** `Intrv_Intervals::Subtract` via `OCCTIntrvIntervalsSubtract`.

---

### `intersect(start:end:)`

Intersects the set with an interval, keeping only the overlap.

```swift
public func intersect(start: Double, end: Double)
```

- **OCCT:** `Intrv_Intervals::Intersect` via `OCCTIntrvIntervalsIntersect`.

---

### `xUnite(start:end:)`

Applies exclusive union (symmetric difference) with an interval.

```swift
public func xUnite(start: Double, end: Double)
```

- **OCCT:** `Intrv_Intervals::XUnite` via `OCCTIntrvIntervalsXUnite`.

---

## ShapeRayIntersection (BRepIntCurveSurface_Inter)

### `ShapeRayIntersection`

Iterator over line/curve–shape intersection results, wrapping `BRepIntCurveSurface_Inter`.

```swift
public final class ShapeRayIntersection: @unchecked Sendable
```

- **Note:** A separate, richer sibling of `Shape.curveShapeIntersect(origin:direction:)`
  (`LocOpe_CurveShapeIntersector`, parameters only), added independently, twelve releases later,
  without either being made aware of the other. Use this type for the 3D hit point, the face
  struck, or curve (not just line) input; use `curveShapeIntersect` for a one-shot line query that
  only needs parameters, or for the `gp_Circ`-axis input `LocOpe_CurveShapeIntersector` supports
  that this type does not (#852).

---

### `ShapeRayIntersection.Hit`

A single intersection hit between the line/curve and a face.

```swift
public struct Hit {
    public let x: Double, y: Double, z: Double  // 3D intersection point
    public let u: Double, v: Double              // UV parameters on face surface
    public let w: Double                         // parameter on the curve/line
}
```

---

| Field | Meaning |
|---|---|
| `x`, `y`, `z` | The 3D intersection point. |
| `u`, `v` | UV parameters of that point on the intersected face's surface. |
| `w` | Parameter of that point along the intersecting line or curve. |

---

### `ShapeRayIntersection.init?(shape:originX:originY:originZ:dirX:dirY:dirZ:tolerance:)`

Creates an intersection of a line with a shape.

```swift
public init?(shape: Shape, originX: Double, originY: Double, originZ: Double,
             dirX: Double, dirY: Double, dirZ: Double, tolerance: Double = 1e-6)
```

- **Parameters:** `shape`, target B-Rep shape; `originX/Y/Z`, ray origin; `dirX/Y/Z`, ray direction; `tolerance`, intersection tolerance.
- **Returns:** `nil` if initialisation fails.
- **OCCT:** `BRepIntCurveSurface_Inter::Init(shape, gp_Lin)` via `OCCTCurveSurfaceInterCreateLine`.
- **Example:**
  ```swift
  if let inter = ShapeRayIntersection(shape: box,
                                       originX: 0, originY: 0, originZ: -10,
                                       dirX: 0, dirY: 0, dirZ: 1) {
      let hits = inter.allHits()
  }
  ```

---

### `ShapeRayIntersection.init?(shape:curve:tolerance:)`

Creates an intersection of a `Curve3D` with a shape.

```swift
public init?(shape: Shape, curve: Curve3D, tolerance: Double = 1e-6)
```

- **Parameters:** `shape`, target shape; `curve`, 3D curve; `tolerance`, intersection tolerance.
- **Returns:** `nil` if initialisation fails.
- **OCCT:** `BRepIntCurveSurface_Inter::Init(shape, curve)` via `OCCTCurveSurfaceInterCreateCurve`.

---

### `hasMore`

Whether more intersection results are available for iteration.

```swift
public var hasMore: Bool { get }
```

- **OCCT:** `BRepIntCurveSurface_Inter::More` via `OCCTCurveSurfaceInterMore`.

---

### `next()`

Advances to the next intersection result.

```swift
public func next()
```

- **OCCT:** `BRepIntCurveSurface_Inter::Next` via `OCCTCurveSurfaceInterNext`.

---

### `currentHit`

Returns the current intersection hit data.

```swift
public var currentHit: Hit { get }
```

- **Returns:** `Hit` with 3D point, UV face parameters, and curve parameter `w`.
- **OCCT:** `BRepIntCurveSurface_Inter::Pnt`, `UParameter`, `VParameter`, `WParameter` via `OCCTCurveSurfaceInterHit`.

---

### `currentFace`

Returns the face at the current intersection.

```swift
public var currentFace: Face? { get }
```

- **Returns:** The `Face` that was hit, or `nil` on failure.
- **OCCT:** `BRepIntCurveSurface_Inter::Face` via `OCCTCurveSurfaceInterFace`.

---

### `allHits()`

Collects all intersection hits by draining the iterator.

```swift
public func allHits() -> [Hit]
```

- **Returns:** Array of all `Hit` values (may be empty if no intersections).
- **Note:** Calling this exhausts the iterator, `hasMore` will be `false` afterward.
- **Example:**
  ```swift
  if let inter = ShapeRayIntersection(shape: shape,
                                       originX: 0, originY: 0, originZ: 50,
                                       dirX: 0, dirY: 0, dirZ: -1) {
      for hit in inter.allHits() {
          print("hit at z=\(hit.z), u=\(hit.u), v=\(hit.v)")
      }
  }
  ```

---

## ShapeConstruct (Triangulation)

### `Shape.triangulationFromPoints(_:)`

Creates a triangulated face from a flat list of 3D points.

```swift
public static func triangulationFromPoints(_ points: [(Double, Double, Double)]) -> Shape?
```

- **Parameters:** `points`, ordered list of 3D coordinate triples.
- **Returns:** A triangulated `Shape` (face), or `nil` on failure.
- **OCCT:** `ShapeConstruct_MakeTriangulation` via `OCCTShapeConstructTriangulationFromPoints`.
- **Example:**
  ```swift
  let pts = [(0.0, 0.0, 0.0), (1.0, 0.0, 0.0), (0.5, 1.0, 0.0)]
  if let tri = Shape.triangulationFromPoints(pts) {
      // tri is a triangulated face
  }
  ```

---

### `Shape.triangulationFromWire(_:)`

Creates a triangulated face from a planar wire.

```swift
public static func triangulationFromWire(_ wire: Wire) -> Shape?
```

- **Parameters:** `wire`, a closed planar wire to triangulate.
- **Returns:** A triangulated `Shape`, or `nil` on failure.
- **OCCT:** `ShapeConstruct_MakeTriangulation` via `OCCTShapeConstructTriangulationFromWire`.
- **Example:**
  ```swift
  if let rect = Wire.rectangle(width: 10, height: 5),
     let tri = Shape.triangulationFromWire(rect) {
      // tri is a mesh of the rectangle
  }
  ```

---

## Surface Extensions (ShapeCustom_Surface periodic + gap)

### `Surface.convertToPeriodic()`

Converts a surface to periodic form.

```swift
public func convertToPeriodic() -> Surface?
```

- **Returns:** The periodified surface, or `nil` if the surface is already periodic or cannot be converted.
- **OCCT:** `ShapeCustom_Surface::ConvertToPeriodic` via `OCCTSurfaceConvertToPeriodic`.
- **Note:** This is a pure knot rearrangement (OCCT reinterprets an already-closed clamped
  B-spline as periodic by reusing its own poles); it has no deviation from the original to
  measure, so there is no accompanying gap accessor. See `conversionGap` below (#1510).
- **Example:**
  ```swift
  if let periodic = surface.convertToPeriodic() {
      print(periodic.isUPeriodic)  // true for converted cylinder/cone
  }
  ```

---

### `conversionGap` (deprecated)

**Deprecated, always returns -1.0. Do not use.** OCCT's `ShapeCustom_Surface::Gap()` reports the
deviation from the *last call to `ConvertToAnalytical`*, per its own header doc, never
`ConvertToPeriodic`, which never writes it at all: `ConvertToPeriodic` is a pure knot
rearrangement with no deviation to compute. This accessor used to run an unrelated, throwaway
`ConvertToAnalytical(1e-3)` recognition pass just to read *its* gap, which could be nonzero even
when that recognition failed outright, and was identical whether or not `convertToPeriodic()` had
ever been called. Kept only so existing callers keep compiling. See
[`Scripts/repro/1510-surface-conversion-gap/`](https://github.com/SecondMouseAU/OCCTSwift/tree/main/Scripts/repro/1510-surface-conversion-gap)
for the direct-sampling confirmation that a real measurement here would be uninformative (the
converted surface is geometrically identical to the original within its own domain, in every case
tried).

```swift
public var conversionGap: Double { get }
```

- **Returns:** Always `-1.0`.
- **OCCT:** `ShapeCustom_Surface::Gap` via `OCCTSurfaceConversionGap`, deprecated.

---

## MeshCinert (Linear Mass Properties from Mesh)

### `MeshCinertResult`

Result of linear mass property computation from polygon points.

`centerOfMass` is `nil` when `mass` is 0, which covers a polygon of fewer than two points and one
whose points are all coincident. The three separate `centerX`/`centerY`/`centerZ` fields it replaced
could not express "no centroid", and reported (0,0,0) instead (#609).

```swift
public struct MeshCinertResult {
    public let mass: Double
    public let centerOfMass: SIMD3<Double>?
}
```

---

### `Edge.meshPolygonPoints()`

Prepares polygon points from a meshed edge for use with `meshCinertCompute(points:)`.

```swift
public func meshPolygonPoints() -> [(Double, Double, Double)]
```

- **Returns:** Array of 3D coordinate triples from the edge's mesh polygon (up to 1000 points).
- **OCCT:** `BRepGProp_MeshCinert::PreparePolygon` via `OCCTMeshCinertPreparePolygon`.
- **Example:**
  ```swift
  let pts = someEdge.meshPolygonPoints()
  let props = meshCinertCompute(points: pts)
  ```

---

### `meshCinertCompute(points:)`

Computes linear mass properties (mass and centre of mass) from polygon point coordinates.

```swift
public func meshCinertCompute(points: [(Double, Double, Double)]) -> MeshCinertResult
```

This is a free function (not a method). Feed it the output of `Edge.meshPolygonPoints()`.

- **Parameters:** `points`, array of 3D coordinate triples.
- **Returns:** `MeshCinertResult` with `mass` (total arc length) and centre coordinates.
- **OCCT:** `BRepGProp_MeshCinert::Perform` via `OCCTMeshCinertCompute`.

---

## MeshProps (Surface/Volume Properties from Mesh)

### `MeshPropsType`

Selects the type of mesh property to compute.

```swift
public enum MeshPropsType {
    case volume
    case surface
}
```

---

### `MeshPropsResult`

Result of mesh property computation.

```swift
public struct MeshPropsResult {
    public let mass: Double
    public let centerOfMass: SIMD3<Double>?
}
```

`mass` is surface area when `type == .surface`, or enclosed volume when `type == .volume`.

`centerOfMass` is `nil` when `mass` is 0, which covers both an untriangulated face and a volume
contribution that cancels. The mass itself stays non-optional because a zero contribution is a real
answer for a caller summing over a shell (#609).

---

### `Face.meshProps(type:)`

Computes mesh surface or volume properties for a triangulated face.

```swift
public func meshProps(type: MeshPropsType) -> MeshPropsResult
```

- **Parameters:** `type`, `.surface` for area and centroid, `.volume` for enclosed volume and centroid.
- **Returns:** `MeshPropsResult` with mass and centre of mass.
- **OCCT:** `BRepGProp_MeshProps` (Sinert/Vinert path) via `OCCTMeshPropsCompute`.
- **Example:**
  ```swift
  let result = triangulatedFace.meshProps(type: .surface)
  print("area =", result.mass)
  ```

---

## MeshShapeTool (Static Mesh Utilities)

### `Face.maxMeshTolerance`

Maximum tolerance of edges and vertices on this face.

```swift
public var maxMeshTolerance: Double { get }
```

- **Returns:** Maximum tolerance in model units.
- **OCCT:** `BRepMesh_ShapeTool::MaxFaceTolerance` via `OCCTMeshShapeToolMaxFaceTolerance`.

---

### `Face.uvPoints(edge:)`

Gets the UV parameter points of an edge on this face.

```swift
public func uvPoints(edge: Edge) -> (u1: Double, v1: Double, u2: Double, v2: Double)?
```

- **Parameters:** `edge`, an edge that lies on this face.
- **Returns:** Tuple of UV parameters at each end of the edge, or `nil` if the edge is not on this face.
- **OCCT:** `BRepMesh_ShapeTool::UVPoints` via `OCCTMeshShapeToolUVPoints`.
- **Example:**
  ```swift
  if let uv = face.uvPoints(edge: edge) {
      print("start UV: (\(uv.u1), \(uv.v1))")
  }
  ```

---

### `Shape.meshMaxDimension`

Maximum dimension of this shape's bounding box (useful for mesh sizing heuristics).

```swift
public var meshMaxDimension: Double { get }
```

- **Returns:** The largest of the bounding box width, height, and depth.
- **OCCT:** `BRepMesh_ShapeTool::BoxMaxDimension` via `OCCTMeshShapeToolBoxMaxDimension`.

---

## ValidateEdge (BRepLib_ValidateEdge)

### `ValidateEdgeResult`

Result of 3D curve vs curve-on-surface consistency check.

```swift
public struct ValidateEdgeResult {
    public let isDone: Bool
    public let isWithinTolerance: Bool
    public let maxDistance: Double
    public let tolerance: Double
}
```

| Field | Meaning |
|---|---|
| `isWithinTolerance` | `true` if the maximum deviation between the 3D curve and the curve-on-surface is within `tolerance`. |
| `maxDistance` | Maximum measured deviation between the 3D curve and the curve-on-surface. |
| `tolerance` | The tolerance value the check was run against. |

#### `ValidateEdgeResult.tolerance`

---

### `Edge.validate(on:tolerance:)`

Validates edge geometry against a face (3D curve vs curve-on-surface consistency).

```swift
public func validate(on face: Face, tolerance: Double = 1e-3) -> ValidateEdgeResult
```

- **Parameters:** `face`, the face containing this edge's pcurve; `tolerance`, acceptable maximum deviation.
- **Returns:** `ValidateEdgeResult` with `isDone`, `isWithinTolerance`, `maxDistance`, and the tested `tolerance`.
- **OCCT:** `BRepLib_ValidateEdge` via `OCCTValidateEdge`.
- **Example:**
  ```swift
  let result = edge.validate(on: face)
  if !result.isWithinTolerance {
      print("max deviation:", result.maxDistance)
  }
  ```

---

## BiTgte_Blend (Rolling-Ball Blend)

### `Shape.biTgteBlend(edgeIndices:radius:tolerance:nubs:)`

Creates a rolling-ball blend on specified edges using `BiTgte_Blend`.

```swift
public func biTgteBlend(edgeIndices: [Int], radius: Double, tolerance: Double = 1e-3,
                        nubs: Bool = false) -> Shape?
```

`BiTgte_Blend` is an alternative blend algorithm that can handle configurations where `BRepFilletAPI_MakeFillet` fails.

- **Parameters:**
  - `edgeIndices`: zero-based indices into `edges()`, the same enumeration `edge(at:)` and
    `Edge.index` use, so a geometrically selected edge feeds straight in.
  - `radius`: blend radius. Its sign is OCCT's choice of the side the ball rolls on: positive rounds
    a concave edge and leaves a convex one as it is, negative does the reverse. 0, NaN and the
    infinities answer `nil` (#3613).
  - `tolerance`: geometric tolerance.
  - `nubs`: if `true`, outputs NUBS (Non-Uniform B-Spline) surfaces; if `false`, outputs NURBS.
- **Returns:** Blended shape, or `nil` if blending fails, including when any index names no edge,
  which refuses the whole request rather than blending the rest (#568).
- **The named edges are where the ball starts, not the set of edges rounded (#3674).**
  `BiTgte_Blend` carries the ball on across the faces it meets. Measured: one edge of a box with a
  negative radius rounds all twelve edges and eight corners (26 faces), and one floor or wall edge of
  a square pocket with a positive radius rounds the whole pocket. OCCT limits the roll with stopping
  faces (`SetStoppingFace`), which this method does not take; on a box, stopping at every face away
  from the edge leaves a shell with free edges. Use `filleted(edges:radius:)` to round only the named
  edges. The result is a shell, and it may have free edges.
- **OCCT:** `BiTgte_Blend::Perform` via `OCCTBiTgteBlend`.
- **Changed in #613:** the indices addressed a `TopExp_Explorer` walk, one entry per topology
  *occurrence* (24 on a 12-edge box), not `edges()`. Measured on an L-bracket, no index reached the
  concave edge at all. An index naming no edge was also silently dropped.
- **Example:**
  ```swift
  // Blend the edges you selected, by index, not by position in a walk
  let seams = part.edges { $0.length > 20 }
  if let blended = part.biTgteBlend(edgeIndices: seams.map(\.index), radius: 2.0) {
      // blended has rounded seams
  }
  ```

---

## GeomConvert_ApproxCurve/Surface

`ApproxContinuity` was one of several copies of the same continuity-floor vocabulary, deprecated in
#398 as a typealias of [`ParametricContinuity`](Shape-Healing.md#parametriccontinuity)
(`.c0` ... `.c3`, no raw value moved), and removed at v2.0.0 (#784). Use `ParametricContinuity`
directly.

---

### `ApproxCurveResult`

Result of curve approximation including the output curve, error, and status.

```swift
public struct ApproxCurveResult {
    public let curve: Curve3D?
    public let maxError: Double
    public let isDone: Bool
    public let hasResult: Bool
}
```

---

### `Curve3D.approxWithDetails(tolerance:continuity:maxSegments:maxDegree:)`

Approximates a 3D curve as a BSpline with detailed result information.

```swift
public func approxWithDetails(tolerance: Double, continuity: ParametricContinuity = .c2,
                               maxSegments: Int = 100, maxDegree: Int = 8) -> ApproxCurveResult
```

- **Parameters:**
  - `tolerance`: maximum approximation deviation.
  - `continuity`: desired continuity of the output BSpline.
  - `maxSegments`: maximum number of BSpline segments.
  - `maxDegree`: maximum polynomial degree.
- **Returns:** `ApproxCurveResult` with the output `Curve3D` (or `nil`), `maxError`, and status flags.
- **OCCT:** `GeomConvert_ApproxCurve` via `OCCTGeomConvertApproxCurve`.
- **Example:**
  ```swift
  let result = curve.approxWithDetails(tolerance: 0.01, continuity: .c2)
  if result.isDone, let bsp = result.curve {
      print("max error:", result.maxError)
  }
  ```

---

### `ApproxSurfaceResult`

Result of surface approximation including the output surface, error, and status.

```swift
public struct ApproxSurfaceResult {
    public let surface: Surface?
    public let maxError: Double
    public let isDone: Bool
    public let hasResult: Bool
}
```

---

### `Surface.approxWithDetails(tolerance:uContinuity:vContinuity:maxDegree:maxSegments:)`

Approximates a surface as a BSpline with detailed result information.

```swift
public func approxWithDetails(tolerance: Double, uContinuity: ParametricContinuity = .c2,
                               vContinuity: ParametricContinuity = .c2,
                               maxDegree: Int = 8, maxSegments: Int = 100) -> ApproxSurfaceResult
```

- **Parameters:**
  - `tolerance`: maximum approximation deviation.
  - `uContinuity`: desired continuity in U direction.
  - `vContinuity`: desired continuity in V direction.
  - `maxDegree`: maximum polynomial degree.
  - `maxSegments`: maximum number of BSpline segments.
- **Returns:** `ApproxSurfaceResult` with the output `Surface` (or `nil`), `maxError`, and status flags.
- **OCCT:** `GeomConvert_ApproxSurface` via `OCCTGeomConvertApproxSurface`.
- **Note:** Prefer `Surface.approximated(tolerance:continuity:maxSegments:maxDegree:)` for simpler use; use this variant when you need the error and status separately. Both continuity defaults are C2, matching `Surface.approximated`; before #491 they were C1 here, so the two no-continuity-argument calls fitted to different smoothness and returned different surfaces.
- **Example:**
  ```swift
  let result = surface.approxWithDetails(tolerance: 0.001)
  if result.isDone, let bsp = result.surface {
      print("max error:", result.maxError)
  }
  ```

---

## GCPnts_QuasiUniformAbscissa

### `Edge.quasiUniformParameters(count:)`

Computes a quasi-uniform parameter distribution along an edge.

```swift
public func quasiUniformParameters(count: Int) -> [Double]
```

The returned parameters are distributed so that the chord lengths between consecutive curve points are approximately equal. The first is always the start of the edge and the last is always its end.

- **Parameters:** `count`, the desired number of parameter values. Must be at least 2; below that the result is empty (#501).
- **Returns:** Array of curve parameters of length ≤ `count`.
- **OCCT:** `GCPnts_QuasiUniformAbscissa` via `OCCTGCPntsQuasiUniform`. It can compute one point beyond the request on a poorly-conditioned curve; the surplus is dropped and the edge's end parameter kept. Before #501 the surplus was dropped along with the end parameter, so the distribution stopped short of the edge.
- **Curve3D equivalent:** `Curve3D.quasiUniformParameters(count:)`, which goes through `OCCTCurve3DQuasiUniformAbscissa`. A second Curve3D-based bridge function, `OCCTGCPntsQuasiUniformCurve`, duplicated it from v0.75 with no caller and was removed in #501.
- **Example:**
  ```swift
  let params = edge.quasiUniformParameters(count: 20)
  // params has ~20 evenly-spaced (by chord) parameter values
  ```

---

## GCPnts_TangentialDeflection

### `TangentialDeflectionPoint`

A sampled point from tangential deflection discretisation.

```swift
public struct TangentialDeflectionPoint {
    public let parameter: Double
    public let x: Double, y: Double, z: Double
}
```

---

### `Edge.tangentialDeflectionPoints(angularDeflection:curvatureDeflection:minPoints:)`

Samples an edge using combined angular and chordal deflection criteria.

```swift
public func tangentialDeflectionPoints(angularDeflection: Double = 0.1,
                                       curvatureDeflection: Double = 0.1,
                                       minPoints: Int = 2) -> [TangentialDeflectionPoint]
```

This is the standard adaptive sampling algorithm used by OCCT's meshing pipeline; it produces denser samples where curvature is high.

- **Parameters:**
  - `angularDeflection`: maximum angular deviation between consecutive tangents (radians).
  - `curvatureDeflection`: maximum chordal deviation (model units).
  - `minPoints`: minimum number of sample points (must be ≥ 2).
- **Returns:** Array of `TangentialDeflectionPoint` values (up to 10000).
- **OCCT:** `GCPnts_TangentialDeflection` via `OCCTGCPntsTangentialDeflection`.
- **Example:**
  ```swift
  let pts = edge.tangentialDeflectionPoints(angularDeflection: 0.05,
                                             curvatureDeflection: 0.1)
  for pt in pts {
      print("t=\(pt.parameter): (\(pt.x), \(pt.y), \(pt.z))")
  }
  ```

---

## BRepGProp_Cinert (Curve Inertia per Edge)

### `CurveInertia`

Curve linear inertia properties (arc length and centre of mass).

```swift
public struct CurveInertia {
    public let length: Double
    public let centerOfMass: SIMD3<Double>?
}
```

---

### `Edge.curveInertia`

Computes linear inertia (arc length and centre of mass) for this edge.

```swift
public var curveInertia: CurveInertia { get }
```

- **Returns:** `CurveInertia` with `length` and an optional `centerOfMass`, which is `nil` when the
  length is 0 and there is no centroid to report (#609).
- **OCCT:** `BRepGProp_Cinert` via `OCCTBRepGPropCinert`.
- **Example:**
  ```swift
  let inertia = edge.curveInertia
  print("length:", inertia.length)
  print("center:", inertia.centerOfMass as Any)
  ```

---

## BRepGProp_Sinert (Surface Inertia per Face)

### `FaceSurfaceInertia`

Face surface inertia properties (area and centre of mass).

```swift
public struct FaceSurfaceInertia {
    public let area: Double
    public let centerOfMass: SIMD3<Double>?
    public let epsilon: Double
}
```

`epsilon` is the integration error bound; it is `0` for the non-adaptive overload.

---

### `Face.surfaceInertia`

Computes surface inertia (area and centre of mass) for this face.

```swift
public var surfaceInertia: FaceSurfaceInertia { get }
```

- **Returns:** `FaceSurfaceInertia` with `area` and an optional centre of mass (`epsilon` = 0). The
  centre is `nil` when the area is 0 (#609).
- **OCCT:** `BRepGProp_Sinert` via `OCCTBRepGPropSinert`.
- **Example:**
  ```swift
  let inertia = face.surfaceInertia
  print("area:", inertia.area)
  ```

Both overloads integrate over the face's own `BRepGProp_Domain`, so the wires trim the result: one
20 x 20 face of a plate with a radius-3 hole measures 371.7256661176920, not the untrimmed patch's
400, and agrees with `Face.area(tolerance:)` to double-precision noise. Until #2204 neither overload
built that domain, and this one integrated the untrimmed patch while the adaptive one below
integrated nothing at all.

---

### `Face.surfaceInertia(epsilon:)`

Computes surface inertia using adaptive numerical integration to the given error bound.

```swift
public func surfaceInertia(epsilon: Double) -> FaceSurfaceInertia
```

- **Parameters:** `epsilon`, target integration error bound.
- **Returns:** `FaceSurfaceInertia` with `area`, an optional centre of mass, and the actual
  `epsilon` achieved.
- **OCCT:** `BRepGProp_Sinert` adaptive overload via `OCCTBRepGPropSinertAdaptive`.
- **Example:**
  ```swift
  let face = Shape.sphere(radius: 10)!.faces()[0]
  let inertia = face.surfaceInertia(epsilon: 1e-6)
  inertia.area      // 1256.6370614359173, which is 4 * pi * 10 * 10
  inertia.epsilon   // the error the integration actually reached, here about 4e-16
  ```

---

## BRepGProp_Vinert (Volume Inertia per Face)

### `FaceVolumeInertia`

Face volume inertia contribution.

`volume` stays non-optional because a zero contribution is a real, useful answer: this is the
divergence-theorem decomposition, so a face whose plane contains the reference point contributes
exactly nothing and a caller summing over a shell needs that 0. `centerOfMass` is `nil` there,
because a zero contribution has no centroid and the (0,0,0) reported before #609 was the framework's
location seed.

```swift
public struct FaceVolumeInertia {
    public let volume: Double
    public let centerOfMass: SIMD3<Double>?
}
```

---

### `Face.volumeInertia`

Computes the volume inertia contribution from this face (relative to the origin).

```swift
public var volumeInertia: FaceVolumeInertia { get }
```

- **Returns:** `FaceVolumeInertia` with signed `volume` and an optional centre of mass.
- **OCCT:** `BRepGProp_Vinert` via `OCCTBRepGPropVinert`.
- **Measured against the origin, and only the sum is origin-independent.** The value is the signed
  volume swept between the face and `(0, 0, 0)`, signed by the face's own orientation, so a
  `REVERSED` face (a hole's wall) subtracts. Move the shape and a single face's number changes; the
  sum over a closed shape's faces does not, and equals `Shape.volume`.
- **The trimmed region, not the natural UV patch (#2806).** `OCCTBRepGPropVinert` passed no
  `BRepGProp_Domain`, which took `BRepGProp_Gauss`'s no-domain overload and integrated the surface
  over its own UV bounds, so a face with a hole reported the unholed patch. It now loads the domain
  whenever the face has wires, which is what `BRepGProp::volumePropertiesFaces`
  (`BRepGProp.cxx:355-390`) does for every `BRepGProp::VolumeProperties` call.
- **Orientation is handled one level down.** `BRepGProp_Face::Load` records
  `mySReverse = (F.Orientation() == TopAbs_REVERSED)` and reverses the normal it integrates
  (`BRepGProp_Face.cxx:196`, `:206`), and `BRepGProp_Domain::Init` takes `F.Oriented(TopAbs_FORWARD)`
  itself (`BRepGProp_Domain.lxx:41`), so the boundary does not depend on the sense. OCCT's loop adds
  one shape-level rule this per-face property cannot: it integrates only a `FORWARD` or `REVERSED`
  face and skips an `INTERNAL` or `EXTERNAL` one. Summing over a shape that carries such a face
  gives more than `Shape.volume`.
- **Example:**
  ```swift
  let box = Shape.box(width: 10, height: 10, depth: 10)!
  box.faces().reduce(0) { $0 + $1.volumeInertia.volume }   // 1000, summed per face

  // A trimmed face contributes its trimmed region: this plate's two 20 x 20 caps carry a
  // radius-3 hole, and the hole's wall is a face whose contribution is negative.
  let plate = Shape.box(width: 20, height: 20, depth: 2)!
  let drill = Shape.cylinder(radius: 3, height: 10)!.translated(by: SIMD3(0, 0, -5))!
  let holed = plate.subtracting(drill)!
  holed.faces().reduce(0) { $0 + $1.volumeInertia.volume }   // 743.4513322353836
  holed.volume                                              // 743.4513322353836, the same
  ```

---

### `Face.volumeInertia(planeNormal:planeDistance:)`

Computes volume inertia with respect to a reference plane.

```swift
public func volumeInertia(planeNormal: SIMD3<Double>, planeDistance: Double = 0) -> FaceVolumeInertia
```

- **Parameters:**
  - `planeNormal`: normal of the reference plane.
  - `planeDistance`: offset of the plane from the origin along `planeNormal`, so the plane is
    `planeNormal . X == planeDistance`. An ordinary geometric offset: a face lying in that plane
    contributes 0 (#2873, measured).
- **Returns:** a `FaceVolumeInertia` whose `volume` is the signed volume of the column between this
  face and the reference plane, and whose `centerOfMass` is that column's centroid. `centerOfMass` is
  `nil` exactly when `volume` is 0, which is a real answer for a face parallel to `planeNormal`.
  `FaceVolumeInertia` carries no inertia matrix, so nothing here reports one.
- **OCCT:** `BRepGProp_Vinert(face, gp_Pln)` via `OCCTBRepGPropVinertPlane`.
- **What one face's number means, and the two identities that make it checkable.** The integrand is
  `(planeNormal . faceNormal) * d1 * dS` with `d1` affine in the point and gradient `planeNormal`
  (`BRepGProp_Gauss.cxx:340-348`), so a single face's value is a column volume and means nothing on
  its own, exactly as for `Face.volumeInertia`. Over a closed shape, and for **any** plane:
  - the per-face sum of `volume` is `Shape.volume`. The plane moves how the total is split between
    the faces, not the total.
  - the mass-weighted sum of `centerOfMass` is the solid's first moment, so dividing by `Shape.volume`
    gives `Shape.centerOfMass`.

  Both are asserted in `Tests/OCCTAnalysisTests/BRepGProp/BRepGPropVinertTests.swift` against
  `BRepGProp::VolumeProperties`, which shares no code with this path, on a fixture translated off the
  origin so the second is not a comparison against `(0, 0, 0)`. For a **planar** face there is also a
  closed form, `(planeNormal . faceNormal) * area * (planeNormal . areaCentroid - planeDistance)`, so
  `volume` is affine in `planeDistance` with slope minus the face's signed projected area, and it is
  0 when the plane passes through the face's own area centroid.
- **It returned a fabricated 0 on every kernel before `v4.0.0-kernel.3` (#2827).** OCCT computed the
  by-plane mass and discarded it: `BRepGProp_Gauss::convert` kept the value only when its
  `theIsByPoint` flag was set (`BRepGProp_Gauss.cxx:494-528`), and every by-plane path, all four
  `BRepGProp_Vinert::Perform` overloads and both `BRepGProp_Gauss::Compute` branches, reached it with
  that flag clear. The same `else` also set the centre of mass to `(0, 0, 0)`, which
  `FaceVolumeInertia` reports as `nil`, so neither field was a measurement. Carried patch
  `Scripts/patches/0043-BRepGProp_Gauss-keeps-the-by-plane-mass-2827.patch` drops the condition and is
  pinned from `v4.0.0-kernel.3`; a consumer pinning an older asset still gets the zero. The wasm
  kernel is one repin behind, acknowledged in `Scripts/wasm-kernel-pin.txt`.
- **How the expected value was established**, since OCCT has no caller of this path to copy
  (`BRepGProp.cxx:311` is its only `BRepGProp_Vinert` call site and passes a point): from the
  integrand outwards, then measured against two independent constructions.
  `BRepGProp::VolumePropertiesGK(S, Props, thePln, ...)` goes through `BRepGProp_VinertGK` and
  `math_KronrodSingleIntegration`, a separate integrator, and reports `999.9999999999999`,
  `743.4513322353838` and `785.3981633974456` over a cube, a holed plate and a cylinder; the patched
  by-plane sums are `1000`, `743.4513322353836` and `785.3981633974481` against by-point sums of
  `999.9999999999998`, `743.4513322353837` and `785.3981633974482`. `Scripts/repro/2827/probe.mm` is
  the measurement and `Scripts/repro/2827/patched-kernel-transcript.txt` the transcript, and the
  patch is recorded in
  [`okf/references/carried-occt-patches.md`](../../okf/references/carried-occt-patches.md).
- **And once it was a measurement, it was about the wrong plane (#2873), until `v4.0.0-kernel.4`.**
  The kernel's by-plane integrand consumes `theCoeff[0..3]` as the plane
  `planeNormal . X = theCoeff[3]` and **subtracts** that fourth entry (`BRepGProp_Gauss.cxx:343`, and
  `BRepGProp_UFunction.cxx:99` for the Kronrod path). The conversion that fills it from a `gp_Pln`
  fed in `gp_Pln::Coefficients`' `d`, which belongs to the `planeNormal . X + d = 0` form
  (`BRepGProp_Vinert.cxx:279`, `BRepGProp_VinertGK.cxx:219` and `:244`), so the offset arrived
  inverted and the value was measured about the plane mirrored through the origin. Carried patch
  `0048` corrects the conversion at all five sites and is pinned from `v4.0.0-kernel.4`. This bridge
  function used to build the mirrored plane to compensate, and no longer does (#3015), so
  `planeDistance` is an ordinary geometric offset. Measured before the bridge was changed, in
  `Scripts/repro/2873/probe.mm` and `Scripts/repro/2873/transcript.txt`: on a cap at z = 2 the
  as-passed weights were 2, 3, -98, 7 for planes at z = 0, 1, -100, 5 where the geometric distances
  are 2, 1, 102, -3, both of OCCT's by-plane implementations printed the same numbers, and
  `SetLocation` moved none of them. `BRepGPropVinertTests`' two sign assertions fail if the mirror is
  ever put back.
- **Example:**
  ```swift
  let holed = Shape.box(width: 20, height: 20, depth: 2)!
      .subtracting(Shape.cylinder(radius: 3, height: 10)!.translated(by: SIMD3(0, 0, -5))!)!
  let n = SIMD3(0.0, 0.0, 1.0)

  // The per-face sum is the volume, whichever plane it is measured against.
  holed.faces().reduce(0) { $0 + $1.volumeInertia(planeNormal: n).volume }
  holed.faces().reduce(0) { $0 + $1.volumeInertia(planeNormal: n, planeDistance: -100).volume }
  holed.volume   // all three agree: 743.4513322353836

  // One face is a column: this plate's caps are 1 from the origin, so with the plane through the
  // origin each contributes its own area.
  let topCap = holed.faces().first {
      $0.area() > 300 && ($0.surfaceInertia.centerOfMass?.z ?? 0) > 0
  }!
  topCap.volumeInertia(planeNormal: n).volume   // 371.7256661176918, and .area() is the same

  // The offset is geometric: no column to the plane the cap lies in, twice the column to the
  // plane 2 below it.
  topCap.volumeInertia(planeNormal: n, planeDistance: 1).volume    // 0
  topCap.volumeInertia(planeNormal: n, planeDistance: -1).volume   // 743.4513322353836
  ```

---

## ShapeConstruct_ProjectCurveOnSurface

### `Curve3D.projectOnSurface(_:firstParam:lastParam:precision:)`

Projects a 3D curve onto a surface, returning a 2D (UV) curve.

```swift
public func projectOnSurface(_ surface: Surface, firstParam: Double? = nil,
                              lastParam: Double? = nil, precision: Double = 1e-6) -> Curve2D?
```

- **Parameters:**
  - `surface`: target surface.
  - `firstParam`: start of the curve parameter range (default: `domain.lowerBound`).
  - `lastParam`: end of the curve parameter range (default: `domain.upperBound`).
  - `precision`: projection tolerance.
- **Returns:** A `Curve2D` in UV parameter space of the surface, or `nil` if projection fails.
- **OCCT:** `ShapeConstruct_ProjectCurveOnSurface::Perform` via `OCCTProjectCurveOnSurface`.
- **Example:**
  ```swift
  if let pcurve = curve3D.projectOnSurface(surface, precision: 1e-6) {
      // pcurve is the 2D UV representation of curve3D on surface
  }
  ```

---

## BRepPreviewAPI_MakeBox

### `Shape.previewBox(width:height:depth:)`

Creates a preview box shape that handles degenerate dimensions gracefully.

```swift
public static func previewBox(width: Double, height: Double, depth: Double) -> Shape?
```

Unlike `Shape.box(width:height:depth:)`, this factory accepts degenerate inputs and returns the appropriate lower-dimensional shape: a box for fully 3D dimensions, a face for one zero dimension, an edge for two zero dimensions, or a vertex for all-zero dimensions.

- **Parameters:** `width`, X dimension; `height`, Y dimension; `depth`, Z dimension.
- **Returns:** A `Shape` (solid, face, edge, or vertex), or `nil` on failure.
- **OCCT:** `BRepPreviewAPI_MakeBox` via `OCCTPreviewBox`.
- **Example:**
  ```swift
  // Returns a Face (sheet) when depth is 0
  if let sheet = Shape.previewBox(width: 10, height: 5, depth: 0) {
      print(sheet.shapeType)  // .face
  }
  ```

---

## GeomPoint3D (Geom_CartesianPoint)

### `GeomPoint3D`

A Handle-managed 3D geometric point, wrapping `Geom_CartesianPoint`.

```swift
public final class GeomPoint3D: @unchecked Sendable
```

Useful when you need OCCT's geometry-level point entity (rather than a raw `SIMD3<Double>`) for operations that take `Handle(Geom_Point)` arguments.

| Member | Kind | Meaning |
|---|---|---|
| `handle` | public stored property | The opaque `OCCTGeomPoint3DRef` this wrapper owns; released in `deinit`. Public (unlike most wrapper handles) so other bridge-adjacent APIs can pass it through directly. |

#### `GeomPoint3D.handle`

---

### `GeomPoint3D.init(x:y:z:)`

Creates a geometric point at the given coordinates.

```swift
public init(x: Double, y: Double, z: Double)
```

- **OCCT:** `Geom_CartesianPoint(x, y, z)` via `OCCTGeomPoint3DCreate`.

---

### `GeomPoint3D.init(simd:)`

Creates a geometric point from a `SIMD3<Double>`.

```swift
public init(simd: SIMD3<Double>)
```

---

### `x`, `y`, `z`

The Cartesian coordinates of this point.

```swift
public var x: Double { get }
public var y: Double { get }
public var z: Double { get }
```

- **OCCT:** `Geom_CartesianPoint::X`, `Y`, `Z`.

---

#### `GeomPoint3D.z`

---

### `coordinates`

The coordinates as a `SIMD3<Double>`.

```swift
public var coordinates: SIMD3<Double> { get }
```

---

### `setCoordinates(x:y:z:)`

Sets the point coordinates.

```swift
public func setCoordinates(x: Double, y: Double, z: Double)
```

- **OCCT:** `Geom_CartesianPoint::SetCoord` via `OCCTGeomPoint3DSetCoord`.

---

### `distance(to:)`

Returns the Euclidean distance to another geometric point.

```swift
public func distance(to other: GeomPoint3D) -> Double
```

- **OCCT:** `Geom_Point::Distance` via `OCCTGeomPoint3DDistance`.
- **Example:**
  ```swift
  let a = GeomPoint3D(x: 0, y: 0, z: 0)
  let b = GeomPoint3D(x: 3, y: 4, z: 0)
  print(a.distance(to: b))  // 5.0
  ```

---

### `squareDistance(to:)`

Returns the squared Euclidean distance to another geometric point.

```swift
public func squareDistance(to other: GeomPoint3D) -> Double
```

- **OCCT:** `Geom_Point::SquareDistance` via `OCCTGeomPoint3DSquareDistance`.

---

### `translate(dx:dy:dz:)`

Translates this point in place.

```swift
public func translate(dx: Double, dy: Double, dz: Double)
```

- **OCCT:** `Geom_CartesianPoint::Translate(gp_Vec)` via `OCCTGeomPoint3DTranslate`.

---

## GeomDirection (Geom_Direction)

### `GeomDirection`

A Handle-managed 3D unit vector (always normalised), wrapping `Geom_Direction`.

```swift
public final class GeomDirection: @unchecked Sendable
```

The input vector is automatically normalised on construction. Use this when downstream OCCT APIs require a `Handle(Geom_Direction)`.

---

### `GeomDirection.init(x:y:z:)`

Creates a unit direction from component values. The vector is normalised automatically.

```swift
public init?(x: Double, y: Double, z: Double)
```

- **Returns:** `nil` for a vector that cannot be normalised: a squared magnitude at or below
  `gp::Resolution()` squared, or a component OCCT counts as infinite (`|x| >= 1e100`, which
  includes `NaN` and IEEE infinity). A direction has no meaning for such an input, and the
  refusal, plus both thresholds, is what OCCT's own `StepToGeom::MakeDirection` does with it.
  Before #2331 this initialiser could not fail and returned a direction whose coordinates were
  all `NaN`, because `Geom_Direction`'s zero-length check is compiled out of the shipped Release
  kernel.
- **OCCT:** `Geom_Direction(x, y, z)` via `OCCTGeomDirectionCreate`.
- **Example:**
  ```swift
  let up = GeomDirection(x: 0, y: 0, z: 1)
  let none = GeomDirection(x: 0, y: 0, z: 0)  // nil
  print(up?.coordinates as Any, none as Any)
  ```

---

### `GeomDirection.init(simd:)`

Creates a unit direction from a `SIMD3<Double>`.

```swift
public init?(simd: SIMD3<Double>)
```

- **Returns:** `nil` on the same inputs as `init(x:y:z:)`.

---

### `coordinates`

The unit vector as a `SIMD3<Double>`.

```swift
public var coordinates: SIMD3<Double> { get }
```

- **OCCT:** `Geom_Direction::X`, `Y`, `Z` via `OCCTGeomDirectionCoords`.

---

### `setCoordinates(x:y:z:)`

Sets the direction; the new vector is automatically normalised.

```swift
@discardableResult
public func setCoordinates(x: Double, y: Double, z: Double) -> Bool
```

- **Returns:** `false`, leaving the direction unchanged, for the inputs `init(x:y:z:)` refuses.
  Before #2331 it returned nothing and overwrote the direction with `NaN` coordinates.
- **OCCT:** `Geom_Direction::SetCoord` via `OCCTGeomDirectionSetCoord`.

---

### `crossed(with:)`

Returns the cross product with another direction.

```swift
public func crossed(with other: GeomDirection) -> GeomDirection?
```

- **Returns:** A new `GeomDirection` perpendicular to both, or `nil` if the vectors are parallel (cross product is zero). Before #2331 a parallel pair returned a non-`nil` direction whose coordinates were all `NaN`: `Geom_Direction::Cross`'s zero-norm check is compiled out of the shipped kernel just as its constructor's is, so the bridge now takes the `gp_Dir` cross product, whose identical check is inline and therefore kept.
- **OCCT:** `Geom_Direction::Cross` via `OCCTGeomDirectionCrossed`.
- **Example:**
  ```swift
  if let x = GeomDirection(x: 1, y: 0, z: 0),
      let y = GeomDirection(x: 0, y: 1, z: 0) {
      if let z = x.crossed(with: y) {
          print(z.coordinates)  // SIMD3(0, 0, 1)
      }
      print(x.crossed(with: x) == nil)  // true, parallel
  }
  ```

---

## GeomVector3D (Geom_VectorWithMagnitude)

### `GeomVector3D`

A Handle-managed 3D vector with arbitrary magnitude, wrapping `Geom_VectorWithMagnitude`. Unlike `GeomDirection`, the vector may have any non-negative length including zero.

```swift
public final class GeomVector3D: @unchecked Sendable
```

| Member | Kind | Meaning |
|---|---|---|
| `handle` | public stored property | The opaque `OCCTGeomVector3DRef` this wrapper owns; released in `deinit`. |

#### `GeomVector3D.handle`

---

### `GeomVector3D.init(x:y:z:)`

Creates a vector from component values.

```swift
public init(x: Double, y: Double, z: Double)
```

- **OCCT:** `Geom_VectorWithMagnitude(x, y, z)` via `OCCTGeomVector3DCreate`.

---

### `GeomVector3D.init(simd:)`

Creates a vector from a `SIMD3<Double>`.

```swift
public init(simd: SIMD3<Double>)
```

---

### `GeomVector3D.init(from:to:)`

Creates a vector from point `p1` to point `p2`.

```swift
public init(from p1: SIMD3<Double>, to p2: SIMD3<Double>)
```

- **OCCT:** `Geom_VectorWithMagnitude(p1, p2)` via `OCCTGeomVector3DFromPoints`.
- **Example:**
  ```swift
  let v = GeomVector3D(from: SIMD3(0, 0, 0), to: SIMD3(3, 4, 0))
  print(v.magnitude)  // 5.0
  ```

---

### `coordinates`

The vector components as a `SIMD3<Double>`.

```swift
public var coordinates: SIMD3<Double> { get }
```

- **OCCT:** `Geom_Vector::Vec`, read as `gp_Vec` components, via `OCCTGeomVector3DCoords`.

---

### `magnitude`

The Euclidean length of this vector.

```swift
public var magnitude: Double { get }
```

- **OCCT:** `Geom_Vector::Magnitude` via `OCCTGeomVector3DMagnitude`.

---

### `dot(_:)`

Dot product with another vector.

```swift
public func dot(_ other: GeomVector3D) -> Double
```

- **OCCT:** `Geom_Vector::Dot` via `OCCTGeomVector3DDot`.

---

### `added(_:)`

Returns the sum of this vector and another.

```swift
public func added(_ other: GeomVector3D) -> GeomVector3D
```

- **OCCT:** `Geom_VectorWithMagnitude::Added` via `OCCTGeomVector3DAdded`.

---

### `multiplied(by:)`

Returns this vector scaled by a scalar.

```swift
public func multiplied(by scalar: Double) -> GeomVector3D
```

- **OCCT:** `Geom_VectorWithMagnitude::Multiplied` via `OCCTGeomVector3DMultiplied`.

---

### `normalized()`

Returns a normalised copy of this vector.

```swift
public func normalized() -> GeomVector3D?
```

- **Returns:** Unit vector in the same direction, or `nil` if `magnitude` is near zero.
- **OCCT:** `Geom_VectorWithMagnitude::Normalized` via `OCCTGeomVector3DNormalized`.
- **Example:**
  ```swift
  let v = GeomVector3D(x: 3, y: 4, z: 0)
  if let u = v.normalized() {
      print(u.magnitude)  // ~1.0
  }
  ```

---

### `crossed(_:)`

Returns the cross product with another vector.

```swift
public func crossed(_ other: GeomVector3D) -> GeomVector3D
```

- **Returns:** A new `GeomVector3D` perpendicular to both inputs.
- **OCCT:** `Geom_VectorWithMagnitude::Crossed` via `OCCTGeomVector3DCrossed`.

---

## Axis1Placement (Geom_Axis1Placement)

### `Axis1Placement`

A Handle-managed 3D axis (origin point + direction), wrapping `Geom_Axis1Placement`. Used as a placement entity for geometry operations that require an `Axis1`.

```swift
public final class Axis1Placement: @unchecked Sendable
```

---

### `Axis1Placement.init(origin:direction:)`

Creates an axis placement from an origin point and a direction vector.

```swift
public init(origin: SIMD3<Double>, direction: SIMD3<Double>)
```

- **Parameters:** `origin`, the axis origin point; `direction`, the axis direction (normalised internally).
- **OCCT:** `Geom_Axis1Placement(gp_Pnt, gp_Dir)` via `OCCTAxis1PlacementCreate`.
- **Example:**
  ```swift
  let axis = Axis1Placement(origin: .zero, direction: SIMD3(0, 0, 1))
  ```

---

### `location`

The origin point of the axis.

```swift
public var location: SIMD3<Double> { get }
```

- **OCCT:** `Geom_Axis1Placement::Location` via `OCCTAxis1PlacementLocation`.

---

### `direction`

The unit direction of the axis.

```swift
public var direction: SIMD3<Double> { get }
```

- **OCCT:** `Geom_Axis1Placement::Direction` via `OCCTAxis1PlacementDirection`.

---

### `reverse()`

Reverses the axis direction in place.

```swift
public func reverse()
```

- **OCCT:** `Geom_Axis1Placement::Reverse` via `OCCTAxis1PlacementReverse`.

---

### `reversed()`

Returns a new axis with the direction reversed.

```swift
public func reversed() -> Axis1Placement
```

- **Returns:** A new `Axis1Placement` with the same origin and the direction negated.
- **OCCT:** `Geom_Axis1Placement::Reversed` via `OCCTAxis1PlacementReversed`.
- **Example:**
  ```swift
  let axis = Axis1Placement(origin: .zero, direction: SIMD3(0, 0, 1))
  let flipped = axis.reversed()
  print(flipped.direction)  // SIMD3(0, 0, -1)
  ```

---

### `setDirection(_:)`

Sets the axis direction.

```swift
public func setDirection(_ dir: SIMD3<Double>)
```

- **OCCT:** `Geom_Axis1Placement::SetDirection` via `OCCTAxis1PlacementSetDirection`.

---

### `setLocation(_:)`

Sets the axis origin point.

```swift
public func setLocation(_ loc: SIMD3<Double>)
```

- **OCCT:** `Geom_Axis1Placement::SetLocation` via `OCCTAxis1PlacementSetLocation`.
