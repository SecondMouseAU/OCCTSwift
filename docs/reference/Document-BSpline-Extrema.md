---
title: Document. BSpline/Bezier Methods & Extrema
parent: API Reference
---

# Document. BSpline/Bezier Methods & Extrema

This page covers `Sources/OCCTSwift/Document.swift`'s v0.106–v0.109 additions: topology-flag extensions on `Shape`, continuity properties on `Curve3D`/`Curve2D`/`Surface`, the BSpline and Bezier nested namespaces on those types, `BRepTools`/`BRepLib` utilities, `MakeFace` convenience factories, `SewingBuilder`, `HatchBuilder`, edge/face/vertex extraction, the full `Extrema` family (`ExtremaElC`, `ExtremaElCS`, `ExtremaElSS`, `ExtremaPointCurve`, `ExtremaPointSurface`), and the `TrigRoots` solver.

See the [Document index page](Document.md) for the full split-chunk table of contents.

## Topics

- [Shape Topology Extensions](#shape-topology-extensions) · [Curve3D/Curve2D/Surface Continuity](#curve3dcurve2dsurface-continuity) · [Geom_BSplineCurve Methods](#geom_bsplinecurve-methods) · [Geom_BSplineSurface Methods](#geom_bsplinesurface-methods) · [Geom2d_BSplineCurve Methods](#geom2d_bsplinecurve-methods) · [Bezier Curve Methods](#bezier-curve-methods) · [BRepTools/BRepLib Utilities](#breptools-breplib-utilities) · [MakeFace Extras](#makeface-extras) · [Sewing](#sewing) · [Hatch_Hatcher](#hatch_hatcher) · [Edge/Face Extraction](#edgeface-extraction) · [Extrema Elementary Distances](#extrema-elementary-distances) · [math_TrigonometricFunctionRoots](#math_trigonometricfunctionroots)

---

## Shape Topology Extensions

Extensions on `Shape` exposing `TopoDS_Shape` orientation flags and topology identity checks (v0.106.0).

### `Shape.Orientation`

Orientation enumeration mirroring `TopAbs_Orientation`.

```swift
public enum Orientation: Int32, Sendable {
    case forward = 0
    case reversed = 1
    case `internal` = 2
    case external = 3
}
```

| Case | Meaning |
|---|---|
| `.forward` | Sub-shape traversed in its natural direction (`TopAbs_FORWARD`). |
| `.reversed` | Sub-shape traversed against its natural direction (`TopAbs_REVERSED`). |
| `.internal` | Sub-shape used for construction only, ignored by most boundary algorithms (`TopAbs_INTERNAL`). |
| `.external` | Sub-shape lies outside the normal boundary role, ignored by most boundary algorithms (`TopAbs_EXTERNAL`). |

---

#### `Shape.Orientation.external`

- **OCCT:** `TopAbs_Orientation`.

---

### `orientation`

Read the current orientation of the shape.

```swift
public var orientation: Orientation
```

- **Returns:** One of `.forward`, `.reversed`, `.internal`, `.external`; defaults to `.forward` if the raw value is unrecognised.
- **OCCT:** `TopoDS_Shape::Orientation`.
- **Example:**
  ```swift
  if let box = Shape.box(width: 10, height: 10, depth: 10) {
      print(box.orientation) // .forward
  }
  ```

---

### `setOrientation(_:)`

Mutate the orientation flag of the shape in-place.

```swift
public func setOrientation(_ orient: Orientation)
```

- **Parameters:** `orient`, new orientation.
- **OCCT:** `TopoDS_Shape::Orientation(TopAbs_Orientation)`.

---

### `reversed`

Return a copy of the shape with reversed orientation.

```swift
public var reversed: Shape?
```

- **Returns:** A new `Shape` with `.reversed` orientation, or `nil` on failure.
- **OCCT:** `TopoDS_Shape::Reversed`.
- **Example:**
  ```swift
  if let box = Shape.box(width: 5, height: 5, depth: 5),
     let r = box.reversed {
      // r.orientation == .reversed
  }
  ```

---

### `complemented`

Return a copy of the shape with complemented (toggled) orientation.

```swift
public var complemented: Shape?
```

- **Returns:** A new `Shape` with toggled orientation, or `nil` on failure.
- **OCCT:** `TopoDS_Shape::Complemented`.

---

### `composed(with:)`

Return a copy of the shape with orientation composed with the given value.

```swift
public func composed(with orient: Orientation) -> Shape?
```

- **Parameters:** `orient`, orientation to compose with.
- **Returns:** A new composed `Shape`, or `nil` on failure.
- **OCCT:** `TopoDS_Shape::Composed`.

---

### `isFree`

Whether the shape's `Free` flag is set.

```swift
public var isFree: Bool
```

- **OCCT:** `TopoDS_Shape::Free`.

---

### `isModified`

Whether the shape's `Modified` flag is set.

```swift
public var isModified: Bool
```

- **OCCT:** `TopoDS_Shape::Modified`.

---

### `isChecked`

Whether the shape's `Checked` flag is set.

```swift
public var isChecked: Bool
```

- **OCCT:** `TopoDS_Shape::Checked`.

---

### `isOrientable`

Whether the shape's `Orientable` flag is set.

```swift
public var isOrientable: Bool
```

- **OCCT:** `TopoDS_Shape::Orientable`.

---

### `isInfinite`

Whether the shape's `Infinite` flag is set.

```swift
public var isInfinite: Bool
```

- **OCCT:** `TopoDS_Shape::Infinite`.

---

### `isConvex`

Whether the shape's `Convex` flag is set.

```swift
public var isConvex: Bool
```

- **OCCT:** `TopoDS_Shape::Convex`.

---

### `isNull`

Whether the shape has a null underlying `TShape`.

```swift
public var isNull: Bool
```

- **OCCT:** `TopoDS_Shape::IsNull`.
- **Note:** this is the test for a shape produced by `Shape.nullified`, and the only query that
  separates "this shape is null" from a real negative: every type and flag query answers `false`,
  `.unknown` or `nil` for a null shape, the same way it answers for a real shape of another type
  (#1026).
- **Renamed in #1034, and the old name is gone.** It was `isEmptyShape`, which read as "has no
  sub-shapes" and did not mean that: `Shape.emptied` (`TopoDS_Shape::EmptyCopied`) drops the
  sub-shapes while keeping the type, so `isNull` is `false` for its result even though it has no
  content. `v4.0.0-beta.1` shipped the rename with `isEmptyShape` kept as a deprecated alias, and
  the alias has since been removed: `isEmptyShape` is a compile error now, and `isNull` is the
  same predicate under the name that says what it tests.

---

### `isPartner(with:)`

Test whether two shapes share the same underlying `TShape` (same geometry, potentially different location/orientation).

```swift
public func isPartner(with other: Shape) -> Bool
```

- **Parameters:** `other`, shape to compare.
- **OCCT:** `TopoDS_Shape::IsPartner`.

---

### `isEqual(to:)`

Test full topological equality: same `TShape`, same location, same orientation.

```swift
public func isEqual(to other: Shape) -> Bool
```

- **Parameters:** `other`, shape to compare.
- **OCCT:** `TopoDS_Shape::IsEqual`.

---

### `nbChildren`

Number of direct child sub-shapes.

```swift
public var nbChildren: Int
```

- **OCCT:** `TopoDS_Shape::NbChildren()`, which forwards to `TopoDS_TShape::NbChildren()` (via
  `OCCTShapeNbChildren`). Not `TopoDS_Iterator`, which this entry used to name: no iterator is
  constructed, and `NbChildren()` counts the `TShape`'s stored children directly. (#808)

---

### `hashCode`

Hash code of the shape.

```swift
public var hashCode: Int
```

- **OCCT:** `TopoDS_Shape::HashCode`.

---

## Curve3D/Curve2D/Surface Continuity

Continuity integer accessors added to `Curve3D`, `Curve2D`, and `Surface` (v0.106.0). The integer is
a raw `GeomAbs_Shape` ordinal, in that enum's own declared order, which interleaves the geometric
classes with the parametric ones:

| ordinal | 0 | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|---|
| class | C0 | G1 | C1 | G2 | C2 | C3 | CN |

> This page previously documented the encoding as `0 = C0, 1 = C1, 2 = C2, 3 = C3, 4 = CN, 5 = G1,
> 6 = G2`. That was never what a `static_cast` of `GeomAbs_Shape` produces, it was a copy of the
> incorrect doc comment that let `continuity` and the retired `continuityOrder` disagree unnoticed
> until #485. Prefer `continuityClass`, which names the cases, and `continuityClass.satisfies(_:)`
> for a continuity floor; a raw ordinal compared against a hand-written constant is the defect
> #619 was filed about.

### `Curve3D.continuity`

Global geometric continuity of the 3D curve, as a raw `GeomAbs_Shape` ordinal.

```swift
public var continuity: Int
```

- **OCCT:** `Geom_Curve::Continuity`.
- **Example:**
  ```swift
  if let c = Curve3D.circle(center: .zero, normal: SIMD3(0, 0, 1), radius: 5) {
      print(c.continuity)        // 6. CN, infinitely differentiable
      print(c.continuityClass)   // .cN
  }
  ```

---

### `Curve2D.continuity`

Global geometric continuity of the 2D curve, as a raw `GeomAbs_Shape` ordinal (see the table above).

```swift
public var continuity: Int
```

- **OCCT:** `Geom2d_Curve::Continuity`.

---

### `Surface.continuity`

Global geometric continuity of the surface, as a raw `GeomAbs_Shape` ordinal (see the table above).

```swift
public var continuity: Int
```

- **OCCT:** `Geom_Surface::Continuity`.

---

### `Surface.nBounds`

Number of contiguous spans in the U and V parametric directions.

```swift
public var nBounds: (uSpans: Int, vSpans: Int)
```

- **Returns:** A tuple `(uSpans, vSpans)` reporting how many knot intervals exist in each direction. Always `(1, 1)` for analytic surfaces.
- **OCCT:** `Geom_BSplineSurface::NbUPoles`/`NbVPoles` count derivation (bridge-specific).

---

## Geom_BSplineCurve Methods

`Curve3D.BSpline` is a nested struct exposing low-level knot/pole manipulation for `Geom_BSplineCurve`-backed curves (v0.107.0). Access via `curve.bspline`. All members silently return zero/false/empty if the curve is not a BSpline.

### `Curve3D.BSpline.knotCount`

Number of distinct knot values.

```swift
public var knotCount: Int
```

- **OCCT:** `Geom_BSplineCurve::NbKnots`.

---

### `Curve3D.BSpline.poleCount`

Number of control points.

```swift
public var poleCount: Int
```

- **OCCT:** `Geom_BSplineCurve::NbPoles`.

---

### `Curve3D.BSpline.degree`

Polynomial degree of the curve.

```swift
public var degree: Int
```

- **OCCT:** `Geom_BSplineCurve::Degree`.

---

### `Curve3D.BSpline.isRational`

Whether the BSpline is rational (has non-uniform weights).

```swift
public var isRational: Bool
```

- **OCCT:** `Geom_BSplineCurve::IsRational`.

---

### `Curve3D.BSpline.knots`

All distinct knot parameter values.

```swift
public var knots: [Double]
```

- **Returns:** Array of length `knotCount`, or empty if not a BSpline.
- **OCCT:** `Geom_BSplineCurve::Knots`.

---

### `Curve3D.BSpline.multiplicities`

Multiplicity of each knot.

```swift
public var multiplicities: [Int]
```

- **Returns:** Array of length `knotCount`, or empty if not a BSpline.
- **OCCT:** `Geom_BSplineCurve::Multiplicities`.

---

### `Curve3D.BSpline.pole(at:)`

Get the 3D position of a control point (1-based index).

```swift
public func pole(at index: Int) -> SIMD3<Double>
```

- **Parameters:** `index`, 1-based pole index (1 … `poleCount`).
- **Returns:** The control point coordinates; returns the zero vector if out-of-range.
- **OCCT:** `Geom_BSplineCurve::Pole`.
- **Example:**
  ```swift
  let p = curve.bspline.pole(at: 1)
  ```

---

### `Curve3D.BSpline.setPole(at:to:)`

Reposition a control point.

```swift
@discardableResult
public func setPole(at index: Int, to point: SIMD3<Double>) -> Bool
```

- **Parameters:** `index`, 1-based index; `point`, new position.
- **Returns:** `true` on success.
- **OCCT:** `Geom_BSplineCurve::SetPole`.

---

### `Curve3D.BSpline.weight(at:)`

Get the rational weight at a control point (1-based index).

```swift
public func weight(at index: Int) -> Double
```

- **Parameters:** `index`, 1-based index.
- **Returns:** Weight value; 1.0 for non-rational curves or out-of-range index.
- **OCCT:** `Geom_BSplineCurve::Weight`.

---

### `Curve3D.BSpline.setWeight(at:to:)`

Set the rational weight at a control point.

```swift
@discardableResult
public func setWeight(at index: Int, to weight: Double) -> Bool
```

- **Parameters:** `index`, 1-based index; `weight`, new weight (must be positive).
- **OCCT:** `Geom_BSplineCurve::SetWeight`.

---

### `Curve3D.BSpline.insertKnot(u:multiplicity:tolerance:)`

Insert a knot at parameter `u` with given multiplicity, blending the existing curve.

```swift
@discardableResult
public func insertKnot(u: Double, multiplicity: Int = 1, tolerance: Double = 1e-6) -> Bool
```

- **Parameters:** `u`, parameter value; `multiplicity`, desired multiplicity (default 1); `tolerance`, knot merging tolerance.
- **Returns:** `true` on success.
- **OCCT:** `Geom_BSplineCurve::InsertKnot`.

---

### `Curve3D.BSpline.removeKnot(at:multiplicity:tolerance:)`

Reduce or remove a knot at a 1-based index down to `multiplicity` (0 to remove entirely).

```swift
@discardableResult
public func removeKnot(at index: Int, multiplicity: Int, tolerance: Double) -> Bool
```

- **Parameters:** `index`, 1-based knot index; `multiplicity`, target multiplicity; `tolerance`, geometric tolerance for the removal.
- **Returns:** `true` if removal was geometrically within tolerance.
- **OCCT:** `Geom_BSplineCurve::RemoveKnot`.

---

### `Curve3D.BSpline.segment(u1:u2:)`

Restrict the BSpline to the sub-interval `[u1, u2]` in-place.

```swift
@discardableResult
public func segment(u1: Double, u2: Double) -> Bool
```

- **Parameters:** `u1`, `u2`, parameter bounds (must be within the current domain).
- **Returns:** `true` on success.
- **OCCT:** `Geom_BSplineCurve::Segment`.

---

### `Curve3D.BSpline.increaseDegree(to:)`

Elevate the polynomial degree to at least `degree` without changing the curve shape.

```swift
@discardableResult
public func increaseDegree(to degree: Int) -> Bool
```

- **Parameters:** `degree`, target degree (no-op if already ≥ current degree).
- **Returns:** `true` on success.
- **OCCT:** `Geom_BSplineCurve::IncreaseDegree`.

---

### `Curve3D.BSpline.resolution(tolerance3d:)`

Compute the parametric resolution corresponding to a 3D Euclidean tolerance.

```swift
public func resolution(tolerance3d: Double) -> Double
```

- **Parameters:** `tolerance3d`, 3D distance tolerance.
- **Returns:** Equivalent parametric tolerance.
- **OCCT:** `Geom_BSplineCurve::Resolution`.

---

### `Curve3D.BSpline.setPeriodic(_:)`

Make the BSpline periodic or non-periodic.

```swift
@discardableResult
public func setPeriodic(_ periodic: Bool) -> Bool
```

- **Parameters:** `periodic`, `true` to make periodic, `false` to make non-periodic.
- **Returns:** `true` on success.
- **OCCT:** `Geom_BSplineCurve::SetPeriodic` / `SetNotPeriodic`.

---

### `Curve3D.bspline`

Entry point into BSpline-specific operations on a `Curve3D`.

```swift
public var bspline: BSpline
```

- **Note:** All `BSpline` members silently no-op or return zero/false/empty when the underlying curve is not a `Geom_BSplineCurve`.

---

## Geom_BSplineSurface Methods

`Surface.BSpline` is a nested struct for `Geom_BSplineSurface`-backed surfaces (v0.107.0). Access via `surface.bsplineSurface`.

### `Surface.BSpline.nbUKnots`

Number of distinct knots in the U direction.

```swift
public var nbUKnots: Int
```

- **OCCT:** `Geom_BSplineSurface::NbUKnots`.

---

### `Surface.BSpline.nbVKnots`

Number of distinct knots in the V direction.

```swift
public var nbVKnots: Int
```

- **OCCT:** `Geom_BSplineSurface::NbVKnots`.

---

### `Surface.BSpline.nbUPoles`

Number of control points in the U direction.

```swift
public var nbUPoles: Int
```

- **OCCT:** `Geom_BSplineSurface::NbUPoles`.

---

### `Surface.BSpline.nbVPoles`

Number of control points in the V direction.

```swift
public var nbVPoles: Int
```

- **OCCT:** `Geom_BSplineSurface::NbVPoles`.

---

### `Surface.BSpline.uDegree`

Polynomial degree in the U direction.

```swift
public var uDegree: Int
```

- **OCCT:** `Geom_BSplineSurface::UDegree`.

---

### `Surface.BSpline.vDegree`

Polynomial degree in the V direction.

```swift
public var vDegree: Int
```

- **OCCT:** `Geom_BSplineSurface::VDegree`.

---

### `Surface.BSpline.isURational`

Whether the weights vary along **V**, which is what OCCT calls U-rational.

```swift
public var isURational: Bool
```

`Geom_BSplineSurface::IsURational()` is false when, for each **row** of the weight matrix, all the
weights are identical. A row is one U index across every V (rows run `1...nbUPoles`, columns
`1...nbVPoles`), so the flag is false exactly when the weights do not change as V advances.
Each flag names the axis **opposite** the one a reader supplies, and that is faithful to
OCCT rather than a wrapper defect (#2976). A cylinder, cone, sphere or surface of revolution
converted to this form carries its weights around U and constant weights along V, so it reads
`isURational == false` and `isVRational == true`. Measured in
`Scripts/repro/2976-surface-rational-axes/`.

```swift
let cylinder = Surface.cylinder(origin: .zero, axis: SIMD3(0, 0, 1), radius: 5)!
let bspline = cylinder.trimmed(u1: 0, u2: 2 * .pi, v1: 0, v2: 10)!.toBSpline()!
#expect(bspline.bsplineSurface.isURational == false)
#expect(bspline.bsplineSurface.isVRational == true)
```

- **OCCT:** `Geom_BSplineSurface::IsURational`.

---

### `Surface.BSpline.isVRational`

Whether the weights vary along **U**, which is what OCCT calls V-rational.

```swift
public var isVRational: Bool
```

False when every **column** of the weight matrix is constant, a column being one V index across
every U. `exchangeUV()` transposes the matrix, so it swaps this pair; see
`Surface.BSpline.isURational` above for the convention and the cylinder that shows it.

```swift
let cylinder = Surface.cylinder(origin: .zero, axis: SIMD3(0, 0, 1), radius: 5)!
let bspline = cylinder.trimmed(u1: 0, u2: 2 * .pi, v1: 0, v2: 10)!.toBSpline()!
#expect(bspline.bsplineSurface.isVRational == true)
bspline.bsplineSurface.exchangeUV()
#expect(bspline.bsplineSurface.isVRational == false)
```

- **OCCT:** `Geom_BSplineSurface::IsVRational`.

---

### `Surface.BSpline.pole(uIndex:vIndex:)`

Get the 3D position of a control point at the given (U, V) grid indices (1-based).

```swift
public func pole(uIndex: Int, vIndex: Int) -> SIMD3<Double>
```

- **Parameters:** `uIndex`, `vIndex`, 1-based indices into the pole grid.
- **Returns:** Control point position; returns zero vector for out-of-range indices.
- **OCCT:** `Geom_BSplineSurface::Pole`.

---

### `Surface.BSpline.setPole(uIndex:vIndex:to:)`

Reposition a control point in the pole grid.

```swift
@discardableResult
public func setPole(uIndex: Int, vIndex: Int, to point: SIMD3<Double>) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::SetPole`.

---

### `Surface.BSpline.setWeight(uIndex:vIndex:to:)`

Set the rational weight at a pole grid position.

```swift
@discardableResult
public func setWeight(uIndex: Int, vIndex: Int, to weight: Double) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::SetWeight`.

---

### `Surface.BSpline.insertUKnot(u:multiplicity:tolerance:)`

Insert a knot in the U direction.

```swift
@discardableResult
public func insertUKnot(u: Double, multiplicity: Int = 1, tolerance: Double = 1e-6) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::InsertUKnot`.

---

### `Surface.BSpline.insertVKnot(v:multiplicity:tolerance:)`

Insert a knot in the V direction.

```swift
@discardableResult
public func insertVKnot(v: Double, multiplicity: Int = 1, tolerance: Double = 1e-6) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::InsertVKnot`.

---

### `Surface.BSpline.segment(u1:u2:v1:v2:)`

Restrict the surface to a sub-domain `[u1,u2] × [v1,v2]` in-place.

```swift
@discardableResult
public func segment(u1: Double, u2: Double, v1: Double, v2: Double) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::Segment`.

---

### `Surface.BSpline.increaseDegree(uDeg:vDeg:)`

Elevate the degree in both directions simultaneously.

```swift
@discardableResult
public func increaseDegree(uDeg: Int, vDeg: Int) -> Bool
```

- **OCCT:** `Geom_BSplineSurface::IncreaseDegree`.

---

### `Surface.BSpline.exchangeUV()`

Swap U and V parametric directions of the surface.

```swift
@discardableResult
public func exchangeUV() -> Bool
```

- **OCCT:** `Geom_BSplineSurface::ExchangeUV`.

---

### `Surface.bsplineSurface`

Entry point into BSpline-specific operations on a `Surface`.

```swift
public var bsplineSurface: BSpline
```

---

## Geom2d_BSplineCurve Methods

`Curve2D.BSpline` exposes `Geom2d_BSplineCurve` operations on 2D curves (v0.107.0). Access via `curve.bspline`.

### `Curve2D.BSpline.knotCount`

Number of distinct knot values.

```swift
public var knotCount: Int
```

- **OCCT:** `Geom2d_BSplineCurve::NbKnots`.

---

### `Curve2D.BSpline.poleCount`

Number of control points.

```swift
public var poleCount: Int
```

- **OCCT:** `Geom2d_BSplineCurve::NbPoles`.

---

### `Curve2D.BSpline.degree`

Polynomial degree.

```swift
public var degree: Int
```

- **OCCT:** `Geom2d_BSplineCurve::Degree`.

---

### `Curve2D.BSpline.isRational`

Whether the 2D BSpline is rational.

```swift
public var isRational: Bool
```

- **OCCT:** `Geom2d_BSplineCurve::IsRational`.

---

### `Curve2D.BSpline.pole(at:)`

Get a 2D control point at 1-based index.

```swift
public func pole(at index: Int) -> SIMD2<Double>
```

- **OCCT:** `Geom2d_BSplineCurve::Pole`.

---

### `Curve2D.BSpline.setPole(at:to:)`

Set a 2D control point at 1-based index.

```swift
@discardableResult
public func setPole(at index: Int, to point: SIMD2<Double>) -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::SetPole`.

---

### `Curve2D.BSpline.setWeight(at:to:)`

Set the rational weight at a 1-based control point index.

```swift
@discardableResult
public func setWeight(at index: Int, to weight: Double) -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::SetWeight`.

---

### `Curve2D.BSpline.insertKnot(u:multiplicity:tolerance:)`

Insert a knot at parameter `u`.

```swift
@discardableResult
public func insertKnot(u: Double, multiplicity: Int = 1, tolerance: Double = 1e-6) -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::InsertKnot`.

---

### `Curve2D.BSpline.removeKnot(at:multiplicity:tolerance:)`

Reduce a knot at a 1-based index to the given multiplicity.

```swift
@discardableResult
public func removeKnot(at index: Int, multiplicity: Int, tolerance: Double) -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::RemoveKnot`.

---

### `Curve2D.BSpline.segment(u1:u2:)`

Restrict the 2D BSpline to `[u1, u2]` in-place.

```swift
@discardableResult
public func segment(u1: Double, u2: Double) -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::Segment`.

---

### `Curve2D.BSpline.increaseDegree(to:)`

Elevate the degree without changing the curve shape.

```swift
@discardableResult
public func increaseDegree(to degree: Int) -> Bool
```

- **OCCT:** `Geom2d_BSplineCurve::IncreaseDegree`.

---

### `Curve2D.BSpline.resolution(tolerance:)`

Compute the parametric resolution for a given 2D tolerance.

```swift
public func resolution(tolerance: Double) -> Double
```

- **OCCT:** `Geom2d_BSplineCurve::Resolution`.

---

### `Curve2D.bspline`

Entry point into 2D BSpline operations on a `Curve2D`.

```swift
public var bspline: BSpline
```

---

## Bezier Curve Methods

`Curve3D.Bezier` exposes `Geom_BezierCurve` operations (v0.107.0). Access via `curve.bezier`.

### `Curve3D.Bezier.pole(at:)`

Get the 3D position of a Bezier control point at 1-based index.

```swift
public func pole(at index: Int) -> SIMD3<Double>
```

- **OCCT:** `Geom_BezierCurve::Pole`.

---

### `Curve3D.Bezier.setPole(at:to:)`

Set a Bezier control point at 1-based index.

```swift
@discardableResult
public func setPole(at index: Int, to point: SIMD3<Double>) -> Bool
```

- **OCCT:** `Geom_BezierCurve::SetPole`.

---

### `Curve3D.Bezier.setWeight(at:to:)`

Set the rational weight at a 1-based control point.

```swift
@discardableResult
public func setWeight(at index: Int, to weight: Double) -> Bool
```

- **OCCT:** `Geom_BezierCurve::SetWeight`.

---

### `Curve3D.Bezier.insertPoleAfter(index:point:)`

Insert a new control point after the given 1-based index, raising the degree by 1.

```swift
@discardableResult
public func insertPoleAfter(index: Int, point: SIMD3<Double>) -> Bool
```

- **Parameters:** `index`, insert position (1-based); `point`, position of the new pole.
- **OCCT:** `Geom_BezierCurve::InsertPoleAfter`.

---

### `Curve3D.Bezier.removePole(at:)`

Remove a control point at the given 1-based index, reducing the degree by 1.

```swift
@discardableResult
public func removePole(at index: Int) -> Bool
```

- **Note:** Requires degree ≥ 2.
- **OCCT:** `Geom_BezierCurve::RemovePole`.

---

### `Curve3D.Bezier.segment(u1:u2:)`

Restrict the Bezier to `[u1, u2]` in-place.

```swift
@discardableResult
public func segment(u1: Double, u2: Double) -> Bool
```

- **OCCT:** `Geom_BezierCurve::Segment`.

---

### `Curve3D.Bezier.increaseDegree(to:)`

Elevate the polynomial degree.

```swift
@discardableResult
public func increaseDegree(to degree: Int) -> Bool
```

- **OCCT:** `Geom_BezierCurve::Increase`.

---

### `Curve3D.Bezier.isRational`

Whether the Bezier is rational.

```swift
public var isRational: Bool
```

- **OCCT:** `Geom_BezierCurve::IsRational`.

---

### `Curve3D.Bezier.degree`

Polynomial degree.

```swift
public var degree: Int
```

- **OCCT:** `Geom_BezierCurve::Degree`.

---

### `Curve3D.Bezier.poleCount`

Number of control points.

```swift
public var poleCount: Int
```

- **OCCT:** `Geom_BezierCurve::NbPoles`.

---

### `Curve3D.bezier`

Entry point into Bezier-specific operations on a `Curve3D`.

```swift
public var bezier: Bezier
```

- **Note:** All members silently no-op or return zero/false when the underlying curve is not a `Geom_BezierCurve`.

---

## BRepTools/BRepLib Utilities

Low-level shape repair and edge parametrisation helpers (v0.107.0).

### `Shape.clean()`

Remove all triangulation/mesh tessellation data from the shape.

```swift
public func clean()
```

- **OCCT:** `BRepTools::Clean`.

---

### `Shape.cleanGeometry()`

Remove geometry (PCurves and the like) from the shape, leaving only topology.

```swift
public func cleanGeometry()
```

- **OCCT:** `BRepTools::CleanGeometry`.

---

### `Shape.removeUnusedPCurves()`

Strip PCurves that are no longer referenced by any face.

```swift
public func removeUnusedPCurves()
```

- **OCCT:** `BRepTools::RemoveUnusedPCurves`.

---

### `Shape.updateShape()`

Recompute internal BRep book-keeping after direct topology edits.

```swift
public func updateShape()
```

- **OCCT:** `BRepTools::Update(shape)` (via `OCCTShapeUpdate`), which walks the shape recomputing
  each face's UV points. Not `BRep_Builder::UpdateVertex`/`UpdateEdge`, which this entry used to
  name and which the bridge does not call here. (#808)

---

### `Shape.checkSameRange(edge:)`

Return `true` if the edge has consistent same-range parametrisation across all its PCurves.

```swift
public static func checkSameRange(edge: Shape) -> Bool
```

- **Parameters:** `edge`, a shape of type edge.
- **OCCT:** `BRepLib::CheckSameRange`.

---

### `Shape.sameRange(edge:tolerance:)`

Ensure same-range parametrisation, adjusting PCurves if needed.

```swift
@discardableResult
public static func sameRange(edge: Shape, tolerance: Double = 1e-6) -> Bool
```

- **Parameters:** `edge`, edge shape; `tolerance`, merge tolerance.
- **Returns:** `true` if the operation succeeded.
- **OCCT:** `BRepLib::SameRange`.

---

### `Shape.buildCurve3d(edge:tolerance:)`

Build (or rebuild) the 3D curve of an edge from its PCurves on adjacent faces.

```swift
@discardableResult
public static func buildCurve3d(edge: Shape, tolerance: Double = 1e-6) -> Bool
```

- **Returns:** `true` if the edge has a 3D curve. `false` if none could be built, or if the one
  built could not be brought within the tolerance of its pcurve; no curve is left on the edge
  then. See [`buildCurves3d(tolerance:)`](Document-Mesh-Fixing.md#shapebuildcurves3dtolerance).
- **OCCT:** `BRepLib::BuildCurve3d`.
- **Example:**
  ```swift
  let cylinder = Surface.cylinder(origin: .zero, axis: SIMD3(0, 0, 1), radius: 10)!
  let pcurve = Curve2D.line(through: SIMD2(0.2, -3), direction: SIMD2(0.6, 0.8))!
  let edge = Shape.edgeOnSurface(pcurve: pcurve, surface: cylinder, u1: 0, u2: 2)!

  print(Shape.buildCurve3d(edge: edge))   // true
  ```

---

### `Shape.updateTolerances()`

Propagate tolerance up through all sub-shapes (vertices → edges → faces).

```swift
public func updateTolerances()
```

- **OCCT:** `BRepLib::UpdateTolerances`.

---

### `Shape.updateInnerTolerances()`

Update the inner tolerances of all sub-shapes without propagating outward.

```swift
public func updateInnerTolerances()
```

- **OCCT:** `BRepLib::UpdateTolerances` (inner variant).

---

### `Shape.updateEdgeTolerance(edge:tolerance:maxToleranceToCheck:)`

Recompute one edge's tolerance from the deviation between its 3D curve and its pcurves.

```swift
@discardableResult
public static func updateEdgeTolerance(edge: Shape,
                                       tolerance: Double,
                                       maxToleranceToCheck: Double = .infinity)
    -> Shape.EdgeToleranceUpdate?
```

**`tolerance` is not written to the edge.** It is `MinToleranceRequest`, the sampling tolerance
OCCT starts testing at, and the tolerance the edge ends up with is computed from the measured
curve-to-pcurve distances. It can go down as well as up. An edge whose pcurves already match its
3D curve, which is every edge of a freshly built primitive, has nothing to measure and does not
move: measured across two edges and four requested values from 1e-9 to 2
(`Scripts/repro/1399-refman-coverage-unlaned/probe-healing-transcript.txt`), the tolerance stayed
at 1e-07 every time. To set a tolerance outright, use
[`setTolerance(_:)`](Shape-Measurement.md#settolerance_).

**`maxToleranceToCheck` decides whether the call does anything at all.** `BRepLib::UpdateEdgeTol`
returns `false` without measuring when the edge's own tolerance already exceeds it. Until
[#1639](https://github.com/SecondMouseAU/OCCTSwift/issues/1639) the bridge derived it as
`tolerance * 100` and no caller could override it, so a loose edge could not be examined at a tight
sampling tolerance. Measured on a box whose edges were forced to 0.05: at the default ceiling the
call brings the tolerance back down to 1e-07, and at the old `1e-7 * 100` ceiling it refuses
outright (`Scripts/repro/1639/probe.mm`).

**The result reports what moved, because OCCT's own `Bool` does not.**
`BRepLib::UpdateEdgeTol` returns `false` only for a degenerate edge or one already looser than the
ceiling, and `true` on every other path, including runs that move nothing.
`Shape.EdgeToleranceUpdate` carries `toleranceBefore`, `toleranceAfter` and the derived `changed`,
which is the only thing that answers the question.

- **Parameters:** `edge`, the edge to measure, and nothing else is accepted; `tolerance`,
  `MinToleranceRequest`, the minimum tolerance worth testing from (OCCT's own guidance is around
  1e-5); `maxToleranceToCheck`, the ceiling above which the edge is not examined, defaulting to
  `.infinity`, which examines every edge.
- **Returns:** the tolerance before and after the call, or `nil` when the edge is degenerate,
  already looser than `maxToleranceToCheck`, or not an edge.
- **OCCT:** `BRepLib::UpdateEdgeTol(edge, tolerance, maxToleranceToCheck)` (via
  `OCCTBRepLibUpdateEdgeTolerance`). Not `BRepLib::UpdateEdgeTolerance`, which is the whole-shape
  sweep over every edge and which the pinned header warns is "very slow".
- **Example:**
  ```swift
  let edge = imported.subShapes(ofType: .edge)[0]
  if let update = Shape.updateEdgeTolerance(edge: edge, tolerance: 1e-7), update.changed {
      print("tolerance \(update.toleranceBefore) -> \(update.toleranceAfter)")
  }
  ```

---

## MakeFace Extras

Convenience factories for faces bounded by analytic surfaces with explicit UV domain or wire boundaries (v0.107.0).

### `Shape.faceFromSphere(center:radius:uMin:uMax:vMin:vMax:)`

Create a bounded face on a sphere.

```swift
public static func faceFromSphere(
    center: SIMD3<Double> = .zero, radius: Double,
    uMin: Double, uMax: Double, vMin: Double, vMax: Double
) -> Shape?
```

- **Parameters:** `center`, sphere centre (default origin); `radius`, sphere radius; `uMin`/`uMax`, longitude bounds [0, 2π]; `vMin`/`vMax`, latitude bounds [-π/2, π/2].
- **Returns:** A face shape, or `nil` on failure.
- **OCCT:** `BRepBuilderAPI_MakeFace(gp_Sphere, ...)`.
- **Example:**
  ```swift
  if let f = Shape.faceFromSphere(radius: 10, uMin: 0, uMax: .pi, vMin: -.pi/2, vMax: .pi/2) {
      // half-sphere face
  }
  ```

---

### `Shape.faceFromTorus(center:normal:majorRadius:minorRadius:uMin:uMax:vMin:vMax:)`

Create a bounded face on a torus.

```swift
public static func faceFromTorus(
    center: SIMD3<Double> = .zero, normal: SIMD3<Double> = SIMD3(0, 0, 1),
    majorRadius: Double, minorRadius: Double,
    uMin: Double, uMax: Double, vMin: Double, vMax: Double
) -> Shape?
```

- **OCCT:** `BRepBuilderAPI_MakeFace(gp_Torus, ...)`.

---

### `Shape.faceFromCone(center:normal:semiAngle:radius:uMin:uMax:vMin:vMax:)`

Create a bounded face on a cone.

```swift
public static func faceFromCone(
    center: SIMD3<Double> = .zero, normal: SIMD3<Double> = SIMD3(0, 0, 1),
    semiAngle: Double, radius: Double,
    uMin: Double, uMax: Double, vMin: Double, vMax: Double
) -> Shape?
```

- **Parameters:** `semiAngle`, half-angle of the cone in radians; `radius`, reference radius at the apex plane.
- **OCCT:** `BRepBuilderAPI_MakeFace(gp_Cone, ...)`.

---

### `Shape.faceFromSurface(_:wire:inside:)`

Create a face from a surface trimmed by a wire boundary.

```swift
public static func faceFromSurface(_ surface: Surface, wire: Shape, inside: Bool = true) -> Shape?
```

- **Parameters:** `surface`, the carrier surface; `wire`, outer boundary wire; `inside`, if `true` the face is on the interior side of the wire.
- **OCCT:** `BRepBuilderAPI_MakeFace(surface, wire, inside)`.

---

### `Shape.faceAddHole(face:wire:)`

Add an inner wire (hole) to an existing face.

```swift
public static func faceAddHole(face: Shape, wire: Shape) -> Shape?
```

- **Parameters:** `face`, the existing face; `wire`, hole boundary wire (must lie on the face surface). Polygonal or curved (a `Wire.circle`, an arc, joined arcs), wound either way.
- **Returns:** New face with the hole added, or `nil` if the wire cannot serve as a hole for this face, it encloses no area (#234), or it does not lie inside the face's boundary, so neither winding yields a valid face. A degenerate or unusable hole is declined rather than returned as an invalid face, which is what breaks callers downstream.
- **OCCT:** `BRepBuilderAPI_MakeFace::Add`.
- **Winding:** the hole always *removes* area. `MakeFace::Add` does no reorienting of its own, so a wire wound the same way as the face's outer boundary would be added as a second outer loop; the wrapper compares windings in the face's plane and reverses the wire when needed (#397).

```swift
let plate = Shape.face(from: Wire.polygon3D([SIMD3(0, 0, 0), SIMD3(20, 0, 0),
                                             SIMD3(20, 20, 0), SIMD3(0, 20, 0)],
                                            closed: true)!, planar: true)!
let bore = Shape.fromWire(Wire.circle(origin: SIMD3(10, 10, 0),
                                      normal: SIMD3(0, 0, 1), radius: 3)!)!
let holed = Shape.faceAddHole(face: plate, wire: bore)!
holed.surfaceArea                                  // 400 - pi*9
holed.extruded(by: SIMD3(0, 0, 5))!.isValidSolid   // true, hole runs through
```

---

### `Shape.faceCopy(_:)`

Copy a face's top-level shape. The result is a new face (own `TopoDS_TShape`) that shares the input's surface and wires; it is not a deep copy, use `Shape.deepCopy(_:)` for that.

```swift
public static func faceCopy(_ face: Shape) -> Shape?
```

- **Returns:** `nil` if `face` is not a face.
- **OCCT:** `BRepBuilderAPI_MakeFace(F)` read back with `Face()` (the builder never reports `IsDone()` for this constructor).

---

## Sewing

`SewingBuilder` stitches shell fragments into a closed shell or solid by merging free boundary edges within a tolerance (v0.107.0).

### `SewingBuilder.init(tolerance:)`

Create a new sewing builder.

```swift
public init?(tolerance: Double = 1e-6)
```

- **Parameters:** `tolerance`, maximum gap between edges that will be merged.
- **Returns:** `nil` on allocation failure.
- **OCCT:** `BRepBuilderAPI_Sewing(tolerance)`.

---

### `SewingBuilder.deinit`

Release the underlying sewing context.

```swift
deinit
```

- **OCCT:** `OCCTSewingRelease`.

---

### `SewingBuilder.add(_:)`

Register a shape to be included in the sewing operation.

```swift
public func add(_ shape: Shape)
```

- **OCCT:** `BRepBuilderAPI_Sewing::Add`.

---

### `SewingBuilder.perform()`

Execute the sewing algorithm over all added shapes.

```swift
public func perform()
```

- **OCCT:** `BRepBuilderAPI_Sewing::Perform`.

---

### `SewingBuilder.result`

The sewn output shape after `perform()`.

```swift
public var result: Shape?
```

- **Returns:** The result shape, or `nil` if sewing has not been performed or failed.
- **OCCT:** `BRepBuilderAPI_Sewing::SewedShape`.
- **Example:**
  ```swift
  if let sew = SewingBuilder(tolerance: 1e-5) {
      sew.add(shell1)
      sew.add(shell2)
      sew.perform()
      if let sewn = sew.result {
          // sewn shell
      }
  }
  ```

---

### `SewingBuilder.nbFreeEdges`

Number of boundary edges that were not matched to another edge.

```swift
public var nbFreeEdges: Int
```

- **OCCT:** `BRepBuilderAPI_Sewing::NbFreeEdges`.

---

### `SewingBuilder.nbContigousEdges`

Number of edge pairs that were stitched (made contiguous).

```swift
public var nbContigousEdges: Int
```

- **OCCT:** `BRepBuilderAPI_Sewing::NbContigousEdges`.

---

### `SewingBuilder.nbDegeneratedShapes`

Number of degenerated shapes encountered during sewing.

```swift
public var nbDegeneratedShapes: Int
```

- **OCCT:** `BRepBuilderAPI_Sewing::NbDegeneratedShapes`.

---

## Hatch_Hatcher

`HatchBuilder` clips 2D hatch lines against a domain boundary and reports the resulting intervals (v0.107.0).

### `HatchBuilder.init(tolerance:)`

Create a hatcher with the given coincidence tolerance.

```swift
public init?(tolerance: Double = 1e-6)
```

- **OCCT:** `Hatch_Hatcher(tolerance)`.

---

### `HatchBuilder.deinit`

Release the underlying hatcher.

```swift
deinit
```

---

### `HatchBuilder.addXLine(_:)`

Add a vertical hatch line at parameter `x`.

```swift
public func addXLine(_ x: Double)
```

- **OCCT:** `Hatch_Hatcher::AddXLine`.

---

### `HatchBuilder.addYLine(_:)`

Add a horizontal hatch line at parameter `y`.

```swift
public func addYLine(_ y: Double)
```

- **OCCT:** `Hatch_Hatcher::AddYLine`.

---

### `HatchBuilder.trim(x1:y1:x2:y2:)`

Clip all hatch lines against the segment from `(x1, y1)` to `(x2, y2)`.

```swift
public func trim(x1: Double, y1: Double, x2: Double, y2: Double)
```

- **OCCT:** `Hatch_Hatcher::Trim`.
- **Example:**
  ```swift
  if let h = HatchBuilder(tolerance: 1e-6) {
      h.addXLine(5.0)
      h.trim(x1: 0, y1: 0, x2: 10, y2: 10)
      print(h.nbLines, h.nbIntervals(lineIndex: 1))
  }
  ```

---

### `HatchBuilder.nbLines`

Total number of hatch lines added.

```swift
public var nbLines: Int
```

- **OCCT:** `Hatch_Hatcher::NbLines`.

---

### `HatchBuilder.nbIntervals(lineIndex:)`

Number of trimmed intervals on a given hatch line (1-based).

```swift
public func nbIntervals(lineIndex: Int) -> Int
```

- **Parameters:** `lineIndex`, 1-based line index, `1...nbLines`.
- **Returns:** The interval count, or `0` for an index outside `1...nbLines`. `Hatch_Hatcher::NbIntervals`
  reads its line table unchecked, so the bridge refuses a bad index (including `0`) before the call.
- **OCCT:** `Hatch_Hatcher::NbIntervals`.
- **Example:**
  ```swift
  if let h = HatchBuilder(tolerance: 1e-6) {
      h.addXLine(1)
      h.addXLine(5)
      h.trim(x1: 0, y1: 0, x2: 10, y2: 0)
      h.trim(x1: 0, y1: 4, x2: 10, y2: 4)
      print(h.nbIntervals(lineIndex: 1))  // 1
      print(h.nbIntervals(lineIndex: 0))  // 0, not a crash
  }
  ```

---

## Edge/Face Extraction

Extensions on `Shape` for extracting low-level geometry from edge, face, and vertex sub-shapes (v0.107.0).

### `Shape.extractEdgeCurve3D()`

Extract the 3D curve and its parameter range from an edge shape.

```swift
public func extractEdgeCurve3D() -> (curve: Curve3D, first: Double, last: Double)?
```

- **Returns:** A tuple of the curve handle and parameter bounds, or `nil` if the edge has no 3D curve.
- **OCCT:** `BRep_Tool::Curve`. `TopoDS::Edge` deliberately passes a null shape through rather
  than rejecting it (`TopoDS.hxx:94`), and `BRep_Tool::Curve` dereferences what it hands back,
  so a null shape (from `Shape.nullified`) used to crash the process here. It is refused now and
  answers `nil`, the same answer an edge with no 3D curve already gave (#1035, measured in
  `Scripts/repro/1035-unwrap-guard/`).
- **Example:**
  ```swift
  for edge in shape.edges() {
      if let (c, t0, t1) = edge.extractEdgeCurve3D() {
          let pt = c.point(at: (t0 + t1) / 2)
      }
  }
  ```

---

### `Shape.extractEdgePCurve(onFace:)`

Extract the PCurve (2D curve on surface) of an edge relative to a face.

```swift
public func extractEdgePCurve(onFace face: Shape) -> (curve: Curve2D, first: Double, last: Double)?
```

- **Parameters:** `face`, the face on whose surface the PCurve lives.
- **Returns:** 2D curve and parameter bounds, or `nil` if none exists.
- **OCCT:** `BRep_Tool::CurveOnSurface`.

A null shape (from `Shape.nullified`) in either argument used to crash the process here: the
`TopoDS::Edge` and `TopoDS::Face` casts pass a null through and `BRep_Tool::CurveOnSurface`
dereferences it, so a real edge with a nullified `face` was enough on its own. Both arguments
are guarded now and the call answers `nil` (#1035).

---

### `Shape.edgeTolerance`

Geometric tolerance stored on an edge shape.

```swift
public var edgeTolerance: Double
```

- **OCCT:** `BRep_Tool::Tolerance` (edge overload). A null shape (from `Shape.nullified`) used
  to crash the process here; it answers `0` now, which is what a null pointer already answered
  (#1035).

---

### `Shape.isEdgeDegenerated`

Whether the edge is degenerated (collapsed to a single point).

```swift
public var isEdgeDegenerated: Bool
```

- **OCCT:** `BRep_Tool::Degenerated`. A null shape (from `Shape.nullified`) used to crash the
  process here; it answers `false` now (#1035).

---

### `Shape.extractFaceSurface()`

Extract the carrier surface from a face shape.

```swift
public func extractFaceSurface() -> Surface?
```

- **Returns:** The face's `Geom_Surface`, or `nil` if the shape is not a face.
- **OCCT:** `BRep_Tool::Surface`. A null shape (from `Shape.nullified`) survives the
  `TopoDS::Face` cast and used to crash the process inside `BRep_Tool::Surface`; it answers
  `nil` now (#1035).

---

### `Shape.faceTolerance`

Geometric tolerance stored on a face shape.

```swift
public var faceTolerance: Double
```

- **OCCT:** `BRep_Tool::Tolerance` (face overload). A null shape (from `Shape.nullified`) used
  to crash the process here; it answers `0` now (#1035).

---

### `Shape.faceWireCount`

Number of wire boundaries on a face shape.

```swift
public var faceWireCount: Int
```

- **OCCT:** `TopExp_Explorer(shape, TopAbs_WIRE)`, counted (via `OCCTFaceWireCount`). The shape is
  never cast to `TopoDS_Face`, which this entry used to imply, so the count is well defined for any
  shape and is not restricted to a face. (#808)

---

### `Shape.vertexTolerance`

Geometric tolerance stored on a vertex shape.

```swift
public var vertexTolerance: Double
```

- **OCCT:** `BRep_Tool::Tolerance` (vertex overload). A null shape (from `Shape.nullified`)
  used to crash the process here; it answers `0` now (#1035).

---

### `Shape.vertexPoint`

3D point associated with a vertex shape.

```swift
public var vertexPoint: SIMD3<Double>
```

- **OCCT:** `BRep_Tool::Pnt`.

---

## Extrema Elementary Distances

Closed-form minimum/maximum distance computations between analytic geometry primitives (v0.109.0). All results are returned as `[ExtremaResult]` or `(isParallel: Bool, results: [ExtremaResult])` where relevant.

### `ExtremaResult`

Carrier value type for a single extremum solution.

```swift
public struct ExtremaResult: Sendable {
    public let squareDistance: Double
    public let point1: SIMD3<Double>?
    public let point2: SIMD3<Double>?
    public let isParallel: Bool
}
```

- `squareDistance`: squared Euclidean distance at this extremum, computed on every branch.
- `point1`: closest/farthest point on the first geometric element, `nil` when `isParallel`.
- `point2`: closest/farthest point on the second geometric element, `nil` when `isParallel`.
- `isParallel`: the extremum is an equidistant family rather than an isolated solution.

`point1`/`point2` are measured points wherever they are non-`nil`, and they are `nil` together and
only on a parallel branch (#2993). Five entry points can take one: `ExtremaElC.lineToLine`,
`ExtremaElC.lineToCircle`, `ExtremaElC.circleToCircle`, `ExtremaElC.lineToEllipse` and
`ExtremaElCS.lineToPlane`. Everything else on this page answers `isParallel == false` with both
points present.

Until #2993 the two fields were non-optional and the parallel branch filled them with
`SIMD3(0, 0, 0)`, which for a line on a circle's own axis is the circle's centre, a point the
radius away from every point of the circle, beside a correct distance. OCCT computes no pair
there: the constructors set the square distance and the extremum count and leave the point array
default-constructed, and `Extrema_ExtCC::PrepareResults`, OCCT's own production caller, branches
on `IsParallel()` before its `Points()` loop and keeps only the distance.
`ExtremaElSS.planeToPlane` had the same defect and was fixed differently in #1632, by dropping the
points from its return type altogether; see the `ExtremaElSS` section below.

---

#### `point2`

---

### `ExtremaElC.lineToLine(line1Point:line1Dir:line2Point:line2Dir:tolerance:)`

Closed-form extrema between two infinite 3D lines.

```swift
public static func lineToLine(
    line1Point: SIMD3<Double>, line1Dir: SIMD3<Double>,
    line2Point: SIMD3<Double>, line2Dir: SIMD3<Double>,
    tolerance: Double = 1e-6
) -> (isParallel: Bool, results: [ExtremaResult])
```

- **Returns:** `isParallel` is `true` when the lines are parallel, and the single result then
  carries the real square distance with both witness points `nil` and its own `isParallel` set
  (#2993); otherwise `results` holds one or two extrema with points.
- **OCCT:** `Extrema_ExtElC` (line–line).
- **Example:**
  ```swift
  let r = ExtremaElC.lineToLine(
      line1Point: .zero, line1Dir: SIMD3(1, 0, 0),
      line2Point: SIMD3(0, 5, 0), line2Dir: SIMD3(1, 0, 0)
  )
  if let e = r.results.first {
      print(e.squareDistance.squareRoot())  // 5.0, parallel or not
      print(e.point1 as Any)                // nil here: the lines are parallel
  }
  ```

---

### `ExtremaElC.lineToCircle(linePoint:lineDir:circleCenter:circleNormal:radius:tolerance:)`

Closed-form extrema between a 3D line and a circle.

```swift
public static func lineToCircle(
    linePoint: SIMD3<Double>, lineDir: SIMD3<Double>,
    circleCenter: SIMD3<Double>, circleNormal: SIMD3<Double>, radius: Double,
    tolerance: Double = 1e-6
) -> [ExtremaResult]
```

A line along the circle's own axis is equidistant from the whole circle, so the one result has
`isParallel == true`, the radius as its distance, and both witness points `nil` (#1501, #2993).
There is no separate `isParallel` return here, because the flag is per result and that branch
produces exactly one.

- **OCCT:** `Extrema_ExtElC` (line–circle).

---

### `ExtremaElC.circleToCircle(center1:normal1:radius1:center2:normal2:radius2:)`

Closed-form extrema between two 3D circles.

```swift
public static func circleToCircle(
    center1: SIMD3<Double>, normal1: SIMD3<Double>, radius1: Double,
    center2: SIMD3<Double>, normal2: SIMD3<Double>, radius2: Double
) -> [ExtremaResult]
```

Two coaxial circles are everywhere equidistant, so the one result has `isParallel == true`, the
difference of the radii as its distance, and both witness points `nil` (#1501, #2993).

- **OCCT:** `Extrema_ExtElC` (circle–circle).

---

### `ExtremaElC.lineToEllipse(linePoint:lineDir:center:normal:xDir:majorRadius:minorRadius:)`

Closed-form extrema between a 3D line and an ellipse.

```swift
public static func lineToEllipse(
    linePoint: SIMD3<Double>, lineDir: SIMD3<Double>,
    center: SIMD3<Double>, normal: SIMD3<Double>, xDir: SIMD3<Double>,
    majorRadius: Double, minorRadius: Double
) -> [ExtremaResult]
```

There is no tolerance. Of `Extrema_ExtElC`'s six constructors only the line/line and line/circle ones take one (`AngTol` and `Tol` respectively); `Extrema_ExtElC(gp_Lin, gp_Elips)` takes none.

A genuinely parallel configuration takes the degenerate branch, with both witness points `nil`
and `isParallel` set (#2993). A line on the ellipse's own axis is not one: measured, it reports
four ordinary extrema with real points, unlike the circle of the same construction.

- **OCCT:** `Extrema_ExtElC` (line–ellipse).

---

### `ExtremaElCS.lineToPlane(linePoint:lineDir:planePoint:planeNormal:)`

Closed-form extrema between a line and a plane.

```swift
public static func lineToPlane(
    linePoint: SIMD3<Double>, lineDir: SIMD3<Double>,
    planePoint: SIMD3<Double>, planeNormal: SIMD3<Double>
) -> (isParallel: Bool, results: [ExtremaResult])
```

- **Returns:** `isParallel` is `true` when the line is parallel to the plane, and the single
  result then carries the real square distance with both witness points `nil` (#2993); otherwise
  one extremum with points.
- **OCCT:** `Extrema_ExtElCS` (line–plane).

Reading a point on that branch is fatal rather than merely meaningless: `Extrema_ExtElCS` leaves
`myPoint1` and `myPoint2` as null handles while `NbExt()` returns 1, so `Points(1, ...)`
dereferences null and the process dies with a signal the bridge cannot catch. The bridge returns
before the loop. Measured in `Scripts/repro/2993-extremaelc-parallel-witnesses/`.

---

### `ExtremaElCS.lineToSphere(linePoint:lineDir:sphereCenter:sphereRadius:)`

Closed-form extrema between a line and a sphere.

```swift
public static func lineToSphere(
    linePoint: SIMD3<Double>, lineDir: SIMD3<Double>,
    sphereCenter: SIMD3<Double>, sphereRadius: Double
) -> [ExtremaResult]
```

- **OCCT:** `Extrema_ExtElCS` (line–sphere).

---

### `ExtremaElCS.lineToCylinder(linePoint:lineDir:cylCenter:cylAxis:cylRadius:)`

Closed-form extrema between a line and a cylinder.

```swift
public static func lineToCylinder(
    linePoint: SIMD3<Double>, lineDir: SIMD3<Double>,
    cylCenter: SIMD3<Double>, cylAxis: SIMD3<Double>, cylRadius: Double
) -> [ExtremaResult]
```

- **OCCT:** `Extrema_ExtElCS` (line–cylinder).

---

**`Extrema_ExtElSS` implements plane/plane and nothing else, and even plane/plane computes only a
square distance.** Measured against the pinned 8.0.1 kernel in
`Scripts/repro/1632-extremaelss-refusal/`:

| pair | `Extrema_ExtElSS` on 8.0.1 |
|---|---|
| plane/plane, parallel | `IsDone`, `NbExt() == 1`, a square distance, and both point arrays left null |
| plane/plane, crossing | `IsDone`, `NbExt() == 0` |
| plane/sphere | constructor throws `Standard_NotImplemented` |
| sphere/sphere | constructor throws `Standard_NotImplemented` |
| sphere/cylinder, sphere/cone, sphere/torus | constructor throws `Standard_NotImplemented` |

**Changed in [#1632](https://github.com/SecondMouseAU/OCCTSwift/issues/1632).** This namespace used
to expose `planeToSphere` and `sphereToSphere` as well. Both wrapped a `Perform` overload that is
`throw Standard_NotImplemented();` in OCCT itself, so neither could return a result on any input,
and both answered `[]`, which is how the rest of this page spells "no extrema found". They are
removed rather than left answering a kernel gap in the vocabulary of an ordinary result. For a
plane-sphere or sphere-sphere distance use `Surface.extremaSS(other:)`
(`GeomAPI_ExtremaSurfaceSurface`), which answers both numerically.

`planeToPlane` no longer returns `[ExtremaResult]` either, for the same reason: its `point1` and
`point2` were `SIMD3(0, 0, 0)` written by the bridge, not points OCCT computed.

---

### `ExtremaElSS.planeToPlane(plane1Point:plane1Normal:plane2Point:plane2Normal:)`

Closed-form distance between two planes.

```swift
public static func planeToPlane(
    plane1Point: SIMD3<Double>, plane1Normal: SIMD3<Double>,
    plane2Point: SIMD3<Double>, plane2Normal: SIMD3<Double>
) -> (isParallel: Bool, squareDistance: Double?)
```

Two parallel planes have one extremal distance. Two crossing planes have none: their distance is
zero all along their intersection line, and `Extrema_ExtElSS` reports `NbExt() == 0` for that
rather than an extremum.

No point pair is reported, because OCCT computes none.
`Extrema_ExtElSS::Perform(gp_Pln, gp_Pln)` fills its square-distance array and leaves both point
arrays as null handles, so `Points()` there is an uncatchable fault rather than a value the bridge
could read. Nor is there a pair worth fabricating: for two parallel planes every point of one,
paired with its own projection onto the other, is a minimum, so any single pair would be an
arbitrary choice presented as a measurement.

- **Returns:** `isParallel`, and `squareDistance`, which is non-`nil` exactly when the planes are
  parallel. Coincident planes are parallel at distance zero, and report `.some(0)`. `(false, nil)`
  covers both crossing planes and a refused input, such as a zero-length normal.
- **OCCT:** `Extrema_ExtElSS` (plane-plane), reading `SquareDistance(1)` and never `Points`.
- **Example:**
  ```swift
  let r = ExtremaElSS.planeToPlane(
      plane1Point: .zero, plane1Normal: SIMD3(0, 0, 1),
      plane2Point: SIMD3(0, 0, 5), plane2Normal: SIMD3(0, 0, 1))
  if let sq = r.squareDistance {
      print(sq.squareRoot())  // 5.0
  }
  ```

---

### `ExtremaPointCurve.pointToLine(point:lineOrigin:lineDir:tolerance:)`

Closed-form nearest/farthest point from a 3D point to an infinite line.

```swift
public static func pointToLine(
    point: SIMD3<Double>,
    lineOrigin: SIMD3<Double>, lineDir: SIMD3<Double>,
    tolerance: Double = 1e-6
) -> [ExtremaResult]
```

- **OCCT:** `Extrema_ExtPElC` (point–line).

---

### `ExtremaPointCurve.pointToCircle(point:center:normal:radius:tolerance:)`

Closed-form nearest/farthest point from a 3D point to a circle.

```swift
public static func pointToCircle(
    point: SIMD3<Double>,
    center: SIMD3<Double>, normal: SIMD3<Double>, radius: Double,
    tolerance: Double = 1e-6
) -> [ExtremaResult]
```

- **OCCT:** `Extrema_ExtPElC` (point–circle).
- **Example:**
  ```swift
  let pts = ExtremaPointCurve.pointToCircle(
      point: SIMD3(0, 0, 5),
      center: .zero, normal: SIMD3(0, 0, 1), radius: 3
  )
  if let nearest = pts.min(by: { $0.squareDistance < $1.squareDistance }) {
      print(sqrt(nearest.squareDistance))
  }
  ```

---

### `ExtremaPointCurve.pointToEllipse(point:center:normal:xDir:majorRadius:minorRadius:tolerance:)`

Closed-form nearest/farthest point from a 3D point to an ellipse.

```swift
public static func pointToEllipse(
    point: SIMD3<Double>,
    center: SIMD3<Double>, normal: SIMD3<Double>, xDir: SIMD3<Double>,
    majorRadius: Double, minorRadius: Double,
    tolerance: Double = 1e-6
) -> [ExtremaResult]
```

- **OCCT:** `Extrema_ExtPElC` (point–ellipse).

---

### `ExtremaPointCurve.pointToParabola(point:center:normal:xDir:focal:tolerance:)`

Closed-form nearest/farthest point from a 3D point to a parabola.

```swift
public static func pointToParabola(
    point: SIMD3<Double>,
    center: SIMD3<Double>, normal: SIMD3<Double>, xDir: SIMD3<Double>,
    focal: Double,
    tolerance: Double = 1e-6
) -> [ExtremaResult]
```

- **Parameters:** `focal`, focal parameter of the parabola.
- **OCCT:** `Extrema_ExtPElC` (point–parabola).

---

### `ExtremaPointSurface.pointToPlane(point:planePoint:planeNormal:tolerance:)`

Closed-form nearest/farthest point from a 3D point to a plane.

```swift
public static func pointToPlane(
    point: SIMD3<Double>,
    planePoint: SIMD3<Double>, planeNormal: SIMD3<Double>,
    tolerance: Double = 1e-6
) -> [ExtremaResult]
```

- **OCCT:** `Extrema_ExtPElS` (point–plane).

---

### `ExtremaPointSurface.pointToSphere(point:center:radius:tolerance:)`

Closed-form nearest/farthest point from a 3D point to a sphere.

```swift
public static func pointToSphere(
    point: SIMD3<Double>,
    center: SIMD3<Double>, radius: Double,
    tolerance: Double = 1e-6
) -> [ExtremaResult]
```

- **OCCT:** `Extrema_ExtPElS` (point–sphere).

---

### `ExtremaPointSurface.pointToCylinder(point:center:axis:radius:tolerance:)`

Closed-form nearest/farthest point from a 3D point to a cylinder.

```swift
public static func pointToCylinder(
    point: SIMD3<Double>,
    center: SIMD3<Double>, axis: SIMD3<Double>, radius: Double,
    tolerance: Double = 1e-6
) -> [ExtremaResult]
```

- **OCCT:** `Extrema_ExtPElS` (point–cylinder).

---

### `ExtremaPointSurface.pointToCone(point:apex:axis:semiAngle:refRadius:tolerance:)`

Closed-form nearest/farthest point from a 3D point to a cone.

```swift
public static func pointToCone(
    point: SIMD3<Double>,
    apex: SIMD3<Double>, axis: SIMD3<Double>,
    semiAngle: Double, refRadius: Double,
    tolerance: Double = 1e-6
) -> [ExtremaResult]
```

- **Parameters:** `semiAngle`, cone half-angle in radians; `refRadius`, reference radius at the apex plane.
- **OCCT:** `Extrema_ExtPElS` (point–cone).

---

### `ExtremaPointSurface.pointToTorus(point:center:axis:majorRadius:minorRadius:tolerance:)`

Closed-form nearest/farthest point from a 3D point to a torus.

```swift
public static func pointToTorus(
    point: SIMD3<Double>,
    center: SIMD3<Double>, axis: SIMD3<Double>,
    majorRadius: Double, minorRadius: Double,
    tolerance: Double = 1e-6
) -> [ExtremaResult]
```

- **OCCT:** `Extrema_ExtPElS` (point–torus).

---

## math_TrigonometricFunctionRoots

`TrigRoots` solves equations of the form `A·cos(x) + B·sin(x) + C·cos(2x) + D·sin(2x) + E = 0` over a specified interval (v0.109.0).

### `TrigRoots.solve(a:b:c:d:e:from:to:)`

Find all roots of the trigonometric polynomial in `[inf, sup]`.

```swift
public static func solve(
    a: Double = 0, b: Double = 0, c: Double = 0, d: Double = 0, e: Double = 0,
    from inf: Double, to sup: Double
) -> [Double]
```

- **Parameters:** `A`–`E`, equation coefficients; `inf`/`sup`, parameter interval.
- **Returns:** Array of root values in `[inf, sup]`, or empty if no roots exist.
- **OCCT:** `math_TrigonometricFunctionRoots`.
- **Example:**
  ```swift
  // Solve sin(x) = 0 on [0, 2π]
  let roots = TrigRoots.solve(b: 1, from: 0, to: 2 * .pi)
  // roots ≈ [0.0, π, 2π]
  ```

---

### `TrigRoots.hasInfiniteRoots(a:b:c:d:e:from:to:)`

Check whether all values in `[inf, sup]` satisfy the equation (the equation is identically zero on the interval).

```swift
public static func hasInfiniteRoots(
    a: Double = 0, b: Double = 0, c: Double = 0, d: Double = 0, e: Double = 0,
    from inf: Double, to sup: Double
) -> Bool
```

- **Returns:** `true` if the equation is identically satisfied throughout `[inf, sup]`.
- **OCCT:** `math_TrigonometricFunctionRoots::InfiniteRoots`.
