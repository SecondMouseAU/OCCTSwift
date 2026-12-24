---
title: Document. Builders, Fillet/Chamfer & glTF
parent: API Reference
---

# Document. Builders, Fillet/Chamfer & glTF

This page covers the v0.120–v0.126 additions to `Document.swift`: continuity/parameter extras on
`Curve3D`, `Curve2D`, and `Surface`; `gp_Vec` static helpers on `Shape`; BSpline mutation
completions on all three geometry types; the standalone `FilletBuilder` and `ChamferBuilder` classes
(`BRepFilletAPI_MakeFillet/MakeChamfer`); the `WireAnalyzer` class (`ShapeAnalysis_Wire`); and
glTF/GLB import and export on `Shape`, `Exporter`, and `Document`. See the main
[`Document`](Document.md) page for the XCAF core and assembly hierarchy.

## Topics

- [Final cleanup, IsCN, ReversedParameter, ParametricTransformation](#final-cleanup--iscn-reversedparameter-parametrictransformation)
- [BSpline completions](#bspline-completions)
- [FilletBuilder](#filletbuilder)
- [ChamferBuilder](#chamferbuilder)
- [ChamferBuilder completions](#chamferbuilder-completions)
- [FilletBuilder completions](#filletbuilder-completions)
- [WireAnalyzer](#wireanalyzer)
- [FilletBuilder completions (v0.126.0)](#filletbuilder-completions-v01260)
- [GLTF Import/Export](#gltf-importexport)

---

## Final cleanup. IsCN, ReversedParameter, ParametricTransformation

Extensions on `Curve3D`, `Curve2D`, and `Surface` exposing continuity checks, reversed-parameter
mappings, parametric-transformation scale factors, and Bezier/BSpline static limits.

### `Curve3D.continuityOrder`

**Unavailable** (#619), use `continuityClass`, or `continuity` for a raw ordinal. Any use is a
compile error.

```swift
@available(*, unavailable, message: "...")
public var continuityOrder: Int { get }
```

The values this reported changed in #485, from a hand-invented `C0=0, C1=1, C2=2, C3=3, CN=99,
G1=-2, G2=-3`, matching neither `GeomAbs_Shape` nor its own documentation, and disagreeing with
`continuity` on the same curve for every class except C0, to the real ordinal `0=C0, 1=G1, 2=C1,
3=G2, 4=C2, 5=C3, 6=CN`. The type and name were unchanged, so `continuityOrder >= 2` kept compiling
and went from meaning "at least C2" to meaning "at least C1", and `continuityOrder == 99` (the
analytic fast path) became unreachable. #619 retires the spelling so both become errors.

```swift
// A continuity floor, takes the request vocabulary by type, so the wrong
// constant cannot be written at all.
if curve.continuityClass.satisfies(.c2) { useAsC2Spline() }

// The analytic fast path that `== 99` used to express.
if curve.continuityClass == .cN { useAnalyticFastPath() }

// A raw ordinal, if that is what you want, re-check the constant you compare against.
let ordinal = curve.continuity
```

- **OCCT:** `Geom_Curve::Continuity` (via `OCCTCurve3DGetContinuity`).
- **No error sentinel.** The retired encoding returned `-1` for a null or unreadable handle and from its `default:` branch; `continuity` returns `0`, which is an ordinary C0. A migrated `< 0` error check can never fire (#619).

---

### `Curve3D.isCN(_:)`

Check if this curve has at least Cn continuity.

```swift
public func isCN(_ n: Int) -> Bool
```

- **Parameters:** `n`, minimum continuity order required, which must not be negative.
- **Returns:** `false` for a negative `n`.

`n < 0` is refused on the Swift side, because the answer does not depend on the class.
`Standard_RangeError_Raise_if(N < 0, ...)` sits in a `.cxx` for all eight classes implementing `IsCN`
here, so the pinned Release kernel compiles it out of every one of them
([occt-validation-is-compiled-out](../../okf/policies/occt-validation-is-compiled-out.md)), and
`isCN(-1)` returned `true`: answered by `Geom_BSplineCurve`'s own `N <= 0` test rather than by the
class agreeing. `Curve3D.bezierIsCN`, `Curve2D.bsplineIsCN`, `Surface.bezierIsCNu` and
`Surface.bezierIsCNv` carry the same refusal (#2862).
- **OCCT:** `Geom_Curve::IsCN` (via `OCCTCurve3DIsCN`).
- **Example:**
  ```swift
  let curve: Curve3D = ...
  if curve.isCN(2) { print("C2 continuous") }
  ```

---

### `Curve3D.reversedParameter(_:)`

Get the parameter on the reversed curve corresponding to parameter `u` on this curve.

```swift
public func reversedParameter(_ u: Double) -> Double
```

- **Parameters:** `u`, parameter on the original curve.
- **Returns:** Corresponding parameter on the reversed curve.
- **OCCT:** `Geom_Curve::ReversedParameter` (via `OCCTCurve3DReversedParameter`).

---

### `Curve3D.parametricTransformation(rotation:translation:)`

Get the parametric transformation scale factor under a geometric transform.

```swift
public func parametricTransformation(rotation: [Double], translation: SIMD3<Double>) -> Double
```

- **Parameters:**
  - `rotation`: 3×3 rotation matrix in row-major order (9 elements).
  - `translation`: translation vector.
- **Returns:** Scale factor for parameter intervals under the transform; returns `1.0` if `rotation.count != 9`.
- **OCCT:** `Geom_Curve::ParametricTransformation` (via `OCCTCurve3DParametricTransformation`).

---

### `Curve3D.bezierResolution(tolerance3d:)`

Resolution for 3D Bezier curves: the parameter step corresponding to `tolerance3d` in 3D space.

```swift
public func bezierResolution(tolerance3d: Double) -> Double
```

- **Parameters:** `tolerance3d`, desired 3D tolerance.
- **OCCT:** `Geom_BezierCurve::Resolution` (via `OCCTCurve3DBezierResolution`).

---

### `Curve3D.bezierMaxDegree`

Maximum degree for 3D Bezier curves (static).

```swift
public static var bezierMaxDegree: Int { get }
```

- **OCCT:** `Geom_BezierCurve::MaxDegree` (via `OCCTCurve3DBezierMaxDegree`).

---

### `Curve2D.continuityOrder`

**Unavailable** (#619), use `continuityClass`, or `continuity` for a raw ordinal. Any use is a
compile error.

```swift
@available(*, unavailable, message: "...")
public var continuityOrder: Int { get }
```

```swift
if pcurve.continuityClass.satisfies(.c2) { treatAsC2() }
```

- **Warning:** the raw values changed in #485 and the spelling was retired in #619, see the
  `Curve3D.continuityOrder` note above for the before/after encoding.
- **OCCT:** `Geom2d_Curve::Continuity` (via `OCCTCurve2DGetContinuity`).

---

### `Curve2D.isCN(_:)`

Check if this 2D curve has at least Cn continuity.

```swift
public func isCN(_ n: Int) -> Bool
```

- **Parameters:** `n`, minimum continuity order required, which must not be negative.
- **Returns:** `false` for a negative `n`; see `Curve3D.isCN(_:)` above for why (#2862).
- **OCCT:** `Geom2d_Curve::IsCN` (via `OCCTCurve2DIsCN`).

---

### `Curve2D.reversedParameter(_:)`

Get the parameter on the reversed 2D curve corresponding to parameter `u` on this curve.

```swift
public func reversedParameter(_ u: Double) -> Double
```

- **OCCT:** `Geom2d_Curve::ReversedParameter` (via `OCCTCurve2DReversedParameter`).

---

### `Curve2D.bezierMaxDegree`

Maximum degree for 2D Bezier curves (static).

```swift
public static var bezierMaxDegree: Int { get }
```

- **OCCT:** `Geom2d_BezierCurve::MaxDegree` (via `OCCTCurve2DBezierMaxDegree`).

---

### `Curve2D.bsplineMaxDegree`

Maximum degree for 2D BSpline curves (static).

```swift
public static var bsplineMaxDegree: Int { get }
```

- **OCCT:** `Geom2d_BSplineCurve::MaxDegree` (via `OCCTCurve2DBSplineMaxDegree`).

---

### `Surface.isCNu(_:)`

Check if this surface has at least Cn continuity in the U direction.

```swift
public func isCNu(_ n: Int) -> Bool
```

- **Parameters:** `n`, minimum continuity order required, which must not be negative.
- **Returns:** `false` for a negative `n`; see `Curve3D.isCN(_:)` above for why (#2862).
- **OCCT:** `Geom_Surface::IsCNu` (via `OCCTSurfaceIsCNu`).

---

### `Surface.isCNv(_:)`

Check if this surface has at least Cn continuity in the V direction.

```swift
public func isCNv(_ n: Int) -> Bool
```

- **Parameters:** `n`, minimum continuity order required, which must not be negative.
- **Returns:** `false` for a negative `n`; see `Curve3D.isCN(_:)` above for why (#2862).
- **OCCT:** `Geom_Surface::IsCNv` (via `OCCTSurfaceIsCNv`).

---

### `Surface.uReversed()`

Create a U-reversed copy of this surface.

```swift
public func uReversed() -> Surface?
```

- **Returns:** A new `Surface` with reversed U parameterization, or `nil` on failure.
- **OCCT:** `Geom_Surface::UReversed` (via `OCCTSurfaceUReversed`).

---

### `Surface.vReversed()`

Create a V-reversed copy of this surface.

```swift
public func vReversed() -> Surface?
```

- **Returns:** A new `Surface` with reversed V parameterization, or `nil` on failure.
- **OCCT:** `Geom_Surface::VReversed` (via `OCCTSurfaceVReversed`).

---

### `Surface.uReversedParameter(_:)`

Get the reversed U parameter value corresponding to `u` on the original surface.

```swift
public func uReversedParameter(_ u: Double) -> Double
```

- **OCCT:** `Geom_Surface::UReversedParameter` (via `OCCTSurfaceUReversedParameter`).

---

### `Surface.vReversedParameter(_:)`

Get the reversed V parameter value corresponding to `v` on the original surface.

```swift
public func vReversedParameter(_ v: Double) -> Double
```

- **OCCT:** `Geom_Surface::VReversedParameter` (via `OCCTSurfaceVReversedParameter`).

---

### `Surface.bsplineRemoveVKnot(index:mult:tolerance:)`

Remove a V knot from a BSpline surface, reducing its multiplicity to `mult`.

```swift
@discardableResult
public func bsplineRemoveVKnot(index: Int, mult: Int, tolerance: Double) -> Bool
```

- **Parameters:** `index`, 1-based V knot index; `mult`, target multiplicity; `tolerance`, geometric tolerance.
- **Returns:** `true` if the knot was successfully removed.
- **OCCT:** `Geom_BSplineSurface::RemoveVKnot` (via `OCCTSurfaceBSplineRemoveVKnot`).

---

### `Surface.bezierResolution(tolerance3d:)`

Resolution for Bezier surfaces: parameter steps in U and V corresponding to `tolerance3d` in 3D space.

```swift
public func bezierResolution(tolerance3d: Double) -> (u: Double, v: Double)
```

- **Returns:** Tuple of `(u, v)` parameter steps.
- **OCCT:** `Geom_BezierSurface::Resolution` (via `OCCTSurfaceBezierResolution`).

---

### `Surface.bezierMaxDegree`

Maximum degree for Bezier surfaces (static).

```swift
public static var bezierMaxDegree: Int { get }
```

- **OCCT:** `Geom_BezierSurface::MaxDegree` (via `OCCTSurfaceBezierMaxDegree`).

---

### `Surface.bsplineMaxDegree`

Maximum degree for BSpline surfaces (static).

```swift
public static var bsplineMaxDegree: Int { get }
```

- **OCCT:** `Geom_BSplineSurface::MaxDegree` (via `OCCTSurfaceBSplineMaxDegree`).

---

### `Shape.vecCrossMagnitude(_:_:)`

Compute the magnitude of the cross product of two 3D vectors.

```swift
public static func vecCrossMagnitude(_ v1: SIMD3<Double>, _ v2: SIMD3<Double>) -> Double
```

- **OCCT:** `gp_Vec::CrossMagnitude` (via `OCCTVecCrossMagnitude`).
- **Example:**
  ```swift
  let mag = Shape.vecCrossMagnitude(SIMD3(1, 0, 0), SIMD3(0, 1, 0))  // 1.0
  ```

---

### `Shape.vecCrossSquareMagnitude(_:_:)`

Compute the square magnitude of the cross product of two 3D vectors.

```swift
public static func vecCrossSquareMagnitude(_ v1: SIMD3<Double>, _ v2: SIMD3<Double>) -> Double
```

- **OCCT:** `gp_Vec::CrossSquareMagnitude` (via `OCCTVecCrossSquareMagnitude`).

---

### `Shape.dirIsOpposite(_:_:tolerance:)`

Check if two directions are opposite within angular tolerance (radians).

```swift
public static func dirIsOpposite(_ d1: SIMD3<Double>, _ d2: SIMD3<Double>,
                                 tolerance: Double = 1e-10) -> Bool
```

- **Parameters:** `d1`, `d2`, unit direction vectors; `tolerance`, angular tolerance in radians.
- **Returns:** `true` if the angle between `d1` and `d2` is within `tolerance` of π.
- **OCCT:** `gp_Dir::IsOpposite` (via `OCCTDirIsOpposite`).

---

### `Shape.dirIsNormal(_:_:tolerance:)`

Check if two directions are normal (perpendicular) within angular tolerance (radians).

```swift
public static func dirIsNormal(_ d1: SIMD3<Double>, _ d2: SIMD3<Double>,
                               tolerance: Double = 1e-10) -> Bool
```

- **Parameters:** `tolerance`, angular tolerance in radians.
- **Returns:** `true` if the angle between the two directions is within `tolerance` of π/2.
- **OCCT:** `gp_Dir::IsNormal` (via `OCCTDirIsNormal`).

---

## BSpline completions

BSpline mutation helpers added to `Surface`, `Curve3D`, and `Curve2D`.

### `Surface.bsplineSetUNotPeriodic()`

Remove U periodicity from a BSpline surface.

```swift
@discardableResult
public func bsplineSetUNotPeriodic() -> Bool
```

- **OCCT:** `Geom_BSplineSurface::SetUNotPeriodic` (via `OCCTSurfaceBSplineSetUNotPeriodic`).

---

### `Surface.bsplineSetVNotPeriodic()`

Remove V periodicity from a BSpline surface.

```swift
@discardableResult
public func bsplineSetVNotPeriodic() -> Bool
```

- **OCCT:** `Geom_BSplineSurface::SetVNotPeriodic` (via `OCCTSurfaceBSplineSetVNotPeriodic`).

---

### `Surface.bsplineSetUOrigin(index:)`

Set the origin knot index in the U direction on a periodic BSpline surface (1-based).

```swift
@discardableResult
public func bsplineSetUOrigin(index: Int) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::SetUOrigin` (via `OCCTSurfaceBSplineSetUOrigin`).

---

### `Surface.bsplineSetVOrigin(index:)`

Set the origin knot index in the V direction on a periodic BSpline surface (1-based).

```swift
@discardableResult
public func bsplineSetVOrigin(index: Int) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::SetVOrigin` (via `OCCTSurfaceBSplineSetVOrigin`).

---

### `Surface.bsplineIncreaseUMultiplicity(index:multiplicity:)`

Increase U multiplicity at a knot index to at least `multiplicity` (1-based).

```swift
@discardableResult
public func bsplineIncreaseUMultiplicity(index: Int, multiplicity: Int) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::IncreaseUMultiplicity` (via `OCCTSurfaceBSplineIncreaseUMultiplicity`).

---

### `Surface.bsplineIncreaseVMultiplicity(index:multiplicity:)`

Increase V multiplicity at a knot index to at least `multiplicity` (1-based).

```swift
@discardableResult
public func bsplineIncreaseVMultiplicity(index: Int, multiplicity: Int) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::IncreaseVMultiplicity` (via `OCCTSurfaceBSplineIncreaseVMultiplicity`).

---

### `Surface.bsplineInsertUKnots(_:multiplicities:tolerance:)`

Batch insert U knots with their multiplicities.

```swift
@discardableResult
public func bsplineInsertUKnots(_ knots: [Double], multiplicities: [Int], tolerance: Double = 1e-10) -> Bool
```

- **Parameters:** `knots`, sorted knot values to insert; `multiplicities`, corresponding multiplicities; `tolerance`, knot merging tolerance.
- **Returns:** `false` if either array is empty.
- **OCCT:** `Geom_BSplineSurface::InsertUKnots` (via `OCCTSurfaceBSplineInsertUKnots`).

---

### `Surface.bsplineInsertVKnots(_:multiplicities:tolerance:)`

Batch insert V knots with their multiplicities.

```swift
@discardableResult
public func bsplineInsertVKnots(_ knots: [Double], multiplicities: [Int], tolerance: Double = 1e-10) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::InsertVKnots` (via `OCCTSurfaceBSplineInsertVKnots`).

---

### `Surface.bsplineMovePoint(u:v:to:uPoleRange:vPoleRange:)`

Move a BSpline surface to pass through a point at `(u, v)`, adjusting poles within the given ranges.

```swift
@discardableResult
public func bsplineMovePoint(u: Double, v: Double, to point: SIMD3<Double>,
                             uPoleRange: ClosedRange<Int>, vPoleRange: ClosedRange<Int>) -> Bool
```

- **Parameters:**
  - `u`, `v`, parameter at which the surface should pass through `point`.
  - `point`: target 3D point.
  - `uPoleRange`, `vPoleRange`, 1-based ranges of poles allowed to move.
- **OCCT:** `Geom_BSplineSurface::MovePoint` (via `OCCTSurfaceBSplineMovePoint`).

---

### `Surface.bsplineSetPoleCol(vIndex:poles:)`

Set an entire column of poles (all U poles at `vIndex`, 1-based).

```swift
@discardableResult
public func bsplineSetPoleCol(vIndex: Int, poles: [SIMD3<Double>]) -> Bool
```

- **Parameters:** `vIndex`, 1-based V index; `poles`, array of `NbUPoles` points.
- **OCCT:** `Geom_BSplineSurface::SetPoleCol` (via `OCCTSurfaceBSplineSetPoleCol`).

---

### `Surface.bsplineSetPoleRow(uIndex:poles:)`

Set an entire row of poles (all V poles at `uIndex`, 1-based).

```swift
@discardableResult
public func bsplineSetPoleRow(uIndex: Int, poles: [SIMD3<Double>]) -> Bool
```

- **Parameters:** `uIndex`, 1-based U index; `poles`, array of `NbVPoles` points.
- **OCCT:** `Geom_BSplineSurface::SetPoleRow` (via `OCCTSurfaceBSplineSetPoleRow`).

---

### `Surface.bsplineSetWeightCol(vIndex:weights:)`

Set a column of weights on a BSpline surface (`vIndex` 1-based, count = `NbUPoles`).

```swift
@discardableResult
public func bsplineSetWeightCol(vIndex: Int, weights: [Double]) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::SetWeightCol` (via `OCCTSurfaceBSplineSetWeightCol`).

---

### `Surface.bsplineSetWeightRow(uIndex:weights:)`

Set a row of weights on a BSpline surface (`uIndex` 1-based, count = `NbVPoles`).

```swift
@discardableResult
public func bsplineSetWeightRow(uIndex: Int, weights: [Double]) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::SetWeightRow` (via `OCCTSurfaceBSplineSetWeightRow`).

---

### `Surface.bsplineIncrementUMultiplicity(fromIndex:toIndex:step:)`

Increment U knot multiplicities in the range `[fromIndex, toIndex]` by `step` (1-based).

```swift
@discardableResult
public func bsplineIncrementUMultiplicity(fromIndex: Int, toIndex: Int, step: Int) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::IncrementUMultiplicity` (via `OCCTSurfaceBSplineIncrementUMultiplicity`).

---

### `Surface.bsplineIncrementVMultiplicity(fromIndex:toIndex:step:)`

Increment V knot multiplicities in the range `[fromIndex, toIndex]` by `step` (1-based).

```swift
@discardableResult
public func bsplineIncrementVMultiplicity(fromIndex: Int, toIndex: Int, step: Int) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::IncrementVMultiplicity` (via `OCCTSurfaceBSplineIncrementVMultiplicity`).

---

### `Surface.bsplineFirstUKnotIndex`

First U knot index of the BSpline surface.

```swift
public var bsplineFirstUKnotIndex: Int { get }
```

- **OCCT:** `Geom_BSplineSurface::FirstUKnotIndex` (via `OCCTSurfaceBSplineFirstUKnotIndex`).

---

### `Surface.bsplineLastUKnotIndex`

Last U knot index of the BSpline surface.

```swift
public var bsplineLastUKnotIndex: Int { get }
```

- **OCCT:** `Geom_BSplineSurface::LastUKnotIndex` (via `OCCTSurfaceBSplineLastUKnotIndex`).

---

### `Surface.bsplineFirstVKnotIndex`

First V knot index of the BSpline surface.

```swift
public var bsplineFirstVKnotIndex: Int { get }
```

- **OCCT:** `Geom_BSplineSurface::FirstVKnotIndex` (via `OCCTSurfaceBSplineFirstVKnotIndex`).

---

### `Surface.bsplineLastVKnotIndex`

Last V knot index of the BSpline surface.

```swift
public var bsplineLastVKnotIndex: Int { get }
```

- **OCCT:** `Geom_BSplineSurface::LastVKnotIndex` (via `OCCTSurfaceBSplineLastVKnotIndex`).

---

### `Surface.bsplineCheckAndSegment(u1:u2:v1:v2:uTolerance:vTolerance:)`

Validate parameter ranges and segment the BSpline surface to `[u1,u2] × [v1,v2]`.

```swift
@discardableResult
public func bsplineCheckAndSegment(u1: Double, u2: Double, v1: Double, v2: Double,
                                    uTolerance: Double = 1e-10, vTolerance: Double = 1e-10) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::CheckAndSegment` (via `OCCTSurfaceBSplineCheckAndSegment`).

---

### `Curve3D.bsplineSetNotPeriodic()`

Remove periodicity from a 3D BSpline curve.

```swift
@discardableResult
public func bsplineSetNotPeriodic() -> Bool
```

- **OCCT:** `Geom_BSplineCurve::SetNotPeriodic` (via `OCCTCurve3DBSplineSetNotPeriodic`).

---

### `Curve3D.bsplineSetOrigin(index:)`

Set the origin knot index (1-based) on a periodic 3D BSpline curve.

```swift
@discardableResult
public func bsplineSetOrigin(index: Int) -> Bool
```

- **OCCT:** `Geom_BSplineCurve::SetOrigin` (via `OCCTCurve3DBSplineSetOrigin`).

---

### `Curve3D.bsplineIncreaseMultiplicity(index:multiplicity:)`

Increase the multiplicity of knot at `index` to at least `multiplicity` (1-based).

```swift
@discardableResult
public func bsplineIncreaseMultiplicity(index: Int, multiplicity: Int) -> Bool
```

- **OCCT:** `Geom_BSplineCurve::IncreaseMultiplicity` (via `OCCTCurve3DBSplineIncreaseMultiplicity`).

---

### `Curve3D.bsplineIncrementMultiplicity(from:to:step:)`

Increment multiplicity of all knots from `from` to `to` by `step` (1-based).

```swift
@discardableResult
public func bsplineIncrementMultiplicity(from: Int, to: Int, step: Int = 1) -> Bool
```

- **OCCT:** `Geom_BSplineCurve::IncrementMultiplicity` (via `OCCTCurve3DBSplineIncrementMultiplicity`).

---

### `Curve3D.bsplineSetKnots(_:)`

Set all knot values at once; count must match `NbKnots`.

```swift
@discardableResult
public func bsplineSetKnots(_ knots: [Double]) -> Bool
```

- **OCCT:** `Geom_BSplineCurve::SetKnots` (via `OCCTCurve3DBSplineSetKnots`).

---

### `Curve3D.bsplineReverse()`

Reverse the parameterization of this 3D BSpline curve in place.

```swift
@discardableResult
public func bsplineReverse() -> Bool
```

- **OCCT:** `Geom_BSplineCurve::Reverse` (via `OCCTCurve3DBSplineReverse`).

---

### `Curve3D.bsplineMovePointAndTangent(u:point:tangent:tolerance:startingCondition:endingCondition:)`

Move the point and tangent at parameter `u` on a 3D BSpline curve.

```swift
@discardableResult
public func bsplineMovePointAndTangent(u: Double, point: SIMD3<Double>, tangent: SIMD3<Double>,
                                       tolerance: Double, startingCondition: Int, endingCondition: Int) -> Bool
```

- **Parameters:**
  - `u`: parameter value.
  - `point`: desired 3D position at `u`.
  - `tangent`: desired tangent direction at `u`.
  - `tolerance`: geometric tolerance.
  - `startingCondition`/`endingCondition`: OCCT's independent continuity codes, not a pole-index
    range: `-1` means that endpoint is free to move, `0` means the point cannot move, `1` means
    the point and its tangent cannot move, and so on. The two codes are unrelated and need not be
    ordered.
- **OCCT:** `Geom_BSplineCurve::MovePointAndTangent` (via `OCCTCurve3DBSplineMovePointAndTangent`).

---

### `Curve2D.bsplineSetNotPeriodic()`

Remove periodicity from a 2D BSpline curve.

```swift
@discardableResult
public func bsplineSetNotPeriodic() -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::SetNotPeriodic` (via `OCCTCurve2DBSplineSetNotPeriodic`).

---

### `Curve2D.bsplineSetOrigin(index:)`

Set the origin knot index (1-based) on a periodic 2D BSpline curve.

```swift
@discardableResult
public func bsplineSetOrigin(index: Int) -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::SetOrigin` (via `OCCTCurve2DBSplineSetOrigin`).

---

### `Curve2D.bsplineIncreaseMultiplicity(index:multiplicity:)`

Increase the multiplicity of knot at `index` to at least `multiplicity` (1-based).

```swift
@discardableResult
public func bsplineIncreaseMultiplicity(index: Int, multiplicity: Int) -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::IncreaseMultiplicity` (via `OCCTCurve2DBSplineIncreaseMultiplicity`).

---

### `Curve2D.bsplineIncrementMultiplicity(from:to:step:)`

Increment multiplicity of all knots from `from` to `to` by `step` (1-based).

```swift
@discardableResult
public func bsplineIncrementMultiplicity(from: Int, to: Int, step: Int = 1) -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::IncrementMultiplicity` (via `OCCTCurve2DBSplineIncrementMultiplicity`).

---

### `Curve2D.bsplineSetKnots(_:)`

Set all knot values at once; count must match `NbKnots`.

```swift
@discardableResult
public func bsplineSetKnots(_ knots: [Double]) -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::SetKnots` (via `OCCTCurve2DBSplineSetKnots`).

---

### `Curve2D.bsplineReverse()`

Reverse the parameterization of this 2D BSpline curve in place.

```swift
@discardableResult
public func bsplineReverse() -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::Reverse` (via `OCCTCurve2DBSplineReverse`).

---

### `Curve2D.bsplineMovePointAndTangent(u:point:tangent:tolerance:startingCondition:endingCondition:)`

Move the point and tangent at parameter `u` on a 2D BSpline curve.

```swift
@discardableResult
public func bsplineMovePointAndTangent(u: Double, point: SIMD2<Double>, tangent: SIMD2<Double>,
                                       tolerance: Double, startingCondition: Int, endingCondition: Int) -> Bool
```

- **Parameters:** `point` and `tangent` are 2D here (unlike the `Curve3D` variant).
  `startingCondition`/`endingCondition` are OCCT's independent continuity codes, not a pole-index
  range: see the `Curve3D` entry above for the code meanings.
- **OCCT:** `Geom2d_BSplineCurve::MovePointAndTangent` (via `OCCTCurve2DBSplineMovePointAndTangent`).

---

## FilletBuilder

Builder for applying rounded fillets to selected edges of a solid, wrapping `BRepFilletAPI_MakeFillet`.

```swift
```

**Contour and edge indices.** Every method that takes a contour index takes it 1-based, in
`1...contourCount`; the edge index inside a contour is `1...edgeCount(contour:)`. An index outside
its range, `0` and the negatives included, is refused with the answer each method documents (`0`,
`-1`, `false`, `nil` or no effect) and never reaches the kernel. OCCT range-checks neither end
reliably: `ChFi3d_Builder::Value(I)` walks its stripe list `I - 1` times, so an index past the end,
or any index on a builder with no contour, steps onto a null node and faults the process
uncatchably, while `0` and the negatives run no steps and read, or write, contour 1 (#3518,
`Scripts/repro/3518/`).

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let builder = FilletBuilder(shape: box)!
print(builder.edgeCount(contour: 1))        // 0: no contour yet, and not a crash
builder.addEdge(box.edges()[0], radius: 1)
print(builder.edgeCount(contour: 1))        // 1
print(builder.edgeCount(contour: 0))        // 0, not contour 1
print(builder.edgeCount(contour: 2))        // 0
```

**Building again.** Every `build()` runs on a new `BRepFilletAPI_MakeFillet`, made from the calls
that have changed the builder, so building twice, building after `reset()`, and changing contours or
radii between builds give what a new builder given the same calls would. OCCT's maker cannot be used
twice: a second `Build()` returned the unfilleted input, or segfaulted when 9 to 12 edges of a box
were filleted, and a radius changed after a build was ignored (#3588, `Scripts/repro/3588/`).

The contour queries (`contourCount`, `radius(contour:)`, `contour(for:)` and the rest) describe the
builder as it is now. `hasResult`, `badShape`, the faulty contours and vertices, `surfaceCount`,
`generated(from:)`, `modified(from:)` and `isDeleted(_:)` describe the last `build()`, and
`stripeStatus(contour:)`, `computedSurfaceCount(contour:)` and `simulatedSurfaceCount(contour:)` the
contour's last `build()` or `simulate(contour:)`, until the next one or `reset()`.
`getBounds`, `getLaw` and `setLaw` need a `build()` or `simulate(contour:)` since the last change.

```swift
let box = Shape.box(width: 20, height: 20, depth: 20)!
let edge = box.edges()[0]
let builder = FilletBuilder(shape: box)!
builder.addEdge(edge, radius: 2)
let first = builder.build()                    // the filleted box
let again = builder.build()                    // the same solid
builder.setRadius(3, contour: 1, edge: edge)
let wider = builder.build()                    // the box filleted at radius 3
```

**Changing radii after a build.** A contour that holds a `build()` or a `simulate(contour:)` result
refuses a radius change that OCCT would have to replay on the finished contour:
`setRadius(_:contour:vertex:)`, `setTwoRadii(_:_:contour:edgeInContour:)`, and `addEdge(_:radius:)`
and `addEdge(_:radius1:radius2:)` for an edge that already belongs to such a contour all answer
`false` and change nothing. `reset()` lifts it, and it is what `BRepFilletAPI_MakeFillet`'s own
header names for changing a built fillet. A contour whose build was declined holds no result, and a
radius can still be changed on it.

On a maker that has run, `ChFiDS_FilSpine::SetRadius(UandR, IinC)` replays the radius law on the
spine's elementary spines and reads the first of them with no emptiness test. An analytic blend
(plane and plane, plane and cylinder, and so on) has none, so the read was an uncatchable SIGSEGV
with a valid contour and edge index (#3524, `Scripts/repro/3524/`). No call reaches a maker that has
run since #3588, and the refusal stays as the builder's contract. A contour counts as holding a
result after `simulate(contour:)` as well as after `build()`. `setRadius(_:contour:edge:)` is not
refused: it applies to the next build.

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let builder = FilletBuilder(shape: box)!
builder.addEdge(box.edges()[0], radius: 1)
let vertex = builder.firstVertex(contour: 1)!
_ = builder.build()
print(builder.setRadius(2, contour: 1, vertex: vertex))   // false: built, reset() first
builder.reset()
print(builder.setRadius(2, contour: 1, vertex: vertex))   // true
```

### `FilletBuilder.init?(shape:)`

Create a fillet builder on the given shape.

```swift
public init?(shape: Shape)
```

- **Parameters:** `shape`, the solid or shell to fillet.
- **Returns:** `nil` if the bridge cannot initialise the builder for this shape.
- **OCCT:** `BRepFilletAPI_MakeFillet` (via `OCCTFilletBuilderCreate`).
- **Example:**
  ```swift
  guard let box = Shape.box(width: 20, height: 20, depth: 20),
        let builder = FilletBuilder(shape: box) else { return }
  for edge in box.edges() {
      _ = builder.addEdge(edge, radius: 2.0)
  }
  if let filleted = builder.build() {
      print("filleted shape valid:", filleted.isValid)
  }
  ```

---

### `FilletBuilder.addEdge(_:radius:)`

Add an edge with a constant fillet radius.

```swift
@discardableResult
public func addEdge(_ edge: Edge, radius: Double) -> Bool
```

- **Parameters:** `edge`, the edge to fillet; `radius`, constant fillet radius (> 0).
- **Returns:** `false`, and nothing changes, for an edge that already belongs to a contour holding a
  `build()` or `simulate(contour:)` result: `reset()` first (#3524).
- **No contour (#3617):** `false`, and nothing is added, when OCCT makes no contour of the edge: it
  joins tangent faces or a free boundary, or the shape does not hold it. A second add for an edge
  already in a contour is applied: the new radius replaces the edge's.
- **Refused values (#3613):** a radius that is not finite and above 0 answers `false` and adds nothing.
- **OCCT:** `BRepFilletAPI_MakeFillet::Add` (via `OCCTFilletBuilderAddEdge`).

---

### `FilletBuilder.addEdge(_:radius1:radius2:)`

Add an edge with an evolving fillet radius (`r1` at the start vertex, `r2` at the end vertex).

```swift
@discardableResult
public func addEdge(_ edge: Edge, radius1: Double, radius2: Double) -> Bool
```

- **Returns:** `false` in the same case as `addEdge(_:radius:)` (#3524).
- **No contour (#3617):** `false`, as for `addEdge(_:radius:)`.
- **Refused values (#3613):** a negative, NaN or infinite radius, and two radii of 0, answer `false`.
  A 0 at one end alone is allowed: the blend closes to a point there.
- **OCCT:** `BRepFilletAPI_MakeFillet::Add` with two radii (via `OCCTFilletBuilderAddEdgeEvolving`).

---

### `FilletBuilder.build()`

Build the filleted result shape.

```swift
public func build() -> Shape?
```

- **Returns:** The filleted solid, or `nil` if no edges have been added or all contours failed.
- **Note:** Check `hasResult` first when a partial result is acceptable.
- **Calling it again:** each call builds on a new maker (see above), so a second call returns the
  same solid.
- **Where a radius has to be:** somewhere on each contour, not on every edge. Adding one edge of a
  tangent chain takes the whole chain and gives that edge the radius, which OCCT carries along the
  rest (#3604). A contour with no radius, the state `resetContour(_:)` leaves (#3367), and a
  constant radius that is not positive answer `nil` without running.

  ```swift
  let box = Shape.box(width: 10, height: 10, depth: 10)!
  let upright = box.edges().filter {
      let ends = $0.endpoints
      return abs(ends.start.x - ends.end.x) < 1e-9 && abs(ends.start.y - ends.end.y) < 1e-9
  }
  let rounded = box.filleted(edges: upright, radius: 2)!   // the top rim is one tangent chain
  let top = rounded.edges().map { $0.endpoints.start.z }.max()!
  let rim = rounded.edges().first {
      abs($0.endpoints.start.z - top) < 1e-9 && abs($0.endpoints.end.z - top) < 1e-9
  }!
  let builder = FilletBuilder(shape: rounded)!
  builder.addEdge(rim, radius: 1)
  print(builder.edgeCount(contour: 1))   // 8
  print(builder.build() != nil)          // true
  ```
- **OCCT:** `BRepFilletAPI_MakeFillet::Shape` (via `OCCTFilletBuilderBuild`).

---

### `FilletBuilder.contourCount`

Number of contours registered in the builder.

```swift
public var contourCount: Int { get }
```

- **OCCT:** `BRepFilletAPI_MakeFillet::NbContours` (via `OCCTFilletBuilderNbContours`).

---

### `FilletBuilder.edgeCount(contour:)`

Number of edges in a contour (1-based index, `1...contourCount`).

```swift
public func edgeCount(contour: Int) -> Int
```

Answers `0` for a contour that does not exist. OCCT reads its stripe list with no range test here,
so an index past the end faulted the process, and so did any index on a builder with no contour
(#3518).

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let builder = FilletBuilder(shape: box)!
builder.addEdge(box.edges()[0], radius: 1)
print(builder.edgeCount(contour: 1))   // 1
print(builder.edgeCount(contour: 2))   // 0: past contourCount, not a crash
```

- **OCCT:** `BRepFilletAPI_MakeFillet::NbEdges` (via `OCCTFilletBuilderNbEdges`), read only for a
  contour in `1...NbContours()`.

---

### `FilletBuilder.hasResult`

Whether the builder has a result, may be a partial result even if some contours failed.

```swift
public var hasResult: Bool { get }
```

- **OCCT:** `BRepFilletAPI_MakeFillet::HasResult` (via `OCCTFilletBuilderHasResult`).

---

### `FilletBuilder.badShape`

The shape that caused failure (if any).

```swift
public var badShape: Shape? { get }
```

- **Returns:** The problematic sub-shape, or `nil` if no failure has been recorded.
- **OCCT:** `BRepFilletAPI_MakeFillet::BadShape` (via `OCCTFilletBuilderBadShape`).

---

### `FilletBuilder.faultyContourCount`

Number of faulty contours after a build attempt.

```swift
public var faultyContourCount: Int { get }
```

- **OCCT:** `BRepFilletAPI_MakeFillet::NbFaultyContours` (via `OCCTFilletBuilderNbFaultyContours`).

---

### `FilletBuilder.faultyVertexCount`

Number of faulty vertices after a build attempt.

```swift
public var faultyVertexCount: Int { get }
```

- **OCCT:** `BRepFilletAPI_MakeFillet::NbFaultyVertices` (via `OCCTFilletBuilderNbFaultyVertices`).

---

### `FilletBuilder.radius(contour:)`

Get the radius of a contour (1-based index, `1...contourCount`).

```swift
public func radius(contour: Int) -> Double
```

Answers `-1` for a contour that does not exist, the value OCCT documents for an index outside its
table. `0` and the negatives used to answer contour 1's radius, and any index faulted on a builder
with no contour (#3518).

It also answers `-1` for a contour that has no single radius, which is where `isConstant(contour:)`
is `false`: an evolving radius, radii that differ along the contour, or a contour emptied by `resetContour(_:)`. OCCT throws "Spine is not constant" there, and
the answer used to be `0` (#3554).

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let builder = FilletBuilder(shape: box)!
builder.addEdge(box.edges()[0], radius1: 1, radius2: 3)
print(builder.isConstant(contour: 1))   // false
print(builder.radius(contour: 1))       // -1.0
```

- **OCCT:** `BRepFilletAPI_MakeFillet::GetFilletShape` / radius query (via `OCCTFilletBuilderGetRadius`).

---

### `FilletBuilder.length(contour:)`

Get the length of a contour (1-based index, `1...contourCount`).

```swift
public func length(contour: Int) -> Double
```

Answers `-1` for a contour that does not exist, as `radius(contour:)` does (#3518).

- **OCCT:** `BRepFilletAPI_MakeFillet::Length` (via `OCCTFilletBuilderGetLength`).

---

### `FilletBuilder.isConstant(contour:)`

Whether a contour has a constant radius (1-based index, `1...contourCount`).

```swift
public func isConstant(contour: Int) -> Bool
```

Answers `false` for a contour that does not exist (#3518).

- **OCCT:** `BRepFilletAPI_MakeFillet::IsConstant` (via `OCCTFilletBuilderIsConstant`).

---

### `FilletBuilder.removeEdge(_:)`

Remove an edge from its contour.

```swift
@discardableResult
public func removeEdge(_ edge: Edge) -> Bool
```

- **OCCT:** `BRepFilletAPI_MakeFillet::Remove` (via `OCCTFilletBuilderRemoveEdge`).

---

### `FilletBuilder.reset()`

Forget every build and simulation. The edges, their radii and the settings stay.

```swift
public func reset()
```

- **OCCT:** none (via `OCCTFilletBuilderReset`). The next call runs on a new
  `BRepFilletAPI_MakeFillet`; OCCT's `Reset()` is not used, since it segfaults after
  `ResetContour` (#3588).

---

## ChamferBuilder

Builder for applying chamfers to selected edges of a solid, wrapping `BRepFilletAPI_MakeChamfer`.

**Contour and edge indices.** Every method that takes a contour index takes it 1-based, in
`1...contourCount`; the edge index inside a contour is `1...edgeCount(contour:)`. An index outside
its range, `0` and the negatives included, is refused with the answer each method documents (`0`,
`-1`, `false`, `nil`) and never reaches the kernel. OCCT range-checks neither end reliably:
`ChFi3d_Builder::Value(I)` walks its stripe list `I - 1` times, so an index past the end, or any
index on a builder with no contour, steps onto a null node and faults the process uncatchably,
while `0` and the negatives run no steps and read, or write, contour 1 (#3523,
`Scripts/repro/3523/`). It is the defect #3518 fixed for `FilletBuilder`, over eighteen accessors
instead of sixteen.

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let builder = ChamferBuilder(shape: box)!
print(builder.edgeCount(contour: 1))        // 0: no contour yet, and not a crash
builder.addEdge(box.edges()[0], distance: 1)
print(builder.edgeCount(contour: 1))        // 1
print(builder.edgeCount(contour: 0))        // 0, not contour 1
print(builder.edgeCount(contour: 2))        // 0
```

### `ChamferBuilder.init?(shape:)`

Create a chamfer builder on the given shape.

```swift
public init?(shape: Shape)
```

- **OCCT:** `BRepFilletAPI_MakeChamfer` (via `OCCTChamferBuilderCreate`).
- **Example:**
  ```swift
  guard let box = Shape.box(width: 10, height: 10, depth: 10),
        let builder = ChamferBuilder(shape: box) else { return }
  for edge in box.edges() {
      _ = builder.addEdge(edge, distance: 1.0)
  }
  if let chamfered = builder.build() {
      print("valid:", chamfered.isValid)
  }
  ```

---

### `ChamferBuilder.addEdge(_:distance:)`

Add an edge with a symmetric chamfer distance.

```swift
@discardableResult
public func addEdge(_ edge: Edge, distance: Double) -> Bool
```

- **Returns:** `false`, and adds nothing, when OCCT makes no contour of the edge: it joins tangent
  faces, or the shape does not hold it (#3614). OCCT says nothing in either case, and a build then
  leaves the edge sharp. An edge already in a contour, as one of its chain, is not added again: the
  answer is `true` only when the contour already measures `distance` on both sides (#3615), where
  OCCT dropped the second request and the bridge answered `true`.
- **Refused values (#3613):** a distance that is not finite and above 0.
- **OCCT:** `BRepFilletAPI_MakeChamfer::Add` (via `OCCTChamferBuilderAddEdge`).

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let builder = ChamferBuilder(shape: box)!
print(builder.addEdge(box.edges()[0], distance: 1))   // true
print(builder.contourCount)                            // 1

let other = Shape.box(width: 10, height: 10, depth: 10)!
print(builder.addEdge(other.edges()[0], distance: 1)) // false: not an edge of `box`
print(builder.addEdge(box.edges()[0], distance: 3))   // false: the contour measures 1
print(builder.addEdge(box.edges()[0], distance: 1))   // true: what it already measures
```

---

### `ChamferBuilder.addEdge(_:face:distance1:distance2:)`

Add an edge with two distances. `distance1` is measured on the side of the contour `face` is on.

```swift
@discardableResult
public func addEdge(_ edge: Edge, face: Face, distance1: Double, distance2: Double) -> Bool
```

- **Parameters:** `face`, a face on the side that gets `distance1`: one of the edge's two faces, or
  a face beside another edge of the chain of tangent edges the contour is built from.
- **Returns:** `false`, and adds nothing, when `face` is on neither side of the contour, or on both
  (#3608). OCCT's `Add` uses `face` only when it is one of the edge's two and otherwise silently
  measures from the edge's first face, which could put `distance1` on the opposite side; the bridge
  refuses such a face, and for a face of the chain gives OCCT the face of the edge on the same
  side. Also `false` when OCCT makes no contour of the edge: it joins tangent faces, or the shape
  does not hold it (#3614). An edge already in a contour is not added again: the answer is `true`
  only when the contour already has these distances on these sides.
- **Refused values (#3613):** a distance that is not finite and above 0.
- **OCCT:** `BRepFilletAPI_MakeChamfer::Add` with two distances (via `OCCTChamferBuilderAddEdgeTwoDists`).

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let edge = box.edges()[0]                                          // between faces()[0] and faces()[2]
let builder = ChamferBuilder(shape: box)!
let opposite = box.faces()[1]                                      // does not touch the edge
print(builder.addEdge(edge, face: opposite, distance1: 1, distance2: 2))   // false
print(builder.addEdge(edge, face: box.faces()[2], distance1: 1, distance2: 2))   // true
```

---

### `ChamferBuilder.addEdge(_:face:distance:angle:)`

Add an edge with a distance and angle. The distance is measured on the side of the contour `face` is
on, and the angle from that face.

```swift
@discardableResult
public func addEdge(_ edge: Edge, face: Face, distance: Double, angle: Double) -> Bool
```

- **Parameters:** `face`, as for `addEdge(_:face:distance1:distance2:)`; `angle`, chamfer angle in
  radians.
- **Returns:** `false`, and adds nothing, when `face` is on neither side of the contour, or on both
  (#3608), and when OCCT makes no contour of the edge (#3614). An edge already in a contour is not
  added again: the answer is `true` only when the contour already has this distance and angle,
  measured on `face`'s side.
- **Refused values (#3613):** a distance or an angle that is not finite and above 0.
- **OCCT:** `BRepFilletAPI_MakeChamfer::AddDA` (via `OCCTChamferBuilderAddEdgeDistAngle`).

---

### `ChamferBuilder.build()`

Build the chamfered result shape.

```swift
public func build() -> Shape?
```

- **Returns:** The chamfered solid, or `nil` on failure.
- **Calling it again:** each call builds on a new `BRepFilletAPI_MakeChamfer`, made from the calls
  that have changed the builder, so building twice, building after `reset()`, and changing contours
  or distances between builds give what a new builder would. OCCT's maker cannot be used twice: a
  second `Build()` returned the input or segfaulted (#3588, `Scripts/repro/3588/`).
  `generated(from:)`, `modified(from:)` and `isDeleted(_:)` describe the last `build()`, and
  `simulatedSurfaceCount(contour:)` the contour's last `build()` or `simulate(contour:)`, until the
  next one or `reset()`.
- **OCCT:** `BRepFilletAPI_MakeChamfer::Shape` (via `OCCTChamferBuilderBuild`).

---

### `ChamferBuilder.contourCount`

Number of contours registered in the builder.

```swift
public var contourCount: Int { get }
```

- **OCCT:** `BRepFilletAPI_MakeChamfer::NbContours` (via `OCCTChamferBuilderNbContours`).

---

### `ChamferBuilder.isDistanceAngle(contour:)`

Whether a contour uses distance-angle mode (1-based index, `1...contourCount`).

```swift
public func isDistanceAngle(contour: Int) -> Bool
```

Answers `false` for a contour that does not exist (#3523).

- **OCCT:** `BRepFilletAPI_MakeChamfer::IsDistanceAngle` (via `OCCTChamferBuilderIsDistAngle`).

---

## ChamferBuilder completions

Additional inspection and mutation methods on `ChamferBuilder`.

### `ChamferBuilder.edgeCount(contour:)`

Number of edges in a contour (1-based index, `1...contourCount`).

```swift
public func edgeCount(contour: Int) -> Int
```

Answers `0` for a contour that does not exist. OCCT reads its stripe list with no range test here,
so an index past the end faulted the process, and so did any index on a builder with no contour
(#3523).

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let builder = ChamferBuilder(shape: box)!
builder.addEdge(box.edges()[0], distance: 1)
print(builder.edgeCount(contour: 1))   // 1
print(builder.edgeCount(contour: 2))   // 0: past contourCount, not a crash
```

- **OCCT:** `BRepFilletAPI_MakeChamfer::NbEdges` (via `OCCTChamferBuilderNbEdges`), read only for a
  contour in `1...NbContours()`.

---

### `ChamferBuilder.getDistance(contour:)`

Get the symmetric chamfer distance for a contour (1-based).

```swift
public func getDistance(contour: Int) -> Double
```

- **Returns:** The distance, or `-1.0` if not set, and for a contour that does not exist, the
  value OCCT documents for an index outside its table. `0` and the negatives used to answer
  contour 1 (#3523).
- **OCCT:** `BRepFilletAPI_MakeChamfer::GetDist` (via `OCCTChamferBuilderGetDist`).

---

### `ChamferBuilder.getDistances(contour:)`

Get the two distances for a contour (1-based).

```swift
public func getDistances(contour: Int) -> (d1: Double, d2: Double)
```

- **Returns:** Tuple of `(d1, d2)`; both `-1.0` if not set and for a contour that does not exist
  (#3523).
- **OCCT:** `BRepFilletAPI_MakeChamfer::Dists` (via `OCCTChamferBuilderGetDists`).

---

### `ChamferBuilder.getDistAngle(contour:)`

Get the distance and angle for a contour (1-based).

```swift
public func getDistAngle(contour: Int) -> (distance: Double, angle: Double)
```

- **Returns:** Tuple of `(distance, angle)`; both `-1.0` if not set and for a contour that does not
  exist (#3523).
- **OCCT:** `BRepFilletAPI_MakeChamfer::GetDistAngle` (via `OCCTChamferBuilderGetDistAngle`).

---

### `ChamferBuilder.setDistance(_:contour:face:)`

Set symmetric distance on a contour (1-based, requires face for orientation).

```swift
@discardableResult
public func setDistance(_ dist: Double, contour: Int, face: Face) -> Bool
```

Returns `false`, and changes nothing, for a contour that does not exist. `0` and the negatives used
to rewrite contour 1, and an index past the end answered `true` for a write that never happened
(#3523). `setDistances(_:_:contour:face:)` and `setDistAngle(distance:angle:contour:face:)` refuse
the same way.

Also `false` when `face` is on no edge of the contour.

All three setters also answer `false` for a distance or an angle that is not finite and above 0
(#3613).

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let edge = box.edges()[0]
let face = edge.adjacentFaces(in: box)![0]
let builder = ChamferBuilder(shape: box)!
builder.addEdge(edge, distance: 1)
print(builder.setDistance(3, contour: 1, face: face))   // true
print(builder.setDistance(3, contour: 0, face: face))   // false: no contour 0
print(builder.getDistance(contour: 1))                   // 3.0
```

- **OCCT:** `BRepFilletAPI_MakeChamfer::SetDist` (via `OCCTChamferBuilderSetDist`).

---

### `ChamferBuilder.setDistances(_:_:contour:face:)`

Set two distances on a contour (1-based). `d1` is measured on the side of the contour `face` is on,
`d2` on the other.

```swift
@discardableResult
public func setDistances(_ d1: Double, _ d2: Double, contour: Int, face: Face) -> Bool
```

- **Returns:** `false`, and changes nothing, for a contour that does not exist, or a `face` on
  neither side of it, or on both (#3608).
- **Note:** OCCT's `SetDists` exchanged the two distances after an add that named the edge's other
  face, and on an open chain of tangent edges even after an add that named none. The bridge does not
  pass that on. `getDistances(contour:)` answers the pair in the contour's own order, the side it
  was built from first, so it can read `(d2, d1)`.
- **OCCT:** `BRepFilletAPI_MakeChamfer::SetDists` (via `OCCTChamferBuilderSetDists`).

---

### `ChamferBuilder.setDistAngle(distance:angle:contour:face:)`

Set distance and angle on a contour (1-based). `face` must be on the side the contour already
measures on: the side the face given to `addEdge` was on, or the first face of the edge for an add
that named none.

```swift
@discardableResult
public func setDistAngle(distance: Double, angle: Double, contour: Int, face: Face) -> Bool
```

- **Returns:** `false`, and changes nothing, for a contour that does not exist, a `face` on no edge
  of it, or a `face` on the other side (#3608). OCCT's `SetDistAngle` checks that the face is on the
  contour and then applies neither it nor its side, so the distance cannot be moved to the other
  side. To change sides, remove the contour with `removeEdge(_:)` and add it again naming the face.
- **OCCT:** `BRepFilletAPI_MakeChamfer::SetDistAngle` (via `OCCTChamferBuilderSetDistAngle`).

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let edge = box.edges()[0]                                              // between faces()[0] and faces()[2]
let builder = ChamferBuilder(shape: box)!
builder.addEdge(edge, face: box.faces()[0], distance1: 1, distance2: 1)
print(builder.setDistAngle(distance: 2, angle: 0.5, contour: 1, face: box.faces()[2]))   // false
print(builder.setDistAngle(distance: 2, angle: 0.5, contour: 1, face: box.faces()[0]))   // true
```

---

### `ChamferBuilder.length(contour:)`

Length of a contour (1-based, `1...contourCount`).

```swift
public func length(contour: Int) -> Double
```

Answers `-1` for a contour that does not exist, the value OCCT documents for an index outside its
table (#3523).

- **OCCT:** `BRepFilletAPI_MakeChamfer::Length` (via `OCCTChamferBuilderLength`).

---

### `ChamferBuilder.removeEdge(_:)`

Remove the contour containing the given edge.

```swift
@discardableResult
public func removeEdge(_ edge: Edge) -> Bool
```

- **OCCT:** `BRepFilletAPI_MakeChamfer::Remove` (via `OCCTChamferBuilderRemoveEdge`).

---

### `ChamferBuilder.reset()`

Forget every build and simulation. The edges, their distances and the settings stay.

```swift
public func reset()
```

- **OCCT:** none (via `OCCTChamferBuilderReset`). The next call runs on a new
  `BRepFilletAPI_MakeChamfer`.

---

### `ChamferBuilder.isClosed(contour:)`

Whether a contour (1-based) is closed.

```swift
public func isClosed(contour: Int) -> Bool
```

Answers `false` for a contour that does not exist (#3523). `isClosedAndTangent(contour:)`,
`isSymmetric(contour:)` and `isTwoDistances(contour:)` answer `false` the same way.

- **OCCT:** `BRepFilletAPI_MakeChamfer::Closed` (via `OCCTChamferBuilderClosed`).

---

### `ChamferBuilder.isClosedAndTangent(contour:)`

Whether a contour (1-based) is closed and tangent at closure.

```swift
public func isClosedAndTangent(contour: Int) -> Bool
```

- **OCCT:** `BRepFilletAPI_MakeChamfer::ClosedAndTangent` (via `OCCTChamferBuilderClosedAndTangent`).

---

### `ChamferBuilder.isSymmetric(contour:)`

Whether a contour (1-based) uses a symmetric (single-distance) chamfer.

```swift
public func isSymmetric(contour: Int) -> Bool
```

- **OCCT:** `BRepFilletAPI_MakeChamfer::IsSymetric` (via `OCCTChamferBuilderIsSymmetric`).

---

### `ChamferBuilder.isTwoDistances(contour:)`

Whether a contour (1-based) uses the two-distance mode.

```swift
public func isTwoDistances(contour: Int) -> Bool
```

- **OCCT:** `BRepFilletAPI_MakeChamfer::IsTwoDistances` (via `OCCTChamferBuilderIsTwoDists`).

---

### `ChamferBuilder.edge(contour:index:)`

Get edge `index` in contour `contour` (both 1-based) as a `Shape`.

```swift
public func edge(contour: Int, index: Int) -> Shape?
```

- **Returns:** The edge as a `Shape`, or `nil` when either index is outside its range (#3523): the
  contour in `1...contourCount`, the edge in `1...edgeCount(contour:)`.
- **OCCT:** `BRepFilletAPI_MakeChamfer::Edge` (via `OCCTChamferBuilderEdge`).

---

### `ChamferBuilder.firstVertex(contour:)`

Get the first vertex of a contour (1-based) as a `Shape`.

```swift
public func firstVertex(contour: Int) -> Shape?
```

Answers `nil` for a contour that does not exist (#3523); `lastVertex(contour:)` does too.

- **OCCT:** `BRepFilletAPI_MakeChamfer::FirstVertex` (via `OCCTChamferBuilderFirstVertex`).

---

### `ChamferBuilder.lastVertex(contour:)`

Get the last vertex of a contour (1-based) as a `Shape`.

```swift
public func lastVertex(contour: Int) -> Shape?
```

- **OCCT:** `BRepFilletAPI_MakeChamfer::LastVertex` (via `OCCTChamferBuilderLastVertex`).

---

### `ChamferBuilder.contour(for:)`

Get the contour index for an edge (returns 0 if not found).

```swift
public func contour(for edge: Edge) -> Int
```

- **OCCT:** `BRepFilletAPI_MakeChamfer::Contour` (via `OCCTChamferBuilderContour`).

---

### `ChamferBuilder.abscissa(contour:vertex:)`

Curvilinear abscissa of a vertex on a contour (1-based).

```swift
public func abscissa(contour: Int, vertex: Shape) -> Double
```

Answers `-1` for a contour that does not exist, the value OCCT documents for an index outside its
table (#3523); `relativeAbscissa(contour:vertex:)` does too.

- **OCCT:** `BRepFilletAPI_MakeChamfer::Abscissa` (via `OCCTChamferBuilderAbscissa`).

---

### `ChamferBuilder.relativeAbscissa(contour:vertex:)`

Relative abscissa (0–1) of a vertex on a contour (1-based).

```swift
public func relativeAbscissa(contour: Int, vertex: Shape) -> Double
```

- **OCCT:** `BRepFilletAPI_MakeChamfer::RelativeAbscissa` (via `OCCTChamferBuilderRelativeAbscissa`).

---

## FilletBuilder completions

Additional inspection and mutation methods on `FilletBuilder`.

### `FilletBuilder.setRadius(_:contour:edge:)`

Set a radius on a specific edge in a contour (1-based, `1...contourCount`).

```swift
@discardableResult
public func setRadius(_ radius: Double, contour: Int, edge: Edge) -> Bool
```

Returns `false`, and changes nothing, for a contour that does not exist and for an edge the contour
does not hold. `0` and the negatives used to re-radius contour 1, an index past the end answered
`true` for a write that never happened (#3518), and the radius of an edge the contour does not hold
was written at the start of the contour (#3604).

Also `false` for a radius that is not finite and above 0 (#3613).

- **OCCT:** `BRepFilletAPI_MakeFillet::SetRadius` on edge (via `OCCTFilletBuilderSetRadiusOnEdge`).

---

### `FilletBuilder.setRadius(_:contour:vertex:)`

Set a radius at a specific vertex in a contour (1-based, `1...contourCount`).

```swift
@discardableResult
public func setRadius(_ radius: Double, contour: Int, vertex: Shape) -> Bool
```

Returns `false`, and changes nothing, for a contour that does not exist (#3518), for a vertex that
is not on the contour (#3604), and for a contour that holds a `build()` or a `simulate(contour:)`
result, until `reset()` (#3524).

Also `false` for a radius that is negative, NaN or infinite. 0 is allowed at a vertex, where the
blend closes to a point (#3613).

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let builder = FilletBuilder(shape: box)!
builder.addEdge(box.edges()[0], radius: 1)
let vertex = builder.firstVertex(contour: 1)!
print(builder.setRadius(2, contour: 1, vertex: vertex))   // true: nothing has run yet
_ = builder.build()
print(builder.setRadius(3, contour: 1, vertex: vertex))   // false: built, reset() first
```

- **OCCT:** `BRepFilletAPI_MakeFillet::SetRadius` at vertex (via `OCCTFilletBuilderSetRadiusAtVertex`).

---

### `FilletBuilder.setTwoRadii(_:_:contour:edgeInContour:)`

Set two evolving radii on a specific edge in a contour (both 1-based: `contour` in
`1...contourCount`, `edgeInContour` in `1...edgeCount(contour:)`).

```swift
@discardableResult
public func setTwoRadii(_ r1: Double, _ r2: Double, contour: Int, edgeInContour: Int) -> Bool
```

Returns `false`, and changes nothing, when either index is outside its range. `0` is not an edge:
OCCT reads it as an absolute abscissa, and an index past the contour's edges reads the spine's
abscissa table out of bounds (#3518). Also `false` for a contour that holds a `build()` or a
`simulate(contour:)` result, until `reset()` (#3524).

Also `false` for a negative, NaN or infinite radius, and for two radii of 0 (#3613).

- **OCCT:** `BRepFilletAPI_MakeFillet::SetRadius` two-radius variant (via `OCCTFilletBuilderSetTwoRadii`).

---

### `FilletBuilder.contour(for:)`

Get the contour index for an edge (returns 0 if not found).

```swift
public func contour(for edge: Edge) -> Int
```

- **OCCT:** `BRepFilletAPI_MakeFillet::Contour` (via `OCCTFilletBuilderContour`).

---

### `FilletBuilder.edge(contour:index:)`

Get edge `index` in contour `contour` (both 1-based) as a `Shape`.

```swift
public func edge(contour: Int, index: Int) -> Shape?
```

Returns `nil` when `contour` is outside `1...contourCount` or `index` is outside
`1...edgeCount(contour:)`. OCCT checks neither: `0` faulted and an index past the end answered a
stale node or memory that is not an edge (#3518).

- **OCCT:** `BRepFilletAPI_MakeFillet::Edge` (via `OCCTFilletBuilderEdge`).

---

### `FilletBuilder.firstVertex(contour:)`

Get the first vertex of a contour (1-based, `1...contourCount`) as a `Shape`.

```swift
public func firstVertex(contour: Int) -> Shape?
```

Returns `nil` for a contour that does not exist (#3518).

- **OCCT:** `BRepFilletAPI_MakeFillet::FirstVertex` (via `OCCTFilletBuilderFirstVertex`).

---

### `FilletBuilder.lastVertex(contour:)`

Get the last vertex of a contour (1-based, `1...contourCount`) as a `Shape`.

```swift
public func lastVertex(contour: Int) -> Shape?
```

Returns `nil` for a contour that does not exist (#3518).

- **OCCT:** `BRepFilletAPI_MakeFillet::LastVertex` (via `OCCTFilletBuilderLastVertex`).

---

### `FilletBuilder.abscissa(contour:vertex:)`

Curvilinear abscissa of a vertex on a contour (1-based, `1...contourCount`).

```swift
public func abscissa(contour: Int, vertex: Shape) -> Double
```

Answers `-1` for a contour that does not exist (#3518).

- **OCCT:** `BRepFilletAPI_MakeFillet::Abscissa` (via `OCCTFilletBuilderAbscissa`).

---

### `FilletBuilder.relativeAbscissa(contour:vertex:)`

Relative abscissa (0 to 1) of a vertex on a contour (1-based, `1...contourCount`).

```swift
public func relativeAbscissa(contour: Int, vertex: Shape) -> Double
```

Answers `-1` for a contour that does not exist (#3518).

- **OCCT:** `BRepFilletAPI_MakeFillet::RelativeAbscissa` (via `OCCTFilletBuilderRelativeAbscissa`).

---

### `FilletBuilder.isClosedAndTangent(contour:)`

Whether a contour (1-based, `1...contourCount`) is closed and tangent at its closure.

```swift
public func isClosedAndTangent(contour: Int) -> Bool
```

Answers `false` for a contour that does not exist (#3518).

- **OCCT:** `BRepFilletAPI_MakeFillet::ClosedAndTangent` (via `OCCTFilletBuilderClosedAndTangent`).

---

### `FilletBuilder.isClosed(contour:)`

Whether a contour (1-based, `1...contourCount`) is closed.

```swift
public func isClosed(contour: Int) -> Bool
```

Answers `false` for a contour that does not exist (#3518).

- **OCCT:** `BRepFilletAPI_MakeFillet::Closed` (via `OCCTFilletBuilderClosed`).

---

### `FilletBuilder.surfaceCount`

Number of fillet surfaces computed after build.

```swift
public var surfaceCount: Int { get }
```

Answers `0` unless the last `build()` completed: the builder was never built, the build was
declined (`faultyContourCount` says how many contours the kernel refused), there was no contour to
build, or `reset()` has been called since. OCCT reads this count from a data structure that exists
only once a build got that far, and reading it on any of those builders used to fault the process
uncatchably (#3516, upstream `Open-Cascade-SAS/OCCT#1716`).

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let edge = box.edges()[0]

let declined = FilletBuilder(shape: box)!
declined.addEdge(edge, radius: 20)           // far past half a face width
_ = declined.build()                         // nil: the builder refused it
print(declined.surfaceCount)                 // 0, and faultyContourCount is 1

let built = FilletBuilder(shape: box)!
built.addEdge(edge, radius: 1)
_ = built.build()                            // the filleted box
print(built.surfaceCount)                    // 2
```

- **OCCT:** `BRepFilletAPI_MakeFillet::NbSurfaces` (via `OCCTFilletBuilderNbSurfaces`), read only
  while `IsDone()` is true.

---

### `FilletBuilder.computedSurfaceCount(contour:)`

Number of computed fillet surfaces for a contour (1-based, `1...contourCount`).

```swift
public func computedSurfaceCount(contour: Int) -> Int
```

Answers `0` for a contour that does not exist (#3518). It reads the contour's last `build()` or
`simulate(contour:)`, and answers `0` if there has been none since `reset()`.

- **OCCT:** `BRepFilletAPI_MakeFillet::NbComputedSurfaces` (via `OCCTFilletBuilderNbComputedSurfaces`).

---

### `FilletBuilder.stripeStatus(contour:)`

Error status for a contour (1-based, `1...contourCount`), returned as `ChFiDS_ErrorStatus` encoded
as `Int`.

```swift
public func stripeStatus(contour: Int) -> Int
```

- **Returns:** `0` = no error; other values correspond to `ChFiDS_ErrorStatus` enumerators; `-1`
  for a contour that does not exist.
- **Which run:** the contour's last `build()` or `simulate(contour:)`, until the next one or
  `reset()`.

OCCT walks its stripe list for the index and dereferences the stripe whether or not it found one,
so any index outside the range faulted the process before #3518.

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let builder = FilletBuilder(shape: box)!
builder.addEdge(box.edges()[0], radius: 1)
print(builder.stripeStatus(contour: 1))   // 0
print(builder.stripeStatus(contour: 2))   // -1: past contourCount, not a crash
```

- **OCCT:** `BRepFilletAPI_MakeFillet::StripeStatus` (via `OCCTFilletBuilderStripeStatus`), read
  only for a contour in `1...NbContours()`.

---

### `FilletBuilder.faultyContour(index:)`

Get the faulty contour index for the i-th fault (1-based, `1...faultyContourCount`).

```swift
public func faultyContour(index: Int) -> Int
```

An index outside that range answers `0`. OCCT already did; only the conversion to a C integer is
clamped (#3518).

- **OCCT:** `BRepFilletAPI_MakeFillet::FaultyContour` (via `OCCTFilletBuilderFaultyContour`).

---

### `FilletBuilder.faultyVertex(index:)`

Get the faulty vertex for the i-th fault (1-based, `1...faultyVertexCount`).

```swift
public func faultyVertex(index: Int) -> Shape?
```

An index outside that range answers `nil`. OCCT already did; only the conversion to a C integer is
clamped (#3518).

- **OCCT:** `BRepFilletAPI_MakeFillet::FaultyVertex` (via `OCCTFilletBuilderFaultyVertex`).

---

## WireAnalyzer

Analyzer for wire geometry and topology, wrapping `ShapeAnalysis_Wire`.

### `WireAnalyzer.init?(wire:face:precision:)`

Create a wire analyzer from a wire shape, a face it lies on, and precision.

```swift
public init?(wire: Wire, face: Shape, precision: Double = 1e-7)
```

- **Parameters:**
  - `wire`: the wire to analyse.
  - `face`: the face context (used for 2D checks).
  - `precision`: geometric precision (default `1e-7`).
- **Returns:** `nil` if initialisation fails.
- **OCCT:** `ShapeAnalysis_Wire` (via `OCCTWireAnalyzerCreate`).
- **Example:**
  ```swift
  if let face = Shape.box(width: 10, height: 10, depth: 1)?.faces().first.flatMap(Shape.fromFace),
     let wire = Wire.rectangle(width: 5, height: 5),
     let analyzer = WireAnalyzer(wire: wire, face: face) {
      _ = analyzer.perform()
      print("self-intersects:", analyzer.checkSelfIntersection())
  }
  ```

---

### `WireAnalyzer.perform()`

Run all checks (order, small, connected, degenerated, self-intersection, lacking, closed).

```swift
public func perform() -> Bool
```

- **Returns:** `true` if all checks pass.
- **OCCT:** `ShapeAnalysis_Wire::Perform` (via `OCCTWireAnalyzerPerform`).

---

### `WireAnalyzer.checkOrder()`

Check edge ordering (each edge's start matches the previous edge's end).

```swift
public func checkOrder() -> Bool
```

- **OCCT:** `ShapeAnalysis_Wire::CheckOrder` (via `OCCTWireAnalyzerCheckOrder`).

---

### `WireAnalyzer.checkConnected(edgeNum:)`

Check if edge `edgeNum` (1-based) is connected to the previous one.

```swift
public func checkConnected(edgeNum: Int) -> Bool
```

- **OCCT:** `ShapeAnalysis_Wire::CheckConnected` (via `OCCTWireAnalyzerCheckConnected`).

---

### `WireAnalyzer.checkSmall(edgeNum:)`

Check if edge `edgeNum` (1-based) is degenerate-small (shorter than precision).

```swift
public func checkSmall(edgeNum: Int) -> Bool
```

- **OCCT:** `ShapeAnalysis_Wire::CheckSmall` (via `OCCTWireAnalyzerCheckSmall`).

---

### `WireAnalyzer.checkDegenerated(edgeNum:)`

Check if edge `edgeNum` (1-based) is topologically degenerated.

```swift
public func checkDegenerated(edgeNum: Int) -> Bool
```

- **OCCT:** `ShapeAnalysis_Wire::CheckDegenerated` (via `OCCTWireAnalyzerCheckDegenerated`).

---

### `WireAnalyzer.checkGap3d(edgeNum:)`

Check for a 3D gap at edge `edgeNum` (1-based; pass `0` to check all edges).

```swift
public func checkGap3d(edgeNum: Int = 0) -> Bool
```

- **OCCT:** `ShapeAnalysis_Wire::CheckGap3d` (via `OCCTWireAnalyzerCheckGap3d`).

---

### `WireAnalyzer.checkGap2d(edgeNum:)`

Check for a 2D gap at edge `edgeNum` (1-based; pass `0` to check all edges).

```swift
public func checkGap2d(edgeNum: Int = 0) -> Bool
```

- **OCCT:** `ShapeAnalysis_Wire::CheckGap2d` (via `OCCTWireAnalyzerCheckGap2d`).

---

### `WireAnalyzer.checkSeam(edgeNum:)`

Check if edge `edgeNum` (1-based) is a seam edge.

```swift
public func checkSeam(edgeNum: Int) -> Bool
```

- **OCCT:** `ShapeAnalysis_Wire::CheckSeam` (via `OCCTWireAnalyzerCheckSeam`).

---

### `WireAnalyzer.checkLacking(edgeNum:)`

Check if edge `edgeNum` (1-based) is lacking (missing a 2D curve on the face).

```swift
public func checkLacking(edgeNum: Int) -> Bool
```

- **OCCT:** `ShapeAnalysis_Wire::CheckLacking` (via `OCCTWireAnalyzerCheckLacking`).

---

### `WireAnalyzer.checkSelfIntersection()`

Check whether the wire self-intersects.

```swift
public func checkSelfIntersection() -> Bool
```

- **OCCT:** `ShapeAnalysis_Wire::CheckSelfIntersection` (via `OCCTWireAnalyzerCheckSelfIntersection`).

---

### `WireAnalyzer.checkClosed()`

Check whether the wire is topologically closed.

```swift
public func checkClosed() -> Bool
```

- **OCCT:** `ShapeAnalysis_Wire::CheckClosed` (via `OCCTWireAnalyzerCheckClosed`).

---

### `WireAnalyzer.minDistance3d`

The minimum 3D gap distance found across all checked edges.

```swift
public var minDistance3d: Double { get }
```

- **OCCT:** `ShapeAnalysis_Wire::MinDistance3d` (via `OCCTWireAnalyzerMinDistance3d`).

---

### `WireAnalyzer.maxDistance3d`

The maximum 3D gap distance found across all checked edges.

```swift
public var maxDistance3d: Double { get }
```

- **OCCT:** `ShapeAnalysis_Wire::MaxDistance3d` (via `OCCTWireAnalyzerMaxDistance3d`).

---

### `WireAnalyzer.edgeCount`

Number of edges in the wire.

```swift
public var edgeCount: Int { get }
```

- **OCCT:** `ShapeAnalysis_Wire::NbEdges` (via `OCCTWireAnalyzerNbEdges`).

---

### `WireAnalyzer.isLoaded`

Whether the wire is loaded into the analyzer.

```swift
public var isLoaded: Bool { get }
```

- **OCCT:** `ShapeAnalysis_Wire::IsLoaded` (via `OCCTWireAnalyzerIsLoaded`).

---

### `WireAnalyzer.isReady`

Whether the analyzer is ready (wire and face both loaded).

```swift
public var isReady: Bool { get }
```

- **OCCT:** `ShapeAnalysis_Wire::IsReady` (via `OCCTWireAnalyzerIsReady`).

---

## FilletBuilder completions (v0.126.0)

Advanced parameter and simulation controls for `FilletBuilder`.

### `FilletBuilder.setParams(tang:tesp:t2d:tApp3d:tApp2d:fleche:)`

Set fillet tolerances for the builder.

```swift
public func setParams(tang: Double, tesp: Double, t2d: Double,
                      tApp3d: Double, tApp2d: Double, fleche: Double)
```

- **Parameters:** `tang`, tangency tolerance; `tesp`, surface tolerance; `t2d`, 2D tolerance; `tApp3d`, 3D approximation tolerance; `tApp2d`, 2D approximation tolerance; `fleche`, sag for approximation.
- **OCCT:** `BRepFilletAPI_MakeFillet::SetParams` (via `OCCTFilletBuilderSetParams`).

---

### `FilletBuilder.setContinuity(_:angularTolerance:)`

Set the fillet surface continuity: `0`=C0, `1`=C1, `2`=C2.

```swift
public func setContinuity(_ internalContinuity: Int, angularTolerance: Double)
```

- **Parameters:** `internalContinuity`, target continuity class; `angularTolerance`, angular tolerance for the join.
- **OCCT:** `BRepFilletAPI_MakeFillet::SetContinuity` (via `OCCTFilletBuilderSetContinuity`).

---

### `FilletBuilder.setFilletShape(_:)`

Set the fillet shape type: `0`=Rational, `1`=QuasiAngular, `2`=Polynomial.

```swift
public func setFilletShape(_ filletShape: Int)
```

- **OCCT:** `BRepFilletAPI_MakeFillet::SetFilletShape` (via `OCCTFilletBuilderSetFilletShape`).

---

### `FilletBuilder.filletShape`

Get the current fillet shape type: `0`=Rational, `1`=QuasiAngular, `2`=Polynomial.

```swift
public var filletShape: Int { get }
```

- **OCCT:** `BRepFilletAPI_MakeFillet::GetFilletShape` (via `OCCTFilletBuilderGetFilletShape`).

---

### `FilletBuilder.resetContour(_:)`

Reset radius info on a specific contour (1-based, `1...contourCount`).

```swift
public func resetContour(_ contourIndex: Int)
```

Does nothing for a contour that does not exist. `0` and the negatives used to reset contour 1, and
any index faulted on a builder with no contour (#3518).

The contour is left with no radius, so `build()` answers `nil` (#3367) and `simulate(contour:)` runs
nothing on it (#3590), until it is given a radius again, anywhere on it: OCCT faults the process on
a contour with none in both.

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let builder = FilletBuilder(shape: box)!
builder.addEdge(box.edges()[0], radius: 1)
builder.resetContour(0)             // no contour 0: contour 1 keeps its radius
print(builder.radius(contour: 1))   // 1.0
```

- **OCCT:** `BRepFilletAPI_MakeFillet::ResetContour` (via `OCCTFilletBuilderResetContour`).

---

### `FilletBuilder.simulate(contour:)`

Simulate filleting on a contour, computes cross-sections without building the final shape.

```swift
public func simulate(contour: Int)
```

- **Parameters:** `contour`, 1-based contour index, `1...contourCount`. An index outside that range
  does nothing.
- **A contour with no radius:** the state `resetContour(_:)` leaves. It is not simulated, because
  OCCT faults the process on it (#3590): `ChFiDS_FilSpine::Reset` reads the first of the contour's
  radii with no test that there is one. One radius anywhere on the contour, at one vertex or on one
  edge of a tangent chain, is enough. A refused call is not a run, so `stripeStatus(contour:)`,
  `computedSurfaceCount(contour:)` and `simulatedSurfaceCount(contour:)` answer as they did before
  it.

  ```swift
  let box = Shape.box(width: 10, height: 10, depth: 10)!
  let edge = box.edges()[0]
  let builder = FilletBuilder(shape: box)!
  builder.addEdge(edge, radius: 1)
  builder.resetContour(1)
  builder.simulate(contour: 1)                       // nothing runs
  print(builder.simulatedSurfaceCount(contour: 1))   // 0
  builder.setRadius(1, contour: 1, edge: edge)
  builder.simulate(contour: 1)
  print(builder.simulatedSurfaceCount(contour: 1))   // 1
  ```
- **Declined simulations:** the call returns normally whether or not the simulation completes, so
  `stripeStatus(contour:)` is how to tell. A simulation OCCT declines partway keeps the surfaces it
  had computed and sets the status to `3`, which since OCCT 8.0.2 is what a blend reports when it
  reaches a vertex whose neighbour face holds no edge to follow. `build()` reports the same contour
  through `faultyContourCount`.
- **OCCT:** `BRepFilletAPI_MakeFillet::Simulate` (via `OCCTFilletBuilderSimulate`).

---

### `FilletBuilder.simulatedSurfaceCount(contour:)`

Get the number of simulated surfaces for a contour (1-based) after `simulate(contour:)`.

```swift
public func simulatedSurfaceCount(contour: Int) -> Int
```

Answers `0` while the contour holds no surface data: the builder was never built or simulated,
`reset()` has been called since, the simulation was declined before it computed anything, or
`contour` names no contour. A simulation that fails partway keeps the surfaces it had computed and
counts them, so read `stripeStatus(contour:)` first (see `simulate(contour:)`). OCCT
reads this count from a sequence that only `build()` or `simulate(contour:)` creates for a contour,
and reading it before either had run, or after a reset, used to fault the process uncatchably
(#3519). A contour keeps the count of its last `build()` or `simulate(contour:)` until the next one
or `reset()`.

```swift
let box = Shape.box(width: 10, height: 10, depth: 10)!
let builder = FilletBuilder(shape: box)!
builder.addEdge(box.edges()[0], radius: 1)

print(builder.simulatedSurfaceCount(contour: 1))   // 0: nothing has run on it yet
builder.simulate(contour: 1)
print(builder.simulatedSurfaceCount(contour: 1))   // 1: one fillet face on a box edge
builder.reset()
print(builder.simulatedSurfaceCount(contour: 1))   // 0: reset discards the surface data
```

- **OCCT:** `BRepFilletAPI_MakeFillet::NbSurf` (via `OCCTFilletBuilderNbSimulatedSurf`), read only
  while `NbComputedSurfaces` for the same contour is above 0.
- **Example:**
  ```swift
  guard let box = Shape.box(width: 30, height: 30, depth: 30),
        let builder = FilletBuilder(shape: box) else { return }
  let edge = box.edges().first!
  _ = builder.addEdge(edge, radius: 3.0)
  builder.simulate(contour: 1)
  print("simulated sections:", builder.simulatedSurfaceCount(contour: 1))
  ```

---

## GLTF Import/Export

glTF/GLB import on `Shape` and `Document`, plus glTF/GLB export on `Exporter` and `Document`.

### `Shape.loadGLTF(fromPath:)`

Load a shape from a glTF or GLB file path.

```swift
public static func loadGLTF(fromPath path: String) -> Shape?
```

- **Parameters:** `path`, file system path to a `.gltf` or `.glb` file.
- **Returns:** The imported shape, or `nil` on failure.
- **OCCT:** `RWGltf_CafReader` (via `OCCTImportGLTF`).
- **Note:** Colors and materials are not preserved; use `Document.loadGLTF(fromPath:)` to retain those.

---

### `Shape.loadGLTF(from:)`

Load a shape from a glTF or GLB file URL.

```swift
public static func loadGLTF(from url: URL) -> Shape?
```

- **OCCT:** `RWGltf_CafReader` (via `OCCTImportGLTF`).
- **Example:**
  ```swift
  let url = URL(fileURLWithPath: "/tmp/model.glb")
  if let shape = Shape.loadGLTF(from: url) {
      print("loaded shape valid:", shape.isValid)
  }
  ```

---

### `Exporter.writeGLTF(shape:to:binary:deflection:)`

Export a shape to glTF or GLB format.

```swift
public static func writeGLTF(shape: Shape, to url: URL, binary: Bool = true, deflection: Double = 0.1) throws
```

- **Parameters:**
  - `shape`: shape to export (meshed internally by the bridge).
  - `url`: output file URL (`.gltf` or `.glb`).
  - `binary`: `true` writes binary GLB; `false` writes text glTF.
  - `deflection`: mesh linear deflection tolerance.
- **Throws:** `Exporter.ExportError.exportFailed` if writing fails.
- **OCCT:** `RWGltf_CafWriter` (via `OCCTExportGLTF`).
- **Example:**
  ```swift
  guard let box = Shape.box(width: 10, height: 10, depth: 10) else { return }
  let out = URL(fileURLWithPath: "/tmp/box.glb")
  try Exporter.writeGLTF(shape: box, to: out, binary: true, deflection: 0.05)
  ```

---

### `Document.loadGLTF(fromPath:)`

Load a glTF or GLB file into an XDE document, preserving names, materials, and colors.

```swift
public static func loadGLTF(fromPath path: String) -> Document?
```

- **Parameters:** `path`, file system path to a `.gltf` or `.glb` file.
- **Returns:** A `Document` with the assembly hierarchy, or `nil` on failure.
- **OCCT:** `RWGltf_CafReader` into `TDocStd_Document` (via `OCCTDocumentLoadGLTF`).

---

### `Document.loadGLTF(from:)`

Load a glTF or GLB file URL into an XDE document.

```swift
public static func loadGLTF(from url: URL) -> Document?
```

- **OCCT:** `RWGltf_CafReader` (via `OCCTDocumentLoadGLTF`).
- **Example:**
  ```swift
  let url = URL(fileURLWithPath: "/tmp/model.glb")
  if let doc = Document.loadGLTF(from: url) {
      for node in doc.rootNodes {
          print(node.name ?? "<unnamed>")
      }
  }
  ```

---

### `Document.writeGLTF(to:binary:)`

Write this XDE document to glTF or GLB format.

```swift
public func writeGLTF(to url: URL, binary: Bool = true) -> Bool
```

- **Parameters:**
  - `url`: output file URL (`.gltf` or `.glb`).
  - `binary`: `true` writes binary GLB; `false` writes text glTF.
- **Returns:** `true` if the file was written successfully.
- **OCCT:** `RWGltf_CafWriter` (via `OCCTDocumentWriteGLTF`).
- **Example:**
  ```swift
  let doc = try Document.load(from: stepURL)
  let glb = URL(fileURLWithPath: "/tmp/out.glb")
  if doc.writeGLTF(to: glb) {
      print("exported GLB to", glb.path)
  }
  ```
