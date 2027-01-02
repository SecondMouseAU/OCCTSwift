---
title: Booleans
parent: Cookbook
nav_order: 1
---

# Booleans

Boolean operations combine two solids: **union** (fuse), **subtracting** (cut), and **intersection**
(common). In OCCTSwift they're methods on `Shape`, wrapping OCCT's `BRepAlgoAPI_Fuse` / `_Cut` /
`_Common`. Each is **fallible** (returns `Shape?`), a degenerate or failed boolean yields `nil`.

OCCT C++ reference: [Boolean Operations user guide](https://dev.opencascade.org/doc/overview/html/specification__boolean_operations.html)
(`/open-cascade-sas/occt` on context7).

## The three operations

OCCT's one-liner `TopoDS_Shape S = BRepAlgoAPI_Fuse(A, B);` becomes, here a cube and a
cylinder passing through it:

```swift
guard let box = Shape.box(width: 10, height: 10, depth: 10),
      let cyl = Shape.cylinder(at: SIMD3(0, 0, -8), direction: SIMD3(0, 0, 1),
                               radius: 3, height: 16) else { return }

let fused = box.union(cyl)          // BRepAlgoAPI_Fuse . A ∪ B  (box + protruding rod)
let cut = box.subtracting(cyl)      // BRepAlgoAPI_Cut  . A − B  (box with a through-hole)
let common = box.intersection(cyl)  // BRepAlgoAPI_Common. A ∩ B  (the rod stub inside the box)
```

<script type="module" src="https://cdn.jsdelivr.net/npm/@google/model-viewer/dist/model-viewer.min.js"></script>

<table>
<tr>
<td align="center"><model-viewer src="models/booleans-union.glb" poster="images/booleans-union.png" camera-controls auto-rotate environment-image="neutral" exposure="1.1" shadow-intensity="1" style="width:240px;height:220px;background:#eef1f5;border-radius:6px"></model-viewer><br><code>union</code> (A ∪ B)</td>
<td align="center"><model-viewer src="models/booleans-cut.glb" poster="images/booleans-cut.png" camera-controls auto-rotate environment-image="neutral" exposure="1.1" shadow-intensity="1" style="width:240px;height:220px;background:#eef1f5;border-radius:6px"></model-viewer><br><code>subtracting</code> (A − B)</td>
<td align="center"><model-viewer src="models/booleans-common.glb" poster="images/booleans-common.png" camera-controls auto-rotate environment-image="neutral" exposure="1.1" shadow-intensity="1" style="width:240px;height:220px;background:#eef1f5;border-radius:6px"></model-viewer><br><code>intersection</code> (A ∩ B)</td>
</tr>
</table>

<sub>🖱️ Drag to orbit · scroll to zoom · auto-rotating. The static render shows until the 3D model loads. (Models exported straight from these snippets via `Exporter.writeGLTF`.)</sub>

Volumes confirm the result (note `volume` is `Double?`, `nil` for non-solids / failures):

```swift
guard let a = Shape.box(origin: .zero, width: 10, height: 10, depth: 10),
      let b = Shape.box(origin: SIMD3(5, 0, 0), width: 10, height: 10, depth: 10) else { return }

a.union(b)?.volume        // 1500  (1000 + 1000 − 500 overlap)
a.intersection(b)?.volume // 500
a.subtracting(b)?.volume  // 500   (1000 − 500)
```

## Fuzzy value, tolerance for near-tangent faces

When operands share **near-coincident or near-tangent** faces, the exact boolean can produce
spurious slivers or fail. OCCT's fuzzy value (`SetFuzzyValue`) widens the intersection tolerance.
OCCT's C++ example sets `aFuzzyValue = 2.1e-5`; in OCCTSwift it's a parameter (default `0` = OCCT's
own default tolerance, negatives ignored):

```swift
// Two solids whose walls nearly coincide, a small fuzzy value lets them fuse cleanly.
let merged = outer.union(inner, fuzzyValue: 2.1e-5)
```

## Glue, coincident-face arguments

When you *know* the arguments share **coincident** faces (e.g. stacked blocks, consecutive loft
chunks sharing an end section), `glue` tells OCCT those faces touch instead of intersecting them,
a large robustness and speed win. Use it only when the faces really are coincident; gluing genuinely
interpenetrating solids gives a wrong result.

```swift
// Two unit cubes stacked along Z, sharing the face at z = 10.
guard let lower = Shape.box(origin: .zero, width: 10, height: 10, depth: 10),
      let upper = Shape.box(origin: SIMD3(0, 0, 10), width: 10, height: 10, depth: 10) else { return }

let stacked = lower.union(upper, glue: .shift)   // .off (default) / .shift / .full
// stacked.volume == 2000, a single shell
```

`BooleanGlue`: `.off` (default), `.shift` (`BOPAlgo_GlueShift`, shared faces, otherwise disjoint),
`.full` (`BOPAlgo_GlueFull`, all arguments coincident; fastest, strictest).

## Timeout, never hang on a pathological operand

A self-intersecting / inside-out operand can make a boolean **spin indefinitely**. Every boolean is
**wall-clock bounded** and returns `nil` at the deadline instead of hanging (default
`Shape.defaultBooleanTimeout` = 120 s; pass `0` to disable):

```swift
// Returns nil within ~5 s if the cut can't complete, rather than blocking forever.
let result = blank.subtracting(toolThatMightBeBad, timeout: 5)

// Opt out (unbounded, prior behaviour) for a known-heavy but valid boolean:
let heavy = assembly.union(part, timeout: 0)
```

The parameters compose: `a.subtracting(b, fuzzyValue: 1e-4, glue: .shift, timeout: 30)`.

## Tell a timeout apart from a failure

That `nil` is the same `nil` a failed boolean returns, and the two mean opposite things: a failure is
a property of the geometry, a timeout is a property of the deadline and of whatever else the machine
was doing. Reporting the second as the first sends whoever reads the error to inspect a shape that is
fine. Each boolean has an `*Outcome` sibling that separates them
([#1067](https://github.com/SecondMouseAU/OCCTSwift/issues/1067)):

```swift
switch blank.subtractionOutcome(tools) {
case .success(let cut):
    print("volume \(cut.volume as Any)")
case .timedOut:
    // Not the geometry. Give it longer, or run it somewhere less busy.
    print(blank.subtractionOutcome(tools, timeout: 600).shape as Any)
case .failed:
    // The geometry. A larger timeout will not help; screen the operands instead.
    print("the boolean declined these operands")
}
```

`unionOutcome` and `intersectionOutcome` are the same for `+` and `&`. Each takes exactly the
parameters its named sibling takes, and `union` / `subtracting` / `intersection` are now thin
wrappers returning `BooleanOutcome.shape`, so nothing changes for a caller who does not want the
distinction:

```swift
// These two lines are the same call.
let a = blank.subtracting(tools, timeout: 30)
let b = blank.subtractionOutcome(tools, timeout: 30).shape
```

`.timedOut` is **indeterminate**, not a negative result: the boolean might well have succeeded given
longer. That is the reading `isSelfIntersecting(timeout:)` gives its `nil`, and it inherits the
same caveat, that `timeout:` is cooperative rather than a hard deadline
([#293](https://github.com/SecondMouseAU/OCCTSwift/issues/293)). With `timeout: 0` there is no
watchdog at all, so `.timedOut` cannot occur.

The two signals are not interchangeable, though. `.timedOut` is the watchdog and only the watchdog;
`isSelfIntersecting`'s `nil` is wider, covering a refused argument and an errored analysis as well
([#1054](https://github.com/SecondMouseAU/OCCTSwift/issues/1054)), which is why it has no `timeout: 0`
escape.

## Validate an operand before a boolean

`isValidSolid` is a **topology** check, it does **not** catch global self-intersection (overlapping
faces of one solid), which is exactly what poisons a boolean. Screen operands with
`isSelfIntersecting(timeout:)` (returns `true` / `false` / `nil` = indeterminate). It's accurate but
**expensive** (seconds on B-spline solids), so it's opt-in:

```swift
switch solid.isSelfIntersecting(timeout: 30) {
case false: break    // clean, safe to use
case true:  return   // reject, would poison the boolean
case nil:   break    // indeterminate, treat as unknown, decide per use case
}
```

`nil` covers three things, not just the timeout: the analysis ran out of `timeout`, the analyzer
refused the shape as an argument Boolean Operations cannot use, or the check errored. All three
mean "unknown", never "clean" (#1054).

### Recipe: trust a loft result before cutting with it

A `loft(ruled: false)` can return a solid whose wall crosses itself and that still reports
`isValidSolid == true` (see [issue #206](https://github.com/gsdali/OCCTSwift/issues/206)). Two tests
at the source screen for it. **Neither proves the loft sound**: a loft that passes both is not known
to be bad, and that is all they say.

**Refuse a negative `signedVolume`. Do not turn it with `orientedForward()`.**
`BRepOffsetAPI_ThruSections` already reverses the shell it builds when the point at infinity
classifies as inside it, so a loft does not come back merely facing inward: a clean loft built from
the top profile down reads the same positive volume as one built from the bottom up. A loft whose
`signedVolume` is still negative had a wall that crossed itself in every case measured
([#3742](https://github.com/SecondMouseAU/OCCTSwift/issues/3742)), and `orientedForward()` turns the
sign and keeps the crossing. A cylinder of radius 2 lofted through z = 0, 10 and 5 reads
`signedVolume == -62.83`; turned, it reads `+62.83`, `isValid == true` and
`isSelfIntersecting() == false`, with its wall lying on itself from z = 5 to z = 10. That is what
this recipe used to accept.

**Then reject what `isSelfIntersecting` reports**, knowing what it gets wrong. It repeats what
`BOPAlgo_ArgumentAnalyzer` records, which is wrong in two cases
([#3675](https://github.com/SecondMouseAU/OCCTSwift/issues/3675)): a loft closed on its first
profile reads `true` although it is sound (the closing seam is recorded as an intersection), so the
recipe is for **open** lofts; and a wall that folds back onto itself, so that two parts of one face
coincide, reads `false`.

**A fold can pass both.** The same cylinder lofted through z = 0, 10, 5 and 20 folds the same way and
ends above where it started, so its `signedVolume` is `+251.33`, and `isSelfIntersecting()` reads
`false` for it. Subtracting it from a 10 x 10 x 3 box placed across the fold removed 0.0003 of the
37.70 a sound cylinder would have removed, and the result reported `isValid == true`
(`Scripts/repro/3742/`, measured on `kernel-8.0.2-c4`). Where the profiles come from data you do
not control, check the result of the boolean as well, for example its `volume` against the figure
you expect.

```swift
let sections = [0.0, 5, 10].map {
    Wire.circle(origin: SIMD3(0, 0, $0), normal: SIMD3(0, 0, 1), radius: 2)!
}
let stock = Shape.box(origin: SIMD3(-5, -5, 2), width: 10, height: 10, depth: 6)!

guard let solid = Shape.loft(profiles: sections, solid: true, ruled: false),
      solid.signedVolume > 0,                       // negative: the wall crosses itself, so refuse it
      solid.isSelfIntersecting() == false           // catches some crossings, not a fold (#3675)
else {
    // fall back (e.g. ruled: true, or a simpler profile correspondence)
    return
}
let part = stock.subtracting(solid)                 // not known to be bad; neither test proves more
print(part?.volume ?? .nan)                         // 524.60, the box less a cylinder of radius 2
```

## See also

- API mapping: [`../../API_REFERENCE.md`](../../API_REFERENCE.md)
- Concepts (B-Rep topology, handles): [`occt-concepts.md`](../occt-concepts.md)
- History recording across booleans: `unionWithFullHistory` / `subtractedWithFullHistory` (CHANGELOG v1.0.2).
