---
title: Shape. Healing, Recognition & Feature Ops
parent: API Reference
---

# Shape. Healing, Recognition & Feature Ops

This page covers geometry repair, shape upgrade, point classification, proximity, wedge and half-space primitives, sub-shape manipulation, periodic shapes, draft, non-uniform scale, shell/vertex creation, offset, edge fusion, volume building, canonical recognition, wireframe fixing, boolean validation, splits, multi-tool booleans, feature operations, and per-input boolean history for [`Shape`](Shape.md). For core creation, transforms, and mesh operations see the main `Shape` page (todo).

## Topics

- [Advanced Healing](#advanced-healing) · [A Face With No Surface](#a-face-with-no-surface-and-which-shapecustom-operations-refuse-one) · [Point Classification](#point-classification) · [Shape Proximity](#shape-proximity) · [Wedge Primitive](#wedge-primitive) · [NURBS Conversion](#nurbs-conversion) · [Fast Sewing](#fast-sewing) · [Normal Projection](#normal-projection) · [Half-Space](#half-space) · [Sub-Shape Replacement](#sub-shape-replacement) · [Periodic Shapes](#periodic-shapes) · [Draft from Shape](#draft-from-shape) · [Non-Uniform Scale](#non-uniform-scale) · [Shell & Vertex Creation](#shell--vertex-creation) · [Simple Offset](#simple-offset) · [Middle Path](#middle-path) · [Fuse Edges](#fuse-edges) · [Volume from Faces](#volume-from-faces) · [Shape Contents](#shape-contents) · [Canonical Recognition](#canonical-recognition) · [Find Surface](#find-surface) · [Fix Wireframe](#fix-wireframe) · [Remove Internal Wires](#remove-internal-wires) · [Contiguous Edges](#contiguous-edges) · [Quilt Faces](#quilt-faces) · [Fix Small Faces](#fix-small-faces) · [Remove Locations](#remove-locations) · [Revolution from Curve](#revolution-from-curve) · [Linear Rib Feature](#linear-rib-feature) · [Revolution Form Feature](#revolution-form-feature) · [Draft Prism Feature](#draft-prism-feature) · [Revolution Feature](#revolution-feature) · [Face from Surface](#face-from-surface) · [Edges to Faces](#edges-to-faces) · [Shape-to-Shape Section](#shape-to-shape-section) · [Boolean Pre-Validation](#boolean-pre-validation) · [Split Shape by Wire](#split-shape-by-wire) · [Split by Angle](#split-by-angle) · [Drop Small Edges](#drop-small-edges) · [Multi-Tool Boolean Fuse](#multi-tool-boolean-fuse) · [Multi-Offset Wire](#multi-offset-wire) · [Cylindrical Projection](#cylindrical-projection) · [Same Parameter](#same-parameter) · [Conical Projection](#conical-projection) · [Encode Regularity](#encode-regularity) · [Update Tolerances](#update-tolerances) · [Divide by Number](#divide-by-number) · [Boolean with History](#boolean-with-history)

---

## Advanced Healing

### `ParametricContinuity`

Minimum parametric continuity to require of a piece of geometry. Shared by every operation
that splits, approximates or simplifies against a continuity floor:
`Shape.bsplineRestriction(...)`, `Curve3D.approxWithDetails(...)`,
`Surface.approxWithDetails(tolerance:uContinuity:vContinuity:...)` and the whole BSpline
knot-splitting family: `Curve3D.continuityBreaks(minContinuity:)`,
`Curve2D.splitIndicesAtDiscontinuities(continuity:)`,
`Surface.knotSplitting(uContinuity:vContinuity:)`, `LawFunction.knotSplitting(continuityOrder:)`
and `LawFunction.knotSplitParameters(continuityOrder:)`.

`Shape.divided(at:)` used to be one of these too, but #438 widened it to the strict superset
[`Shape.ContinuityLevel`](Shape-Measurement.md#continuitylevel), see
[`divided(at:tolerance:)`](#dividedattolerance) below.

What the value becomes depends on the consumer. Most decode it to a `GeomAbs_Shape` (`GeomAbs_C0`
through `GeomAbs_C3`); the knot-splitting family instead passes it to OCCT as a literal derivative
order against the geometry's own degree, so `.c3` is exact for a cubic but is the strictest question
askable of a degree-4-or-higher BSpline (#480). Each API's own page states its measured domain.

```swift
public enum ParametricContinuity: Int32, Sendable, CaseIterable {
    case c0 = 0   // positional
    case c1 = 1   // first derivative
    case c2 = 2   // second derivative
    case c3 = 3   // third derivative
}
```

> **Renamed in #398.** This type used to be called `GeometricContinuity`, which was a misnomer:
> the value maps to `GeomAbs_C0...C3`, so it is *parametric* continuity (equal derivative
> vectors), not the geometric G0/G1/G2 constraint order of
> [`SurfaceContinuity`](Shape-Features.md#surfacecontinuity) (parallel tangent directions).
> `GeometricContinuity`, `ApproxContinuity`, `Shape.BSplineContinuity` and
> `Curve3D.ContinuityOrder` were deprecated typealiases of it (no raw value moved), removed at
> v2.0.0 (#784).

---

| Case | Meaning |
|---|---|
| `.c0` | Positional continuity: the two pieces meet. |
| `.c1` | First-derivative continuity: equal tangent vectors, not merely parallel ones. |
| `.c2` | Second-derivative continuity. |
| `.c3` | Third-derivative continuity. |

---

### `divided(at:tolerance:)`

Divide a shape wherever its geometry drops below the required continuity.

```swift
public func divided(at continuity: Shape.ContinuityLevel, tolerance: Double = 1e-7) -> Shape?
```

Sets `ShapeUpgrade_ShapeDivideContinuity`'s boundary, pcurve AND surface criteria together to
`continuity`, plus `SetSurfaceSegmentMode(true)`, the usage OCCT's own shape-healing guide
demonstrates. Until #438 this was one of two public entry points over that same OCCT class:
[`dividedByContinuity(criterion:tolerance:)`](Shape-Measurement.md#dividedbycontinuitycriteriontolerance)
(now deprecated, forwarding here) set only the boundary criterion, leaving pcurve/surface pinned
at the class's own C1 constructor default regardless of the requested continuity, measured
(`Scripts/repro/cluster-d-continuity`) as a flat result across every criterion on a fixture where
this method's own three-criteria behaviour varies (1/4/4/25 faces at C0/C1/C2/C3).

- **Parameters:**
  - `continuity`: target minimum continuity; the shape is split at any face/edge boundary that
    does not meet this standard. `.cn`, `.g1` and `.g2` are accepted in addition to `.c0`...`.c3`
    (#438 widened this from `ParametricContinuity`); OCCT's own criterion setters have no case for
    G1/G2 and would otherwise silently substitute their own C1 default, so those two are decoded
    ahead of the call instead.
  - `tolerance`: tolerance for the continuity check. Defaults to `1e-7`
    (`Precision::Confusion()`), OCCT's own default and this method's behavior before #438 added
    the parameter.
- **Returns:** Divided shape, the unchanged input when nothing needed dividing, or nil on failure.
- **OCCT:** `ShapeUpgrade_ShapeDivideContinuity` (via `OCCTShapeDivide`).
- **Nothing to divide is not a failure (#2769).** A shape with nothing below `continuity` comes
  back unchanged rather than as `nil`. This is the entry point where the whole family's rule is
  written down, because this is the one whose contract was documented the other way round:
  `divided(at:tolerance:)` promised "`nil` if no divisions were needed **or** on failure", so a
  caller may have been reading that `nil` as the no-op signal.

  OCCT distinguishes three outcomes, and the bridge now distinguishes the same three:

  | `Perform()` | `Status(ShapeExtend_FAIL)` | meaning | this method returns |
  |---|---|---|---|
  | `true` | `false` | something was divided | the divided shape |
  | `false` | `false` | nothing needed dividing | the **input shape**, unchanged |
  | `false` | `true` | the operation failed | `nil` |

  The two-part test is OCCT's own, not an inference from `Perform()`'s return statement.
  `ShapeProcess_OperLibrary.cxx` is the shape-processing library STEP and IGES import healing runs
  through, and all five of its `ShapeUpgrade_ShapeDivide`-family call sites are
  `if (!tool.Perform() && tool.Status(ShapeExtend_FAIL)) return false;` followed by
  `ctx->SetResult(tool.Result());`. The DRAW commands agree from the other side
  (`SWDRAW_ShapeUpgrade.cxx`): `Perform()`, then `Result()`, then `Status(...)` reported separately.
  `ShapeExtend_FAIL` is the any-of-`FAIL1`..`FAIL8` aggregate from `ShapeExtend_Status.hxx`.

  Every entry point over this family follows the same rule: [`splitByAngle(_:)`](#splitbyangle_),
  [`dividedByNumber(_:)`](#dividedbynumber_),
  [`dividedClosedEdges(splitPoints:)`](Shape-Measurement.md#dividedclosededgessplitpoints),
  [`dividedByParts(_:)`](Shape-Measurement.md#dividedbyparts_),
  [`dividedByArea(maxArea:)`](Shape-Measurement.md#dividedbyareamaxarea),
  [`dividedClosedFaces(splitPoints:)`](Shape-Measurement.md#dividedclosedfacessplitpoints),
  [`convertedToBezier`](Shape-Measurement.md#convertedtobezier),
  [`convertCurves3dToBezier`](Shape-Builders-2.md#convertcurves3dtobezierlinemodecirclemodeconicmode)
  and [`convertSurfacesToBezier`](Shape-Builders-2.md#convertsurfacestobezierplanemoderevolutionmodeextrusionmodebsplinemode).
  Measured per wrapper, with all three columns above, in
  `Scripts/repro/2765-convert-to-bezier-perform/` (`siblings.mm` and the transcript in its
  `README.md`).

  The `false`/`true` row has **no test**: against the pinned kernel no input was found that sets
  `Status(ShapeExtend_FAIL)` through any of these entry points. The repro `README.md` records what
  was tried.
- **Example:**
  ```swift
  if let divided = myShape.divided(at: .c1) {
      // faces now have at least C1 continuity boundaries
  }

  let box = Shape.box(width: 10, height: 20, depth: 30)!
  if let unchanged = box.divided(at: .c0) {
      print(unchanged.isSame(as: box))  // true: every face of a box is already planar
  }
  ```

---

### `directFaces()`

Convert geometry to direct faces (canonical surfaces).

```swift
public func directFaces() -> Shape?
```

Applies `ShapeCustom_DirectModification` to replace indirect or offset surface references with direct canonical geometry, normalising outward face normals.

- **Returns:** Shape with canonical surfaces, or nil on failure.
- **OCCT:** `ShapeCustom::DirectFaces` (via `OCCTShapeDirectFaces`).
- **Note:** `nil` also for a shape carrying a face with no surface, whatever edges that face has.
  `ShapeCustom_DirectModification::NewSurface` is called on every face and dereferences the surface
  handle with no null test (`ShapeCustom_DirectModification.cxx:55`), so this used to take the process
  down with SIGSEGV rather than failing (#2777). Such a face is not constructible through this API but
  a `.brep` file carries one exactly. This is the same operation `IGESControl_Writer::AddShape` runs
  before it transfers anything, which is why an IGES export was affected too.
- **Example:**
  ```swift
  if let direct = imported.directFaces() {
      // surfaces are now stored directly, not via references
  }
  ```

---

### `scaledGeometry(factor:)`

Scale shape geometry by a factor.

```swift
public func scaledGeometry(factor: Double) -> Shape?
```

Unlike `scaled(by:)` which applies a topological `gp_Trsf`, this modifies the underlying curve and surface pole coordinates directly.

- **Parameters:** `factor`, uniform scale factor applied to all geometry definitions.
- **Returns:** Scaled shape, or nil on failure.
- **OCCT:** `ShapeCustom::ScaleShape` (via `OCCTShapeScaleGeometry`).
- **Note:** deliberately **not** guarded against a face with no surface, unlike the three
  `ShapeCustom` converters below: `BRepTools_TrsfModification::NewSurface` tests the handle itself,
  so this answers for such a shape rather than refusing it, measured (#2790). See
  [A face with no surface](#a-face-with-no-surface-and-which-shapecustom-operations-refuse-one).
- **Example:**
  ```swift
  if let mmShape = inchShape.scaledGeometry(factor: 25.4) {
      // geometry converted from inches to millimetres
  }
  ```

---

### `bsplineRestriction(surfaceTolerance:curveTolerance:maxDegree:maxSegments:)`

Re-approximate surfaces, curves and pcurves as BSplines within a degree and segment budget.

```swift
public func bsplineRestriction(surfaceTolerance: Double = 0.01,
                               curveTolerance: Double = 0.01,
                               maxDegree: Int = 9,
                               maxSegments: Int = 10000) -> Shape?
```

This does **not** recognise analytic forms, nothing here converts a BSpline back to a plane, cylinder, cone, sphere or torus; [`sweptToElementary()`](#swepttoelementary) is the operation that does.

**Nor does it convert every geometry.** The bridge passes a default-constructed
`ShapeCustom_RestrictionParameters`, and callers cannot reach its toggles through either entry
point. Measured on the pinned kernel
(`Scripts/repro/1399-refman-coverage-unlaned/probe-healing-transcript.txt`), those defaults are:

| converted | left alone |
|---|---|
| surfaces of revolution, surfaces of linear extrusion, offset surfaces | planes, cylinders, cones, spheres, tori, Bezier surfaces |
| 3D curves, 2D curves, offset curves of both | |

So a cylinder through this call comes back with all three faces still elementary and no BSpline at
all. What is approximated is approximated no worse than the supplied tolerances, capped at
`maxDegree` and `maxSegments`. To choose the toggles, use
[`bsplineRestriction(tol3d:tol2d:maxDegree:maxSegments:continuity3d:continuity2d:degreePriority:rational:parameters:)`](Shape-Measurement.md#bsplinerestrictiontol3dtol2dmaxdegreemaxsegmentscontinuity3dcontinuity2ddegreepriorityrationalparameters),
whose `parameters` argument reaches every one of them (#1637); this entry point keeps OCCT's own
defaults deliberately.

Continuity is fixed at C1 here; [`bsplineRestriction(tol3d:tol2d:maxDegree:maxSegments:continuity3d:continuity2d:degreePriority:rational:parameters:)`](Shape-Measurement.md#bsplinerestrictiontol3dtol2dmaxdegreemaxsegmentscontinuity3dcontinuity2ddegreepriorityrationalparameters) lets you choose it. Either way the continuity is a **ceiling, not a guarantee**: OCCT reduces what it delivers, with no diagnostic, whenever the requested continuity cannot meet the tolerance within `maxDegree`. Measured in #570, a face on an offset sphere comes back at C0 whichever of C0/C1/C2 was asked for.

- **Parameters:**
  - `surfaceTolerance`: maximum allowable deviation for surface approximation (default 0.01).
  - `curveTolerance`: maximum allowable deviation for curve approximation (default 0.01).
  - `maxDegree`: maximum BSpline degree to allow (default 9).
  - `maxSegments`: maximum number of BSpline segments (default 10000).
- **Returns:** Shape with restricted BSplines, or nil on failure.
- **OCCT:** `ShapeCustom_BSplineRestriction` (via `OCCTShapeBSplineRestriction`).
- **Note:** deliberately **not** guarded against a face with no surface:
  `ShapeCustom_BSplineRestriction::NewSurface` tests the handle itself and returns false, so an
  edgeless one passes through untouched, and one carrying a wire raises a catchable
  `Standard_NullObject` further down the modifier which becomes the documented `nil`. Measured, no
  process death either way (#2790). See
  [A face with no surface](#a-face-with-no-surface-and-which-shapecustom-operations-refuse-one).
- **Example:**
  ```swift
  if let simplified = imported.bsplineRestriction(surfaceTolerance: 0.001, curveTolerance: 0.001) {
      print(simplified.contents.faces)
  }
  ```

---

### `sweptToElementary()`

Convert swept surfaces to elementary (canonical) surfaces.

```swift
public func sweptToElementary() -> Shape?
```

Recognises surfaces of extrusion and revolution that degenerate into planes, cylinders, cones, spheres, or tori, and replaces them with the exact canonical form.

- **Returns:** Shape with elementary surfaces, or nil on failure.
- **OCCT:** `ShapeCustom_SweptToElementary` (via `OCCTShapeSweptToElementary`).
- **Inverse:** [`withSurfacesAsRevolution()`](Shape-Measurement.md#withsurfacesasrevolution) runs
  the other direction, elementary periodic surfaces into surfaces of revolution.
- **Note:** `nil` also for a shape carrying a face with no surface. See
  [A face with no surface, and which `ShapeCustom` operations refuse one](#a-face-with-no-surface-and-which-shapecustom-operations-refuse-one)
  below; the faulting line for this operation is `ShapeCustom_SweptToElementary.cxx:59` (#2790).
- **Example:**
  ```swift
  if let canonical = swept.sweptToElementary() {
      // cylindrical extrusion is now a true Geom_CylindricalSurface
  }
  ```

---

### `convertedToBSpline()`

Convert all surfaces to BSpline representation.

```swift
public func convertedToBSpline() -> Shape?
```

Replaces every analytic and swept surface with an equivalent BSpline/NURBS form. Useful for export to systems that only handle polynomial geometry.

- **Returns:** Shape with BSpline surfaces, or nil on failure.
- **OCCT:** `ShapeCustom::ConvertToBSpline(shape, extrusion: true, revolution: true, offset: true,
  plane: false)`, which drives `ShapeCustom_ConvertToBSpline` through a `BRepTools_Modifier` (via
  `OCCTShapeConvertToBSpline`). Neither `ShapeCustom_BSplineRestriction` nor
  `BRepBuilderAPI_NurbsConvert`, which this entry used to name: both are wrapped, but by
  [`bsplineRestriction(surfaceTolerance:curveTolerance:maxDegree:maxSegments:)`](#bsplinerestrictionsurfacetolerancecurvetolerancemaxdegreemaxsegments)
  and [`convertedToNURBS()`](#convertedtonurbs) respectively, and neither shares this call path.
  Note the `plane: false` argument: planar faces are left alone. (#808)
- **Note:** `nil` also for a shape carrying a face with no surface. See
  [A face with no surface, and which `ShapeCustom` operations refuse one](#a-face-with-no-surface-and-which-shapecustom-operations-refuse-one)
  below; the faulting line for this operation is `ShapeCustom_ConvertToBSpline.cxx:104` (#2790).
- **Also:** this call is
  [`withSurfacesAsBSpline(extrusion:revolution:offset:plane:)`](Shape-Measurement.md#withsurfacesasbsplineextrusionrevolutionoffsetplane)
  at that method's own default flags, and
  [`convertToBSplineAdvanced(_:extrusionMode:revolutionMode:offsetMode:planeMode:)`](Shape-Recognition.md#shapeconverttobsplineadvanced_extrusionmoderevolutionmodeoffsetmodeplanemode)
  is a third spelling that reaches `ShapeCustom_ConvertToBSpline` through a bare
  `BRepTools_Modifier` instead of `ShapeCustom::ApplyModifier`. All three were measured to agree on a
  box, a cylinder and a compound of two cylinders (#2790); prefer the parameterised one, since this
  one cannot reach `plane: true`.
- **Example:**
  ```swift
  if let bspline = solid.convertedToBSpline() {
      // all faces backed by Geom_BSplineSurface
  }
  ```

---

### `sewn(tolerance:)`

Sew disconnected faces in this shape together.

```swift
public func sewn(tolerance: Double = 1e-6) -> Shape?
```

Applies `BRepBuilderAPI_Sewing` to merge near-coincident edges and produce a closed shell or solid.

- **Parameters:** `tolerance`, sewing tolerance; edges closer than this distance are merged (default 1e-6).
- **Returns:** Sewn shape, or nil on failure.
- **OCCT:** `BRepBuilderAPI_Sewing` (via `OCCTShapeSewSingle`).
- **Example:**
  ```swift
  if let shell = faceCompound.sewn(tolerance: 1e-4) { }
  ```

---

### `upgraded(tolerance:)`

Upgrade shape: sew + make solid + heal pipeline.

```swift
public func upgraded(tolerance: Double = 1e-6) -> Shape?
```

Applies a complete upgrade pipeline: sewing of disconnected faces, an attempt to build a solid from the resulting shells, and a final `ShapeFix_Shape` healing pass.

The solid step builds one solid per **body-bounding** shell the sewing produced, so a multi-body part stays a multi-body part: it comes back as a compound of solids, and a single body as a bare solid. Body selection is the same rule as `Shape.solid(from:)`: every shell that an **even** number of the other shells in its group enclose, where a group is one solid's own shells, or all the shells belonging to no solid, so a free shell that is itself an even-enclosed cavity is skipped, not turned into a body.

Two things this pipeline does not preserve, both inherent to sewing first:

- Sewing dissolves the input's solids, so a hollow body reaches the solid step as two free shells and comes back as one body with its **cavity filled** (8000 mm³ for a 7000 mm³ hollow cube). A body nested inside another body's cavity is still read as a body. To heal a hollow part without losing its cavities, use `fixed(tolerance:)`, which does not sew.
- The solid step *replaces* the sewn shape rather than merging into it, so content sewing could not attach to a shell (a stray face, a loose edge) is not carried into the result.

- **Parameters:** `tolerance`, tolerance used for sewing and healing (default 1e-6).
- **Returns:** Upgraded shape, or nil on failure.
- **OCCT:** `BRepBuilderAPI_Sewing` + `BRepBuilderAPI_MakeSolid` + `ShapeFix_Shape` (via `OCCTShapeUpgrade`).
- **Example:**
  ```swift
  if let solid = roughImport.upgraded(tolerance: 0.01) {
      #expect(solid.isValid)
  }

  // A raw imported mesh holding two separate bodies stays two bodies.
  let part = twoBodyImport.upgraded(tolerance: 1e-6)!
  print(part.solids.count)   // 2, not 1
  ```

---

## A face with no surface, and which `ShapeCustom` operations refuse one

A `TopoDS_Face` whose `BRep_TFace` holds no surface is not constructible through this API: it needs
`BRep_Builder::MakeFace` with no argument. A `.brep` file carries one exactly, so
`Shape.loadBREP(from:)` followed by one of these operations is the whole route (#2773).

`BRepTools_Modifier::FillNewSurfaceInfo` calls `NewSurface` on **every** face of the shape with no
test of anything, so each `ShapeCustom` operation's answer comes down to whether its own
`BRepTools_Modification` subclass tests the handle it has just fetched. Three do not and used to take
the process down with SIGSEGV; two do, and OCCT names the case in a comment. Measured on the pinned
kernel, one process per case, in `Scripts/repro/2790-shapecustom-surfaceless-face/`:

| operation | subclass, and what it does with a null surface | result |
|---|---|---|
| `directFaces()`, IGES export | `ShapeCustom_DirectModification.cxx:55` dereferences it | refuses (#2777) |
| `directModification()` | the same line, reached through a bare `BRepTools_Modifier` | refuses (#2790) |
| `sweptToElementary()` | `ShapeCustom_SweptToElementary.cxx:59` dereferences it | refuses (#2790) |
| `withSurfacesAsRevolution()` | `ShapeCustom_ConvertToRevolution.cxx:54` dereferences it | refuses (#2790) |
| `convertedToBSpline()` and its two siblings | `ShapeCustom_ConvertToBSpline.cxx:104` dereferences it | refuses (#2790) |
| `scaledGeometry(factor:)`, `trsfModificationScale(_:)` | `BRepTools_TrsfModification.cxx:73` tests it | answers normally |
| `bsplineRestriction(...)`, both overloads | `ShapeCustom_BSplineRestriction.cxx:430` tests it | answers normally |

The predicate the refusals use is **the face's surface alone**, with no clause about its edges: all
three faults hit a surface-less face carrying a wire exactly as hard as an edgeless one, unlike
`ShapeUpgrade_ShapeDivide`'s (#2773), which handles the with-wire case correctly and must not refuse
it. The last two rows are deliberately **not** guarded, and that is the evidence for what the kernel
fix should be: two of the five subclasses in the same class family already hold the test the other
three are missing, and `BRepTools_TrsfModification` labels it "processing cases when there is no
geometry".

---

## Point Classification

### `PointClassification`

Classification of a point relative to a shape or face.

```swift
public enum PointClassification: Int32, Sendable {
    case inside    = 0   // TopAbs_IN
    case outside   = 1   // TopAbs_OUT
    case onBoundary = 2  // TopAbs_ON
    case unknown   = 3   // TopAbs_UNKNOWN
}
```

| Case | Meaning |
|---|---|
| `.inside` | Point lies inside the shape/face (`TopAbs_IN`). |
| `.outside` | Point lies outside the shape/face (`TopAbs_OUT`). |
| `.onBoundary` | Point lies on the shape/face's boundary (`TopAbs_ON`). |
| `.unknown` | Classification could not be determined (`TopAbs_UNKNOWN`). |

#### `PointClassification.unknown`

---

### `Shape.classify(point:tolerance:)`

Classify a point relative to this solid.

```swift
public func classify(point: SIMD3<Double>, tolerance: Double = 1e-6) -> PointClassification
```

Determines whether a 3D point is inside, outside, or on the boundary of this shape. The shape should be a closed solid for reliable results.

- **Parameters:**
  - `point`: the 3D world-space point to classify.
  - `tolerance`: boundary-detection tolerance (default 1e-6).
- **Returns:** `.inside`, `.outside`, `.onBoundary`, or `.unknown`.
- **OCCT:** `BRepClass3d_SolidClassifier` (via `OCCTClassifyPointInSolid`).
- **Example:**
  ```swift
  let box = Shape.box(width: 10, height: 10, depth: 10)!
  let result = box.classify(point: SIMD3(5, 5, 5))
  #expect(result == .inside)
  ```

---

### `Face.classify(point:tolerance:)`

Classify a point relative to this face using a 3D point.

```swift
public func classify(point: SIMD3<Double>, tolerance: Double = 1e-6) -> PointClassification
```

Projects the 3D point to the face's surface and tests whether the resulting UV coordinate lies inside the face boundary.

- **Parameters:**
  - `point`: 3D point to classify.
  - `tolerance`: boundary-detection tolerance (default 1e-6).
- **Returns:** `.inside`, `.outside`, `.onBoundary`, or `.unknown`.
- **OCCT:** `BRepClass_FaceClassifier` (via `OCCTClassifyPointOnFace`).
- **Example:**
  ```swift
  let face: Face = ...
  let cls = face.classify(point: SIMD3(1, 1, 0))
  ```

---

### `Face.classify(u:v:tolerance:)`

Classify a point relative to this face using UV parameters.

```swift
public func classify(u: Double, v: Double, tolerance: Double = 1e-6) -> PointClassification
```

Tests the given parametric UV coordinate directly against the face boundary, faster than the 3D overload when UV is already known.

- **Parameters:**
  - `u`: U parameter on the face's surface.
  - `v`: V parameter on the face's surface.
  - `tolerance`: boundary-detection tolerance (default 1e-6).
- **Returns:** `.inside`, `.outside`, `.onBoundary`, or `.unknown`.
- **OCCT:** `BRepClass_FaceClassifier` (via `OCCTClassifyPointOnFaceUV`).
- **Note:** Answers the same "in/on/out of the face boundary" question as
  `Shape.classifyPoint2d(u:v:tolerance:)` (see "Shape-Builders-2") and
  `Shape.classifyPoint2D(faceIndex:u:v:tolerance:)` (see "Document-Math-Bounds"), and now shares
  their `1e-6` default, `classifyPoint2d` used to default to `1e-7` for the identical question,
  aligned in #840.
- **Example:**
  ```swift
  let face: Face = ...
  let cls = face.classify(u: 0.5, v: 0.5)
  ```

---

## Shape Proximity

### `FaceProximityPair`

A pair of face indices detected as near-miss (within tolerance).

```swift
public struct FaceProximityPair: Sendable {
    public let face1Index: Int
    public let face2Index: Int
}
```

| Field | Meaning |
|---|---|
| `face1Index` | 0-based index (in `self`'s face-iteration order) of one face in the near-miss pair. |
| `face2Index` | 0-based index (in `other`'s face-iteration order) of the other face in the near-miss pair. |

---

#### `Shape.FaceProximityPair.face2Index`

Each instance identifies one pair of faces, one from `self`, one from `other`, that lie within the supplied tolerance. Indices refer to the face-iteration order of the respective shape.

---

### `proximityFaces(with:tolerance:deflection:)`

Detect face pairs between this shape and another that are within tolerance.

```swift
public func proximityFaces(with other: Shape, tolerance: Double, deflection: Double = 0.1) -> [FaceProximityPair]
```

Triangulates both shapes and tests proximity using `BRepExtrema_ShapeProximity`.

- **Parameters:**
  - `other`: the second shape to test against.
  - `tolerance`: maximum gap distance for a pair to be reported.
  - `deflection`: linear mesh deflection for proximity triangulation (default 0.1 mm).
- **Returns:** Array of `FaceProximityPair`; may be empty.
- **OCCT:** `BRepExtrema_ShapeProximity` (via `OCCTShapeProximity`).
- **Example:**
  ```swift
  let pairs = partA.proximityFaces(with: partB, tolerance: 0.5)
  for p in pairs {
      print("face \(p.face1Index) ↔ face \(p.face2Index)")
  }
  ```

---

### `selfIntersects`

**Deprecated** ([#1088](https://github.com/SecondMouseAU/OCCTSwift/issues/1088)). Use
[`isSelfIntersecting(timeout:)`](Shape-Features.md#isselfintersectingtimeout) instead.

```swift
@available(*, deprecated)
public var selfIntersects: Bool { get }
```

- **Returns:** `true` if the shape has self-intersecting faces.
- **OCCT:** `BOPAlgo_CheckerSI` (via `OCCTShapeSelfIntersects`).
- **Why it is deprecated:** it is unbounded, and its `Bool` has no way to say "could not answer".
  A check that fails returns `false`, the same value a clean shape returns.
  `isSelfIntersecting(timeout:)` bounds the work and returns `nil` for indeterminate, which is the
  contract the rest of this family uses.
- **It used to answer the wrong question.** Until #1088 it returned `BOPAlgo_CheckerSI::HasErrors()`,
  which is "did this algorithm fail", not "did it find an interference". Every shape that genuinely
  self-intersects came back `false`, measured on three independent constructions, and a shape the
  checker merely errored on came back `true`. It now reads `BOPDS_DS::Interferences()`, the map
  `BOPAlgo_ArgumentAnalyzer::TestSelfInterferences` reads, skipping pairs that involve a shape the
  pave filler created.
- **Example:**
  ```swift
  // Prefer this:
  switch shape.isSelfIntersecting(timeout: 30) {
  case .some(true):  break  // apply healing before booleans
  case .some(false): break  // clean
  case .none:        break  // unknown, not clean
  }
  ```

---

## Wedge Primitive

### `Shape.wedge(dx:dy:dz:ltx:)`

Create a wedge (tapered box).

```swift
public static func wedge(dx: Double, dy: Double, dz: Double, ltx: Double) -> Shape?
```

A wedge is a box whose top face is narrowed in the X direction. When `ltx == dx` the result is a regular box; when `ltx == 0` the result is a pyramid.

- **Parameters:**
  - `dx`: width in X.
  - `dy`: height in Y.
  - `dz`: depth in Z.
  - `ltx`: width of the top face in X (0 to dx).
- **Returns:** Wedge solid, or nil if parameters are invalid (any dimension ≤ 0 or `ltx` < 0).
- **OCCT:** `BRepPrimAPI_MakeWedge` (via `OCCTShapeCreateWedge`).
- **Example:**
  ```swift
  if let wedge = Shape.wedge(dx: 10, dy: 5, dz: 8, ltx: 4) { }
  ```

---

### `Shape.wedge(dx:dy:dz:xmin:zmin:xmax:zmax:)`

Create an advanced wedge with custom top-face bounds.

```swift
public static func wedge(dx: Double, dy: Double, dz: Double,
                         xmin: Double, zmin: Double,
                         xmax: Double, zmax: Double) -> Shape?
```

- **Parameters:**
  - `dx`, `dy`, `dz`, box dimensions.
  - `xmin`, `zmin`, `xmax`, `zmax`, top face bounds within the XZ plane of the box.
- **Returns:** Wedge solid, or nil on failure.
- **OCCT:** `BRepPrimAPI_MakeWedge` (via `OCCTShapeCreateWedgeAdvanced`).
- **Example:**
  ```swift
  if let w = Shape.wedge(dx: 10, dy: 5, dz: 8, xmin: 2, zmin: 1, xmax: 8, zmax: 7) { }
  ```

---

### `Shape.wedge(at:direction:dx:dy:dz:ltx:)`

Create an oriented wedge at an arbitrary origin along an arbitrary direction.

```swift
public static func wedge(
    at origin: SIMD3<Double>,
    direction: SIMD3<Double>,
    dx: Double, dy: Double, dz: Double,
    ltx: Double
) -> Shape?
```

- **Parameters:**
  - `origin`: corner point of the wedge.
  - `direction`: axis direction for the wedge height (normalised internally).
  - `dx`, `dy`, `dz`, dimensions in the local frame.
  - `ltx`: width of top face in X (0 to dx).
- **Returns:** Wedge solid, or nil on failure.
- **OCCT:** `BRepPrimAPI_MakeWedge` (via `OCCTShapeCreateWedgeOriented`).
- **Example:**
  ```swift
  if let w = Shape.wedge(at: SIMD3(0, 0, 5), direction: SIMD3(0, 0, 1),
                         dx: 10, dy: 5, dz: 8, ltx: 4) { }
  ```

---

## NURBS Conversion

### `convertedToNURBS()`

Convert all curves and surfaces to NURBS representation.

```swift
public func convertedToNURBS() -> Shape?
```

Ensures uniform polynomial representation before export or for algorithms that require NURBS geometry (e.g. certain CAM kernels).

Internally, `BRepBuilderAPI_NurbsConvert` is `Shape.nurbsConvertViaModifier()`'s own `BRepTools_Modifier` + `BRepTools_NurbsConvertModification` pair plus one more step, `CorrectVertexTol()`, which raises a vertex's tolerance to cover any edge meeting it that the conversion enlarged. `nurbsConvertViaModifier()` skips that step; prefer this method unless you have a specific reason to drive the bare modifier pipeline directly (#836).

- **Returns:** Shape with all geometry as NURBS, or nil on failure.
- **OCCT:** `BRepBuilderAPI_NurbsConvert` (via `OCCTShapeConvertToNURBS`).
- **Example:**
  ```swift
  if let nurbs = solid.convertedToNURBS() {
      // export to a NURBS-only format
  }
  ```

---

## Fast Sewing

### `fastSewn(tolerance:)`

Sew faces using the fast sewing algorithm.

```swift
public func fastSewn(tolerance: Double = 1e-6) -> Shape?
```

Faster than `sewn(tolerance:)` for large models with many faces, but requires every face's
surface to be naturally bounded (e.g. a sphere, cylinder, cone, or torus). A face whose surface
is only trimmed by its wire (an ordinary planar `TopoDS_Face`, the common shape of a box or any
other polyhedral solid) is declined and produces no result, so this returns nil for most
everyday B-Rep solids; use [`sewn(tolerance:)`](#sewntolerance) for those (#1475).

- **Parameters:** `tolerance`, sewing tolerance (default 1e-6).
- **Returns:** Sewn shape, or nil on failure.
- **OCCT:** `BRepBuilderAPI_FastSewing` (via `OCCTShapeFastSewn`).
- **Example:**
  ```swift
  let sewn = Shape.sphere(radius: 10)!.fastSewn()  // naturally-bounded surface: succeeds
  let box = Shape.box(width: 10, height: 10, depth: 10)!.fastSewn()  // nil: trimmed planes
  ```

---

## Normal Projection

### `normalProjection(of:tolerance3D:tolerance2D:maxDegree:maxSegments:)`

Project a wire or edge onto this shape along surface normals.

```swift
public func normalProjection(of wireOrEdge: Shape,
                              tolerance3D: Double = 1e-4,
                              tolerance2D: Double = 1e-5,
                              maxDegree: Int = 14,
                              maxSegments: Int = 16) -> Shape?
```

Projects `wireOrEdge` onto `self` along the normal of the nearest surface face, producing a wire that lies exactly on the surface. The result is approximated as BSplines within the given tolerances.

- **Parameters:**
  - `wireOrEdge`: the wire or edge `Shape` to project.
  - `tolerance3D`: 3D approximation tolerance (default 1e-4).
  - `tolerance2D`: 2D (parametric) approximation tolerance (default 1e-5).
  - `maxDegree`: maximum BSpline degree for the result (default 14).
  - `maxSegments`: maximum BSpline segments (default 16).
- **Returns:** Projected shape (compound of wires), or nil on failure.
- **OCCT:** `BRepOffsetAPI_NormalProjection` (via `OCCTShapeNormalProjection`).
- **Example:**
  ```swift
  let logo: Shape = ...  // a planar wire
  if let onSurface = cylinder.normalProjection(of: logo) { }
  ```

---

## Half-Space

### `Shape.halfSpace(face:referencePoint:)`

Create a half-space solid from a face.

```swift
public static func halfSpace(face: Shape, referencePoint: SIMD3<Double>) -> Shape?
```

A half-space is an infinite solid bounded by the dividing face. The reference point indicates which side of the face is considered "solid."

- **Parameters:**
  - `face`: a `Shape` containing the dividing face.
  - `referencePoint`: a point on the desired solid side of the face.
- **Returns:** Half-space solid, or nil on failure.
- **OCCT:** `BRepPrimAPI_MakeHalfSpace` (via `OCCTShapeCreateHalfSpace`).
- **Example:**
  ```swift
  let plane = Shape.face(from: Surface.plane(origin: .zero, normal: SIMD3(0,0,1))!,
                         uRange: -100...100, vRange: -100...100)!
  if let upper = Shape.halfSpace(face: plane, referencePoint: SIMD3(0, 0, 1)) { }
  ```

---

## Sub-Shape Replacement

### `replacingSubShape(_:with:)`

Replace a sub-shape within this shape.

```swift
public func replacingSubShape(_ oldSubShape: Shape, with newSubShape: Shape) -> Shape?
```

- **Parameters:**
  - `oldSubShape`: the sub-shape to replace (face, edge, vertex, etc.).
  - `newSubShape`: the replacement sub-shape of the same type.
- **Returns:** Modified shape, or nil on failure.
- **OCCT:** `BRepTools_ReShape` (via `OCCTShapeReplaceSubShape`).
- **Example:**
  ```swift
  if let modified = compound.replacingSubShape(oldFace, with: newFace) { }
  ```

---

### `removingSubShape(_:)`

Remove a sub-shape from this shape.

```swift
public func removingSubShape(_ subShape: Shape) -> Shape?
```

- **Parameters:** `subShape`, the sub-shape to remove.
- **Returns:** Modified shape, or nil on failure.
- **OCCT:** `BRepTools_ReShape` (via `OCCTShapeRemoveSubShape`).
- **Example:**
  ```swift
  if let cleaned = compound.removingSubShape(unwantedFace) { }
  ```

---

## Periodic Shapes

### `makePeriodic(xPeriod:yPeriod:zPeriod:)`

Make this shape periodic in one or more directions.

```swift
public func makePeriodic(xPeriod: Double? = nil,
                          yPeriod: Double? = nil,
                          zPeriod: Double? = nil) -> Shape?
```

- **Parameters:**
  - `xPeriod`: period in X, or nil for no periodicity in X.
  - `yPeriod`: period in Y, or nil for no periodicity in Y.
  - `zPeriod`: period in Z, or nil for no periodicity in Z.
- **Returns:** Periodic shape, or nil on failure.
- **OCCT:** `BOPAlgo_MakePeriodic` (via `OCCTShapeMakePeriodic`).
- **Example:**
  ```swift
  if let lattice = cell.makePeriodic(xPeriod: 5.0, yPeriod: 5.0) { }
  ```

---

### `repeated(xPeriod:xCount:yPeriod:yCount:zPeriod:zCount:)`

Repeat this shape periodically in one or more directions.

```swift
public func repeated(xPeriod: Double? = nil, xCount: Int = 0,
                      yPeriod: Double? = nil, yCount: Int = 0,
                      zPeriod: Double? = nil, zCount: Int = 0) -> Shape?
```

- **Parameters:**
  - `xPeriod`: period in X (nil = no repetition in X).
  - `xCount`: number of repetitions along X.
  - `yPeriod`, `yCount`, period and count in Y.
  - `zPeriod`, `zCount`, period and count in Z.
- **Returns:** Repeated shape, or nil on failure.
- **OCCT:** `BOPAlgo_MakePeriodic` (via `OCCTShapeRepeat`).
- **Example:**
  ```swift
  if let grid = cell.repeated(xPeriod: 5, xCount: 4, yPeriod: 5, yCount: 3) { }
  ```

---

## Draft from Shape

### `draft(direction:angle:length:)`

Create a draft shell by sweeping this shape along a direction with a taper angle.

```swift
public func draft(direction: SIMD3<Double>, angle: Double, length: Double) -> Shape?
```

- **Parameters:**
  - `direction`: draft direction vector.
  - `angle`: taper angle in radians.
  - `length`: maximum draft length.
- **Returns:** Draft shell shape, or nil on failure.
- **OCCT:** `BRepOffsetAPI_MakeDraft` (via `OCCTShapeMakeDraft`).
- **Example:**
  ```swift
  if let drafted = profile.draft(direction: SIMD3(0, 0, -1), angle: 0.05, length: 20) { }
  ```

---

## Non-Uniform Scale

### `nonUniformScaled(sx:sy:sz:)`

Scale this shape non-uniformly along each axis.

```swift
public func nonUniformScaled(sx: Double, sy: Double, sz: Double) -> Shape?
```

Unlike `scaled(by:)` (uniform), this applies independent scale factors per axis using a general affine transform.

- **Parameters:**
  - `sx`: scale factor along X.
  - `sy`: scale factor along Y.
  - `sz`: scale factor along Z.
- **Returns:** Scaled shape, or nil on failure.
- **OCCT:** `BRepBuilderAPI_GTransform` (via `OCCTShapeNonUniformScale`).
- **Example:**
  ```swift
  if let stretched = shape.nonUniformScaled(sx: 2, sy: 1, sz: 0.5) { }
  ```

---

## Shell & Vertex Creation

### `Shape.shell(from:)` *(Surface overload)*

Create a shell from a parametric surface.

```swift
public static func shell(from surface: Surface) -> Shape?
```

Converts a `Surface` to a topological shell shape (a single face inside a shell, no trimming).

**A surface unbounded in exactly one direction returns `nil`.** `BRepBuilderAPI_MakeShell` builds an
edge for every finite parametric boundary, so an infinite `Surface.cylinder` or `.cone` (bounded
in `u`, unbounded in `v`) gets seam edges with a +-1e100 range, and approximating them recursed
until the process died (#3360, `Scripts/repro/3360/probe.mm`). The bridge now refuses that case.
A surface unbounded in both directions (`Surface.plane`) has no such edges and is still built,
with a +-1e100 extent that is not a usable shell. Build the bounded form
(`Surface.trimmedCylinder(...)`, `trimmed(u1:u2:v1:v2:)`) or use
`Shape.shell(from:uRange:vRange:)`.

- **Parameters:** `surface`, the parametric surface to convert.
- **Returns:** Shell shape, or nil on failure or for a surface unbounded in exactly one direction.
- **OCCT:** `BRepBuilderAPI_MakeShell` (via `OCCTShapeCreateShellFromSurface`).
- **Example:**
  ```swift
  let cyl = Surface.trimmedCylinder(
      origin: .zero, direction: SIMD3(0, 0, 1), radius: 5, height: 20)!
  if let shell = Shape.shell(from: cyl) { }
  ```

---

### `Shape.vertex(at:)`

Create a vertex shape at a point.

```swift
public static func vertex(at point: SIMD3<Double>) -> Shape?
```

- **Parameters:** `point`, the 3D position of the vertex.
- **Returns:** Vertex-type `Shape`, or nil on failure.
- **OCCT:** `BRepBuilderAPI_MakeVertex` (via `OCCTShapeCreateVertex`).
- **Example:**
  ```swift
  if let v = Shape.vertex(at: SIMD3(1, 2, 3)) { }
  ```

---

## Simple Offset

### `simpleOffset(by:)`

Create a simple surface-level offset of this shape.

```swift
public func simpleOffset(by distance: Double) -> Shape?
```

Moves each face by a constant distance without filleting intersections. Faster than `offset(by:)` for thin-wall shell operations where sharp offset corners are acceptable. Returns `nil` on failure, including a done-but-null result ([#3061](https://github.com/SecondMouseAU/OCCTSwift/issues/3061)).

- **Parameters:** `distance`, offset distance; positive moves outward.
- **Returns:** Offset shape, or nil on failure.
- **OCCT:** `BRepOffset_MakeSimpleOffset` (via `OCCTShapeSimpleOffset`).
- **Example:**
  ```swift
  if let thick = sheet.simpleOffset(by: 1.5) { }
  ```

---

## Middle Path

### `middlePath(start:end:)`

Extract the middle (spine) path from a pipe-like shape.

```swift
public func middlePath(start startShape: Shape, end endShape: Shape) -> Shape?
```

The intended input is the two end caps (faces or wires) of an extruded, lofted or swept body, and the result is the sweep path through the centres of its sections. The use case is recovering sweep parameters from imported geometry.

For any other pair the function is best-effort. It never crashes: it returns the path the kernel traces through the section centroids, which the caller must judge (it can zigzag, loop or leave the solid), or nil when no path exists. nil never means "the shape is not a pipe", only "no path could be built".

- **Parameters:**
  - `startShape`: one end of the pipe, a face or a wire. Any other shape type answers nil.
  - `endShape`: the other end of the pipe, a face or a wire. Any other shape type answers nil.
- **Returns:** The middle path wire, or nil when no path could be built.
- **Answers nil:** a null shape, a start or end that is not a face or a wire, the same face or wire twice, two sections that share a vertex (the bridge refuses these before the call, #3098), and a pair whose sweep from the start section does not reach the end section (a cap of a tube against its bore, opposite triangles of an octahedron).
- **Pinned kernel:** a pair of faces that share no vertex and are not a pipe's ends answers a path or nil from `v4.0.0-kernel.6` (carried patch `0058`, #3105); on an older kernel it can abort the process.
- **OCCT:** `BRepOffsetAPI_MiddlePath` (via `OCCTShapeMiddlePath`).
- **Example:**
  ```swift
  if let spine = pipeSolid.middlePath(start: capA, end: capB) { }
  let faces = box.subShapes(ofType: .face)
  print(box.middlePath(start: faces[0], end: faces[0]) == nil)  // true, not a crash
  ```

---

## Fuse Edges

### `fusedEdges()`

Merge connected edges that lie on the same curve.

```swift
public func fusedEdges() -> Shape?
```

Removes unnecessary edge splits introduced by boolean operations or sewing, simplifying topology for downstream algorithms and display.

- **Returns:** Shape with fused edges, or nil on failure.
- **OCCT:** `BRepLib_FuseEdges` (via `OCCTShapeFuseEdges`).
- **Example:**
  ```swift
  if let clean = boolResult.fusedEdges() { }
  ```

---

## Volume from Faces

### `Shape.makeVolume(from:)`

Create a solid volume from a set of overlapping faces/shells.

```swift
public static func makeVolume(from shapes: [Shape]) -> Shape?
```

Closes open geometry or creates solids from imported face soups by computing the volume enclosed by the input faces.

- **Parameters:** `shapes`, array of face or shell shapes.
- **Returns:** Solid shape, or nil on failure.
- **OCCT:** `BOPAlgo_MakerVolume` (via `OCCTShapeMakeVolume`).
- **Example:**
  ```swift
  if let solid = Shape.makeVolume(from: [bottom, sides, top]) { }
  ```

---

### `Shape.makeConnected(_:)`

Connect separate shapes by making them share common geometry.

```swift
public static func makeConnected(_ shapes: [Shape]) -> Shape?
```

Makes shapes share geometry at coincident boundaries. Particularly useful for finite element mesh preparation where shapes must be conformally connected.

- **Parameters:** `shapes`, array of shapes to connect.
- **Returns:** Connected compound shape, or nil on failure.
- **OCCT:** `BOPAlgo_MakeConnected` (via `OCCTShapeMakeConnected`).
- **Example:**
  ```swift
  if let mesh = Shape.makeConnected([block1, block2, block3]) { }
  ```

---

## Shape Contents

### `ShapeContents`

Census of sub-shape counts in a shape.

```swift
public struct ShapeContents: Sendable {
    public let solids:    Int
    public let shells:    Int
    public let faces:     Int
    public let wires:     Int
    public let edges:     Int
    public let vertices:  Int
    public let freeEdges: Int
    public let freeWires: Int
    public let freeFaces: Int
}
```

---

#### `ShapeContents.freeEdges`

Edges reachable directly from the shape that do not belong to any face, per `ShapeAnalysis_ShapeContents::NbFreeEdges` (a `TopExp_Explorer` walk for `TopAbs_EDGE` that stops descending once it enters a `TopAbs_FACE`).

#### `ShapeContents.freeWires`

Wires reachable directly from the shape that do not belong to any face, computed the same way as `freeEdges` but for `TopAbs_WIRE`.

#### `ShapeContents.freeFaces`

Faces not belonging to any shell: `faces` minus the number of faces found inside shells.

---

### `contents`

A census of sub-shape **occurrences** in this shape.

```swift
public var contents: ShapeContents { get }
```

A complexity metric, not the addressable sub-shape enumeration. It counts one entry per visit in
the topology tree, so a sub-shape reachable from two parents is counted twice, and every edge of a
box is counted once per adjacent face.

- **Returns:** A `ShapeContents` struct: counts of solids, shells, faces, wires, edges, vertices,
  and free (unconnected) elements.
- **OCCT:** `ShapeAnalysis_ShapeContents` (via `OCCTShapeGetContents`).
- **Example:**
  ```swift
  let box = Shape.box(width: 10, height: 10, depth: 10)!
  print(box.edgeCount)        // 12, the distinct edges, and the addressable ones
  print(box.contents.edges)   // 24, one per (face, edge) visit
  print(box.faceCount)        // 6
  print(box.contents.faces)   // 6, a box shares no face, so these agree
  ```
- **Note:** **None of these numbers is an index bound.** `0..<contents.faces` overruns `face(at:)`
  on any shape with a shared face; use `faceCount`. There is a third count again in
  `contentsExtended()`: its `nbSharedFaces` deduplicates with the location *discarded*, so unlike
  `faceCount`: which follows `TopoDS_Shape::IsSame` and keeps placements apart, it also collapses
  two instances of one body. Measured on a compound of a box with a `moved(dx:dy:dz:)` copy of
  itself: `faceCount` 12, `contents.faces` 12, `nbSharedFaces` 6. (#541)

---

## Canonical Recognition

### `CanonicalForm`

Recognised canonical geometric form.

```swift
public struct CanonicalForm: Sendable {
    public enum FormType: Int32, Sendable {
        case unknown = 0, plane = 1, cylinder = 2, cone = 3, sphere = 4
        case line = 5, circle = 6, ellipse = 7
    }
    public let type:      FormType
    public let origin:    SIMD3<Double>
    public let direction: SIMD3<Double>
    public let radius:    Double
    public let radius2:   Double
    public let gap:       Double
}
```

- `origin` and `direction` define the axis or normal of the recognised form.
- `radius` is the primary radius; `radius2` is the secondary radius (used for ellipses and cones).
- `gap` reports the fitting residual.

| Case / Field | Meaning |
|---|---|
| `FormType.unknown` | No canonical form was recognised. |
| `radius2` | Secondary radius; the minor radius for `.ellipse`, the second cone radius for `.cone`. Unused (0) for forms with a single radius. |
| `gap` | Fitting residual: how far the actual geometry deviates from the recognised canonical form. |

#### `CanonicalForm.gap`

---

### `recognizeCanonical(tolerance:)`

Recognise canonical geometric forms in this shape.

```swift
public func recognizeCanonical(tolerance: Double = 1e-4) -> CanonicalForm?
```

Identifies whether the shape's geometry matches a canonical form (plane, cylinder, cone, sphere, line, circle, ellipse) within the supplied tolerance.

- **Parameters:** `tolerance`, recognition tolerance (default 1e-4).
- **Returns:** A `CanonicalForm` describing the recognised form, or nil if none is found.
- **OCCT:** `ShapeAnalysis_CanonicalRecognition`, asked in order `IsPlane`, `IsCylinder`,
  `IsCone`, `IsSphere`, `IsCircle`, `IsLine`, `IsEllipse`, with `GetGap()` read after each
  accepted form (via `OCCTShapeRecognizeCanonical`). Neither `ShapeAnalysis_Curve` nor
  `BRepGProp` is on this path.
- **Example:**
  ```swift
  if let form = face.recognizeCanonical() {
      switch form.type {
      case .cylinder: print("radius: \(form.radius)")
      default: break
      }
  }
  ```

---

## Find Surface

### `findSurface(tolerance:)`

Find the underlying surface of a shape (edges or wire).

```swift
public func findSurface(tolerance: Double = -1) -> Surface?
```

Determines the best-fit surface for a set of edges or a wire. Useful for reconstructing faces from imported wireframes.

- **Parameters:** `tolerance`, surface-fitting tolerance; pass -1 to use an automatic value (default).
- **Returns:** The best-fit `Surface`, or nil if none could be determined.
- **OCCT:** `BRepLib_FindSurface(shape, tolerance, onlyPlane = false)` (via
  `OCCTShapeFindSurface`). Neither `BRepBuilderAPI_FindPlane` nor `GeomPlate`, which this entry used
  to name: `BRepLib_FindSurface` fits any surface, not only a plane, which is what this method's
  own `Returns` promises. `BRepBuilderAPI_FindPlane` is wrapped, separately, by
  [`findPlane(tolerance:)`](Shape-Measurement.md#findplanetolerance). (#808)
- **Example:**
  ```swift
  if let surface = wireFrame.findSurface() {
      print(surface.surfaceKind)
  }
  ```

---

## Fix Wireframe

### `fixedWireframe(tolerance:)`

Fix wireframe issues (small edges, gaps).

```swift
public func fixedWireframe(tolerance: Double = 1e-4) -> Shape?
```

Applies `ShapeFix_Wireframe` to close small gaps and remove degenerate edges in the shape's wires.

- **Parameters:** `tolerance`, fixing tolerance (default 1e-4).
- **Returns:** Shape with fixed wireframe, or nil on failure.
- **OCCT:** `ShapeFix_Wireframe` (via `OCCTShapeFixWireframe`).
- **Example:**
  ```swift
  if let fixed = imported.fixedWireframe(tolerance: 0.01) { }
  ```

---

## Remove Internal Wires

### `removingInternalWires(minArea:)`

Remove internal wires (holes) smaller than a minimum area.

```swift
public func removingInternalWires(minArea: Double) -> Shape?
```

Drops holes in faces whose area is below `minArea`. Useful for cleaning up small artefact holes from boolean or import operations.

- **Parameters:** `minArea`, minimum area threshold; holes smaller than this are removed.
- **Returns:** Shape with small holes removed, or nil on failure.
- **OCCT:** `ShapeUpgrade_RemoveInternalWires` (via `OCCTShapeRemoveInternalWires`).
- **Example:**
  ```swift
  if let clean = sheet.removingInternalWires(minArea: 0.25) { }
  ```

---

## Contiguous Edges

### `contiguousEdgeCount(tolerance:)`

Find pairs of edges that are coincident within tolerance.

```swift
public func contiguousEdgeCount(tolerance: Double = 1e-6) -> Int
```

Returns the count of edge pairs that are geometrically coincident (within `tolerance`) but not yet sewn. Useful as a pre-sewing diagnostic.

- **Parameters:** `tolerance`, contiguity tolerance (default 1e-6).
- **Returns:** Number of contiguous (but unsewn) edge pairs found.
- **OCCT:** `BRepOffsetAPI_FindContigousEdges` (via `OCCTShapeFindContiguousEdges`).
- **Example:**
  ```swift
  let gaps = faceSoup.contiguousEdgeCount(tolerance: 0.01)
  print("\(gaps) sewable edge pairs found")
  ```

---

## Quilt Faces

### `Shape.quilt(_:)`

Quilt multiple shapes (faces/shells) together into a single shell.

```swift
public static func quilt(_ shapes: [Shape]) -> Shape?
```

Joins faces that share common edges into a connected shell by identifying and merging coincident edge pairs.

- **Parameters:** `shapes`, array of face or shell shapes to quilt.
- **Returns:** Quilted shell, or nil on failure.
- **OCCT:** `BRepTools_Quilt::Add` then `Shells()` (via `OCCTShapeQuilt`). Not
  `BRepBuilderAPI_Sewing`, which this entry used to name: quilting joins faces that **already**
  share edges, where sewing reconciles near-coincident ones within a tolerance. Use
  [`sewn(tolerance:)`](#sewntolerance) for the latter. (#808)
- **Example:**
  ```swift
  if let shell = Shape.quilt([top, bottom, left, right, front, back]) { }
  ```

---

## Fix Small Faces

### `fixingSmallFaces(tolerance:)`

Fix small faces by removing or merging them.

```swift
public func fixingSmallFaces(tolerance: Double = 1e-4) -> Shape?
```

Applies `ShapeFix_FixSmallFace` to identify and remove degenerate or very small faces that can cause issues in boolean and meshing operations.

- **Parameters:** `tolerance`, precision tolerance for identifying small faces (default 1e-4).
- **Returns:** Shape with small faces removed, or nil on failure.
- **OCCT:** `ShapeFix_FixSmallFace` (via `OCCTShapeFixSmallFaces`).
- **Example:**
  ```swift
  if let clean = boolResult.fixingSmallFaces(tolerance: 0.001) { }
  ```

---

## Remove Locations

### `removingLocations()`

Remove all location transforms, baking them into the geometry.

```swift
public func removingLocations() -> Shape?
```

Converts a shape with nested `TopLoc_Location` transforms (as set by assembly placement) into an equivalent shape with all geometry coordinates in the global frame.

- **Returns:** Shape with locations removed (geometry in world coordinates), or nil on failure.
- **OCCT:** `ShapeUpgrade_RemoveLocations::Remove` then `GetResult()` (via
  `OCCTShapeRemoveLocations`). Not `BRepBuilderAPI_Copy`, which this entry used to name and which
  the bridge does not call here; `BRepBuilderAPI_Copy` is wrapped by
  `Shape.copy(copyGeometry:copyMesh:)` and does not remove locations. (#808)
- **Example:**
  ```swift
  if let flat = assemblyShape.removingLocations() {
      // all faces/edges now have identity location
  }
  ```

---

## Revolution from Curve

### `Shape.revolution(meridian:axisOrigin:axisDirection:angle:)`

Create a solid of revolution by revolving a meridian curve.

```swift
public static func revolution(meridian: Curve3D,
                              axisOrigin: SIMD3<Double> = .zero,
                              axisDirection: SIMD3<Double> = SIMD3<Double>(0, 0, 1),
                              angle: Double = 2 * .pi) -> Shape?
```

Unlike `Shape.revolution(profile:...)` which takes a wire, this revolves a `Geom_Curve` (e.g. a BSpline or arc) directly around the specified axis.

- **Parameters:**
  - `meridian`: the curve to revolve.
  - `axisOrigin`: origin of the revolution axis (default `.zero`).
  - `axisDirection`: direction of the revolution axis (default Z+).
  - `angle`: revolution angle in radians (default full revolution, 2π).
- **Returns:** Revolved shape, or nil on failure. A NaN, infinite or absurd `angle` (past `1e4` radians, about 1591 turns; the builders ran for a time proportional to the angle, #3109), a NaN or infinite component of the axis origin, or an axis direction that is NaN, infinite, zero or overflowing, answers `nil` (a NaN angle built an invalid solid, #3100; an unusable axis answered a shape, #3113).
- **OCCT:** `BRepPrimAPI_MakeRevolution(gp_Ax2, meridian, angle)` (via
  `OCCTShapeCreateRevolutionFromCurve`). Not `BRepPrimAPI_MakeRevol`, which this entry used to name:
  that is the separate class revolving an existing **shape**, and it backs
  [`Shape.revolve(profile:...)`](Shape.md#shaperevolveprofileaxisoriginaxisdirectionangle). This one revolves a
  `Geom_Curve` meridian. (#808)
- **Example:**
  ```swift
  let arc = Curve3D.arcOfCircle(start: SIMD3(5, 0, 0), interior: SIMD3(0, 5, 0), end: SIMD3(-5, 0, 0))!
  if let solid = Shape.revolution(meridian: arc, axisDirection: SIMD3(0, 1, 0)) { }
  ```

---

## Linear Rib Feature

### `addingLinearRib(profile:direction:draftDirection:fuse:)`

Add a linear rib feature to a shape.

```swift
public func addingLinearRib(profile: Wire,
                            direction: SIMD3<Double>,
                            draftDirection: SIMD3<Double>,
                            fuse: Bool = true) -> Shape?
```

Creates a rib (reinforcement) or slot by extruding a wire profile in a given direction against the base shape.

- **Parameters:**
  - `profile`: wire profile of the rib.
  - `direction`: extrusion direction of the rib.
  - `draftDirection`: secondary direction controlling draft angle.
  - `fuse`: `true` to add material (rib); `false` to remove material (slot).
- **Returns:** Shape with rib/slot added, or nil on failure.
- **OCCT:** `BRepFeat_MakeLinearForm` (via `OCCTShapeAddLinearRib`).
- **Example:**
  ```swift
  if let ribbed = body.addingLinearRib(profile: ribWire,
                                       direction: SIMD3(0, 0, 1),
                                       draftDirection: SIMD3(1, 0, 0)) { }
  ```

---

## Revolution Form Feature

### `addingRevolutionForm(profile:axisOrigin:axisDirection:height1:height2:fuse:)`

Add a revolution form (revolved rib or groove) to a shape.

```swift
public func addingRevolutionForm(profile: Wire,
                                 axisOrigin: SIMD3<Double>,
                                 axisDirection: SIMD3<Double>,
                                 height1: Double, height2: Double,
                                 fuse: Bool = true) -> Shape?
```

Similar to `addingLinearRib`, but the rib profile follows a rotational path around the given axis, useful for knurling and annular ribs.

- **Parameters:**
  - `profile`: wire profile of the rib.
  - `axisOrigin`: origin of the revolution axis.
  - `axisDirection`: direction of the revolution axis.
  - `height1`: height on one side of the profile.
  - `height2`: height on the other side.
  - `fuse`: `true` for rib (add material); `false` for groove (remove material).
- **Returns:** Shape with revolution form, or nil on failure.
- **OCCT:** `BRepFeat_MakeRevolutionForm` (via `OCCTShapeAddRevolutionForm`).
- **Example:**
  ```swift
  if let knurled = shaft.addingRevolutionForm(profile: profileWire,
                                              axisOrigin: .zero,
                                              axisDirection: SIMD3(0, 0, 1),
                                              height1: 2, height2: 2) { }
  ```

---

## Draft Prism Feature

### `addingDraftPrism(profile:sketchFaceIndex:draftAngle:height:fuse:)`

Add a draft prism (tapered extrusion) to a shape.

```swift
public func addingDraftPrism(profile: Wire, sketchFaceIndex: Int,
                             draftAngle: Double, height: Double,
                             fuse: Bool = true) -> Shape?
```

Creates a boss or pocket with draft angle (taper), commonly used in injection mould design.

- **Parameters:**
  - `profile`: wire profile to extrude.
  - `sketchFaceIndex`: 0-based index of the face on which the profile sits.
  - `draftAngle`: draft angle in degrees.
  - `height`: extrusion height.
  - `fuse`: `true` to add material (boss); `false` to cut (pocket).
- **Returns:** Shape with draft prism, or nil on failure. A NaN or infinite `height`, and a NaN or infinite `draftAngle`, answer
  `nil`: it never returned from `BRepFill_Evolved::PrepareProfile` (#3100). A zero or small finite
  angle is passed to OCCT as before.
- **OCCT:** `BRepFeat_MakeDPrism` (via `OCCTShapeDraftPrism`).
- **Example:**
  ```swift
  if let boss = mould.addingDraftPrism(profile: bossWire, sketchFaceIndex: 0,
                                       draftAngle: 2.0, height: 15) { }
  ```

---

### `addingDraftPrismThruAll(profile:sketchFaceIndex:draftAngle:fuse:)`

Add a draft prism that extends through the entire shape.

```swift
public func addingDraftPrismThruAll(profile: Wire, sketchFaceIndex: Int,
                                    draftAngle: Double,
                                    fuse: Bool = true) -> Shape?
```

Like `addingDraftPrism` but the extrusion continues until it exits the opposite side of the shape.

- **Parameters:**
  - `profile`: wire profile to extrude.
  - `sketchFaceIndex`: 0-based index of the sketch face.
  - `draftAngle`: draft angle in degrees.
  - `fuse`: `true` to add material; `false` to cut.
- **Returns:** Shape with through-all draft prism, or nil on failure. A NaN or infinite `draftAngle`
  answers `nil` (it never returned, #3100).
- **OCCT:** `BRepFeat_MakeDPrism` (via `OCCTShapeDraftPrismThruAll`).
- **Example:**
  ```swift
  if let pocket = mould.addingDraftPrismThruAll(profile: holeWire,
                                                sketchFaceIndex: 2,
                                                draftAngle: 1.5, fuse: false) { }
  ```

---

## Revolution Feature

### `addingRevolvedFeature(profile:sketchFaceIndex:axisOrigin:axisDirection:angle:fuse:)`

Add a revolved feature (boss or pocket) to a shape.

```swift
public func addingRevolvedFeature(profile: Wire, sketchFaceIndex: Int,
                                  axisOrigin: SIMD3<Double>,
                                  axisDirection: SIMD3<Double>,
                                  angle: Double = 360,
                                  fuse: Bool = true) -> Shape?
```

Revolves a profile around an axis to add or remove material, the parametric solid modelling equivalent of a lathe operation.

- **Parameters:**
  - `profile`: wire profile to revolve.
  - `sketchFaceIndex`: 0-based index of the face on which the profile sits.
  - `axisOrigin`: origin of the revolution axis.
  - `axisDirection`: direction of the revolution axis.
  - `angle`: revolution angle in degrees (default 360).
  - `fuse`: `true` to add material (boss); `false` to cut (pocket).
- **Returns:** Shape with revolved feature, or nil on failure. A NaN, infinite or absurd `angle` (past `1e4` radians, about 1591 turns; the builders ran for a time proportional to the angle, #3109), a NaN or infinite component of the axis origin, or an axis direction that is NaN, infinite, zero or overflowing, answers `nil`:
  the angle never returned from `BRepLib::FindValidRange` or `BRepSweep_Revol` (#3100) and an
  unusable axis answered a shape (#3113). Any angle within that bound (`1e4` radians is about 572958 degrees here), `0` and `360` included, is passed to
  OCCT as before.
- **OCCT:** `BRepFeat_MakeRevol` (via `OCCTShapeRevolFeature`).
- **Example:**
  ```swift
  if let groove = shaft.addingRevolvedFeature(profile: grooveWire, sketchFaceIndex: 0,
                                              axisOrigin: .zero,
                                              axisDirection: SIMD3(0, 0, 1),
                                              angle: 360, fuse: false) { }
  ```

---

### `addingRevolvedFeatureThruAll(profile:sketchFaceIndex:axisOrigin:axisDirection:fuse:)`

Add a revolved feature that revolves through 360 degrees.

```swift
public func addingRevolvedFeatureThruAll(profile: Wire, sketchFaceIndex: Int,
                                         axisOrigin: SIMD3<Double>,
                                         axisDirection: SIMD3<Double>,
                                         fuse: Bool = true) -> Shape?
```

Convenience overload that always performs a full 360° revolution.

- **Parameters:**
  - `profile`, `sketchFaceIndex`, `axisOrigin`, `axisDirection`, same as above.
  - `fuse`: `true` to add; `false` to cut.
- **Returns:** Shape with through-all revolved feature, or nil on failure. A NaN or infinite component of the axis origin, or an axis direction that is NaN, infinite, zero or overflowing, answers `nil`: such an axis handed back the original shape, a silent no-op reported as success (#3113).
- **OCCT:** `BRepFeat_MakeRevol` (via `OCCTShapeRevolFeatureThruAll`).
- **Example:**
  ```swift
  if let annularSlot = disc.addingRevolvedFeatureThruAll(profile: slotWire,
                                                         sketchFaceIndex: 0,
                                                         axisOrigin: .zero,
                                                         axisDirection: SIMD3(0, 0, 1),
                                                         fuse: false) { }
  ```

---

## Face from Surface

### `Shape.face(from:uRange:vRange:tolerance:)`

Create a face from a surface with specific UV parameter bounds.

```swift
public static func face(from surface: Surface,
                        uRange: ClosedRange<Double>,
                        vRange: ClosedRange<Double>,
                        tolerance: Double = 1e-6) -> Shape?
```

- **Parameters:**
  - `surface`: the parametric surface.
  - `uRange`: U parameter range (uMin...uMax).
  - `vRange`: V parameter range (vMin...vMax).
  - `tolerance`: tolerance for face creation (default 1e-6).
- **Returns:** Face shape, or nil on failure.
- **OCCT:** `BRepBuilderAPI_MakeFace` (via `OCCTShapeCreateFaceFromSurface`).
- **Example:**
  ```swift
  let cyl = Surface.cylinder(origin: .zero, axis: SIMD3(0, 0, 1), radius: 5)!
  if let face = Shape.face(from: cyl, uRange: 0...(.pi), vRange: 0...10) { }
  ```

---

### `Shape.face(from:boundary:)`

Create a face from a surface bounded by a 3D wire.

```swift
public static func face(from surface: Surface, boundary: Wire) -> Shape?
```

Tries two strategies in order:
1. **Exact:** if the wire genuinely lies on the surface (edges have or admit pcurves), builds the face directly with `ShapeFix_Face` to project pcurves.
2. **Fallback:** projects the wire's ordered points onto the surface UV and trims by that polygon, same path as `Surface.toFace(uvBoundary:)`.

If you already have the boundary in UV space, call `Surface.toFace(uvBoundary:)` directly for efficiency.

- **Parameters:**
  - `surface`: the parametric surface to trim.
  - `boundary`: a closed wire on (or near) the surface.
- **Returns:** Trimmed face shape, or nil on failure. A boundary crossing a periodic seam (e.g. the u = 0/2π seam of a cylinder) is not handled by the projection fallback.
- **OCCT:** `BRepBuilderAPI_MakeFace` + `ShapeFix_Face` (via `OCCTShapeCreateFaceFromSurfaceWire`).
- **Example:**
  ```swift
  let plane = Surface.plane(origin: .zero, normal: SIMD3(0, 0, 1))!
  let boundary: Wire = ...   // a closed planar wire
  if let face = Shape.face(from: plane, boundary: boundary) { }
  ```

---

### `Shape.face(from:outer:innerWires:)` (#266)

Trim a surface by an **outer** boundary **with interior hole wires** (windows / cutouts), a single
face with real openings. Wraps `BRepBuilderAPI_MakeFace(surface, outer)` + `.Add(hole)` per hole +
`ShapeFix_Face`; hole winding is normalized automatically.

```swift
public static func face(from surface: Surface, outer: Wire, innerWires: [Wire]) -> Shape?
```

- **OCCT:** `BRepBuilderAPI_MakeFace(surface, outer)` + `Add(hole)` + `ShapeFix_Face`.
- **Example:**
  ```swift
  // A fitted panel surface trimmed to its outline, with two window cutouts:
  let panel = Shape.face(from: fittedSurface, outer: outline, innerWires: [window1, window2])
  ```

---

## Face Analysis (#266 follow-up)

Per-wire validity checks (`BRepCheck_Face`), Gauss-integration introspection (`BRepGProp_Face`), and
the V tangent (`BRepLProp_SLProps`) for a single face.

### `Shape.checkFaceIntersectingWires(geometricControls:)`

Do this face's boundary wires cross each other. `.checkFail` if the shape isn't a single face.

```swift
public func checkFaceIntersectingWires(geometricControls: Bool = true) -> CheckStatus
```

- **Parameters:** `geometricControls`: when `true` (the default), also runs the geometric
  (curve-level) intersection test, not just the topological one.
- **Returns:** The specific `BRepCheck_Status` for this one check.
- **OCCT:** `BRepCheck_Face::IntersectWires`.
- **Example:**
  ```swift
  if let face = Shape.faceFromPlane(origin: .zero, normal: SIMD3(0, 0, 1),
                                     uBounds: -5...5, vBounds: -5...5) {
      print(face.checkFaceIntersectingWires())   // .noError on a clean face
  }
  ```

### `Shape.checkFaceWireImbrication(geometricControls:)`

Are this face's boundary wires correctly nested: exactly one outer wire, every other wire strictly
inside it (a hole, not itself crossing the outer boundary). `.checkFail` if the shape isn't a single
face.

```swift
public func checkFaceWireImbrication(geometricControls: Bool = true) -> CheckStatus
```

- **Parameters:** `geometricControls`: when `true` (the default), also runs the geometric nesting
  test, not just the topological one.
- **Returns:** The specific `BRepCheck_Status` for this one check.
- **OCCT:** `BRepCheck_Face::ClassifyWires`.

### `Shape.checkFaceWireOrientation(geometricControls:)`

Is this face's outer wire wound counter-clockwise (in the face's own parameter space) and every hole
wire wound the opposite way, the orientation convention a valid face requires. `.checkFail` if the
shape isn't a single face.

```swift
public func checkFaceWireOrientation(geometricControls: Bool = true) -> CheckStatus
```

- **Parameters:** `geometricControls`: when `true` (the default), also runs the geometric
  orientation test, not just the topological one.
- **Returns:** The specific `BRepCheck_Status` for this one check.
- **OCCT:** `BRepCheck_Face::OrientationOfWires`.

### `Shape.checkFaceIntersectingWires/WireImbrication/WireOrientation(geometricControls:)`

The specific `BRepCheck_Status` for one wire-topology check: do the boundary wires intersect, are they
correctly nested (one outer, the rest holes), and are they correctly oriented. `.checkFail` if the
shape isn't a single face.

```swift
public func checkFaceIntersectingWires(geometricControls: Bool = true) -> CheckStatus
public func checkFaceWireImbrication(geometricControls: Bool = true) -> CheckStatus
public func checkFaceWireOrientation(geometricControls: Bool = true) -> CheckStatus
```

- **OCCT:** `BRepCheck_Face::IntersectWires` / `ClassifyWires` / `OrientationOfWires`.

### `Shape.faceIntegrationOrders` / `faceIntegrationKnotsU()` / `faceIntegrationKnotsV()` / `faceSurfaceIntegration(precision:)` / `faceBoundaryIntegration(edgeIndex:precision:)`

`BRepGProp_Face` Gauss-integration introspection, the quadrature a face needs for exact surface
integrals (non-trivial only for BSpline faces), and per-boundary-edge integration.

```swift
public var faceIntegrationOrders: (u: Int, v: Int)? { get }
public func faceIntegrationKnotsU() -> [Double]
public func faceIntegrationKnotsV() -> [Double]
public func faceSurfaceIntegration(precision: Double = 1e-6) -> (order: Int, uSubs: Int, vSubs: Int)?
public func faceBoundaryIntegration(edgeIndex: Int, precision: Double = 1e-6)
    -> (order: Int, subs: Int, knots: [Double])?
```

- **OCCT:** `BRepGProp_Face::UIntegrationOrder`/`VIntegrationOrder`, `GetUKnots`/`VKnots`, `SIntOrder`/`SUIntSubs`/`SVIntSubs`, and the edge-loaded `LIntOrder`/`LIntSubs`/`LKnots`.

*(The four members below share the combined heading and code block above; each gets its own tiny
anchor here purely for cross-reference.)*

### `Shape.faceLPropTangentU/V(u:v:)`

The two axes of the tangent plane at a face `(u, v)`: the V companion (`faceLPropTangentV`) makes the
tangent plane two-sided.

```swift
public func faceLPropTangentU(u: Double, v: Double) -> SIMD3<Double>?
public func faceLPropTangentV(u: Double, v: Double) -> SIMD3<Double>?
```

- **OCCT:** `BRepLProp_SLProps::TangentU` / `TangentV`.

---

#### `Shape.faceLPropTangentV(u:v:)`

---

## Edges to Faces

### `Shape.facesFromEdges(_:onlyPlanar:)`

Reconstruct faces from a compound of loose edges.

```swift
public static func facesFromEdges(_ compound: Shape, onlyPlanar: Bool = true) -> Shape?
```

Takes a shape containing edges, builds closed wires from them, and creates faces from those wires.

- **Parameters:**
  - `compound`: shape containing the edges to assemble.
  - `onlyPlanar`: if `true`, only creates planar faces (default `true`).
- **Returns:** Compound of faces, or nil on failure.
- **OCCT:** `BRepBuilderAPI_MakeFace` + wire recovery (via `OCCTShapeEdgesToFaces`).
- **Example:**
  ```swift
  if let faces = Shape.facesFromEdges(edgeCompound, onlyPlanar: false) { }
  ```

---

## Shape-to-Shape Section

### `section(_:)`

Compute the intersection curves/edges between two shapes.

```swift
public func section(_ other: Shape) -> Shape?
```

Returns the intersection geometry (edges/wires) where the two shapes meet. Useful for contact curves, trim boundaries, and interference analysis.

- **Parameters:** `other`, the second shape to intersect with.
- **Returns:** Shape containing intersection edges, or nil on failure.
- **OCCT:** `BRepAlgoAPI_Section` (via `OCCTShapeSection`).
- **Example:**
  ```swift
  let plane = Shape.box(width: 100, height: 100, depth: 0.1)!
  if let crossSection = solid.section(plane) { }
  ```

---

`section(with:)`, the deprecated `with:`-labelled alias, was removed at v2.0.0 (#784); use
`section(_:)`.

## Boolean Pre-Validation

### `isValidForBoolean`

Check whether this shape is valid for boolean operations.

```swift
public var isValidForBoolean: Bool { get }
```

- **Returns:** `true` if the shape passes the OCCT boolean readiness check.
- **OCCT:** `BRepAlgoAPI_Check` (via `OCCTShapeBooleanCheckSingle`; a convenience spelling of
  `isBooleanValid()` at its defaults, see [Document-Transforms.md](Document-Transforms.md#shapeisbooleanvalidtestsmalledgestestselfinterference)).
- **Example:**
  ```swift
  guard shape.isValidForBoolean else { return }
  let result = shape.union(other)
  ```

---

### `isValidForBoolean(with:)`

Check whether two shapes are valid for boolean operations with each other.

```swift
public func isValidForBoolean(with other: Shape) -> Bool
```

- **Parameters:** `other`, the second shape to check compatibility with.
- **Returns:** `true` if both shapes are suitable for boolean operations together.
- **OCCT:** `BRepAlgoAPI_Check` (via `OCCTShapeBooleanCheckPair`; a convenience spelling of
  `isBooleanValidWith(_:operation:)` at its defaults, see [Document-Transforms.md](Document-Transforms.md#shapeisbooleanvalidwith_operationtestsmalledgestestselfinterference)).
- **Example:**
  ```swift
  guard partA.isValidForBoolean(with: partB) else { return }
  ```

---

## Split Shape by Wire

### `splittingFace(with:faceIndex:)`

Split a face by imprinting a wire onto it.

```swift
public func splittingFace(with wire: Wire, faceIndex: Int) -> Shape?
```

The wire is projected/imprinted onto the specified face, dividing it into multiple faces. Useful for mesh preparation and feature line imprinting.

- **Parameters:**
  - `wire`: wire to imprint onto the face.
  - `faceIndex`: 0-based index of the face to split.
- **Returns:** Shape with the face split by the wire, or nil on failure.
- **OCCT:** `BRepFeat_SplitShape::Add(wire, face)` then `Build()` (via `OCCTShapeSplitByWire`),
  with the face resolved through `TopExp::MapShapes(TopAbs_FACE)`. Not `BRepAlgoAPI_Splitter`, which
  this entry used to name: that is the boolean splitter taking whole tool shapes, reached from
  [`split(by:)`](Shape-Features.md#splitby). (#808)
- **Example:**
  ```swift
  if let split = plate.splittingFace(with: splitWire, faceIndex: 0) { }
  ```

---

## Split by Angle

### `splitByAngle(_:)`

Split surfaces that span more than a specified angle.

```swift
public func splitByAngle(_ maxAngleDegrees: Double) -> Shape?
```

Useful for export to systems that cannot handle full 360° surfaces (e.g. splitting a full cylinder into quarter-cylinders).

- **Parameters:** `maxAngleDegrees`, maximum surface angular span in degrees (e.g. 90 for quarter-turns).
- **Returns:** Shape with surfaces split at angle boundaries, the unchanged input when no surface
  spans more than `maxAngleDegrees`, or nil on failure.
- **OCCT:** `ShapeUpgrade_ShapeDivideAngle` (via `OCCTShapeSplitByAngle`).
- **Nothing to split is not a failure (#2769).** An all-planar shape such as a box, which has no surface with an angular span at all, comes back unchanged rather than as `nil`:
  `ShapeUpgrade_ShapeDivide::Perform()` returning `false` means "nothing changed", and the failure
  signal is that `false` together with `Status(ShapeExtend_FAIL)`, which is how OCCT's own
  `ShapeProcess_OperLibrary.cxx` reads the pair. The three outcomes, the precedent and the
  measurement are on
  [`divided(at:tolerance:)`](Shape-Healing.md#dividedattolerance).
- **Example:**
  ```swift
  if let split = fullCylinder.splitByAngle(90) {
      // cylinder is now 4 quarter-cylindrical faces
  }
  ```

---

## Drop Small Edges

### `droppingSmallEdges(tolerance:)`

Remove degenerate/tiny edges from a shape.

```swift
public func droppingSmallEdges(tolerance: Double = 1e-7) -> Shape?
```

Useful for cleaning up imported geometry with tolerance issues where very short edges prevent boolean or meshing operations.

Equivalent to `fixSmallEdges(tolerance:dropSmall: true)` (see "Document-Analysis-Builders"), both
build a `ShapeFix_Wireframe` with the same precision/drop-mode/perform sequence. The default used
to be `1e-6` here against `1e-7` there for the identical underlying call; aligned to `1e-7` (#839),
matching `fixSmallEdges` and its sibling `fixWireGaps`.

- **Parameters:** `tolerance`, tolerance below which edges are considered small and removed (default 1e-7).
- **Returns:** Shape with small edges removed, or nil on failure.
- **OCCT:** `ShapeFix_Wireframe` small-edge removal (via `OCCTShapeDropSmallEdges`).
- **Example:**
  ```swift
  if let clean = imported.droppingSmallEdges(tolerance: 0.001) { }
  ```

---

## Multi-Tool Boolean Fuse

### `Shape.fuseAll(_:)`

Fuse multiple shapes simultaneously.

```swift
public static func fuseAll(_ shapes: [Shape]) -> Shape?
```

More robust than sequential pairwise `union(with:)` calls, processes all intersections at once, avoiding intermediate tolerance accumulation. Requires at least two shapes.

- **Parameters:** `shapes`, array of shapes to fuse (must have ≥ 2 elements).
- **Returns:** Fused shape, or nil on failure.
- **OCCT:** `BRepAlgoAPI_BuilderAlgo::SetArguments` then `Build()` (via `OCCTShapeFuseMulti`). Not
  `BRepAlgoAPI_Fuse`, which this entry used to name and which is never constructed here:
  `BuilderAlgo` is the general-fuse base, and passing every shape as an argument with no tools is
  what makes this one pass rather than a chain of pairwise fuses. (#808)
- **History:** [`fuseAllWithFullHistory(_:)`](#shapefuseallwithfullhistory_) returns the same
  result with the history of every argument.
- **Example:**
  ```swift
  if let merged = Shape.fuseAll([a, b, c, d]) { }
  ```

---

### `Shape.fuseAllWithFullHistory(_:)`

Fuse multiple shapes simultaneously, keeping the General Fuse history of every argument.

```swift
public static func fuseAllWithFullHistory(_ shapes: [Shape]) -> (result: Shape, history: ShapeHistoryRef)?
```

The result is exactly `fuseAll(_:)`'s, because both run one bridge implementation (#3560): General
Fuse, a compound of the split parts rather than one merged solid. The history answers
`record(of:)` for a sub-shape of any of `shapes`, so it can be read after a split's history to
carry a sub-shape through both, and a `BRepGraph` absorbing it walks every argument's sub-shapes.

What OCCT records, measured on two 10 mm cubes touching on the plane x = 0:

| Input sub-shape | `modified` | `generated` | `isDeleted` |
|---|---|---|---|
| either cube's face on x = 0 | the one face the two solids of the result now share | empty | `false` |
| a face away from x = 0 | empty: it is in the result unchanged | empty | `false` |

- **Parameters:** `shapes`, the shapes to fuse (at least two).
- **Returns:** The result and its history, or nil where `fuseAll(_:)` returns nil.
- **OCCT:** `BRepAlgoAPI_BuilderAlgo`, the history read through `Modified` / `Generated` /
  `IsDeleted` (via `OCCTShapeFuseMultiWithHistory`).
- **Example:**
  ```swift
  let a = Shape.box(origin: SIMD3(-10, 0, 0), width: 10, height: 10, depth: 10)!
  let b = Shape.box(origin: .zero, width: 10, height: 10, depth: 10)!
  if let (result, history) = Shape.fuseAllWithFullHistory([a, b]) {
      // The face of `a` on x = 0 is now the one face the two solids share.
      let onBoundary = a.subShapes(ofType: .face).first { face in
          guard let box = face.bounds else { return false }
          return abs(box.min.x) < 1e-6 && abs(box.max.x) < 1e-6
      }!
      print(result.solids.count, history.record(of: onBoundary).modified.count)  // 2 1
  }
  ```

---

### `Shape.commonAll(_:)`

Intersect multiple shapes simultaneously, the intersection counterpart to `fuseAll(_:)`.

```swift
public static func commonAll(_ shapes: [Shape]) -> Shape?
```

Computes the common volume of all inputs at once. Same rationale as `fuseAll(_:)`: multi-tool mode avoids the intermediate tolerance accumulation of chained pairwise `intersection(_:)` calls. Requires at least two shapes.

- **Parameters:** `shapes`, array of shapes to intersect (must have ≥ 2 elements).
- **Returns:** Common shape (intersection of all), or nil on failure.
- **OCCT:** `BRepAlgoAPI_Common` multi-tool mode (via `OCCTShapeCommonMulti`).
- **Example:**
  ```swift
  if let overlap = Shape.commonAll([a, b, c]) { }
  ```

---

## Multi-Offset Wire

### `multiOffsetWires(offsets:joinType:)`

Generate multiple parallel offset wires from a planar face boundary.

```swift
public func multiOffsetWires(offsets: [Double],
                             joinType: OffsetJoinType = .arc) -> [Wire]
```

More efficient than calling `Wire.offset` multiple times, and produces consistent results for CNC toolpath generation.

- **Parameters:**
  - `offsets`: array of offset distances (positive = outward, negative = inward).
  - `joinType`: how to join offset segments (default `.arc`).
- **Returns:** Array of offset `Wire`s (may be empty on failure or empty input).
- **OCCT:** `BRepOffsetAPI_MakeOffset` (via `OCCTWireMultiOffset`).
- **Example:**
  ```swift
  let paths = faceBoundary.multiOffsetWires(offsets: [-0.5, -1.0, -1.5])
  // paths[0] is the innermost wire, [2] is outermost
  ```

### `OffsetJoinType`

Join type for offset operations.

```swift
public enum OffsetJoinType: Int32, Sendable {
    case arc          = 0   // fill gaps with pipe arcs and spheres (smooth)
    case tangent      = 1   // tangent extension of faces
    case intersection = 2   // extend and intersect adjacent faces (sharp edges)
}
```

---

## Cylindrical Projection

### `Shape.projectWire(_:onto:direction:)` *(Shape overload)*

Project a wire/edge shape onto another shape along a direction (cylindrical projection).

```swift
public static func projectWire(_ wire: Shape, onto target: Shape,
                               direction: SIMD3<Double>) -> Shape?
```

Parallel-ray projection (like an orthographic shadow), each point on `wire` is projected along `direction` until it hits `target`.

- **Parameters:**
  - `wire`: wire or edge `Shape` to project.
  - `target`: target shape to project onto.
  - `direction`: projection direction (rays are parallel).
- **Returns:** Compound of projected wires, or nil on failure.
- **OCCT:** `BRepProj_Projection` with direction (via `OCCTShapeProjectWire`).
- **Example:**
  ```swift
  if let projected = Shape.projectWire(logoShape, onto: cylinder,
                                       direction: SIMD3(1, 0, 0)) { }
  ```

---

### `Shape.projectWire(_:onto:direction:)` *(Wire overload)*

Project a Wire onto another shape along a direction (cylindrical projection).

```swift
public static func projectWire(_ wire: Wire, onto target: Shape,
                               direction: SIMD3<Double>) -> Shape?
```

Convenience overload accepting a `Wire` directly; internally converts it to a `Shape` then delegates to the `Shape` overload.

- **Parameters:** Same as the `Shape` overload but `wire` is a `Wire`.
- **Returns:** Compound of projected wires, or nil on failure.
- **OCCT:** `BRepProj_Projection` (via `OCCTShapeProjectWire`).
- **Example:**
  ```swift
  if let projected = Shape.projectWire(logoWire, onto: surface, direction: SIMD3(0, 0, -1)) { }
  ```

---

## Same Parameter

### `sameParameter(tolerance:)`

Enforce same-parameter consistency on the shape.

```swift
public func sameParameter(tolerance: Double = 1e-6) -> Shape?
```

Ensures 3D and 2D (pcurve) representations of edges are consistent in their parametrisation. Important after importing geometry or performing complex operations that may desynchronise 3D/2D curves.

- **Parameters:** `tolerance`, tolerance for the same-parameter check (default 1e-6).
- **Returns:** Fixed shape, or nil on failure.
- **OCCT:** `BRepLib::SameParameter` (via `OCCTShapeSameParameter`).
- **Example:**
  ```swift
  if let fixed = imported.sameParameter(tolerance: 1e-5) { }
  ```

---

## Conical Projection

### `Shape.projectWireConical(_:onto:eye:)` *(Shape overload)*

Project a wire/edge shape onto another shape from a point (conical projection).

```swift
public static func projectWireConical(_ wire: Shape, onto target: Shape,
                                      eye: SIMD3<Double>) -> Shape?
```

Unlike cylindrical projection (parallel rays), conical projection fans rays out from a point source, like a spotlight or perspective camera.

- **Parameters:**
  - `wire`: wire or edge `Shape` to project.
  - `target`: target shape to project onto.
  - `eye`: point source of the projection rays.
- **Returns:** Compound of projected wires, or nil on failure.
- **OCCT:** `BRepProj_Projection` with point source (via `OCCTShapeProjectWireConical`).
- **Example:**
  ```swift
  if let shadow = Shape.projectWireConical(outlineShape, onto: ground,
                                           eye: SIMD3(0, 0, 100)) { }
  ```

---

### `Shape.projectWireConical(_:onto:eye:)` *(Wire overload)*

Project a Wire onto another shape from a point (conical projection).

```swift
public static func projectWireConical(_ wire: Wire, onto target: Shape,
                                      eye: SIMD3<Double>) -> Shape?
```

Convenience overload accepting a `Wire` directly.

- **Parameters:** Same as the `Shape` overload but `wire` is a `Wire`.
- **Returns:** Compound of projected wires, or nil on failure.
- **OCCT:** `BRepProj_Projection` (via `OCCTShapeProjectWireConical`).
- **Example:**
  ```swift
  if let shadow = Shape.projectWireConical(outline, onto: floor, eye: lightPos) { }
  ```

---

## Encode Regularity

### `encodingRegularity(toleranceDegrees:)`

Mark smooth (G1-continuous) edges as "regular."

```swift
public func encodingRegularity(toleranceDegrees: Double = 1.0e-10 * 180.0 / Double.pi) -> Shape?
```

Downstream algorithms (e.g. offset, draft) can skip regular edges for better performance. The angular tolerance controls what counts as smooth.

- **Parameters:** `toleranceDegrees`, angular tolerance in degrees; edges whose dihedral angle deviates less than this from 180° are marked regular. Defaults to `1.0e-10 * 180.0 / Double.pi` (~5.7295779513e-9), OCCT's own `BRepLib::EncodeRegularity` default (`1.0e-10` **radians**) converted to degrees. Before #1545 this defaulted to the bare literal `1e-10` *degrees* (~1.745e-12 radians), about 172x stricter than OCCT's own default.
- **Returns:** Shape with regularity encoded, or nil on failure.
- **OCCT:** `BRepLib::EncodeRegularity` (via `OCCTShapeEncodeRegularity`).
- **Example:**
  ```swift
  if let encoded = fillet.encodingRegularity(toleranceDegrees: 0.01) { }
  ```

---

## Update Tolerances

### `updatingTolerances(verifyFaces:)`

Recalculate and update geometric tolerances on the shape.

```swift
public func updatingTolerances(verifyFaces: Bool = true) -> Shape?
```

- **Parameters:** `verifyFaces`, whether to verify and correct face tolerances (default `true`).
- **Returns:** Shape with updated tolerances, or nil on failure.
- **OCCT:** `BRepLib::UpdateTolerances` (via `OCCTShapeUpdateTolerances`).
- **Example:**
  ```swift
  if let tightened = result.updatingTolerances() { }
  ```

---

## Divide by Number

### `dividedByNumber(_:)`

Split faces into approximately the specified number of patches.

```swift
public func dividedByNumber(_ parts: Int) -> Shape?
```

Splits each face into `parts` strips along its **U** parametric direction, leaving V undivided.
Since #1491 the split count is exact and per-axis, not the "roughly square grid" the algorithm
derives when the per-axis counts are left unset, and it lands on U specifically rather than on
whichever of a face's extents is geometrically longer. Useful for mesh preparation and parametric
surface subdivision. Requires `parts > 1`.

- **Parameters:** `parts`, number of U strips per face.
- **Returns:** Shape with divided faces, the unchanged input when no face was split, or nil if
  `parts ≤ 1` or on failure.
- **Nothing to split is not a failure (#2769).** A shape the splitter finds no face to split on, such as a lone edge, comes back unchanged rather than as `nil`:
  `ShapeUpgrade_ShapeDivide::Perform()` returning `false` means "nothing changed", and the failure
  signal is that `false` together with `Status(ShapeExtend_FAIL)`, which is how OCCT's own
  `ShapeProcess_OperLibrary.cxx` reads the pair. The three outcomes, the precedent and the
  measurement are on
  [`divided(at:tolerance:)`](Shape-Healing.md#dividedattolerance).
- **OCCT:** `ShapeUpgrade_ShapeDivide` driving a `ShapeUpgrade_FaceDivideArea` split-face tool with
  `SetSplittingByNumber(true)`, `NbParts() = parts`, `MaxArea() = -1` and
  `SetNumbersUVSplits(parts, 1)` (via `OCCTShapeDivideByNumber`). Not
  `ShapeUpgrade_ShapeDivideArea`, which is the class `dividedByArea(maxArea:)` and
  [`dividedByParts(_:)`](Shape-Measurement.md#dividedbyparts_) use, and which derives its own
  roughly-square grid instead. Measured on a 10 x 20 x 10 box at 2 parts, the two give 10 faces and
  18 (`Scripts/repro/1640/transcript.txt`).
  `MaxArea() = -1` is load-bearing rather than cosmetic: its default is `Precision::Infinite()`,
  against which `ShapeUpgrade_FaceDivideArea::Perform()` returns false for every finite face.
- **Example:**
  ```swift
  if let subdivided = face.dividedByNumber(4) { }
  ```

---

## Boolean with History

### `BooleanResult`

Result of a boolean operation with shape tracking.

```swift
public struct BooleanResult: Sendable {
    public let shape: Shape
    public let modifiedFaces: [Shape]
}
```

- `shape`: the result of the boolean operation.
- `modifiedFaces`: faces in the result that are modifications of faces from the first operand.

---

#### `BooleanResult.modifiedFaces`

---

### `fuseWithHistory(_:)`

Fuse this shape with another and track which faces were modified.

```swift
public func fuseWithHistory(_ other: Shape) -> BooleanResult?
```

- **Parameters:** `other`, shape to fuse with.
- **Returns:** `BooleanResult` with result shape and modified-face tracking, or nil on failure.
- **OCCT:** `BRepAlgoAPI_Fuse` with history (via `OCCTShapeFuseWithHistory`).
- **Example:**
  ```swift
  if let result = base.fuseWithHistory(tool) {
      print("\(result.modifiedFaces.count) faces modified")
  }
  ```

---

### `ShapeHistoryRecord`

Per-input-subshape history for a boolean operation.

```swift
public struct ShapeHistoryRecord: Sendable {
    public let modified:   [Shape]
    public let generated:  [Shape]
    public let isDeleted:  Bool
}
```

- `modified`: output sub-shapes that are modifications of the tracked input (one face may split into several).
- `generated`: output sub-shapes generated from the input but not replacing it (e.g. fillet faces generated from an edge).
- `isDeleted`: `true` if the input was deleted with no replacement.

---

### `ShapeHistoryRef`

Retained handle to a boolean operation's builder, queryable for per-input history.

```swift
public final class ShapeHistoryRef: @unchecked Sendable
```

Used by tools that need to track selection IDs across boolean / split mutations (e.g. parametric editors that replay features). Released automatically when the reference is deallocated.

#### `record(of:)`

Look up the post-mutation history of one input sub-shape.

```swift
public func record(of inputSubShape: Shape) -> ShapeHistoryRecord
```

- **Parameters:** `inputSubShape`, any face, edge, or vertex from an original input shape.
- **Returns:** `ShapeHistoryRecord` describing what happened to that sub-shape.
- **OCCT:** `BRepAlgoAPI_BuilderAlgo::Modified` / `Generated` / `IsDeleted` (via `OCCTBooleanHistoryModified`, `OCCTBooleanHistoryGenerated`, `OCCTBooleanHistoryIsDeleted`).
- **Example:**
  ```swift
  if let (result, history) = base.unionWithFullHistory(tool) {
      let record = history.record(of: someFace)
      print("deleted: \(record.isDeleted), modified into \(record.modified.count) faces")
  }
  ```

---

---
### `unionWithFullHistory(_:)`

Boolean union with full per-input-subshape history.

```swift
public func unionWithFullHistory(_ other: Shape) -> (result: Shape, history: ShapeHistoryRef)?
```

- **Parameters:** `other`, shape to union with.
- **Returns:** Tuple of result shape and queryable `ShapeHistoryRef`, or nil on failure.
- **OCCT:** `BRepAlgoAPI_Fuse` (via `OCCTBooleanUnionWithHistory`).
- **Example:**
  ```swift
  if let (result, history) = a.unionWithFullHistory(b) {
      let record = history.record(of: aFace)
  }
  ```

---

### `subtractedWithFullHistory(_:)`

Boolean subtract with full per-input-subshape history.

```swift
public func subtractedWithFullHistory(_ tool: Shape) -> (result: Shape, history: ShapeHistoryRef)?
```

- **Parameters:** `tool`, shape to subtract from `self`.
- **Returns:** Tuple of result shape and history, or nil on failure.
- **OCCT:** `BRepAlgoAPI_Cut` (via `OCCTBooleanSubtractWithHistory`).
- **Example:**
  ```swift
  if let (result, history) = body.subtractedWithFullHistory(pocket) { }
  ```

---

### `intersectionWithFullHistory(_:)`

Boolean intersect with full per-input-subshape history.

```swift
public func intersectionWithFullHistory(_ other: Shape) -> (result: Shape, history: ShapeHistoryRef)?
```

- **Parameters:** `other`, shape to intersect with.
- **Returns:** Tuple of result shape and history, or nil on failure.
- **OCCT:** `BRepAlgoAPI_Common` (via `OCCTBooleanIntersectWithHistory`).
- **Example:**
  ```swift
  if let (result, history) = shapeA.intersectionWithFullHistory(shapeB) { }
  ```

---

### `splitWithFullHistory(by:)`

Split `self` by `tool` with full per-input-subshape history.

```swift
public func splitWithFullHistory(by tool: Shape) -> (pieces: [Shape], history: ShapeHistoryRef)?
```

The top-level children of the compound result are returned as individual pieces. Query history per input sub-shape via `history.record(of:)`.

- **Parameters:** `tool`, shape to split with (acts as a cutting tool).
- **Returns:** Tuple of pieces array and history, or nil on failure.
- **OCCT:** `BRepAlgoAPI_Splitter` (via `OCCTBooleanSplitWithHistory`).
- **Example:**
  ```swift
  if let (pieces, history) = solid.splitWithFullHistory(by: plane) {
      print("\(pieces.count) pieces")
  }
  ```

---

### `splitWithFullHistory(atPlane:normal:)`

Split `self` by a plane with full per-input-subshape history.

```swift
public func splitWithFullHistory(atPlane point: SIMD3<Double>, normal: SIMD3<Double>)
    -> (pieces: [Shape], history: ShapeHistoryRef, cuttingFace: Shape)?
```

The pieces are exactly [`split(atPlane:normal:)`](Shape-Features.md#splitatplanenormal)'s, in the
same order, because both run one bridge implementation (#3559): the solids of the splitter's
result, else its shells, else the result itself. A solid the plane misses therefore comes back as
one piece that `isSame(as:)` the input. Wrapping the plane face in `splitWithFullHistory(by:)`
instead returns the result's children, and the splitter returns a single item unwrapped, so that
solid would come back as its shells.

`cuttingFace` is the bounded face of the plane the splitter cut with: the one input of the split
the caller did not build, returned so its record can be read. What OCCT records
(`BOPAlgo_Builder::PrepareHistory`), measured on a 10 mm box cut at z = 1:

| Input sub-shape | `modified` | `generated` | `isDeleted` |
|---|---|---|---|
| `cuttingFace` | the cap face, one face both pieces share | the 4 section edges and their 4 vertices | `false`; `true` when the plane misses |
| a face the plane crosses | its 2 pieces, one in each piece of the box | its section edge | `false` |
| an edge the plane crosses | its 2 pieces | its section vertex | `false` |
| a face the plane misses | empty: it is in one piece unchanged | empty | `false` |

The cap face is the cutting face's `modified`, not its `generated`: it is a split of the tool face,
and OCCT generates only edges and vertices from a face (`BOPAlgo_Builder::LocGenerated`).

- **Parameters:** `point`, a point on the cutting plane; `normal`, the plane normal.
- **Returns:** The pieces, the history and the cutting face, or nil where `split(atPlane:normal:)`
  returns nil.
- **OCCT:** `BRepBuilderAPI_MakeFace` + `BRepAlgoAPI_Splitter`, the history read through
  `BRepAlgoAPI_BuilderAlgo::Modified` / `Generated` / `IsDeleted` (via
  `OCCTShapeSplitByPlaneWithHistory`).
- **Example:**
  ```swift
  let box = Shape.box(width: 10, height: 10, depth: 10)!
  if let (pieces, history, cuttingFace) = box.splitWithFullHistory(
      atPlane: SIMD3(0, 0, 1), normal: SIMD3(0, 0, 1))
  {
      let cap = history.record(of: cuttingFace).modified
      print(pieces.count, cap.count)  // 2 1
  }
  ```

---

### `filletedWithFullHistory(radius:edges:)`

Apply a uniform-radius fillet to the given edges with history tracking.

```swift
public func filletedWithFullHistory(radius: Double, edges: [Int])
    -> (result: Shape, history: ShapeHistoryRef)?
```

- **Parameters:**
  - `radius`: fillet radius. Must be > 0.
  - `edges`: 0-based edge indices to fillet. An index that does not resolve on this shape is skipped.
- **Returns:** Result shape and history, or nil on failure, an empty edge list, or a non-positive
  radius (#489).
- **OCCT:** `BRepFilletAPI_MakeFillet` (via `OCCTShapeHistoryFromFilletEdges`).
- **`isDeleted`:** true for a face, edge or vertex that is not in the result and that nothing
  replaces. A filleted edge is deleted, with its fillet face in `generated`; an edge or vertex the
  fillet leaves alone is not.
- **Finding a declined edge (#639):** an edge OCCT declines to fillet is skipped, not rejected. To
  find which requested edges those were, check `!history.record(of: edge).isDeleted &&
  history.record(of: edge).generated.isEmpty` for each one. An edge that WAS filleted is always
  deleted with the new fillet-boundary edges in `generated`. Do not test `modified.isEmpty` alone:
  a declined edge can still show a non-empty `modified` when an *accepted* neighbour's fillet trims
  its shared endpoint.
- **Example:**
  ```swift
  if let (result, history) = box.filletedWithFullHistory(radius: 2, edges: [0, 1, 2]) { }
  ```

---

### `filletedWithFullHistory(edge:startRadius:endRadius:)`

Variable-radius fillet on a single edge with history tracking.

```swift
public func filletedWithFullHistory(edge: Int, startRadius: Double, endRadius: Double)
    -> (result: Shape, history: ShapeHistoryRef)?
```

Radius varies linearly from `startRadius` (at the edge's first parameter) to `endRadius` (at last).

- **Parameters:**
  - `edge`: 0-based edge index.
  - `startRadius`: radius at the start of the edge. Must be > 0.
  - `endRadius`: radius at the end of the edge. Must be > 0.
- **Returns:** Result shape and history, or nil on failure, or a non-positive radius at either
  end (#489).
- **OCCT:** `BRepFilletAPI_MakeFillet` variable-radius (via `OCCTShapeHistoryFromFilletEdgeVariable`).
- **Example:**
  ```swift
  if let (result, _) = body.filletedWithFullHistory(edge: 3, startRadius: 1, endRadius: 3) { }
  ```

---

### `chamferedWithFullHistory(distance:edges:)`

Apply a uniform chamfer to the given edges with history tracking.

```swift
public func chamferedWithFullHistory(distance: Double, edges: [Int])
    -> (result: Shape, history: ShapeHistoryRef)?
```

- **Parameters:**
  - `distance`: chamfer distance.
  - `edges`: 0-based edge indices to chamfer.
- **Returns:** Result shape and history, or nil on failure or empty edge list.
- **OCCT:** `BRepFilletAPI_MakeChamfer` (via `OCCTShapeHistoryFromChamferEdges`).
- **`isDeleted`:** true for a face, edge or vertex that is not in the result and that nothing
  replaces. A chamfered edge is deleted, with its chamfer face in `generated`; an edge or vertex the
  chamfer leaves alone is not.
- **Note:** an index naming no edge of this shape fails the whole call rather than being skipped
  (#568), matching `filletedWithFullHistory(radius:edges:)` (#520). So does an edge OCCT makes no
  chamfer contour of, one between tangent faces or on a free boundary (#3617): the other edges used
  to be chamfered and that one left sharp.
- **Example:**
  ```swift
  if let (chamfered, history) = part.chamferedWithFullHistory(distance: 1, edges: [4, 5]) { }
  ```

---

### `shelledWithFullHistory(facesToRemove:thickness:tolerance:)`

Shell / hollow a shape with history tracking.

```swift
public func shelledWithFullHistory(facesToRemove: [Int], thickness: Double, tolerance: Double = 1e-3)
    -> (result: Shape, history: ShapeHistoryRef)?
```

Removes the listed faces and offsets the remaining shell outward by `thickness` (negative = inward, matching `offset(by:)` and `shelled(thickness:openFaces:)`, [#2736](https://github.com/SecondMouseAU/OCCTSwift/issues/2736)). Returns per-face history.

- **Parameters:**
  - `facesToRemove`: 0-based indices of faces to remove (become openings).
  - `thickness`: wall thickness; positive = outward offset, negative = inward.
  - `tolerance`: offset tolerance (default 1e-3).
- **Returns:** Result shape and history, or nil on failure or empty face list.
- **OCCT:** `BRepOffsetAPI_MakeThickSolid` (via `OCCTShapeHistoryFromShell`).
- **Example:**
  ```swift
  if let (hollow, history) = block.shelledWithFullHistory(facesToRemove: [0], thickness: 2) { }
  ```

---

### `defeaturedWithFullHistory(faces:)`

Defeature: remove given faces by reconnecting surrounding topology, with history.

```swift
public func defeaturedWithFullHistory(faces: [Int])
    -> (result: Shape, history: ShapeHistoryRef)?
```

History reports each removed face as deleted and surrounding faces as modified.

- **Parameters:** `faces`, 0-based indices of faces to remove.
- **Returns:** Result shape and history, or nil on failure or empty face list.
- **OCCT:** `BRepAlgoAPI_Defeaturing` (via `OCCTShapeHistoryFromDefeature`).
- **Example:**
  ```swift
  if let (defeatured, history) = cad.defeaturedWithFullHistory(faces: [12, 13]) { }
  ```

---

### `translatedWithFullHistory(by:)`

Translate the shape with full per-input-subshape history.

```swift
public func translatedWithFullHistory(by offset: SIMD3<Double>)
    -> (result: Shape, history: ShapeHistoryRef)?
```

- **Parameters:** `offset`, translation vector.
- **Returns:** Result shape and history, or nil on failure.
- **OCCT:** `BRepBuilderAPI_Transform` (via `OCCTShapeHistoryFromTranslate`).
- **Example:**
  ```swift
  if let (moved, history) = box.translatedWithFullHistory(by: SIMD3(5, 0, 0)) {
      let record = history.record(of: someFace)   // exactly one modified face
  }
  ```

---

### `rotatedWithFullHistory(axis:angle:)`

Rotate around an axis through the origin with full per-input-subshape history.

```swift
public func rotatedWithFullHistory(axis: SIMD3<Double>, angle: Double)
    -> (result: Shape, history: ShapeHistoryRef)?
```

- **Parameters:**
  - `axis`: rotation axis direction (through the origin).
  - `angle`: rotation angle in radians.
- **Returns:** Result shape and history, or nil on failure.
- **OCCT:** `BRepBuilderAPI_Transform` (via `OCCTShapeHistoryFromRotate`).
- **Example:**
  ```swift
  if let (tilted, history) = box.rotatedWithFullHistory(axis: SIMD3(0, 0, 1), angle: .pi / 4) { }
  ```

---

### `scaledWithFullHistory(by:)`

Scale uniformly from the origin with full per-input-subshape history.

```swift
public func scaledWithFullHistory(by factor: Double)
    -> (result: Shape, history: ShapeHistoryRef)?
```

- **Parameters:** `factor`, uniform scale factor.
- **Returns:** Result shape and history, or nil on failure.
- **OCCT:** `BRepBuilderAPI_Transform` (via `OCCTShapeHistoryFromScale`).
- **Example:**
  ```swift
  if let (big, history) = box.scaledWithFullHistory(by: 2.0) { }
  ```

---

### `mirroredWithFullHistory(planeNormal:planeOrigin:)`

Mirror across a plane with full per-input-subshape history.

```swift
public func mirroredWithFullHistory(planeNormal: SIMD3<Double>, planeOrigin: SIMD3<Double> = .zero)
    -> (result: Shape, history: ShapeHistoryRef)?
```

- **Parameters:**
  - `planeNormal`: normal of the mirror plane.
  - `planeOrigin`: a point on the mirror plane (default origin).
- **Returns:** Result shape and history, or nil on failure.
- **OCCT:** `BRepBuilderAPI_Transform` (via `OCCTShapeHistoryFromMirror`).
- **Example:**
  ```swift
  if let (reflected, history) = part.mirroredWithFullHistory(planeNormal: SIMD3(0, 1, 0)) { }
  ```

---

### `linearPatternWithFullHistory(direction:spacing:count:)`

Create a linear pattern of the shape with full history.

```swift
public func linearPatternWithFullHistory(direction: SIMD3<Double>, spacing: Double, count: Int)
    -> (result: Shape, history: ShapeHistoryRef)?
```

The pattern is N:1 (deterministic): each instance's sub-shapes correspond to the source's by
construction. `history.record(of:)` on a source sub-shape reports all `count` corresponding instance
sub-shapes as `modified`, one per copy, including the identity-transformed original at index 0.

- **Parameters:**
  - `direction`: pattern direction (normalized internally).
  - `spacing`: distance between copies.
  - `count`: number of copies, including the original.
- **Returns:** Compound of all copies and history, or nil on failure.
- **OCCT:** `BRepBuilderAPI_Transform` × `count`, folded into one `BRepTools_History` (via
  `OCCTShapeHistoryFromLinearPattern`).
- **Example:**
  ```swift
  let hole = Shape.cylinder(radius: 3, height: 10)!
  if let (row, history) = hole.linearPatternWithFullHistory(direction: SIMD3(20, 0, 0), spacing: 20, count: 5) {
      let copies = history.record(of: someHoleFace).modified   // 5 corresponding faces
  }
  ```

---

### `circularPatternWithFullHistory(axisPoint:axisDirection:count:angle:)`

Create a circular pattern of the shape with full history.

```swift
public func circularPatternWithFullHistory(axisPoint: SIMD3<Double>, axisDirection: SIMD3<Double>,
                                            count: Int, angle: Double = 0)
    -> (result: Shape, history: ShapeHistoryRef)?
```

Same N:1 semantics as `linearPatternWithFullHistory(direction:spacing:count:)`, see
`circularPattern(axisPoint:axisDirection:count:angle:)` for what "duplicates the whole body" means for
feature-cut use cases (drill one hole, pattern the tool, subtract).

- **Parameters:**
  - `axisPoint`: point on the rotation axis.
  - `axisDirection`: direction of the rotation axis.
  - `count`: number of copies, including the original.
  - `angle`: total angle to span in radians, first to last copy (0 = full circle); spacing is the same as `circularPattern` (#3356).
- **Returns:** Compound of all copies and history, or nil on failure.
- **OCCT:** `BRepBuilderAPI_Transform` × `count`, folded into one `BRepTools_History` (via
  `OCCTShapeHistoryFromCircularPattern`).
- **Example:**
  ```swift
  let hole = Shape.cylinder(radius: 3, height: 10)!.translated(by: SIMD3(20, 0, 0))!
  if let (tools, history) = hole.circularPatternWithFullHistory(axisPoint: .zero, axisDirection: SIMD3(0, 0, 1), count: 6) { }
  ```

---

### `Shape.sewWithFullHistory(shapes:tolerance:)`

Sew multiple shapes into a connected shell or solid, with full per-input-subshape history
(vertex/edge merges, small-face removal). Where two coincident inputs merge into one shared output
(the common case), both inputs show up as `modified` into that same output sub-shape: there is no
ambiguity about which side "won".

```swift
public static func sewWithFullHistory(shapes: [Shape], tolerance: Double = 1e-6)
    -> (result: Shape, history: ShapeHistoryRef)?
```

- **Parameters:**
  - `shapes`: the shapes to sew together.
  - `tolerance`: sewing tolerance; edges closer than this distance are merged.
- **Returns:** `(result, history)` on success; nil if `shapes` is empty or the sew fails.
- **OCCT:** `BRepBuilderAPI_Sewing`, history from its `ShapeBuild_ReShape` context
  (via `OCCTShapeSewWithHistory`). If the sewn result is a closed shell, it is wrapped into a
  solid with `BRepBuilderAPI_MakeSolid` before being returned.
- **Example:**
  ```swift
  let faces = [topFace, bottomFace, frontFace, backFace, leftFace, rightFace]
  guard let (solid, history) = Shape.sewWithFullHistory(shapes: faces, tolerance: 1e-6) else { return }
  let record = history.record(of: topFace)
  print(record.modified, record.isDeleted)
  ```

### `sewnWithFullHistory(with:tolerance:)` / `sewnWithFullHistory(tolerance:)`

Instance-method siblings of `Shape.sewWithFullHistory(shapes:tolerance:)`: the first sews `self`
with `other`; the second sews the disconnected faces already inside `self` together.

```swift
public func sewnWithFullHistory(with other: Shape, tolerance: Double = 1e-6)
    -> (result: Shape, history: ShapeHistoryRef)?
public func sewnWithFullHistory(tolerance: Double = 1e-6)
    -> (result: Shape, history: ShapeHistoryRef)?
```

- **OCCT:** the first forwards to `sewWithFullHistory(shapes: [self, other], tolerance:)`; the
  second calls `BRepBuilderAPI_Sewing` directly on `self` alone (via
  `OCCTShapeSewSingleWithHistory`).

### `Shape.quiltWithFullHistory(_:)`

Quilt multiple shapes (faces/shells) into a single shell, with full per-input-subshape history.

```swift
public static func quiltWithFullHistory(_ shapes: [Shape])
    -> (result: Shape, history: ShapeHistoryRef)?
```

- **Returns:** `(result, history)` on success; nil if `shapes` is empty or any entry is invalid.
- **OCCT:** `BRepTools_Quilt` (via `OCCTShapeQuiltWithHistory`). `BRepTools_Quilt` has no
  `ShapeBuild_ReShape` context and no `Modified`/`Generated`/`IsDeleted`, only per-shape
  `IsCopied()`/`Copy()`, so the bridge builds the `BRepTools_History` by hand from those instead
  of reusing the templated history path the other `WithFullHistory` entries share.

### `healedWithFullHistory()`

Attempt to repair/heal the shape, with full per-input-subshape history.

```swift
public func healedWithFullHistory() -> (result: Shape, history: ShapeHistoryRef)?
```

- **Returns:** `(result, history)` on success; nil if the shape has a self-intersecting wire (an
  upfront guard, since `ShapeFix_Shape` does not reliably report that condition itself) or the fix
  fails.
- **OCCT:** `ShapeFix_Shape` (via `OCCTShapeHealWithHistory`). Its `Init` auto-creates a
  `ShapeBuild_ReShape` context, and every internal sub-fixer (Solid/Shell/Face/Wire/Edge) shares
  it, so `Context()->History()` after `Perform()` is complete without an explicit `SetContext()`
  call.
- **Example:**
  ```swift
  guard let (healed, history) = brokenShape.healedWithFullHistory() else { return }
  let record = history.record(of: someFace)
  ```

### `Shape.solidWithFullHistory(from:)`

Create a solid from a closed shell, with full per-input-subshape history. The history only
reflects the orientation-fix pass: wrapping an already-closed shell into a solid does not itself
modify any sub-shape.

```swift
public static func solidWithFullHistory(from shell: Shape) -> (result: Shape, history: ShapeHistoryRef)?
```

Body selection matches `Shape.solid(from:)`: one solid per body-bounding shell, a compound when
there is more than one, cavity shells skipped. The single returned history covers every body,
since every per-body `ShapeFix_Solid` fixer shares one `ShapeBuild_ReShape` context.

The result is read from that same context (`Context()->Apply`), the way `ShapeFix_Shape::Perform` reads a solid's outcome, so a face the history reports as replaced is the face the result holds (#3041). That includes a body that stays open: it comes back as a solid that is not closed, wrapping the repaired shell. Before #3041 the bridge read `ShapeFix_Solid::Solid()`, which a single shell that cannot be closed never assigns, so such a result kept the unrepaired face while its history reported the repair.

- **Returns:** `(result, history)` on success; nil on failure.
- **OCCT:** `ShapeFix_Solid` per body-bounding shell, sharing one `ShapeBuild_ReShape` context
  (via `OCCTShapeCreateSolidFromShellWithHistory`). Unlike `ShapeFix_Shape` above,
  `ShapeFix_Solid::Init` does not auto-create a context, so the bridge calls `SetContext()`
  explicitly before each body's `Perform()`.
- **Example:**
  ```swift
  let sewn = Shape.sew(shapes: [bodyA, bodyB], tolerance: 1e-6)!
  guard let (solids, history) = Shape.solidWithFullHistory(from: sewn) else { return }
  print(solids.solids.count)   // 2

  // The history's replacement is in the result.
  if let repaired = history.record(of: faceOfBodyA).modified.first {
      print(solids.subShapes(ofType: .face).contains { $0.isSame(as: repaired) })   // true
  }
  ```

---

## `Shape`

Further private/internal helpers (not public API)

Documented here for anyone reading the source; none of these four are callable from outside the
module.

### `overwrittenDuplicateIndices`

`private static func overwrittenDuplicateIndices(in:)` (`Shape+Modeling.swift`). Given a
`[(edgeIndex, radius)]` request list, returns the 0-based edge indices where a *later* entry named
the same edge, so it overwrote an earlier one. A property of the request list itself, not of OCCT:
`edgeIndex` maps to a unique edge via `Shape`'s own `TopExp` enumeration, so no round trip is
needed. Backs the public `Shape.FilletResult.overwrittenDuplicateIndices`, which reports every
overwritten *entry* (not just the distinct edges), matching `declinedEdgeIndices`'s own convention.
