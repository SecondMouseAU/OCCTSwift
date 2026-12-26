---
title: Shape. Builders & Boolean Internals II
parent: API Reference
---

# Shape. Builders & Boolean Internals II

Continuation of the low-level builder and algorithm wrappers on `Shape`, covering GeomFill sweep/evolved-section, projection, offset, iso-curve evaluation, parameter transfer, boolean section/feature removal, shape build/extend/upgrade utilities, 2D vector math, topological transition analysis, GeomFill trihedrons, 2D polygon interference, analytical 2D circle construction, IntTools intersection, BOPAlgo builders, BRepFeat split/hole/glue, LocOpe split/glue, and 2D chamfer/fillet APIs.

See also: **[Shape](Shape.md)** (index).

## Topics

- [GeomFill\_Sweep](#geomfill_sweep) · [GeomFill\_EvolvedSection](#geomfill_evolvedsection) · [ProjLib\_ComputeApprox](#projlib_computeapprox) · [BRepOffset\_Offset](#brepoffset_offset) · [Adaptor3d\_IsoCurve](#adaptor3d_isocurve) · [ShapeAnalysis\_TransferParametersProj](#shapeanalysis_transferparametersrproj) · [BOPAlgo\_RemoveFeatures](#bopalgo_removefeatures) · [BOPAlgo\_Section](#bopalgo_section) · [ShapeBuild\_Edge](#shapebuild_edge) · [ShapeBuild\_Vertex](#shapebuild_vertex) · [ShapeExtend\_Explorer](#shapeextend_explorer) · [ShapeUpgrade\_FaceDivide](#shapeupgrade_facedivide) · [ShapeUpgrade\_WireDivide](#shapeupgrade_wiredivide) · [ShapeUpgrade\_EdgeDivide](#shapeupgrade_edgedivide) · [ShapeUpgrade\_ClosedEdgeDivide](#shapeupgrade_closededgedivide) · [ShapeUpgrade\_ConvertCurve3dToBezier](#shapeupgrade_convertcurve3dtobezier) · [ShapeUpgrade\_ConvertSurfaceToBezierBasis](#shapeupgrade_convertsurfacetobezierbasis) · [2D Vector/Direction Utilities & LProp](#2d-vectordirection-utilities--lprop) · [TopTrans Surface Transition](#toptrans-surface-transition) · [TopTrans Curve Transition](#toptrans-curve-transition) · [GeomFill Trihedrons](#geomfill-trihedrons) · [Polygon Interference](#polygon-interference) · [GccAna\_Circ2d3Tan](#gccana_circ2d3tan) · [IntTools](#inttools) · [BOPAlgo Builder](#bopalgo-builder) · [BOPTools](#boptools) · [IntTools\_BeanFaceIntersector](#inttools_beanfaceintersector) · [BOPAlgo\_WireSplitter](#bopalgo_wiresplitter) · [BRepFeat\_SplitShape](#brepfeat_splitshape) · [BRepFeat\_MakeCylindricalHole](#brepfeat_makecylindricalhole) · [BRepFeat\_Gluer](#brepfeat_gluer) · [LocOpe\_WiresOnShape + LocOpe\_Spliter](#locope_wiresonshape--locope_spliter) · [LocOpe\_Gluer](#locope_gluer) · [ChFi2d\_Builder](#chfi2d_builder) · [ChFi2d\_ChamferAPI](#chfi2d_chamferapi) · [ChFi2d\_FilletAPI](#chfi2d_filletapi) · [FilletSurf\_Builder](#filletsorf_builder)

---

## GeomFill\_Sweep

### `Shape.geomFillSweep(path:section:)`

Sweep a section edge along a path edge to create a surface face.

```swift
public static func geomFillSweep(path: Shape, section: Shape) -> Shape?
```

- **Parameters:** `path`, edge defining the sweep path. `section`, edge defining the cross-section profile.
- **Returns:** A `Shape` wrapping the swept face, or `nil` on failure, including when `GeomFill_Sweep`
  fits the surface but misses its own 1e-4 tolerance (`ErrorOnSurface()`); a surface reported `IsDone()`
  is not necessarily within the tolerance it was built at, so this is checked rather than assumed (#597).
- **OCCT:** `GeomFill_Sweep`
- **Example:**
  ```swift
  if let face = Shape.geomFillSweep(path: pathEdge, section: sectionEdge) {
      // face is a swept surface
  }
  ```

---

## GeomFill\_EvolvedSection

### `evolvedSectionInfo()`

Get evolved section info for an edge curve.

```swift
public func evolvedSectionInfo() -> EvolvedSectionInfo
```

- **Returns:** `EvolvedSectionInfo` with `nbPoles`, `nbKnots`, `degree`, and `isRational`.
- **OCCT:** `GeomFill_EvolvedSection`
- **Example:**
  ```swift
  let info = edge.evolvedSectionInfo()
  print(info.degree, info.isRational)
  ```

---

#### `EvolvedSectionInfo.nbPoles`

Number of BSpline control poles in the evolved section curve.

#### `EvolvedSectionInfo.nbKnots`

Number of BSpline knots in the evolved section curve.

---

## ProjLib\_ComputeApprox

### `projectOntoSurface(_:tolerance:)`

Project this edge's 3D curve onto a face's surface, returning an edge-on-surface.

```swift
public func projectOntoSurface(_ face: Shape, tolerance: Double = 1e-3) -> Shape?
```

- **Parameters:** `face`, target face. `tolerance`, approximation tolerance.
- **Returns:** Projected edge as shape, or `nil` on failure.
- **OCCT:** `ProjLib_ComputeApprox`
- **Example:**
  ```swift
  if let proj = edge.projectOntoSurface(face) { }
  ```

---

### `projectOntoPolarSurface(_:tolerance:)`

Project this edge's 3D curve onto a polar surface (sphere, torus).

```swift
public func projectOntoPolarSurface(_ face: Shape, tolerance: Double = 1e-3) -> Shape?
```

- **Parameters:** `face`, polar face. `tolerance`, approximation tolerance.
- **Returns:** Projected edge as shape, or `nil` on failure.
- **OCCT:** `ProjLib_ComputeApproxOnPolarSurface`
- **Example:**
  ```swift
  if let proj = edge.projectOntoPolarSurface(sphereFace) { }
  ```

---

## BRepOffset\_Offset

### `offsetFace(distance:)`

Offset a face by a distance, creating a new offset face.

```swift
public func offsetFace(distance: Double) -> Shape?
```

- **Parameters:** `distance`, signed offset amount; positive moves along the face normal.
- **Returns:** Offset face, or `nil` on failure.
- **OCCT:** `BRepOffset_Offset`
- **Example:**
  ```swift
  if let off = face.offsetFace(distance: 2.0) { }
  ```

---

## Adaptor3d\_IsoCurve

### `uIsoCurvePoints(u:count:)`

Evaluate sample points along a U-iso curve on a face.

```swift
public func uIsoCurvePoints(u: Double, count: Int = 20) -> [SIMD3<Double>]
```

- **Parameters:** `u`, U parameter value. `count`, number of sample points, a *request* honoured within `1...Sampling.maximumSampleCount` (10,000,000); outside that range the result is empty (#558).
- **Returns:** Array of 3D points along the iso curve.
- **OCCT:** `Adaptor3d_IsoCurve`, selected with `GeomAbs_IsoU`/`GeomAbs_IsoV` (iso kind 0 = U)
- **Note:** The samples are spread evenly over the iso curve's own parameter range, clamped to
  `-1e6...1e6` when the surface is infinite in that direction (a plane, or a cylinder's V), so on
  an unbounded face the points span that clamp rather than anything derived from the face's own
  extent. When the shape is not a face, or its surface cannot be read, the bridge writes nothing
  and the array comes back as `count` points at the origin rather than empty.
- **Example:**
  ```swift
  let pts = face.uIsoCurvePoints(u: 0.5, count: 50)
  ```

---

### `vIsoCurvePoints(v:count:)`

Evaluate sample points along a V-iso curve on a face.

```swift
public func vIsoCurvePoints(v: Double, count: Int = 20) -> [SIMD3<Double>]
```

- **Parameters:** `v`, V parameter value. `count`, number of sample points, a *request* honoured within `1...Sampling.maximumSampleCount` (10,000,000); outside that range the result is empty (#558).
- **Returns:** Array of 3D points along the iso curve.
- **OCCT:** `Adaptor3d_IsoCurve`, selected with `GeomAbs_IsoU`/`GeomAbs_IsoV` (iso kind 1 = V)
- **Note:** The samples are spread evenly over the iso curve's own parameter range, clamped to
  `-1e6...1e6` when the surface is infinite in that direction (a plane, or a cylinder's V), so on
  an unbounded face the points span that clamp rather than anything derived from the face's own
  extent. When the shape is not a face, or its surface cannot be read, the bridge writes nothing
  and the array comes back as `count` points at the origin rather than empty.
- **Example:**
  ```swift
  let pts = face.vIsoCurvePoints(v: 0.25)
  ```

---

### `uIsoCurveEdge(u:vMin:vMax:)`

Extract a U-iso curve from a face as an edge.

```swift
public func uIsoCurveEdge(u: Double, vMin: Double, vMax: Double) -> Shape?
```

- **Parameters:** `u`, U parameter. `vMin`/`vMax`, V parameter range for the edge.
- **Returns:** Edge shape representing the iso curve, or `nil` on failure.
- **OCCT:** `Geom_Surface::UIso` / `VIso` turned into an edge by `BRepBuilderAPI_MakeEdge` (no `Adaptor3d_IsoCurve`, unlike the point samplers above)
- **Example:**
  ```swift
  if let e = face.uIsoCurveEdge(u: 0.5, vMin: 0, vMax: 1) { }
  ```

---

### `vIsoCurveEdge(v:uMin:uMax:)`

Extract a V-iso curve from a face as an edge.

```swift
public func vIsoCurveEdge(v: Double, uMin: Double, uMax: Double) -> Shape?
```

- **Parameters:** `v`, V parameter. `uMin`/`uMax`, U parameter range for the edge.
- **Returns:** Edge shape representing the iso curve, or `nil` on failure.
- **OCCT:** `Geom_Surface::UIso` / `VIso` turned into an edge by `BRepBuilderAPI_MakeEdge` (no `Adaptor3d_IsoCurve`, unlike the point samplers above)
- **Example:**
  ```swift
  if let e = face.vIsoCurveEdge(v: 0.5, uMin: 0, uMax: 1) { }
  ```

---

## ShapeAnalysis\_TransferParametersProj

### `transferParameterToFace(_:face:)`

Transfer a parameter from edge to face coordinate system via projection.

```swift
public func transferParameterToFace(_ param: Double, face: Shape) -> Double
```

- **Parameters:** `param`, edge parameter. `face`, face to transfer into.
- **Returns:** Corresponding parameter in the face's coordinate system.
- **OCCT:** `ShapeAnalysis_TransferParametersProj` (toFace = true)
- **Example:**
  ```swift
  let faceParam = edge.transferParameterToFace(0.5, face: face)
  ```

---

### `transferParameterFromFace(_:face:)`

Transfer a parameter from face to edge coordinate system via projection.

```swift
public func transferParameterFromFace(_ param: Double, face: Shape) -> Double
```

- **Parameters:** `param`, face parameter. `face`, face to transfer from.
- **Returns:** Corresponding parameter in the edge's coordinate system.
- **OCCT:** `ShapeAnalysis_TransferParametersProj` (toFace = false)
- **Example:**
  ```swift
  let edgeParam = edge.transferParameterFromFace(0.5, face: face)
  ```

---

## BOPAlgo\_RemoveFeatures

`removeFeatures(faces:)` was [`defeature(faces:)`](Document-Transforms.md#shapedefeaturefaces)
under a second name: `BRepAlgoAPI_Defeaturing`, which `defeature(faces:)` drives, is an API
wrapper over `BOPAlgo_RemoveFeatures`, and both spellings drove one algorithm object with identical
defaults, measured byte-for-byte identical on every case including the refusals (see
[`Scripts/repro/536-defeature-removefeatures-unify/`](https://github.com/SecondMouseAU/OCCTSwift/tree/main/Scripts/repro/536-defeature-removefeatures-unify)).
Deprecated as a forward to `defeature(faces:)` in #536, `removeFeatures(faces:)` was removed at
v2.0.0 (#784); use `defeature(faces:)`.

```swift
let faces = solid.subShapes(ofType: .face)
if let cleaned = solid.defeature(faces: [faces[2]]) { }
```

---

## BOPAlgo\_Section

### `section(with:)`

Compute section (intersection curves/vertices) between this shape and tools.

```swift
public func section(with tools: [Shape]) -> Shape?
```

- **Parameters:** `tools`, tool shapes to intersect with this shape.
- **Returns:** Compound of intersection edges and vertices, or `nil` on failure.
- **OCCT:** `BOPAlgo_Section`
- **Example:**
  ```swift
  if let sect = solid.section(with: [plane]) { }
  ```

---

### `Shape.section(shapes:)`

Compute section between multiple shapes (static variant).

```swift
public static func section(shapes: [Shape]) -> Shape?
```

- **Parameters:** `shapes`, at least 2 shapes; all are treated as equal arguments.
- **Returns:** Compound of intersection edges and vertices, or `nil` on failure (requires ≥ 2 shapes).
- **OCCT:** `BOPAlgo_Section`
- **Example:**
  ```swift
  if let sect = Shape.section(shapes: [box, sphere]) { }
  ```

---

## ShapeBuild\_Edge

### `copyEdge(sharePCurves:)`

Copy an edge, optionally sharing its PCurves with the original.

```swift
public func copyEdge(sharePCurves: Bool = true) -> Shape?
```

- **Parameters:** `sharePCurves`, if `true`, the copy shares PCurves with the original edge.
- **Returns:** Copied edge as shape, or `nil` on failure.
- **OCCT:** `ShapeBuild_Edge::Copy`
- **Example:**
  ```swift
  if let copy = edge.copyEdge() { }
  ```

---

### `copyEdgeReplacingVertices(startVertex:endVertex:)`

Copy an edge, replacing its start and/or end vertices.

```swift
public func copyEdgeReplacingVertices(startVertex: Shape?, endVertex: Shape?) -> Shape?
```

- **Parameters:** `startVertex`, new start vertex, or `nil` to keep original. `endVertex`, new end vertex, or `nil` to keep original.
- **Returns:** Edge with replaced vertices, or `nil` on failure.
- **OCCT:** `ShapeBuild_Edge::CopyReplaceVertices`
- **Example:**
  ```swift
  if let e = edge.copyEdgeReplacingVertices(startVertex: v1, endVertex: nil) { }
  ```

---

### `setEdgeRange3d(first:last:)`

Set the 3D parameter range on this edge shape.

```swift
public func setEdgeRange3d(first: Double, last: Double)
```

- **Parameters:** `first`, start parameter. `last`, end parameter.
- **OCCT:** `ShapeBuild_Edge::SetRange3d`
- **Example:**
  ```swift
  edge.setEdgeRange3d(first: 0, last: 1)
  ```

---

### `buildEdgeCurve3d()`

Rebuild the 3D curve of an edge from its PCurves.

```swift
@discardableResult
public func buildEdgeCurve3d() -> Bool
```

- **Returns:** `true` if the edge has a 3D curve. `false` if none could be built within tolerance
  of the pcurve (at least `1e-5`), in which case no curve is left on the edge.
- **OCCT:** `ShapeBuild_Edge::BuildCurve3d`
- **Example:**
  ```swift
  edge.buildEdgeCurve3d()
  ```

---

### `removeEdgeCurve3d()`

Remove the 3D curve from this edge.

```swift
public func removeEdgeCurve3d()
```

- **OCCT:** `ShapeBuild_Edge::RemoveCurve3d`
- **Example:**
  ```swift
  edge.removeEdgeCurve3d()
  ```

---

### `copyEdgeRanges(from:)`

Copy parameter ranges from another edge to this edge.

```swift
public func copyEdgeRanges(from source: Shape)
```

- **Parameters:** `source`, edge from which to copy ranges.
- **OCCT:** `ShapeBuild_Edge::CopyRanges`
- **Example:**
  ```swift
  edge.copyEdgeRanges(from: sourceEdge)
  ```

---

### `copyEdgePCurves(from:)`

Copy PCurves from another edge to this edge.

```swift
public func copyEdgePCurves(from source: Shape)
```

- **Parameters:** `source`, edge from which to copy PCurves.
- **OCCT:** `ShapeBuild_Edge::CopyPCurves`
- **Example:**
  ```swift
  edge.copyEdgePCurves(from: sourceEdge)
  ```

---

### `removeEdgePCurve(onFace:)`

Remove the PCurve from this edge for a given face.

```swift
public func removeEdgePCurve(onFace face: Shape)
```

- **Parameters:** `face`, the face whose PCurve should be removed from this edge.
- **OCCT:** `ShapeBuild_Edge::RemovePCurve`
- **Example:**
  ```swift
  edge.removeEdgePCurve(onFace: face)
  ```

---

### `reassignEdgePCurve(from:to:)`

Reassign a PCurve from one face to another.

```swift
@discardableResult
public func reassignEdgePCurve(from oldFace: Shape, to newFace: Shape) -> Bool
```

- **Parameters:** `oldFace`, face that currently holds the PCurve. `newFace`, destination face.
- **Returns:** `true` if reassignment succeeded.
- **OCCT:** `ShapeBuild_Edge::ReassignPCurve`
- **Example:**
  ```swift
  edge.reassignEdgePCurve(from: oldFace, to: newFace)
  ```

---

## ShapeBuild\_Vertex

### `combineVertex(with:tolFactor:)`

Combine this vertex shape with another at their average position.

```swift
public func combineVertex(with other: Shape, tolFactor: Double = 1.0001) -> Shape?
```

- **Parameters:** `other`, vertex to combine with. `tolFactor`, tolerance scale factor.
- **Returns:** Combined vertex as shape, or `nil` on failure.
- **OCCT:** `ShapeBuild_Vertex::CombineVertex`
- **Example:**
  ```swift
  if let v = v1.combineVertex(with: v2) { }
  ```

---

### `Shape.combineVertices(point1:tol1:point2:tol2:tolFactor:)`

Create a vertex by combining two 3D points with tolerances.

```swift
public static func combineVertices(
    point1: SIMD3<Double>, tol1: Double,
    point2: SIMD3<Double>, tol2: Double,
    tolFactor: Double = 1.0001
) -> Shape?
```

- **Parameters:** `point1`/`tol1`, first point and its tolerance. `point2`/`tol2`, second point and its tolerance. `tolFactor`, scale factor applied to the combined tolerance.
- **Returns:** Combined vertex, or `nil` on failure.
- **OCCT:** `ShapeBuild_Vertex::CombineVertex` (from points)
- **Example:**
  ```swift
  if let v = Shape.combineVertices(point1: .zero, tol1: 1e-7, point2: SIMD3(0,0,0.001), tol2: 1e-7) { }
  ```

---

## ShapeExtend\_Explorer

### `ShapeFilterType`

Shape type enum for filtering compounds.

```swift
public typealias ShapeFilterType = ShapeType
```

A typealias for the canonical `ShapeType` (see "Shape-Features"), this used to be an independent
local mirror of the same `TopAbs_ShapeEnum` ordinals, with its own, differently-cased `compsolid`
case (`ShapeType` spells it `compSolid`). `ShapeExtend_Explorer` uses the identical ordinal
convention every other sub-shape-type API in this package does, so there was no reason for a
second declaration once the casing was reconciled (#844).

---

### `sortedCompound(type:explore:)`

Filter this compound, extracting only sub-shapes of the specified type.

```swift
public func sortedCompound(type: ShapeFilterType, explore: Bool = true) -> Shape?
```

- **Parameters:** `type`, target shape type. `explore`, if `true`, recurse into sub-compounds.
- **Returns:** Compound of matching sub-shapes, or `nil` on failure.
- **OCCT:** `ShapeExtend_Explorer::SortedCompound`
- **Example:**
  ```swift
  if let faces = compound.sortedCompound(type: .face) { }
  ```

---

### `predominantShapeType(lookInsideCompounds:)`

Get the predominant shape type in this compound.

```swift
public func predominantShapeType(lookInsideCompounds: Bool = true) -> ShapeFilterType
```

- **Parameters:** `lookInsideCompounds`, if `true`, inspect sub-compounds.
- **Returns:** The most-common `ShapeFilterType` found, or `.unknown` if the underlying OCCT walk
  throws (PR #870 aggregate review, this used to decode as `.vertex`, a real, legitimate case,
  indistinguishable from an actual vertex-dominated shape).
- **OCCT:** `ShapeExtend_Explorer::ShapeType`
- **Example:**
  ```swift
  let t = compound.predominantShapeType()
  ```

---

## ShapeUpgrade\_FaceDivide

### `divideFace()`

Divide a face using surface segmentation.

```swift
public func divideFace() -> Shape?
```

- **Returns:** Divided shape, or `nil` on failure.
- **OCCT:** `ShapeUpgrade_FaceDivide`
- **Example:**
  ```swift
  if let divided = face.divideFace() { }
  ```

---

## ShapeUpgrade\_WireDivide

### `divideWire(onFace:)`

Divide a wire on a face.

```swift
public func divideWire(onFace face: Shape) -> Shape?
```

- **Parameters:** `face`, face the wire lies on.
- **Returns:** Divided wire as shape, or `nil` on failure.
- **OCCT:** `ShapeUpgrade_WireDivide`
- **Example:**
  ```swift
  if let w = wire.divideWire(onFace: face) { }
  ```

---

## ShapeUpgrade\_EdgeDivide

### `EdgeDivideResult`

Result of an edge divide analysis.

```swift
public struct EdgeDivideResult: Sendable {
    public let hasCurve2d: Bool
    public let hasCurve3d: Bool
}
```

| Field | Meaning |
|---|---|
| `hasCurve2d` | `true` if the edge carries a 2D (pcurve) representation on the analysed face. |
| `hasCurve3d` | `true` if the edge carries a 3D curve representation. |

#### `Shape.EdgeDivideResult.hasCurve2d`

---

### `analyzeEdgeDivide(onFace:)`

Analyze an edge for potential division on a face.

```swift
public func analyzeEdgeDivide(onFace face: Shape) -> EdgeDivideResult?
```

- **Parameters:** `face`, face context for the edge.
- **Returns:** Analysis result indicating 2D/3D curve presence, or `nil` on failure.
- **OCCT:** `ShapeUpgrade_EdgeDivide::Compute`
- **Example:**
  ```swift
  if let r = edge.analyzeEdgeDivide(onFace: face) {
      print(r.hasCurve3d)
  }
  ```

---

## ShapeUpgrade\_ClosedEdgeDivide

### `canDivideClosedEdge(onFace:)`

Check if a closed (seam) edge can be divided on a face.

```swift
public func canDivideClosedEdge(onFace face: Shape) -> Bool
```

- **Parameters:** `face`, face context.
- **Returns:** `true` if the edge is closed and divisible.
- **OCCT:** `ShapeUpgrade_ClosedEdgeDivide::Compute`
- **Example:**
  ```swift
  if edge.canDivideClosedEdge(onFace: face) { }
  ```

---

## ShapeUpgrade\_ConvertCurve3dToBezier

### `convertCurves3dToBezier(lineMode:circleMode:conicMode:)`

Convert 3D curves in this shape to Bezier representation.

```swift
public func convertCurves3dToBezier(lineMode: Bool = true, circleMode: Bool = true,
                                     conicMode: Bool = true) -> Shape?
```

- **Parameters:** `lineMode`, convert line segments. `circleMode`, convert circles, but only
  together with `conicMode` (see below). `conicMode`, convert conics, including circles.
- **Returns:** Shape with Bezier curves, or `nil` on failure.
- **OCCT:** `ShapeUpgrade_ShapeConvertToBezier` with 3D-curve conversion enabled
- **`circleMode` and `conicMode` are not independent selectors (#2748).** `ShapeUpgrade_ConvertCurve3dToBezier::Compute()`
  (`Scripts/repro/2748-bezier-circle-mode/probe.mm` reads it from a same-tag `V8_0_1` `occt-src`
  checkout, per `okf/policies/context-first.md`) skips a curve when
  `(IsKind(Geom_Conic) && !myConicMode) || (IsKind(Geom_Circle) && !myCircleMode)`. `Geom_Circle`
  is a subtype of `Geom_Conic`, so for a circle the first clause is already true whenever
  `conicMode` is false, whatever `circleMode` says. A circle converts only when **both** modes are
  true; `circleMode: true, conicMode: false` (the natural reading of "convert circles, not other
  conics") converts nothing, on a cylinder or any other shape, and returns the input shape
  unchanged rather than `nil`. This is `ShapeUpgrade`'s own behavior, not a bridge defect: the
  bridge passes both flags to their matching setters exactly as named, and every fixture this was
  checked against ran against the pinned kernel via the bridge, not a rebuilt one.
  `circleMode: false` still works as a pure exclusion within an enabled `conicMode: true` pass
  (skip circles, convert other conics). The all-modes-at-once entry point,
  [`convertedToBezier`](Shape-Measurement.md#convertedtobezier), reports a nothing-to-convert
  input the same way since #2765.
- **A mode set that matches nothing is not a failure, and a genuine failure is `nil` (#2769).**
  This wrapper read no failure signal at all: it called `Perform()` and ignored the answer. That is
  right for "nothing matched the mode set", which returns the input shape unchanged, and wrong for a
  genuine `Status(ShapeExtend_FAIL)`, which used to come back as a result and now gives `nil`. PR
  #2743's review asked for `if (!converter.Perform()) return nullptr;` here instead; that turns the
  no-op into a failure, which is the defect #2769 fixes in seven other wrappers. OCCT's rule, its
  three outcomes and the measurement are on
  [`divided(at:tolerance:)`](Shape-Healing.md#dividedattolerance).
- **Validity:** the result can report `isValid == false`. `ShapeUpgrade_ShapeConvertToBezier` converts curve geometry only; it does not re-derive the converted edges' `SameRange`/pcurve consistency, which `BRepCheck_Analyzer` treats as invalid on its own, without checking the actual geometric deviation any further. That is the documented split between OCCT's "ShapeUpgrade" (convert) and "ShapeFix" (repair) families, not a defect in this wrapper; run `shape.healed()` afterward if a `BRepCheck`-valid result is required.

- **Example:**
  ```swift
  if let bez = shape.convertCurves3dToBezier(lineMode: false) { }
  // Circles convert only with BOTH modes true (#2748):
  if let circlesOnly = shape.convertCurves3dToBezier(
      lineMode: false, circleMode: true, conicMode: true) { }
  ```

---

## ShapeUpgrade\_ConvertSurfaceToBezierBasis

### `convertSurfacesToBezier(planeMode:revolutionMode:extrusionMode:bsplineMode:)`

Convert surfaces in this shape to Bezier patches.

```swift
public func convertSurfacesToBezier(planeMode: Bool = true, revolutionMode: Bool = true,
                                     extrusionMode: Bool = true, bsplineMode: Bool = true) -> Shape?
```

- **Parameters:** `planeMode`, convert planes. `revolutionMode`, convert revolution surfaces. `extrusionMode`, convert extrusions. `bsplineMode`, convert BSpline surfaces.
- **Returns:** Shape with Bezier surfaces, or `nil` on failure.
- **OCCT:** `ShapeUpgrade_ShapeConvertToBezier` with surface conversion enabled
- **Nothing to convert is not a failure.** As with `convertCurves3dToBezier` above, a mode set that
  matches no surface on the input returns the input shape unchanged rather than `nil`:
  `ShapeUpgrade_ShapeDivide::Perform()` reports "nothing changed", not "failed", and this wrapper
  reads `Result()`. The all-modes-at-once entry point,
  [`convertedToBezier`](Shape-Measurement.md#convertedtobezier), behaves the same way since #2765.
- **A genuine failure is `nil` again (#2769).** Same correction as
  `convertCurves3dToBezier` above: reading nothing at all from `Perform()` also discarded the
  `Status(ShapeExtend_FAIL)` half OCCT keeps, so a genuine failure was being returned as a result.
- **Validity:** the result can report `isValid == false` when a converted face's edges border another face (e.g. a box, where every face is converted and every edge borders two of them); a single converted face bounded only by unconverted neighbors (e.g. a cylinder's end caps) stays valid. Same cause and the same non-goal for this wrapper as `convertCurves3dToBezier(lineMode:circleMode:conicMode:)` above.
- **Example:**
  ```swift
  if let bez = shape.convertSurfacesToBezier(bsplineMode: false) { }
  ```

---

## 2D Vector/Direction Utilities & LProp

### `Shape.vector2DAngle(a:b:)`

Signed angle between two 2D vectors, in radians (range −π to π).

```swift
public static func vector2DAngle(a: SIMD2<Double>, b: SIMD2<Double>) -> Double
```

- **OCCT:** `gp_Vec2d::Angle`
- **Example:**
  ```swift
  let angle = Shape.vector2DAngle(a: SIMD2(1, 0), b: SIMD2(0, 1))  // π/2
  ```

---

### `Shape.vector2DCross(a:b:)`

Cross product of two 2D vectors (scalar Z component).

```swift
public static func vector2DCross(a: SIMD2<Double>, b: SIMD2<Double>) -> Double
```

- **OCCT:** Inline arithmetic `ax * by - ay * bx` via `OCCTVector2DCross` (no `gp_Vec2d` constructed).
- **Example:**
  ```swift
  let z = Shape.vector2DCross(a: SIMD2(1, 0), b: SIMD2(0, 1))  // 1.0
  ```

---

### `Shape.vector2DDot(a:b:)`

Dot product of two 2D vectors.

```swift
public static func vector2DDot(a: SIMD2<Double>, b: SIMD2<Double>) -> Double
```

- **OCCT:** Inline arithmetic `ax * bx + ay * by` via `OCCTVector2DDot` (no `gp_Vec2d` constructed).
- **Example:**
  ```swift
  let d = Shape.vector2DDot(a: SIMD2(1, 0), b: SIMD2(0.5, 0.5))
  ```

---

### `Shape.vector2DMagnitude(_:)`

Magnitude of a 2D vector.

```swift
public static func vector2DMagnitude(_ v: SIMD2<Double>) -> Double
```

- **OCCT:** inline arithmetic `sqrt(x * x + y * y)` (no `gp_Vec2d` constructed)
- **Example:**
  ```swift
  let m = Shape.vector2DMagnitude(SIMD2(3, 4))  // 5.0
  ```

---

### `Shape.vector2DNormalized(_:)`

Return a normalized copy of a 2D vector.

```swift
public static func vector2DNormalized(_ v: SIMD2<Double>) -> SIMD2<Double>
```

- **OCCT:** inline arithmetic dividing each component by the magnitude (no `gp_Vec2d` constructed)
- **Example:**
  ```swift
  let n = Shape.vector2DNormalized(SIMD2(3, 4))
  ```

---

### `Shape.direction2DNormalized(_:)`

Create a normalized 2D direction from components.

```swift
public static func direction2DNormalized(_ v: SIMD2<Double>) -> SIMD2<Double>
```

- **OCCT:** `gp_Dir2d` constructor (normalizes on construction)
- **Example:**
  ```swift
  let d = Shape.direction2DNormalized(SIMD2(1, 1))
  ```

---

### `Shape.direction2DAngle(a:b:)`

Signed angle between two 2D directions, in radians.

```swift
public static func direction2DAngle(a: SIMD2<Double>, b: SIMD2<Double>) -> Double
```

- **OCCT:** `gp_Dir2d::Angle`
- **Example:**
  ```swift
  let angle = Shape.direction2DAngle(a: SIMD2(1, 0), b: SIMD2(0, 1))
  ```

---

### `Shape.direction2DCross(a:b:)`

Cross product of two 2D directions.

```swift
public static func direction2DCross(a: SIMD2<Double>, b: SIMD2<Double>) -> Double
```

- **OCCT:** `gp_Dir2d::Crossed`
- **Example:**
  ```swift
  let z = Shape.direction2DCross(a: SIMD2(1, 0), b: SIMD2(0, 1))
  ```

---

### `CurvaturePointType`

Type of a special curvature point found by LProp analysis.

```swift
public enum CurvaturePointType: Int32 {
    case inflection = 0
    case minimumCurvature = 1
    case maximumCurvature = 2
}
```

| case | meaning |
|---|---|
| `.inflection` | Parameter where curvature changes sign. |
| `.minimumCurvature` | Parameter at a minimum of the **radius** of curvature, so a local maximum of the curvature magnitude (the ends of an ellipse's major axis, #3035). |
| `.maximumCurvature` | Parameter at a maximum of the radius of curvature, so a local minimum of the curvature magnitude. |

*(Per-case anchors below, for cross-reference; the table above has the actual meaning of each.)*

#### `maximumCurvature`

---

### `CurvatureSpecialPoint`

A special point on a curve at a given parameter.

```swift
public struct CurvatureSpecialPoint {
    public let parameter: Double
    public let type: CurvaturePointType
}
```

---

### `Shape.analyticCurvaturePoints(curveType:first:last:)`

Compute the curvature extrema of an analytic curve type, as parameter/kind pairs.

Only `curveType: 2` (ellipse) ever produces a point: a line has zero curvature, a circle constant
curvature, and a parabola and a hyperbola monotonic curvature, so none of them has an extremum,
and every other value returns an empty array. An ellipse reports the four axis vertices that fall
inside `first...last`, classified the way `LProp_CurAndInf` classifies them, by radius of
curvature rather than by curvature: the major-axis vertices at `0` and `π` are
`.minimumCurvature` (minimum radius) and the minor-axis vertices at `π/2` and `3π/2` are
`.maximumCurvature`. `CurvaturePointType.inflection` is declared but never returned; an analytic
conic has no inflection.

```swift
public static func analyticCurvaturePoints(curveType: Int32, first: Double,
                                            last: Double) -> [CurvatureSpecialPoint]
```

- **Parameters:** `curveType`, the `GeomAbs_CurveType` ordinal: 0=Line, 1=Circle, 2=Ellipse, 3=Hyperbola, 4=Parabola. `first`/`last`, parameter domain.
- **Returns:** Array of curvature extrema; empty for every `curveType` but 2, and for an ellipse whose domain excludes all four vertices.
- **OCCT:** `LProp_CurAndInf` (the result container) and `LProp_CIType` (the kind enum). The extrema themselves are computed in the bridge rather than by an OCCT algorithm, since the closed form for a conic is four fixed parameters; `OCCTLPropAnalyticCurInf` fills the container with `AddExtCur` and reads it back with `Parameter`/`Type`.
- **Example:**
  ```swift
  let pts = Shape.analyticCurvaturePoints(curveType: 2, first: 0, last: .pi)
  ```

---

## TopTrans Surface Transition

### `TopologicalState`

OCCT `TopAbs_State` mapping.

```swift
public enum TopologicalState: Int32, Sendable {
    case `in` = 0, out = 1, on = 2, unknown = 3
}
```

The point or curve lies strictly inside the boundary for `` `in` `` (`TopAbs_IN`, not independently documented below since `` ` ``-escaped keyword case names aren't headings this project's own tooling resolves).

#### `TopologicalState.out`

The point or curve lies strictly outside the boundary (`TopAbs_OUT`).

```swift
case out = 1
```

#### `TopologicalState.on`

The point or curve lies exactly on the boundary element itself (`TopAbs_ON`).

```swift
case on = 2
```

#### `TopologicalState.unknown`

The transition analysis could not determine a state (`TopAbs_UNKNOWN`).

```swift
case unknown = 3
```

---

### `SurfaceTransitionResult`

Result of a surface or curve transition analysis.

```swift
public struct SurfaceTransitionResult: Sendable {
    public let stateBefore: TopologicalState
    public let stateAfter: TopologicalState
}
```

---

#### `SurfaceTransitionResult.stateBefore`

The `TopologicalState` immediately before the curve crosses the surface or boundary element.

```swift
public let stateBefore: TopologicalState
```

#### `SurfaceTransitionResult.stateAfter`

The `TopologicalState` immediately after the curve crosses the surface or boundary element.

```swift
public let stateAfter: TopologicalState
```

---

### `Shape.surfaceTransition(tangent:normal:surfaceNormal:tolerance:surfaceOrientation:boundaryOrientation:)`

Analyze topological state before and after a curve crosses a surface boundary.

```swift
public static func surfaceTransition(
    tangent: SIMD3<Double>, normal: SIMD3<Double>,
    surfaceNormal: SIMD3<Double>, tolerance: Double = 1e-6,
    surfaceOrientation: Int = 0, boundaryOrientation: Int = 0
) -> SurfaceTransitionResult
```

- **Parameters:** `tangent`, curve tangent at crossing. `normal`, boundary normal. `surfaceNormal`, normal of the crossed surface. `tolerance`, angular tolerance. `surfaceOrientation`/`boundaryOrientation`, 0=FORWARD, 1=REVERSED.
- **Returns:** States before and after the surface crossing.
- **OCCT:** `TopTrans_SurfaceTransition`
- **Example:**
  ```swift
  let r = Shape.surfaceTransition(tangent: t, normal: n, surfaceNormal: sn)
  ```

---

### `Shape.surfaceTransitionWithCurvature(...)`

Extended surface transition analysis that accounts for surface curvature.

```swift
public static func surfaceTransitionWithCurvature(
    tangent: SIMD3<Double>, normal: SIMD3<Double>,
    maxDirection: SIMD3<Double>, minDirection: SIMD3<Double>,
    maxCurvature: Double, minCurvature: Double,
    surfaceNormal: SIMD3<Double>,
    surfaceMaxDirection: SIMD3<Double>, surfaceMinDirection: SIMD3<Double>,
    surfaceMaxCurvature: Double, surfaceMinCurvature: Double,
    tolerance: Double = 1e-6,
    surfaceOrientation: Int = 0, boundaryOrientation: Int = 0
) -> SurfaceTransitionResult
```

- **Parameters:** Principal curvature directions and magnitudes for both the boundary and the surface at the crossing point, plus tangent and normals.
- **Returns:** States before and after.
- **OCCT:** `TopTrans_SurfaceTransition` (with curvature)
- **Example:**
  ```swift
  let r = Shape.surfaceTransitionWithCurvature(
      tangent: t, normal: n,
      maxDirection: md, minDirection: nd,
      maxCurvature: k1, minCurvature: k2,
      surfaceNormal: sn,
      surfaceMaxDirection: smd, surfaceMinDirection: snd,
      surfaceMaxCurvature: sk1, surfaceMinCurvature: sk2)
  ```

---

## TopTrans Curve Transition

### `Shape.curveTransition(tangent:boundaryTangent:boundaryNormal:curvature:tolerance:surfaceOrientation:boundaryOrientation:)`

Analyze topological state before and after a curve crosses a boundary element.

```swift
public static func curveTransition(
    tangent: SIMD3<Double>,
    boundaryTangent: SIMD3<Double>, boundaryNormal: SIMD3<Double>,
    curvature: Double = 0.0, tolerance: Double = 1e-6,
    surfaceOrientation: Int = 0, boundaryOrientation: Int = 0
) -> SurfaceTransitionResult
```

- **Parameters:** `tangent`, curve tangent. `boundaryTangent`/`boundaryNormal`, boundary element geometry. `curvature`, boundary curvature (0 for straight boundary).
- **Returns:** `SurfaceTransitionResult` with before/after states.
- **OCCT:** `TopTrans_CurveTransition`
- **Example:**
  ```swift
  let r = Shape.curveTransition(tangent: t, boundaryTangent: bt, boundaryNormal: bn)
  ```

---

### `Shape.curveTransitionWithCurvature(tangent:curveNormal:curveCurvature:boundaryTangent:boundaryNormal:surfaceCurvature:tolerance:surfaceOrientation:boundaryOrientation:)`

Curve transition analysis accounting for boundary curve curvature.

```swift
public static func curveTransitionWithCurvature(
    tangent: SIMD3<Double>,
    curveNormal: SIMD3<Double>, curveCurvature: Double,
    boundaryTangent: SIMD3<Double>, boundaryNormal: SIMD3<Double>,
    surfaceCurvature: Double, tolerance: Double = 1e-6,
    surfaceOrientation: Int = 0, boundaryOrientation: Int = 0
) -> SurfaceTransitionResult
```

- **Returns:** `SurfaceTransitionResult` with before/after states.
- **OCCT:** `TopTrans_CurveTransition` (with curvature)
- **Example:**
  ```swift
  let r = Shape.curveTransitionWithCurvature(
      tangent: t, curveNormal: cn, curveCurvature: kc,
      boundaryTangent: bt, boundaryNormal: bn, surfaceCurvature: ks)
  ```

---

## GeomFill Trihedrons

### `frenetTrihedron(at:)`

Evaluate a Frenet trihedron on an edge at a parameter.

```swift
public func frenetTrihedron(at param: Double) -> (tangent: SIMD3<Double>, normal: SIMD3<Double>, binormal: SIMD3<Double>)?
```

- **Parameters:** `param`, curve parameter.
- **Returns:** Tuple of tangent, normal, binormal, or `nil` if the trihedron cannot be computed (e.g. inflection point).
- **OCCT:** `GeomFill_Frenet`
- **Example:**
  ```swift
  if let f = edge.frenetTrihedron(at: 0.5) {
      print(f.tangent, f.normal, f.binormal)
  }
  ```

---

### `constantBiNormalTrihedron(at:biNormal:)`

Evaluate a constant-binormal trihedron on an edge at a parameter.

```swift
public func constantBiNormalTrihedron(at param: Double, biNormal: SIMD3<Double>) -> (tangent: SIMD3<Double>, normal: SIMD3<Double>, binormal: SIMD3<Double>)?
```

- **Parameters:** `param`, curve parameter. `biNormal`, fixed binormal direction.
- **Returns:** Trihedron tuple, or `nil` on failure.
- **OCCT:** `GeomFill_ConstantBiNormal`
- **Example:**
  ```swift
  if let f = edge.constantBiNormalTrihedron(at: 0.5, biNormal: SIMD3(0, 0, 1)) { }
  ```

---

### `Shape.fixedTrihedron(tangent:normal:at:)`

Evaluate a fixed (constant) trihedron at any parameter.

```swift
public static func fixedTrihedron(tangent: SIMD3<Double>, normal: SIMD3<Double>, at param: Double = 0) -> (tangent: SIMD3<Double>, normal: SIMD3<Double>, binormal: SIMD3<Double>)
```

- **Parameters:** `tangent`/`normal`, fixed trihedron directions. `param`, parameter (unused geometrically; for API consistency).
- **Returns:** Trihedron tuple (binormal = tangent × normal).
- **OCCT:** `GeomFill_Fixed`
- **Example:**
  ```swift
  let f = Shape.fixedTrihedron(tangent: SIMD3(1,0,0), normal: SIMD3(0,1,0))
  ```

---

### `darbouxTrihedron(onFace:at:)`

Evaluate a Darboux trihedron on an edge lying on a face.

```swift
public func darbouxTrihedron(onFace face: Shape, at param: Double) -> (tangent: SIMD3<Double>, normal: SIMD3<Double>, binormal: SIMD3<Double>)?
```

- **Parameters:** `face`, the supporting face. `param`, curve parameter.
- **Returns:** Darboux frame (tangent, surface normal, binormal), or `nil` on failure.
- **OCCT:** `GeomFill_Darboux`
- **Example:**
  ```swift
  if let f = edge.darbouxTrihedron(onFace: face, at: 0.5) { }
  ```

---

## Polygon Interference

### `PolygonIntersection`

Result of 2D polygon interference computation.

```swift
public struct PolygonIntersection: Sendable {
    public let points: [SIMD2<Double>]
}
```

`points` is capped at 100 entries, and the truncation is silent: both entry points below size a
fixed 100-element buffer and pass its length to `Intf_InterferencePolygon2d` as the maximum. A
polyline pair with more than 100 crossings loses the rest with no signal (#1399).

---

### `Shape.polygonInterference(poly1:poly2:)`

Compute intersection points between two 2D polylines.

```swift
public static func polygonInterference(
    poly1: [SIMD2<Double>], poly2: [SIMD2<Double>]
) -> PolygonIntersection
```

- **Parameters:** `poly1`/`poly2`, ordered arrays of 2D vertices defining each polyline.
- **Returns:** `PolygonIntersection` with intersection points (may be empty).
- **OCCT:** `Intf_InterferencePolygon2d`
- **Example:**
  ```swift
  let result = Shape.polygonInterference(poly1: pts1, poly2: pts2)
  ```

---

### `Shape.polygonSelfInterference(polygon:)`

Compute self-intersection points of a 2D polyline.

```swift
public static func polygonSelfInterference(
    polygon: [SIMD2<Double>]
) -> PolygonIntersection
```

- **Parameters:** `polygon`, ordered 2D vertices.
- **Returns:** Self-intersection points.
- **OCCT:** `Intf_InterferencePolygon2d` (self-interference mode)
- **Example:**
  ```swift
  let result = Shape.polygonSelfInterference(polygon: pts)
  ```

---

## GccAna\_Circ2d3Tan

### `Circle2DSolution`

A circle solution from a GccAna tangency solver.

```swift
public struct Circle2DSolution: Sendable {
    public let centerX: Double
    public let centerY: Double
    public let radius: Double
}
```

---

#### `Circle2DSolution.centerX`

X coordinate of the solution circle's center.

```swift
public let centerX: Double
```

#### `Circle2DSolution.centerY`

Y coordinate of the solution circle's center.

```swift
public let centerY: Double
```

#### `Circle2DSolution.radius`

Radius of the solution circle.

```swift
public let radius: Double
```

---

### `Shape.circleThrough3Points(p1:p2:p3:tolerance:)`

Find circles through 3 points (circumscribed circle).

```swift
public static func circleThrough3Points(
    p1: SIMD2<Double>, p2: SIMD2<Double>, p3: SIMD2<Double>,
    tolerance: Double = 1e-6
) -> [Circle2DSolution]
```

- **Returns:** Array of circle solutions (typically 0 or 1).
- **OCCT:** `GccAna_Circ2d3Tan` (3 points)
- **Example:**
  ```swift
  let sols = Shape.circleThrough3Points(p1: SIMD2(0,0), p2: SIMD2(1,0), p3: SIMD2(0,1))
  ```

---

### `Shape.circleTangent3Lines(l1Point:l1Dir:l2Point:l2Dir:l3Point:l3Dir:tolerance:)`

Find circles tangent to 3 lines.

```swift
public static func circleTangent3Lines(
    l1Point: SIMD2<Double>, l1Dir: SIMD2<Double>,
    l2Point: SIMD2<Double>, l2Dir: SIMD2<Double>,
    l3Point: SIMD2<Double>, l3Dir: SIMD2<Double>,
    tolerance: Double = 1e-6
) -> [Circle2DSolution]
```

- **Returns:** Array of up to 8 tangent circles.
- **OCCT:** `GccAna_Circ2d3Tan` (3 lines)
- **Example:**
  ```swift
  let sols = Shape.circleTangent3Lines(
      l1Point: .zero, l1Dir: SIMD2(1,0),
      l2Point: SIMD2(0,1), l2Dir: SIMD2(1,0),
      l3Point: .zero, l3Dir: SIMD2(0,1))
  ```

---

### `Shape.circleTangent3Circles(c1Center:c1Radius:c2Center:c2Radius:c3Center:c3Radius:tolerance:)`

Find circles tangent to 3 circles (Apollonius problem).

```swift
public static func circleTangent3Circles(
    c1Center: SIMD2<Double>, c1Radius: Double,
    c2Center: SIMD2<Double>, c2Radius: Double,
    c3Center: SIMD2<Double>, c3Radius: Double,
    tolerance: Double = 1e-6
) -> [Circle2DSolution]
```

- **Returns:** Array of up to 8 solution circles.
- **OCCT:** `GccAna_Circ2d3Tan` (3 circles)
- **Note:** every radius must be positive (#553). A zero-radius argument is a point, and the solver
  does not answer the point question when it is given one: measured, it returns each solution twice,
  because tangency to a circle of radius zero satisfies the enclosing and the outside qualifier at
  once. Use `circleTangent2CirclesPoint`, `circleTangentCircle2Points` or `circleThrough3Points` to
  name a point as a point. A non-positive radius returns an empty array.
- **Example:**
  ```swift
  let sols = Shape.circleTangent3Circles(
      c1Center: SIMD2(-2,0), c1Radius: 1,
      c2Center: SIMD2(2,0), c2Radius: 1,
      c3Center: SIMD2(0,2), c3Radius: 1)
  ```

---

### `Shape.circleTangent2CirclesPoint(c1Center:c1Radius:c2Center:c2Radius:point:tolerance:)`

Find circles tangent to 2 circles and passing through 1 point.

```swift
public static func circleTangent2CirclesPoint(
    c1Center: SIMD2<Double>, c1Radius: Double,
    c2Center: SIMD2<Double>, c2Radius: Double,
    point: SIMD2<Double>, tolerance: Double = 1e-6
) -> [Circle2DSolution]
```

- **OCCT:** `GccAna_Circ2d3Tan` (2 circles + point)
- **Note:** both radii must be positive (#553). With a zero radius the solution set comes back
  padded with repeats: measured, four solutions holding two distinct circles.
- **Example:**
  ```swift
  let sols = Shape.circleTangent2CirclesPoint(
      c1Center: .zero, c1Radius: 1,
      c2Center: SIMD2(3,0), c2Radius: 1,
      point: SIMD2(1.5, 2))
  ```

---

### `Shape.circleTangentCircle2Points(circleCenter:circleRadius:p1:p2:tolerance:)`

Find circles tangent to 1 circle and passing through 2 points.

```swift
public static func circleTangentCircle2Points(
    circleCenter: SIMD2<Double>, circleRadius: Double,
    p1: SIMD2<Double>, p2: SIMD2<Double>, tolerance: Double = 1e-6
) -> [Circle2DSolution]
```

- **OCCT:** `GccAna_Circ2d3Tan` (circle + 2 points)
- **Note:** `circleRadius` must be positive (#553). This is the case where reading a zero-radius
  circle as a point fails outright: measured, the solver finds nothing at all, where
  `circleThrough3Points` on the same three positions finds the circle through them.
- **Example:**
  ```swift
  let sols = Shape.circleTangentCircle2Points(
      circleCenter: .zero, circleRadius: 1,
      p1: SIMD2(3,0), p2: SIMD2(0,3))
  ```

---

### `Shape.circleTangent2LinesPoint(l1Point:l1Dir:l2Point:l2Dir:point:tolerance:)`

Find circles tangent to 2 lines and passing through 1 point.

```swift
public static func circleTangent2LinesPoint(
    l1Point: SIMD2<Double>, l1Dir: SIMD2<Double>,
    l2Point: SIMD2<Double>, l2Dir: SIMD2<Double>,
    point: SIMD2<Double>, tolerance: Double = 1e-6
) -> [Circle2DSolution]
```

- **OCCT:** `GccAna_Circ2d3Tan` (2 lines + point)
- **Example:**
  ```swift
  let sols = Shape.circleTangent2LinesPoint(
      l1Point: .zero, l1Dir: SIMD2(1,0),
      l2Point: .zero, l2Dir: SIMD2(0,1),
      point: SIMD2(2,2))
  ```

---

## IntTools

### `CommonPartType`

Type of an edge-edge or edge-face intersection common part.

```swift
public enum CommonPartType: Int32, Sendable {
    case vertex = 0
    case edge = 1
}
```

---

### `CommonPart`

A single intersection common part from IntTools.

```swift
public struct CommonPart: Sendable {
    public let type: CommonPartType
    public let param1Range: (first: Double, last: Double)
    public let param2Range: (first: Double, last: Double)
    public let vertexParameter1: Double?
    public let vertexParameter2: Double?
    public let point: SIMD3<Double>?
}
```

| field | meaning |
|---|---|
| `type` | `.vertex` or `.edge`: what OCCT means a boolean operation to make of this part, **not** what the intersection geometrically is. See below. |
| `param1Range` | `IntTools_CommonPrt::Range1()` on the first edge, exactly as the kernel computed it, for either type (#3012). The overlap for an `.edge` part. For a `.vertex` part the extent OCCT attaches to the vertex: the tolerance window round a transversal crossing, or the whole overlap of a tangential `.vertex` part. **Not a point**, see below. |
| `param2Range` | `Ranges2()(1)`, the same on the second edge (#3012). **Only `edgeEdgeIntersection(with:)` has a second edge**, see below. |
| `vertexParameter1` | The parameter on the first edge at which OCCT places the new vertex of a `.vertex` part: where a transversal crossing is, and a representative parameter inside the overlap of a tangential one. Always inside `param1Range`. `nil` for an `.edge` part (#3012). |
| `vertexParameter2` | The same on the second edge. `nil` for an `.edge` part, and **always `nil` from `edgeFaceIntersection(with:)`**, which has no second edge (#3012). |
| `point` | A point on the intersection, the first edge's curve at `vertexParameter1` for a `.vertex` part and at the representative parameter of `param1Range` for an `.edge` part. `nil` only if the part carries no first edge, which no current entry point produces. |

**`param1Range` and `param2Range` used to be a point for every `.vertex` part** (#3012). The bridge
overwrote `IntTools_CommonPrt::Range1()` and `Ranges2()(1)` with `VertexParameter1()` and
`VertexParameter2()` on a `.vertex` part, so `(t, t)` came back whatever the kernel had computed. A
transversal crossing lost the tolerance window OCCT puts round it, and a tangential overlap that
`MergeSolutions` typed `.vertex` lost the overlap itself: two arcs of one radius-10 circle, `[0, pi]`
against `[pi/2, 3pi/2]`, reported `(3pi/4, 3pi/4)` for a quarter circle of coincidence while the kernel
held `(pi/2, pi)`, so the one question the call exists to answer, do these overlap and over what, got
"at one point". OCCT does not do that anywhere. `BOPAlgo_PaveFiller::PerformEE` reads both facts off
a `.vertex` part and keeps them apart: the vertex parameters, through `IntTools_Tools::VertexParameters`,
to place the new vertex (`BOPAlgo_PaveFiller_3.cxx:381`), and `Range1()` and `Ranges2()(1)` as the
part's extent (`:383-384`). `PerformEF` does the same with `IntTools_Tools::VertexParameter` and
`Range1()` (`BOPAlgo_PaveFiller_5.cxx:412`, `:415`), and `IntTools_EdgeFace.cxx` carries
`// aCP.SetRange1 (aTx, aTx);` commented out at four places, which is the collapse the bridge
performed. An `.edge` part is read by neither, and OCCT never gives it a vertex parameter
(`IntTools_EdgeEdge.cxx:804`).

So the ranges are now the kernel's own, and the vertex parameters are their own optional fields, the
pair OCCT resolves: the raw `VertexParameter1()` unless it lies outside `Range1()`, when OCCT takes
the middle of the range (`IntTools_Tools.cxx:593-623`). That differs from the raw field for one part in
the probe, a circle tangent to a face at its seam, where the raw `2pi` sits an ulp past
`Range1().Last()`. **The window is not small.** For a transversal crossing it is `(t - dt, t + dt)`
with `dt` from `IntTools_Tools::ComputeIntRange`: 3e-7 across for two lines at right angles, 3.4e-5
at one degree, 3.4e-3 at one hundredth of a degree, and for an edge approaching a face it is the
stretch of the edge within tolerance of it, 6e-4 across at a slope of 1e-3. **To migrate:** a caller
that read `param1Range.first` as the crossing parameter of a `.vertex` part reads `vertexParameter1`
now, and one that read the overlap off a vertex-typed part gets it from `param1Range` for the first
time. `point` is unchanged. Measured on the pinned kernel in
`Scripts/repro/3012-commonpart-range1/`, with the injection sweep that pins each half.

**`point` used to be `(0, 0, 0)` from `edgeEdgeIntersection(with:)` and the chord midpoint from
`edgeFaceIntersection(with:)`** (#2251). It was the midpoint of `IntTools_CommonPrt::BoundingPoints`,
and `IntTools_EdgeFace.cxx:605` is the only line in all of OCCT that sets those, so every part
`IntTools_EdgeEdge` produces carried the `(0, 0, 0)` of `IntTools_CommonPrt`'s own constructor,
whatever the overlap. Nothing in OCCT reads `BoundingPoints` back. What OCCT does use is
`IntTools_Tools::IntermediatePoint` of the part's range, evaluated on the part's own edge
(`IntTools_EdgeFace.cxx:585`), which is what the bridge now reports: for a vertex part that is the
intersection point, for an edge part an interior point of the overlap that lies on the edge rather
than on the chord across it. A semicircular overlap of radius 10 used to report the circle's centre,
a point 10 away from every point of the intersection.

**`.vertex` does not mean the two edges meet at a point** (#2994). A tangential overlap comes back
`.vertex` whenever it covers the whole of neither edge: `IntTools_EdgeEdge::MergeSolutions` starts
at `TopAbs_VERTEX` and promotes to `TopAbs_EDGE` only on whole-range coverage
(`IntTools_EdgeEdge.cxx:756-765`). Two arcs of one radius-10 circle, `[0, pi]` against
`[pi/2, 3pi/2]`, report `.vertex` for a genuine quarter circle of coincidence, while `[0, pi]`
against `[pi/4, 3pi/4]` reports `.edge`. Two straight edges never take that route: `ComputeLineLine`
types every coincident overlap `.edge`, so the same relation answers differently for lines and for
arcs, which is an inconsistency inside OCCT rather than a bridge choice. `Type()` is a directive to
`BOPAlgo_PaveFiller::PerformEE`, which discards both of those parts and still splits both fixtures
correctly because vertex/edge interference ran first. To ask whether two edges overlap and over
what, read `param1Range`, which holds the overlap under either type. Seven fixtures and the General
Fuse comparison are in `Scripts/repro/2994-edgeedge-overlap-type/`.

**`param2Range` is always `(0, 0)` from `edgeFaceIntersection(with:)`.** A face is not an edge, and
`IntTools_EdgeFace` reflects that: `IntTools_EdgeFace.cxx` never calls `AppendRange2` or
`SetVertexParameter2`, so `IntTools_CommonPrt::Ranges2()` comes back empty and
`VertexParameter2()` comes back as the `0.0` its default constructor set
(`IntTools_CommonPrt.cxx:33`). The bridge reads those and passes them on, so the pair reads as a
measurement and is not one. Measured in
`Scripts/repro/1399-refman-coverage-unlaned/probe-transcript.txt` (#1399). Read `param1Range`, the
range on the edge, and `point`.

*(Per-field anchors below, for cross-reference; the table above has the actual meaning of each.)*

#### `param2Range`

---

### `edgeEdgeIntersection(with:)`

Intersect two edges to find common vertices and edge overlaps.

```swift
public func edgeEdgeIntersection(with other: Shape) -> [CommonPart]?
```

- **Parameters:** `other`, second edge.
- **Returns:** Array of common parts, or `nil` if intersection failed.
- **OCCT:** `IntTools_EdgeEdge`
- **Example:**
  ```swift
  let a = Shape.edgeFromPoints(SIMD3(0, 0, 0), SIMD3(2, 0, 0))!
  let b = Shape.edgeFromPoints(SIMD3(1, 0, 0), SIMD3(3, 0, 0))!
  if let parts = a.edgeEdgeIntersection(with: b), let p = parts.first {
      p.type              // .edge, the two are collinear and overlap
      p.param1Range       // (1, 2) on a
      p.vertexParameter1  // nil, OCCT gives an .edge part no vertex parameter
      p.point             // a point inside the overlap, on a
  }
  ```
- **Example, a crossing:** `vertexParameter1` is where the edges cross, `param1Range` the tolerance
  window round it (#3012).
  ```swift
  let x = Shape.edgeFromPoints(SIMD3(-1, 0, 0), SIMD3(1, 0, 0))!
  let y = Shape.edgeFromPoints(SIMD3(0, -1, 0), SIMD3(0, 1, 0))!
  if let p = x.edgeEdgeIntersection(with: y)?.first {
      p.type              // .vertex
      p.vertexParameter1  // 1, the crossing, on x
      p.param1Range       // about (1 - 1.5e-7, 1 + 1.5e-7), the window round it
      p.point             // (0, 0, 0)
  }
  ```
- **Example, a tangential overlap:** also `.vertex`, and `param1Range` still holds the whole overlap
  (#3012).
  ```swift
  let circle = Curve3D.circle(center: .zero, normal: SIMD3(0, 0, 1), radius: 10)!
  let first = Shape.edgeFromCurve(circle, u1: 0, u2: .pi)!
  let second = Shape.edgeFromCurve(circle, u1: .pi / 2, u2: 3 * .pi / 2)!
  if let p = first.edgeEdgeIntersection(with: second)?.first {
      p.type              // .vertex, neither arc is wholly covered
      p.param1Range       // about (pi/2, pi), the quarter circle the arcs share
      p.vertexParameter1  // about 3pi/4, OCCT's representative parameter inside it
  }
  ```

---

### `edgeFaceIntersection(with:)`

Intersect an edge with a face to find common vertices and edge overlaps.

```swift
public func edgeFaceIntersection(with face: Shape) -> [CommonPart]?
```

- **Parameters:** `face`, face to intersect with.
- **Returns:** Array of common parts, or `nil` on failure.
- **Warning:** an edge-type part is **not clipped to the face**. An edge lying in the face's plane but
  running past its boundary comes back as one part covering the whole edge: from (5, 5, -1) to
  (5, 5, 11) against the x = 5 face of a box spanning z in [-5, 5], `param1Range` is `(0, 12)` rather
  than the `(1, 11)` the face would clip it to. That is `IntTools_EdgeFace`'s own behaviour, recorded
  in #2251, not a bridge defect.
- **Note:** `CommonPart.param2Range` is `(0, 0)` on this path whatever the result, see the
  `CommonPart` entry above.
- **OCCT:** `IntTools_EdgeFace`
- **Example:**
  ```swift
  let box = Shape.box(width: 10, height: 10, depth: 10)!
  let edge = Shape.edgeFromPoints(SIMD3(0, 0, -10), SIMD3(0, 0, 10))!
  var hits: [SIMD3<Double>] = []
  for face in box.subShapes(ofType: .face) {
      for part in edge.edgeFaceIntersection(with: face) ?? [] {
          if let p = part.point { hits.append(p) }
      }
  }
  hits.count   // 2, the z = -5 and z = 5 caps the edge runs through
  ```

`OCCTIntToolsEdgeFace` used to find nothing at all, for every input, because it never called
`IntTools_EdgeFace::SetRange` and `IntTools_Range`'s default is `(0, 0)` ([#1631]
(https://github.com/SecondMouseAU/OCCTSwift/issues/1631)). It calls it now, from
`BRep_Tool::Range(edge, first, last)`, and `IntToolsEdgeFaceTests.onlyCrossedFacesIntersect` pins the
two crossings the example above finds.

---

### `FaceFaceCurve`

An intersection curve from a face-face intersection.

```swift
public struct FaceFaceCurve: Sendable {
    public let start: SIMD3<Double>?
    public let end: SIMD3<Double>?
}
```

---

#### `FaceFaceCurve.start`

Start point of the intersection curve, or `nil` if the curve is unbounded.

```swift
public let start: SIMD3<Double>?
```

#### `FaceFaceCurve.end`

End point of the intersection curve, or `nil` if the curve is unbounded.

```swift
public let end: SIMD3<Double>?
```

---

### `FaceFacePoint`

An intersection point from a face-face intersection.

```swift
public struct FaceFacePoint: Sendable {
    public let pointOnFace1: SIMD3<Double>
    public let pointOnFace2: SIMD3<Double>
}
```

---

#### `FaceFacePoint.pointOnFace1`

The coincident point's coordinates as evaluated on the first face.

```swift
public let pointOnFace1: SIMD3<Double>
```

#### `FaceFacePoint.pointOnFace2`

The coincident point's coordinates as evaluated on the second face.

```swift
public let pointOnFace2: SIMD3<Double>
```

---

### `FaceFaceResult`

Result of a face-face intersection.

```swift
public struct FaceFaceResult: Sendable {
    public let curves: [FaceFaceCurve]
    public let points: [FaceFacePoint]
    public let isTangent: Bool
}
```

| Field | Meaning |
|---|---|
| `curves` | Intersection curves between the two faces. |
| `isTangent` | `true` if the two faces are tangent at the intersection rather than transversally crossing. |

#### `Shape.FaceFaceResult.isTangent`

---

### `faceFaceIntersection(with:tolerance:)`

Intersect two faces to find intersection curves and points.

```swift
public func faceFaceIntersection(with other: Shape, tolerance: Double = 1e-7) -> FaceFaceResult?
```

- **Parameters:** `other`, second face. `tolerance`, approximation tolerance.
- **Returns:** `FaceFaceResult`, or `nil` on failure.
- **OCCT:** `IntTools_FaceFace`
- **Example:**
  ```swift
  if let r = f1.faceFaceIntersection(with: f2) {
      print(r.curves.count, r.isTangent)
  }
  ```

---

### `classifyPoint2d(u:v:tolerance:)`

Classify a UV point relative to a face boundary in parameter space.

```swift
public func classifyPoint2d(u: Double, v: Double, tolerance: Double = 1e-6) -> OCCTSwift.PointClassification
```

Answers the same "in/on/out of the face boundary" question as `Face.classify(u:v:tolerance:)` (see
"Shape-Healing") and `Shape.classifyPoint2D(faceIndex:u:v:tolerance:)` (see
"Document-Math-Bounds"), both backed by `BRepClass_FaceClassifier`/`BRepClass_FClassifier`. This
method's default used to be `1e-7`, an order of magnitude tighter than the other two's `1e-6`;
aligned to `1e-6` (#840). `isHole(tolerance:)` below, this method's own `IntTools_FClass2d`
file-neighbor, keeps its `1e-7` default deliberately, it answers a different question.

- **Parameters:** `u`/`v`, UV coordinates. `tolerance`, classification tolerance (default 1e-6).
- **Returns:** `.inside`, `.onBoundary`, `.outside`, or `.unknown`.
- **OCCT:** `IntTools_FClass2d::Perform`
- **Example:**
  ```swift
  let c = face.classifyPoint2d(u: 0.5, v: 0.5)
  ```

---

### `isHole(tolerance:)`

Check if a face represents a hole (inner-wire orientation).

```swift
public func isHole(tolerance: Double = 1e-7) -> Bool
```

- **Returns:** `true` if the face is classified as a hole.
- **OCCT:** `IntTools_FClass2d` (IsHole query)
- **Example:**
  ```swift
  if face.isHole() { }
  ```

---

## BOPAlgo Builder

### `buildFaces(from:)`

Build faces from edges that lie on this face's surface.

```swift
public func buildFaces(from edges: [Shape]) -> [Shape]?
```

- **Parameters:** `edges`, edge shapes on this face's surface.
- **Returns:** Array of result face shapes, or `nil` on failure.
- **OCCT:** `BOPAlgo_BuilderFace`
- **Example:**
  ```swift
  if let faces = face.buildFaces(from: edges) { }
  ```

---

### `Shape.buildSolids(from:)`

Build solids from a closed set of faces.

```swift
public static func buildSolids(from faces: [Shape]) -> [Shape]?
```

- **Parameters:** `faces`, face shapes forming closed volumes.
- **Returns:** Array of result solid shapes, or `nil` on failure.
- **OCCT:** `BOPAlgo_BuilderSolid`
- **Example:**
  ```swift
  if let solids = Shape.buildSolids(from: faces) { }
  ```

---

### `splitShell()`

Split a shell into connected components.

```swift
public func splitShell() -> [Shape]?
```

- **Returns:** Array of shell shapes (one per connected component), or `nil` on failure.
- **OCCT:** `BOPAlgo_ShellSplitter`
- **Example:**
  ```swift
  if let shells = shell.splitShell() { }
  ```

---

### `edgesToWires(tolerance:)`

Connect a compound of edges into wires.

```swift
public func edgesToWires(tolerance: Double = 1e-7) -> Shape?
```

- **Parameters:** `tolerance`, edge connection tolerance.
- **Returns:** Compound of wires, or `nil` on failure.
- **OCCT:** `BOPAlgo_Tools::EdgesToWires`
- **Example:**
  ```swift
  if let wires = edgeCompound.edgesToWires() { }
  ```

---

### `wiresToFaces(tolerance:)`

Build planar faces from a compound of wires.

```swift
public func wiresToFaces(tolerance: Double = 1e-7) -> Shape?
```

- **Parameters:** `tolerance`, face building tolerance.
- **Returns:** Compound of faces, or `nil` on failure.
- **OCCT:** `BOPAlgo_Tools::WiresToFaces`
- **Example:**
  ```swift
  if let faces = wireCompound.wiresToFaces() { }
  ```

---

## BOPTools

### `Shape.normalOnEdge(edge:face:)`

Get the normal to a face at an edge location.

```swift
public static func normalOnEdge(edge: Shape, face: Shape) -> SIMD3<Double>?
```

- **Parameters:** `edge`, edge on the face. `face`, containing face.
- **Returns:** Unit normal direction, or `nil` on failure.
- **OCCT:** `BOPTools_AlgoTools3D::GetNormalToFaceOnEdge`
- **Example:**
  ```swift
  if let n = Shape.normalOnEdge(edge: e, face: f) { }
  ```

---

### `pointInFace()`

Find a point strictly inside this face.

```swift
public func pointInFace() -> SIMD3<Double>?
```

- **Returns:** A 3D point in the interior of this face, or `nil` on failure.
- **OCCT:** `BOPTools_AlgoTools3D::PointInFace`
- **Example:**
  ```swift
  if let pt = face.pointInFace() { }
  ```

---

### `isEmpty`

Check if this shape has no sub-shapes.

```swift
public var isEmpty: Bool { get }
```

- **OCCT:** `BOPTools_AlgoTools3D::IsEmptyShape`
- **Example:**
  ```swift
  if shape.isEmpty { }
  ```

---

### `isOpenShell`

Check if this shell is open (not all edges shared by two faces).

```swift
public var isOpenShell: Bool { get }
```

- **OCCT:** `BOPTools_AlgoTools::IsOpenShell`
- **Example:**
  ```swift
  if shell.isOpenShell { }
  ```

---

## IntTools\_BeanFaceIntersector

### `BeanFaceIntersection`

Result of an edge-face coincidence check.

```swift
public struct BeanFaceIntersection: Sendable {
    public let ranges: [(first: Double, last: Double)]
    public let minSquareDistance: Double?
}
```

| field | meaning |
|---|---|
| `ranges` | Coincident `(first, last)` parameter ranges on the edge curve where it lies on the face. |
| `minSquareDistance` | Minimum squared distance between the edge curve and the face surface, or `nil` when the kernel measured none. `IntTools_BeanFaceIntersector` initialises its minimum to `RealLast()` and leaves it there on every path that evaluates no distance, which on the pinned kernel is every path, coincidence found or not (#2943). |

*(Per-field anchors below, for cross-reference; the table above has the actual meaning of each.)*

#### `minSquareDistance`

---

### `Shape.beanFaceIntersect(edge:face:)`

Find coincident parameter ranges where an edge lies on a face surface. The search covers the
edge's whole `BRep_Tool::Range`: a "bean" is a part of an edge, so OCCT leaves the interval to the
caller and both of its own callers pass the edge's full range (#2943).

```swift
public static func beanFaceIntersect(edge: Shape, face: Shape) -> BeanFaceIntersection?
```

- **Parameters:** `edge`, edge curve to test. `face`, face surface to test against.
- **Returns:** Ranges of coincidence and minimum squared distance, or `nil` when either shape is
  not of the required type or the kernel does not complete.
- **OCCT:** `IntTools_BeanFaceIntersector`
- **Example:**
  ```swift
  if let plane = Surface.plane(origin: .zero, normal: SIMD3(0, 0, 1)),
      let face = Shape.face(from: plane, uRange: -10...10, vRange: -10...10),
      let e = Shape.edgeFromPoints(SIMD3(-3, 0, 0), SIMD3(3, 0, 0)),
      let r = Shape.beanFaceIntersect(edge: e, face: face)
  {
      // The edge lies in the plane, so the whole of it is coincident: 1 (0.0, 6.0).
      print(r.ranges.count, r.ranges.first?.first ?? -1, r.ranges.first?.last ?? -1)
  }
  ```

---

## BOPAlgo\_WireSplitter

### `Shape.makeWire(from:)`

Assemble edges into a connected wire using BOPAlgo_WireSplitter.

```swift
public static func makeWire(from edges: [Shape]) -> Shape?
```

- **Parameters:** `edges`, array of edge shapes to connect.
- **Returns:** Result wire as shape, or `nil` on failure.
- **OCCT:** `BOPAlgo_WireSplitter::MakeWire`
- **Example:**
  ```swift
  if let wire = Shape.makeWire(from: [e1, e2, e3]) { }
  ```

---

## BRepFeat\_SplitShape

### `splitByEdge(_:onFace:)`

Split this shape by adding an edge to a face.

```swift
public func splitByEdge(_ edge: Shape, onFace face: Shape) -> Shape?
```

- **Parameters:** `edge`, edge to add as a split line. `face`, face the edge lies on.
- **Returns:** Result shape with the split face, or `nil` on failure.
- **OCCT:** `BRepFeat_SplitShape`
- **Example:**
  ```swift
  if let split = solid.splitByEdge(e, onFace: face) { }
  ```

---

### `splitByWire(_:onFace:)`

Split this shape by adding a wire to a face.

```swift
public func splitByWire(_ wire: Shape, onFace face: Shape) -> Shape?
```

- **Parameters:** `wire`, wire to split along. `face`, face the wire lies on.
- **Returns:** Result shape with split face, or `nil` on failure.
- **OCCT:** `BRepFeat_SplitShape`
- **Example:**
  ```swift
  if let split = solid.splitByWire(w, onFace: face) { }
  ```

---

### `SplitShapeResult`

Result of a multi-pair split-shape operation.

```swift
public struct SplitShapeResult: Sendable {
    public let shape: Shape
    public let leftFaces: [Shape]
    public let rightFaces: [Shape]
}
```

---

#### `SplitShapeResult.shape`

The resulting shape after all edge-on-face pairs have been split in.

```swift
public let shape: Shape
```

#### `SplitShapeResult.leftFaces`

The faces `BRepFeat_SplitShape::Left()` classified as lying on the left side of the splitting edges.

```swift
public let leftFaces: [Shape]
```

#### `SplitShapeResult.rightFaces`

The faces `BRepFeat_SplitShape::Right()` classified as lying on the right side of the splitting edges.

```swift
public let rightFaces: [Shape]
```

---

### `splitWithSides(edgesOnFaces:)`

Split this shape with multiple edge-on-face pairs, returning left/right face classifications.

```swift
public func splitWithSides(edgesOnFaces: [(edge: Shape, face: Shape)]) -> SplitShapeResult?
```

- **Parameters:** `edgesOnFaces`, array of `(edge, face)` pairs; each edge is added to the corresponding face.
- **Returns:** Split result with the resulting shape and left/right face arrays, or `nil` on failure.
- **OCCT:** `BRepFeat_SplitShape` with `Left()`/`Right()` queries
- **Example:**
  ```swift
  if let r = solid.splitWithSides(edgesOnFaces: [(edge: e, face: f)]) {
      print(r.leftFaces.count, r.rightFaces.count)
  }
  ```

---

## BRepFeat\_MakeCylindricalHole

OCCT's dedicated feature-drilling operator. It wants a **solid**: every extent but `.throughAll`
reports `.invalidPlacement` for a shell or a face.

This is a different contract from
[`drilled(at:direction:radius:depth:)`](Shape-Features.md#drilledatdirectionradiusdepth), not a
better one, #496 measured six requests where the two disagree. Reach for this family when the
solid's own faces should bound the hole, or when you need a diagnosis of *why* a drill is impossible;
reach for `drilled` when the hole starts where you say it starts, when the input is not a solid, or
when an over-long depth should simply drill through. Full measurements:
[`Scripts/repro/496-drill-hole-contracts/`](https://github.com/SecondMouseAU/OCCTSwift/tree/main/Scripts/repro/496-drill-hole-contracts).

`radius` must exceed `Precision::Confusion` (1e-7) for every spelling below. Under that, OCCT reports
`BRepFeat_NoError` and hands back the **undrilled input**, so the bridge rejects it (#496).

### `CylindricalHoleExtent`

How a feature-drilled hole is bounded. The five modes are not interchangeable.

```swift
public enum CylindricalHoleExtent: Sendable, Equatable {
    case throughAll
    case untilEnd
    case thruNext
    case blind(depth: Double)
    case range(from: Double, to: Double)
}
```

| case | OCCT | bounded by |
|---|---|---|
| `.throughAll` | `Perform(R)` | nothing, an **infinite** cylinder, **both ways** along the axis. The origin anchors the axis; it is not where the hole starts. The only extent that tolerates a non-solid input. |
| `.untilEnd` | `PerformUntilEnd(R)` | the stock's own first and last faces along the axis. The forward-bounded through hole most callers reach for `.throughAll` expecting. |
| `.thruNext` | `PerformThruNext(R)` | the next face after the origin. |
| `.blind(depth:)` | `PerformBlind(R, depth)` | `depth`, measured from the axis origin. The **only** extent that can report `.holeTooLong`: a depth that would leave the far side of the stock is refused rather than drilled through. |
| `.range(from:to:)` | `Perform(R, PFrom, PTo)` | the entry/exit **face pair** the parameter window selects. |

`.range` is the subtle one: the window **chooses a face pair, it does not trim the cut**. A window
lying strictly inside one body still drills all the way through that body; a window naming no face
pair (the gap between two plates) is `.invalidPlacement`. Its use is picking *which* body to drill in
a stack, a window over one plate drills that plate, one spanning several drills all of them.

On a stack, every extent that bounds the hole by the stock's own faces drills every body the axis
crosses: `.untilEnd`, a spanning `.range`, `.throughAll` and `drilled(at:…)` all agree. Until the
kernel patch carried for [#532](https://github.com/SecondMouseAU/OCCTSwift/issues/532) they did not,
`.untilEnd`, `.range` and `.blind(depth:)` reported `.noError` while removing **no material at all**,
because OCCT selected which piece of its drilling tool to keep from the *cut result* rather than from
the split tool.

The three cases the table above covers are `.thruNext`, `.untilEnd`, `.range(from:to:)` and
`.blind(depth:)`; `.blind` bores to a fixed depth from the placement, and `.range` is the one whose
two parameters are measured along the axis rather than from the face.

`bridgeParameters` (`var bridgeParameters: (mode: Int32, p0: Double, p1: Double)`) is `internal`,
not public API: it is the `(mode, p0, p1)` triple the bridge call reads, one row per case above.

---
### `cylindricalHole(axisOrigin:axisDirection:radius:extent:)`

Drill a cylindrical hole bounded by `extent`.

```swift
public func cylindricalHole(axisOrigin: SIMD3<Double>, axisDirection: SIMD3<Double>,
                            radius: Double, extent: CylindricalHoleExtent) -> Shape?
```

- **Parameters:** `axisOrigin`, hole axis origin. `axisDirection`, hole axis direction, any non-zero vector. `radius`, hole radius, above `Precision::Confusion`. `extent`, where the hole stops.
- **Returns:** Shape with hole, or `nil` on failure. Ask `cylindricalHoleStatus(…extent:)` when you need to know *why*; `nil` collapses every reason into one.
- **OCCT:** `BRepFeat_MakeCylindricalHole::Perform` / `PerformUntilEnd` / `PerformThruNext` / `PerformBlind`, per `extent`
- **Example:**
  ```swift
  let plate = Shape.box(width: 50, height: 50, depth: 20)!
  let origin = SIMD3<Double>(0, 0, 15)   // 5mm above the top face
  let axis = SIMD3<Double>(0, 0, -1)

  // Bounded by the plate's own entry and exit faces:
  let through = plate.cylindricalHole(axisOrigin: origin, axisDirection: axis,
                                      radius: 5, extent: .untilEnd)

  // A 6mm-deep blind hole, measured from the origin, so 1mm into the plate:
  let blind = plate.cylindricalHole(axisOrigin: origin, axisDirection: axis,
                                    radius: 5, extent: .blind(depth: 6))
  ```

---

### `cylindricalHoleStatus(axisOrigin:axisDirection:radius:extent:)`

Ask what the matching drill would report, without building the result.

```swift
public func cylindricalHoleStatus(axisOrigin: SIMD3<Double>, axisDirection: SIMD3<Double>,
                                  radius: Double,
                                  extent: CylindricalHoleExtent) -> CylindricalHoleStatus
```

The extent is part of the question, because the answer depends on it: a radius wider than the whole
solid is `.noError` for `.throughAll` and `.invalidPlacement` for `.thruNext`, and `.holeTooLong`
exists only under `.blind(depth:)`.

- **Returns:** `.noError` **if and only if** `cylindricalHole(…extent:)` would return a shape for the same request.
- **OCCT:** `BRepFeat_MakeCylindricalHole::Status` after the matching `Perform*`
- **Example:**
  ```swift
  let origin = SIMD3<Double>(0, 0, 11), axis = SIMD3<Double>(0, 0, -1)
  if plate.cylindricalHoleStatus(axisOrigin: origin, axisDirection: axis,
                                 radius: 5, extent: .blind(depth: 100)) == .holeTooLong {
      // too deep for this stock, drill it through instead
  }
  ```

---

### `CylindricalHoleStatus`

Status result for a cylindrical hole operation.

```swift
public enum CylindricalHoleStatus: Int32, Sendable {
    case noError = 0
    case invalidPlacement = 1
    case holeTooLong = 2
    case unknown = 3
}
```

- `.invalidPlacement` also covers a request with no axis direction, or a radius at or below `Precision::Confusion`.
- `.holeTooLong` is reachable only through `.blind(depth:)`.

---

#### `CylindricalHoleStatus.noError`

The request is drillable.

```swift
case noError = 0
```

#### `CylindricalHoleStatus.invalidPlacement`

The axis does not meet the shape in a way this extent can use, including a request with no axis direction, or a radius at or below `Precision::Confusion`.

```swift
case invalidPlacement = 1
```

#### `CylindricalHoleStatus.holeTooLong`

A `.blind(depth:)` depth that would leave the far side of the stock. Only that extent produces this status.

```swift
case holeTooLong = 2
```

#### `CylindricalHoleStatus.unknown`

OCCT raised something the bridge does not recognise.

```swift
case unknown = 3
```

---

### `cylindricalHole(axisOrigin:axisDirection:radius:)`

Drill a through cylindrical hole in this shape. Convenience for `extent: .throughAll`.

```swift
public func cylindricalHole(axisOrigin: SIMD3<Double>, axisDirection: SIMD3<Double>, radius: Double) -> Shape?
```

- **Parameters:** `axisOrigin`, hole axis origin. `axisDirection`, hole axis direction. `radius`, hole radius.
- **Returns:** Shape with hole, or `nil` on failure.
- **OCCT:** `BRepFeat_MakeCylindricalHole::Perform`, an **infinite** cylinder both ways along the axis. For a hole bounded by the stock's own faces, use `extent: .untilEnd`.
- **Example:**
  ```swift
  if let holed = solid.cylindricalHole(axisOrigin: .zero, axisDirection: SIMD3(0,0,1), radius: 5) { }
  ```

---

### `cylindricalHoleBlind(axisOrigin:axisDirection:radius:depth:)`

Drill a blind cylindrical hole to a specified depth. Convenience for `extent: .blind(depth:)`.

```swift
public func cylindricalHoleBlind(axisOrigin: SIMD3<Double>, axisDirection: SIMD3<Double>, radius: Double, depth: Double) -> Shape?
```

- **Parameters:** `depth`, hole depth, measured **from the axis origin**.
- **Returns:** Shape with blind hole, or `nil` on failure, including a `depth` that would leave the far side of the stock, which is refused rather than drilled through (`.holeTooLong`).
- **OCCT:** `BRepFeat_MakeCylindricalHole::PerformBlind`
- **Example:**
  ```swift
  if let holed = solid.cylindricalHoleBlind(axisOrigin: .zero, axisDirection: SIMD3(0,0,1), radius: 5, depth: 10) { }
  ```

---

### `cylindricalHoleThruNext(axisOrigin:axisDirection:radius:)`

Drill a cylindrical hole through to the next face encountered. Convenience for `extent: .thruNext`.

```swift
public func cylindricalHoleThruNext(axisOrigin: SIMD3<Double>, axisDirection: SIMD3<Double>, radius: Double) -> Shape?
```

- **Returns:** Shape with hole stopping at the first inner face, or `nil` on failure.
- **OCCT:** `BRepFeat_MakeCylindricalHole::PerformThruNext`
- **Example:**
  ```swift
  if let holed = solid.cylindricalHoleThruNext(axisOrigin: .zero, axisDirection: SIMD3(0,1,0), radius: 3) { }
  ```

---

### `cylindricalHoleStatus(axisOrigin:axisDirection:radius:)`

Check whether a **through-all** cylindrical hole can be drilled, without modifying the shape.

```swift
public func cylindricalHoleStatus(axisOrigin: SIMD3<Double>, axisDirection: SIMD3<Double>, radius: Double) -> CylindricalHoleStatus
```

Answers for `.throughAll` only. Pass the extent you are actually about to drill to
`cylindricalHoleStatus(…extent:)`: this spelling reports `.noError` for requests that
`cylindricalHoleThruNext` and `cylindricalHoleBlind` then refuse.

- **Returns:** A `CylindricalHoleStatus` indicating through-all feasibility.
- **OCCT:** `BRepFeat_MakeCylindricalHole` (status query)
- **Example:**
  ```swift
  let s = solid.cylindricalHoleStatus(axisOrigin: .zero, axisDirection: SIMD3(0,0,1), radius: 5)
  if s == .noError { }
  ```

---

## BRepFeat\_Gluer

### `glue(_:facePairs:)`

Glue another shape onto this shape by binding matching face pairs.

```swift
public func glue(_ gluedShape: Shape, facePairs: [(base: Shape, glued: Shape)]) -> Shape?
```

- **Parameters:** `gluedShape`, shape to merge onto this one. `facePairs`, matching face pairs: `base` from this shape, `glued` from `gluedShape`.
- **Returns:** Glued result shape, or `nil` on failure.
- **OCCT:** `BRepFeat_Gluer`
- **Example:**
  ```swift
  if let r = base.glue(toAttach, facePairs: [(base: bf, glued: gf)]) { }
  ```

---

## LocOpe\_WiresOnShape + LocOpe\_Spliter

### `LocOpeSplitResult`

Result of a `LocOpe_Spliter` operation.

```swift
public struct LocOpeSplitResult: Sendable {
    public let shape: Shape
    public let directLeftFaces: [Shape]
}
```

---

#### `LocOpeSplitResult.shape`

The resulting shape after all wire-on-face pairs have been split in.

```swift
public let shape: Shape
```

#### `LocOpeSplitResult.directLeftFaces`

The faces `LocOpe_Spliter::DirectLeft()` classified as lying directly to the left of the splitting wires.

```swift
public let directLeftFaces: [Shape]
```

---

### `locOpeSplit(wiresOnFaces:)`

Split this shape by projecting wires onto specific faces using `LocOpe_Spliter`.

```swift
public func locOpeSplit(wiresOnFaces: [(wire: Shape, face: Shape)]) -> LocOpeSplitResult?
```

- **Parameters:** `wiresOnFaces`, pairs binding each wire to the face it lies on.
- **Returns:** Split result with direct-left faces, or `nil` on failure.
- **OCCT:** `LocOpe_WiresOnShape` + `LocOpe_Spliter`
- **Note:** Each pair contributes only the **first** wire of its `wire` shape. A pair whose
  shape holds several wires binds one of them and ignores the rest; give each wire its own
  pair. A pair whose shape holds no wire at all is skipped silently. (#443 audit)
- **Example:**
  ```swift
  if let r = solid.locOpeSplit(wiresOnFaces: [(wire: w, face: f)]) {
      print(r.directLeftFaces.count)
  }
  ```

---

### `locOpeSplitAuto(wires:)`

Split this shape by automatically projecting wires onto faces.

```swift
public func locOpeSplitAuto(wires: [Shape]) -> Shape?
```

- **Parameters:** `wires`, wires to project and split by; faces are determined automatically.
- **Returns:** Result shape, or `nil` on failure.
- **OCCT:** `LocOpe_WiresOnShape::BindAll` + `LocOpe_Spliter`
- **Example:**
  ```swift
  if let r = solid.locOpeSplitAuto(wires: [w]) { }
  ```

---

## LocOpe\_Gluer

### `locOpeGlue(_:facePairs:edgePairs:)`

Glue another shape onto this shape using `LocOpe_Gluer` with optional edge binding.

```swift
public func locOpeGlue(_ gluedShape: Shape,
                       facePairs: [(base: Shape, glued: Shape)],
                       edgePairs: [(base: Shape, glued: Shape)] = []) -> Shape?
```

- **Parameters:** `gluedShape`, shape to glue. `facePairs`, at least one required matching face pair. `edgePairs`, optional edge pairs for precise alignment.
- **Returns:** Result shape, or `nil` on failure (including empty `facePairs`).
- **OCCT:** `LocOpe_Gluer`
- **Example:**
  ```swift
  if let r = base.locOpeGlue(toGlue, facePairs: [(base: bf, glued: gf)]) { }
  ```

---

## ChFi2d\_Builder

All `ChFi2d_Builder` methods operate exclusively on **planar faces**, not solids. Extract the target face first if working from a solid.

### `addFillet2d(vertexIndex:radius:)`

Add a 2D fillet at a vertex on a planar face.

```swift
public func addFillet2d(vertexIndex: Int, radius: Double) -> Shape?
```

- **Parameters:** `vertexIndex`, 0-based vertex index. `radius`, fillet radius.
- **Returns:** Result face with fillet, or `nil` if the shape is not a planar face.
- **OCCT:** `ChFi2d_Builder::AddFillet`
- **Example:**
  ```swift
  let face = solid.subShapes(ofType: .face)[0]
  if let filleted = face.addFillet2d(vertexIndex: 0, radius: 1.0) { }
  ```

---

### `addChamfer2d(edge1Index:edge2Index:d1:d2:)`

Add a 2D chamfer between two edges on a planar face.

```swift
public func addChamfer2d(edge1Index: Int, edge2Index: Int, d1: Double, d2: Double) -> Shape?
```

- **Parameters:** `edge1Index`/`edge2Index`, 0-based edge indices. `d1`/`d2`, chamfer distances on each edge.
- **Returns:** Result face with chamfer, or `nil` on failure.
- **OCCT:** `ChFi2d_Builder::AddChamfer`
- **Example:**
  ```swift
  if let ch = face.addChamfer2d(edge1Index: 0, edge2Index: 1, d1: 1.0, d2: 1.0) { }
  ```

---

### `addChamfer2dAngle(edgeIndex:vertexIndex:distance:angle:)`

Add a 2D chamfer defined by distance and angle on a planar face.

```swift
public func addChamfer2dAngle(edgeIndex: Int, vertexIndex: Int, distance: Double, angle: Double) -> Shape?
```

- **Parameters:** `edgeIndex`, reference edge. `vertexIndex`, vertex to chamfer. `distance`, distance on the edge. `angle`, chamfer angle in radians.
- **Returns:** Result face with chamfer, or `nil` on failure.
- **OCCT:** `ChFi2d_Builder::AddChamfer` (distance + angle)
- **Example:**
  ```swift
  if let ch = face.addChamfer2dAngle(edgeIndex: 0, vertexIndex: 1, distance: 1.0, angle: .pi/4) { }
  ```

---

### `modifyFillet2d(originalFace:filletEdgeIndex:newRadius:)`

Modify an existing fillet radius on a face.

```swift
public func modifyFillet2d(originalFace: Shape, filletEdgeIndex: Int, newRadius: Double) -> Shape?
```

- **Parameters:** `originalFace`, face before the fillet was added. `filletEdgeIndex`, 0-based index of the fillet edge in `self`. `newRadius`, new fillet radius.
- **Returns:** Result face with modified fillet, or `nil` on failure.
- **OCCT:** `ChFi2d_Builder::ModifyFillet`
- **Example:**
  ```swift
  if let modified = filletedFace.modifyFillet2d(originalFace: original, filletEdgeIndex: 0, newRadius: 2.0) { }
  ```

---

### `removeFillet2d(originalFace:filletEdgeIndex:)`

Remove a fillet from a face, restoring the original corner.

```swift
public func removeFillet2d(originalFace: Shape, filletEdgeIndex: Int) -> Shape?
```

- **Parameters:** `originalFace`, face before the fillet. `filletEdgeIndex`, 0-based fillet edge index in `self`.
- **Returns:** Face with fillet removed, or `nil` on failure.
- **OCCT:** `ChFi2d_Builder::RemoveFillet`
- **Example:**
  ```swift
  if let r = filletedFace.removeFillet2d(originalFace: original, filletEdgeIndex: 0) { }
  ```

---

### `removeChamfer2d(originalFace:chamferEdgeIndex:)`

Remove a chamfer from a face.

```swift
public func removeChamfer2d(originalFace: Shape, chamferEdgeIndex: Int) -> Shape?
```

- **Parameters:** `originalFace`, face before the chamfer. `chamferEdgeIndex`, 0-based chamfer edge index in `self`.
- **Returns:** Face with chamfer removed, or `nil` on failure.
- **OCCT:** `ChFi2d_Builder::RemoveChamfer`
- **Example:**
  ```swift
  if let r = chamferedFace.removeChamfer2d(originalFace: original, chamferEdgeIndex: 0) { }
  ```

---

## ChFi2d\_ChamferAPI

### `Chamfer2DEdgeResult`

Result of a standalone 2D chamfer between two edges.

```swift
public struct Chamfer2DEdgeResult: Sendable {
    public let chamferEdge: Shape
    public let modifiedEdge1: Shape
    public let modifiedEdge2: Shape
}
```

---

#### `Chamfer2DEdgeResult.chamferEdge`

The new chamfer edge connecting the two trimmed originals.

```swift
public let chamferEdge: Shape
```

#### `Chamfer2DEdgeResult.modifiedEdge1`

`edge1`, trimmed back by `d1` to meet the chamfer edge.

```swift
public let modifiedEdge1: Shape
```

#### `Chamfer2DEdgeResult.modifiedEdge2`

`edge2`, trimmed back by `d2` to meet the chamfer edge.

```swift
public let modifiedEdge2: Shape
```

---

### `Shape.chamfer2dEdges(edge1:edge2:d1:d2:)`

Create a chamfer between two linear edges using `ChFi2d_ChamferAPI`.

```swift
public static func chamfer2dEdges(edge1: Shape, edge2: Shape, d1: Double, d2: Double) -> Chamfer2DEdgeResult?
```

- **Parameters:** `edge1`/`edge2`, linear edges sharing a vertex. `d1`/`d2`, chamfer distances on each edge.
- **Returns:** `Chamfer2DEdgeResult` with chamfer edge and trimmed originals, or `nil` on failure, including a
  distance that is not finite and above 0 (#3613).
- **OCCT:** `ChFi2d_ChamferAPI`
- **Example:**
  ```swift
  if let r = Shape.chamfer2dEdges(edge1: e1, edge2: e2, d1: 1.0, d2: 1.0) {
      let chamfer = r.chamferEdge
  }
  ```

---

## ChFi2d\_FilletAPI

### `Fillet2DEdgeResult`

Result of a standalone 2D fillet between two edges.

```swift
public struct Fillet2DEdgeResult: Sendable {
    public let filletEdge: Shape
    public let modifiedEdge1: Shape
    public let modifiedEdge2: Shape
    public let solutionCount: Int
}
```

| Field | Meaning |
|---|---|
| `filletEdge` | The new fillet arc edge. |
| `modifiedEdge1` | `edge1`, trimmed to meet the fillet arc. |
| `modifiedEdge2` | `edge2`, trimmed to meet the fillet arc. |

#### `Shape.Fillet2DEdgeResult.modifiedEdge2`

---

### `Shape.fillet2dEdges(edge1:edge2:planeOrigin:planeNormal:radius:nearPoint:)`

Create a fillet between two edges in a plane using `ChFi2d_FilletAPI`.

```swift
public static func fillet2dEdges(edge1: Shape, edge2: Shape,
                                 planeOrigin: SIMD3<Double> = .zero,
                                 planeNormal: SIMD3<Double>,
                                 radius: Double,
                                 nearPoint: SIMD3<Double>) -> Fillet2DEdgeResult?
```

- **Parameters:** `edge1`/`edge2`, edges to fillet. `planeOrigin`, a point on the plane containing the edges (defaults to the world origin; must match the edges' actual plane for edges not passing through `(0,0,0)`, #1459). `planeNormal`, normal of the plane containing the edges. `radius`, fillet radius. `nearPoint`, point near the desired fillet location, used to select among multiple solutions.
- **Returns:** `Fillet2DEdgeResult` with the fillet arc, trimmed edges, and solution count, or `nil` on failure.
- **OCCT:** `ChFi2d_FilletAPI` (selects analytical or iterative algorithm automatically)
- **Example:**
  ```swift
  if let r = Shape.fillet2dEdges(
      edge1: e1, edge2: e2,
      planeOrigin: SIMD3(0, 0, 0),
      planeNormal: SIMD3(0, 0, 1),
      radius: 2.0,
      nearPoint: SIMD3(1, 1, 0)) {
      print(r.solutionCount)
  }
  ```

---

## FilletSurf\_Builder

### `FilletSurfaceInfo`

Geometry information for one computed fillet surface.

```swift
public struct FilletSurfaceInfo: Sendable {
    public let surface: Surface
    public let supportFace1: Shape
    public let supportFace2: Shape
    public let tolerance: Double
    public let firstParameter: Double
    public let lastParameter: Double
    public let startStatus: Int
    public let endStatus: Int
}
```

| Field | Meaning |
|---|---|
| `supportFace1` | The first of the two original faces this fillet surface blends between. |
| `supportFace2` | The second of the two original faces this fillet surface blends between. |
| `tolerance` | Geometric tolerance achieved for this fillet surface. |
| `firstParameter` | The fillet's parameter on the **first edge of the whole request**, not a per-surface value; see the note below. |
| `lastParameter` | The fillet's parameter on the last edge of the whole request; per request, not per surface, for the same reason. |
| `startStatus` | Where the fillet's start section sits relative to the edge it was built on: both extremities on the edge (`0`), one extremity on the edge (`1`), or neither (`2`); see the note below. |
| `endStatus` | The same scale at the fillet's end section. |

`firstParameter` and `lastParameter` come from `FilletSurf_Builder::FirstParameter()` and
`LastParameter()`, which take no surface index. They are the fillet's parameters on the first and
last edge of the whole request, and this struct repeats the same pair into every element rather
than measuring one per surface.

`startStatus`/`endStatus` come from `FilletSurf_Builder::StartSectionStatus()` and
`EndSectionStatus()`, whose enum is `FilletSurf_StatusType`
(`0` = `FilletSurf_TwoExtremityOnEdge`, `1` = `FilletSurf_OneExtremityOnEdge`,
`2` = `FilletSurf_NoExtremityOnEdge`). **They are not on `FilletSurfaceResult.status`'s scale**, and
reading them as if they were is a silent misread rather than an error: that field carries
`FilletSurf_StatusDone` (`0` = ok, `1` = not ok, `2` = partial). The two enums are unrelated and
share the ordinals `0...2`. This table described both as the ok/not-ok/partial scale until #1399
measured the ordinals against the pinned `FilletSurf_StatusType.hxx`
(`Scripts/repro/1399-refman-coverage-unlaned/probe-transcript.txt`).

#### `Shape.FilletSurfaceInfo.endStatus`

---

### `FilletSurfaceResult`

Result of `FilletSurf_Builder` computation.

```swift
public struct FilletSurfaceResult: Sendable {
    public let surfaces: [FilletSurfaceInfo]
    public let status: Int  // 0=ok, 1=notOk, 2=partial
}
```

| Field | Meaning |
|---|---|
| `surfaces` | One `FilletSurfaceInfo` per requested edge that produced a fillet surface. |
| `status` | Overall outcome of the whole computation: `0` = ok, `1` = not ok, `2` = partial. |

That is `FilletSurf_Builder::IsDone()`'s `FilletSurf_StatusDone`, and it is unrelated to
`FilletSurfaceInfo.startStatus`/`endStatus`, which carry `FilletSurf_StatusType` on the same
ordinals.

#### `Shape.FilletSurfaceResult.surfaces`

---

### `filletSurfaces(edges:radius:)`

Compute fillet surface geometry on this shape without modifying its topology.

```swift
public func filletSurfaces(edges: [Shape], radius: Double) -> FilletSurfaceResult?
```

- **Parameters:** `edges`, edges to fillet. `radius`, fillet radius.
- **Returns:** `FilletSurfaceResult` with NURBS fillet surfaces and support faces, or `nil` on total failure. `status == 1` with an empty `surfaces` array also maps to `nil`.
- **OCCT:** `FilletSurf_Builder`
- **Note:** Returns raw surface geometry only; does not produce a new solid. Use `Shape.filleted(edges:radius:)` to produce a filleted solid.
- **Example:**
  ```swift
  if let r = solid.filletSurfaces(edges: [e1, e2], radius: 1.0) {
      for info in r.surfaces {
          print(info.surface, info.tolerance)
      }
  }
  ```
