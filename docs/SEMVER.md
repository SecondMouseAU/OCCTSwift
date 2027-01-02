---
title: Versioning (SemVer)
nav_order: 11
---

# Versioning. OCCTSwift

This document says what an OCCTSwift version number means and lists what every release changed for
a consumer. The rule itself is
[`okf/policies/version-numbering.md`](../okf/policies/version-numbering.md); this page is its
record.

**From v4.1.0 a version reads `UPSTREAM.BREAKING.COMPATIBLE`.** It is not plain
[SemVer 2.0.0](https://semver.org/): the first number follows upstream OCCT and nothing else, so a
breaking change moves the second number. Releases up to v4.0.2 were numbered by plain SemVer, and
their sections below are kept as they were written.

## Quick reference

| Number | Moves when | Examples |
|--------|------------|----------|
| **First** (`X.0.0`) | OCCTSwift moves to a new upstream OCCT release line (a new OCCT minor or major, such as 8.1 or 9.0) | The release that follows OCCT 8.1 |
| **Second** (`x.Y.0`) | The release holds at least one breaking change: a removed or renamed symbol, a changed signature, a new case on a public enum, a call that answers differently where the old answer was usable | v4.1.0 |
| **Third** (`x.y.Z`) | Anything else: a fix, an additive public API, a kernel rebuild on the same OCCT line | v4.0.1, v4.0.2 |

**Pin up to the next second number:**

```swift no-typecheck: a Package.swift dependency line, not a statement
.package(url: "https://github.com/SecondMouseAU/OCCTSwift.git", .upToNextMinor(from: "4.1.0"))
```

Within one second number every update is safe to take blindly. A new second number has a break
set, listed under its heading below: read it, then move the pin. `from: "4.1.0"` resolves across
second numbers and so across breaks; do not use it.

**Under the earlier numbering a break needed a new first number or a recorded exception.** One
exception was recorded, [v1.17.0](#recorded-exception-v1170-2026-07-29), which breaks source
compatibility in two named places. v2.0.0, v3.0.0 and v4.0.0 were first-number releases cut for
breaks in the Swift surface while the kernel stayed on OCCT 8.0, which is what the present scheme
exists to stop.

**v2.0.0 was a major, so its breaks are not exceptions.** Twelve entries stood in this list as
"recorded exception, Unreleased" while the work was in flight. Every one of them ships in v2.0.0,
where a breaking change needs no exception at all, so they are now [v2.0.0's break
set](#v200) rather than exceptions to anything. That reclassification is the assembly step
[`semver-at-release.md`](../okf/policies/semver-at-release.md) exists to force: the ledger had
grown to thirteen entries of which twelve were about a major that permits breaks outright, and
reviewers had begun faulting PRs for not adding to it.

Read [v2.0.0](#v200) before upgrading from a v1.x. It lists every break in one table, marked as a
compile error or a silent value change, each linked to its measurement and migration.


## Rules

### First number, `X.0.0`

**From v4.1.0 the first number moves only when OCCTSwift moves to a new upstream OCCT release
line.** A new OCCT minor or major reshapes enough of the C++ surface that the wrapper changes with
it, and the bundled kernel is part of what a consumer depends on, so the number says which OCCT a
version carries. An OCCT patch release on the same line, a rebuild with a different set of carried
patches and a new kernel asset do not move it. A breaking Swift change may ride along with a
first-number release and does not need one: it moves the [second number](#second-number-xy0).

**The first-number releases below were cut under the earlier numbering**, where either of two
events was sufficient:

1. **OCCT major version bump.** The whole cohort moved together.

2. **Breaking change to the public Swift API.** A removed type, a renamed method, a changed return type, a tightened parameter type, a raised platform floor, anything a consumer might have to fix on their side after pinning forward. This is the rule the present scheme retires: such a change now moves the second number.

The cohort moved to v1.0.0 on 2026-05-07 alongside [OCCT 8.0.0 GA](https://github.com/Open-Cascade-SAS/OCCT/releases/tag/V8_0_0),
and to v2.0.0 under Rule 2, on the accumulated breaks recorded below. v3.0.0 is a further
Rule 2 major on a much smaller set: the kernel does not move, and the breaks are listed
below. v4.0.0 is a third Rule 2 major, on the breaks tabulated under it below, and is assembled
here; `v4.0.0-rc.1` was its release candidate.

#### v4.0.0

**A major by Rule 2, on a much larger set than v3.0.0.** The kernel moves from OCCT `V8_0_1` to
`V8_0_2`, an OCCT patch release, and is rebuilt as `kernel-8.0.2-c1`, the carry kernel, which holds
fifty-one of the patches in `Scripts/patches/` where the v3.0.0 asset carried seventeen. Rule 1 is
about an OCCT major, so a patch bump is a MINOR trigger at most and forces nothing on its own, as the
rebuild as `v4.0.0-kernel.1` did not. What forces the major is Rule 2, carried by the breaking changes
tabulated below. The three kernel-pin paragraphs that follow, for beta.5, beta.6 and beta.7, are
frozen measurements of those betas and are kept as they were; the pin of the release candidate is the
fourth.

**The kernel pin of `v4.0.0-beta.5`, a frozen measurement of 2026-10-10.** `Package.swift` pins
`v4.0.0-kernel.6` (#3260). That release carries forty-five patches in the native asset and the same
forty-five in the wasm asset, with the eleven WASI-only source changes on top of the wasm one, and
`Scripts/check-wasm-kernel-parity.py` reports the two clean with no acknowledgement standing.
Patch `0031` (the `BSplCLib_Cache`/`BSplSLib_Cache` locks) is retired at this repin and is not in
that asset, and `0058` and `0059` are pinned by it. The first beta.5 assembly (2026-10-03) was
pinned at `v4.0.0-kernel.4` (#3031); `v4.0.0-kernel.5` (#3151) sat between. The behaviour the
kernel changes carry to a consumer is recorded under the headings below, not here.
`ls Scripts/patches/*.patch | wc -l` and that script re-derive it, and
[`okf/references/carried-occt-patches.md`](../okf/references/carried-occt-patches.md) is where the
inventory is kept.

**The kernel pin of `v4.0.0-beta.6`, a frozen measurement of 2026-10-16.** `Package.swift` pins
`v4.0.0-kernel.7` (#3469). That release carries fifty patches in the native asset and the same fifty
in the wasm asset (`0010` to `0069`, the retired numbers absent), with the eleven WASI-only source
changes on top of the wasm one, and `Scripts/check-wasm-kernel-parity.py` reports the two clean with
no acknowledgement standing. Five patches are new since `v4.0.0-kernel.6`: `0064` (#3335), `0065`
(#3350), `0066` (#3464), `0068` (#3449) and `0069` (#3330). The `url:` and `checksum:` in
`Package.swift` are the `OCCT.xcframework.zip` asset of that release, whose published digest is the
checksum recorded there. What each patch changes for a caller is recorded under "What
`v4.0.0-beta.6` adds to the picture" below.

**The kernel pin of `v4.0.0-beta.7`, a frozen measurement of 2026-11-04.** `Package.swift` pins
`v4.0.0-kernel.8` (#3504). That release carries fifty-nine patches in the native asset and the same
fifty-nine in the wasm asset (`0010` to `0078`, the retired numbers absent), with the eleven
WASI-only source changes on top of the wasm one, and `Scripts/check-wasm-kernel-parity.py` reports
the two clean with no acknowledgement standing. Nine patches are new since `v4.0.0-kernel.7`:
`0070`, `0071`, `0072` and `0078` (#3489), `0073`, `0074` and `0077` (#3490), `0075` (#3496) and
`0076` (#3495). The `url:` and `checksum:` in `Package.swift` are the `OCCT.xcframework.zip` asset
of that release, whose published digest is the checksum recorded there. What each patch changes for
a caller is recorded under "What `v4.0.0-beta.7` adds to the picture" below.

**The kernel pin of `v4.0.0-rc.1`, a frozen measurement of 2026-11-25.** `Package.swift` pins the
`kernel-8.0.2-c1` pre-release of this repository, published 2026-11-25, whose asset URL is
independent of any semver tag. It is OCCT `V8_0_2` (tagged 2026-11-21, 36 commits and 184 files after
`V8_0_1`, per `docs/occt-upgrades.md`) plus the fifty-one patches in `Scripts/patches/`:
`ls Scripts/patches/*.patch | wc -l` reports 51, the manifest comment in `Package.swift` enumerates
51, and the native asset lacks none of them. The wasm asset is `libOCCT-wasm.tar.gz` on the same
release, and `Scripts/check-wasm-kernel-parity.py` reports the two clean at fifty-one carried patches
(`0010` to `0080`, the retired numbers absent) and eleven WASI patches, with no acknowledgement
standing. Against `v4.0.0-kernel.9`, the last kernel before this one (sixty-one patches), ten patches
retire because `V8_0_2` absorbed them (`0019`, `0029`, `0034`, `0043`, `0044`, `0045`, `0048`,
`0052`, `0054` and `0064`), three are rebased onto it (`0053`, `0073` and `0074`), and none is new:
`0079` and `0080` (#3506, #3509), which `kernel.9` added, are kept. `kernel.9` was pinned on `main`
(#3532) without a beta being cut and is superseded here, which is why no `v4.0.0-beta.8` exists.
What the move from `V8_0_1` to `V8_0_2` changes for a caller is recorded under "What `v4.0.0-rc.1`
adds to the picture" below.

**Two kernel flavours exist, and v4.0.0 ships the hardened one.** The plan has a hardened carry
kernel as the default and a vanilla kernel as an LTS opt-in (#3544, #3545). The vanilla kernel is the
`kernel-8.0.2` pre-release (OCCT `V8_0_2` with no carried patch; on wasm only the eleven WASI
patches), published 2026-11-25, and a preview of that flavour is released as the pre-release
`v4.0.0-lts.1`. That tag no longer resolves (#3577); its replacement is `v4.0.1-lts.1`, which a
consumer pins with `exact: "4.0.1-lts.1"` because a range such as `from: "4.0.1"` never resolves a
pre-release. The preview is not v4.0.0: this tree's `Package.swift`
pins the carry kernel and carries no trait that selects a flavour, so a build of it links the carry
kernel. `Kernel.flavour` is how a program asks which kernel it has. How the LTS flavour is carried
after v4.0.0 is not decided and waits until the hardened release is out (`docs/v4.0.0-plan.md`,
#3545). This section is written for the carry kernel alone.

Many of these breaks share one shape, and it is worth naming because it explains the release:
**a function that could not fail, and did, gains the ability to say so.**
`SAWireAnalysis.checkOuterBound` returns `Bool?` where it returned `Bool`, because a refused check
and a clean verdict were the same answer. `BoundSortBox.compare` returned indices that were off by
one against its own documented contract. `featFuse` and `featCut` silently returned the wrong shape
for every call ever made, and `dividedByNumber` always returned `nil`. None of these had a correct
behaviour to preserve, which is why several have no migration beyond reading the new answer.

`v4.0.0-beta.5` adds more of the same shape, from the hunt for values that read as measurements and
were never computed (#726). A witness point that was a zero where the kernel produced none becomes
`nil` (`Shape.FaceFaceExtrema`, `Shape.CommonPart`, `ExtremaResult`), a `Double` read from outside an
array's range becomes `Double?` (`MathMatrix`, `IntfTool`), and a `Bool` that could not say "not
checked" becomes `Bool?` (`Shape.isSubShapeValid`). Each was a wrong answer a caller could not tell
from a right one, which is the case for making the type say so.

**Two of the breaks recorded through beta.4 were not declared by the PR that made them**, and were
re-derived from the diff while assembling this section, which is the failure mode
[`semver-at-release.md`](../okf/policies/semver-at-release.md) names and accepts. They are marked
below. One of them, `PaperSize`, had also gone undetected in the documentation for months; the gate
that now catches that class is #2145.

**And one declared MAJOR is not in this list, because the change never landed.** #1138's body says
"Consumers calling any of the 14 `SAWireAnalysis` check functions must now handle the optional
return". Its merged diff is nine lines of comment in `OCCTBridge_Healing.mm` plus a census document,
it touches no header and no Swift file, and `checkOrder` and its thirteen siblings return plain
`Bool` today exactly as they did before. Only `checkOuterBound` returns `Bool?`, from #1096.

Checking the claim against the diff is the reviewer's job under that policy and it did not happen
here, so the release assembly is where it surfaced. Every other MAJOR recorded through beta.4 was
then verified against the current source rather than taken from its PR body: all but this one held.
Documenting it would have told consumers to change working code.

**One MINOR is not internal, and is the largest addition in the line: a new platform.** As of
`v4.0.0-beta.4` the package builds and runs on **`wasm32-unknown-wasip1`** (#1689, #2762).

**The wasm work itself is additive by construction**: its edits to `Sources/` are either a header
include that is a no-op where Foundation already supplied it, or guarded behind `os(WASI)` /
`isWASI`, which is what #2762 states and what the full suite passing unchanged demonstrates. That is
a claim about the wasm work, not about the release: twenty-nine `Sources/` files changed since
beta.3 and most did so for unrelated reasons, including the Apple-platform behaviour changes
recorded under #2186 below.

At `v4.0.0-beta.4` the wasm surface was the whole public API **except
`Shape.isSelfIntersecting(hardTimeout:)`**, whose contract is a hard wall-clock deadline enforced
from a second thread and which therefore cannot exist on a single-threaded target. #3229 settled
the open decision (#2760) by making it exist everywhere with the same signature: on Apple it is
unchanged, and on wasm the bound is cooperative and can overrun where OCCT reaches no checkpoint,
so a worker or process the caller can terminate is the real hard bound there. That is additive
(MINOR), and the cross-platform compile-time difference is gone.

Two things a consumer should know before pinning beta.4 or later for wasm. The kernel is a **separate
release asset**, `libOCCT-wasm.tar.gz`, fetched by `Scripts/fetch-occt-wasm.sh` rather than resolved
by SwiftPM, because there is no `binaryTarget` for a bare static library; and the build needs a
consumer-side toolset, which `Scripts/make-wasi-toolset.py` writes. The recipe is
[`guides/wasm-consumer-setup.md`](guides/wasm-consumer-setup.md). **Module size was unaddressed at
beta.4**, at about 27 MB brotli; see the beta.5 paragraph below for what #2839 changed.

**A second MINOR, on Apple platforms**, from retiring three mitigations the kernel repin made
obsolete (#2186): `Document.datum(at:)` and the datum mutators now succeed on a datum carrying an
annotation point with no annotation plane where they returned `nil`/`false`, `dimTolToolToleranceCount`
returns the real count where it returned `0`, and `rescaleGeometry` no longer refuses such a
document. Each is a wrong or withheld answer becoming a correct one, so nothing that worked stops
working, but a caller asserting on the old refusal will see the new value.

**What `v4.0.0-beta.5` adds to the picture.** Its breaks are in
[their own table](#new-in-v400-beta5-every-break-and-what-a-caller-does) below, each with a
migration. One declaration was removed, the deprecated alias `Shape.isEmptyShape` (#3062); the
other breaks change a type or a value. The other kinds of change are not compile errors and are
listed here, because a consumer upgrading from beta.4 should read them.

**Additive API, MINOR.**

- `BRepGraph.occurrences(of:from:)` and `occurrences(ofNode:from:)`, with `BRepGraph.Occurrence` and
  `BRepGraph.UsagePathStep`: an occurrence-aware lookup that wraps usage paths (#2835).
- `Surface.minDistance(to:uvBounds1:uvBounds2:)`, the distance between parallel surfaces, which
  `Surface.extrema(to:)` still declines to report (#2876).
- `Surface.bezierFill(_:_:_:style:)` and a `Surface.bsplineFill(curves:style:)` taking a triple, the
  three-curve `GeomFill` constructors (#2841, #2842).
- `Messenger.capturingDefaultOutput(_:)`, `Messenger.silencingDefaultOutput(_:)`,
  `Messenger.defaultPrinterCount` and `Messenger.isDefaultOutputCaptured` (#3021).
- `Shape.CommonPart.vertexParameter1` and `vertexParameter2`, the parameters at which OCCT places the
  new vertex of a `.vertex` part (#3012).
- `IntfTool.segmentCount` and `MathMatrix.isSquare`, and a `@discardableResult Bool` return on
  `MathMatrix.setValue(row:col:value:)`, `MathMatrix.transpose()` and
  `GeomDirection.setCoordinates(x:y:z:)` (#2857, #2860, #2331).
- `GProps`, a handle over `GProp_GProps` with `GProps.cylinder`, `cone`, `sphere` and `torus`
  constructors, `mass`, `centreOfMass`, `matrixOfInertia`, `staticMoments`, `momentOfInertia`,
  `radiusOfGyration`, `principalProperties`, `symmetry` and `add`, over `GProp_SelGProps` and
  `GProp_VelGProps` (#3132; carried patch `0057`).
- `Messenger.defaultTraceLevel` and `Messenger.setDefaultTraceLevel(_:)`, the host's control over
  the default messenger's printers, which silences the statistics block of a STEP write while
  keeping warnings and failures. The default is unchanged (#3062, #3029).
- `Shape.isSelfIntersecting(hardTimeout:)` exists on wasm, with a cooperative bound (#3229).
- In the C bridge, `OCCTGProps*` and `OCCTGPropsRef` for `GProps` (#3132),
  `OCCTBridgeRefusedReleaseCount` (#2952) and `OCCTTObjApplicationRefCount` (#2897),
  diagnostics for a release the bridge refused, beside the functions behind the Swift additions
  above. A new internal target, `OCCTPlatform`, is neither a product nor re-exported (#2839).

**Values, MINOR: a wrong or fabricated answer becomes a measurement.** No signature moves in any of
these, so nothing stops compiling, and a caller that compensated for the old number will see the
change.

- `Mesh.normals` returns real surface normals where it returned `(0, 0, 1)` at every vertex (#2337).
  The mesh Booleans, `union(with:deflection:)`, `subtracting(_:deflection:)` and
  `intersection(with:deflection:)`, are documented for what they always did, Booleans on the sewn
  surfaces rather than on volumes (#2301); `Shape.solid(from:)` is the route to the volume answer.
- `Face.surfaceInertia(epsilon:)` returns a real area and centre of mass where it returned `0` and
  `nil`, and `Face.surfaceInertia` returns the trimmed area where it returned the untrimmed patch's:
  a 20 x 20 face with a radius-3 hole moves from 400 to 371.7256661176920 (#2204).
- `Face.volumeInertia` and `Shape.vinertGK(location:tolerance:computeCG:)` integrate the trimmed
  face, so the per-face contributions of a holed plate sum to `Shape.volume` where they overshot it
  by 6 pi (#2806).
- `Face.volumeInertia(planeNormal:planeDistance:)` returns the signed column volume about the plane
  at `planeDistance`, where it returned a fabricated `0.0` with a `nil` centre of mass on both
  platforms at beta.4 (#2827, #2873; carried patches `0043` and `0048`).
- `GeometryProperties.coneSurfaceArea(semiAngle:refRadius:height:)` and `coneVolume(...)` return the
  closed forms. The area was low by a factor of `cos(semiAngle)`, and the volume carried a spurious
  `sin(semiAngle)` and collapsed to zero as the cone approached a cylinder (#2992; carried patches
  `0050` and `0051`).
- `SheetMetal.Builder.build()` returns the correct solid for a stepped seam. It filleted the free
  edge of the wider flange and came out below the flange volume by `r^2 (1 - pi/4)` times the
  surplus length (#2972).
- `BRepGraph.findNode(for:)` and `hasNode(for:)` resolve the sub-shapes of a placed instance to the
  definition node it instantiates, where they returned `nil` and `false` (#2650).
- Edge lengths measure with adaptive arc length where one Gauss rule was wrong by up to 1.5 percent
  on elliptical and other non-circular edges: `Edge.length` (#3077), `Shape.totalEdgeLength` and
  `linearProperties()` (#3085, whose centroid was 0.165 off on a 10 x 1 ellipse) and the small-edge
  classification of `Shape.analyze`, which flips for the narrow band of edges within about 1.5
  percent of the tolerance and so moves `smallEdgeCount`, `totalProblems` and `isHealthy` (#3095).
  Lines and circles read the same. #3077 states PATCH and is recorded MINOR beside the other three.
- A concave sheet-metal bend is rounded with a prism, not a fillet: it returns a valid solid on the
  closed form where it returned an invalid one or one up to 0.375 off, and a radius that reaches past
  a flange's face now throws `filletFailed` (#3096).
- `Curve2D.parabola` and `arcOfParabola` place the focus where asked for a non-unit direction
  (#3090). `ConstructionAxis.intersectionOfPlanes` has its origin on the line the planes share
  (#3078, stated PATCH).
- The `NLPlate` surface deformations pass through their constraint targets where they missed or
  returned `nil`, with a different pole count and knot vector (#3177, stated PATCH).
- `FeatureReconstructor`'s `revolve` builds a Solid where it answered a Shell, so a following hole
  now cuts (#3175, stated PATCH).
- `BRepGraph` absorbed history is recorded in node-id order, so every `sequenceNumber` of absorbed
  history differs and `createdBy(... occurrence:)` can name a different node (#3102).
- `PresentationStyle.isEmpty` is `false` for a hidden style with no colours, where it was `true`
  (#3120, stated PATCH).
- Kernel changes that arrive with the repin to `v4.0.0-kernel.5` and `.6`: a deterministic arc-join
  offset face order where it was allocator-dependent (patch `0053`; the offset of two fused boxes
  with coplanar faces left split deterministically fails, where it succeeded in 7 to 11 of 20
  processes), `GProp_SelGProps` and `GProp_VelGProps` values for a cone, cylinder, sphere and torus
  (patches `0055` and `0057`), and fillets of two edges whose radii sum to the width of the face
  between them (patch `0059`, #3225), which returned `nil` and now return a valid shape (#3151,
  #3260).

**Refusals, MINOR: input that was answered with garbage is refused.** The return type already
allowed the refusal in each case, so nothing stops compiling.

- The `isCN` wrappers, `Curve3D.isCN(_:)`, `Curve3D.bezierIsCN(_:)`, `Curve2D.isCN(_:)`,
  `Curve2D.bsplineIsCN(_:)`, `Surface.isCNu(_:)`, `Surface.isCNv(_:)`, `Surface.bezierIsCNu(_:)` and
  `Surface.bezierIsCNv(_:)`, return `false` for a negative order where they returned `true` (#2862).
- `bezierInsertPoleAfter`, `bezierRemovePole`, `bezierIncreaseDegree`, `setPole(at:point:)` and
  `setWeight(at:weight:)` return `false` where they returned `true` after corrupting the heap.
  `Surface.fromCylinder` and `fromCone` return `nil` for `u2 < u1` or a span past a full turn, where
  they returned a fabricated surface or crashed. `Edge.tangentialDeflectionPoints`,
  `Curve3D.drawAdaptive` and `Curve2D.drawAdaptive` return an empty array for a deflection below the
  kernel's floor, where they returned a fraction of the curve labelled as the whole (#2859, #2861).
- `Document.setBooleanArray(tag:values:)`, `setByteArray`, `setExtStringArray` and
  `setReferenceArray` return `false` for an empty array where they returned `true` and created an
  attribute that could not be reloaded. The PR that did this invited a MAJOR; it is recorded MINOR
  because no input that produced a working result changed (#2866).
- `AssemblyNode.setIntegerArrayValue(at:value:)` and `setRealArrayValue(at:value:)` return `false`
  outside the array's own range, where they wrote out of bounds and returned `true`, and
  `initIntegerArray(lower:upper:)` and `initRealArray(lower:upper:)` refuse `upper < lower` (#2855).
- Every mesh, tessellating-export, proximity, self-intersection, poly-HLR and coherent-triangulation
  entry point refuses a NaN linear deflection, and the meshing entry points refuse a NaN angular
  deflection, each with that call's own documented refusal: `nil`, an empty result, or a thrown
  `ExportError`. A NaN linear deflection started a tessellation that did not return, and a NaN angle
  returned the coarsest mesh with `IsDone()` true. A value below the floor (`1e-7` linear, `1e-12`
  angular) or negative was already refused by the kernel's own throw, so only NaN changes what a
  consumer sees (#2879, #2900).
- `Shape.edgePolyline(at:deflection:maxPoints:)` returns `nil`, and `Shape.allEdgePolylines` and
  `allEdgePolylinesIndexed` return `[]`, for a deflection below `Precision::Confusion()`, where they
  returned a truncated leading sliver of each edge labelled as the whole (#2872).
- `Curve2D.fromEllipseArc` returns `nil` for a sweep of zero or less, past a full turn or with a
  non-finite bound, `CurveProfiler.perform()` returns `false` on an empty profiler where it did not
  return at all, and `CurveProfiler.poles(curveIndex:)` returns `[]` outside `1...n` (#2884).
- `BRepGraph.translated(dx:dy:dz:copyGeometry:)` with `copyGeometry: false` and a non-zero
  translation returns `nil`, where it returned a graph that had not moved (#2913).
- `MathMatrix.invert()` and `transpose()` on a non-square matrix return `false`,
  `MathSolver.uzawa(...)` returns `nil` for more constraints than variables,
  `Shape.scaledAboutPoint(_:factor:)` returns `nil` for a zero factor where it returned a zero-volume
  solid, and `Shape.trsfModification(...)` returns `nil` for a singular 3x3 where it applied a `nan`
  transform (#2860).
- `Shape.middlePath(start:end:)` refuses a null shape, an edge, the same shape twice and touching
  ends where it aborted the process (#3107), and patch `0058` returns a path for the pairs that
  aborted inside the kernel (#3199, stated PATCH; #3260 pins it). The pairs that already answered
  answer the identical path, measured on 42 of 42.
- `Shape.loft` refuses fewer than two sections, where one profile aborted the process (smooth) or
  returned an invalid shape (ruled) (#3103).
- The extrusion, draft, revolve and mesh builders refuse zero, NaN and overflowing input, and the
  revolve and revolved-feature builders return `nil` for an unusable axis where they returned a
  shape (for the thru-all feature, the unchanged original) (#3108). A revolve angle past 1e4
  radians answers `nil` (#3122, stated PATCH), and `Shape.fromMesh` refuses a triangle index outside
  `1...points.count` where it crashed or built an empty shape that read as a valid result (#3119,
  stated PATCH).
- `Curve2D.parameterAtLength` refuses a non-finite distance, `Curve3D.parameterAtLength`,
  `edgeParameterAtArcLength` and `edgeParameterAtFraction` answer `0` for one (#3092), and
  `Curve2D.interpolate(through:tangents:)` answers `nil` for an out-of-range tangent key (#3084).
- Every fillet and chamfer entry point answers `nil` for a result the kernel reported done and
  `BRepCheck` found invalid (#3232). Not PATCH, because a configuration that returned a shape now
  does not; a caller that force-unwrapped the old result now traps at the unwrap, though what it held
  was unusable.
- `FeatureReconstructor` lists in `skipped` a boolean whose result volume its operands cannot allow
  (#3231, stated PATCH) and a boolean with a solid-less operand (#3185, stated PATCH), where each
  reported a wrong result as fulfilled, which its documented contract already promised.
- A done-but-null offset result returns `nil` where it returned a wrapper around a null shape, so
  code that read `isNull` on the result takes its `nil` branch (#3080, stated PATCH).
- `Curve2D.bezierInsertPoleAfter(_:point:)` and the 3D `insertPoleAfter(index:point:)` accept one
  pole more before refusing, `MaxDegree() + 1`, the count the constructors already allow. That
  arrives with the kernel, as carried patch `0045` (#2875, #3013).

**Crash to refusal, PATCH.** Calls that killed the process on malformed input now return their
documented refusal: the `ShapeCustom` converters on a face with no surface (#2790), the `BRep_Tool`
wrappers `Shape.evalAndUpdateTolerance(edge:face:)`, `curveOnSurface(edge:face:)`,
`isDegenerated(edge:)` and `rangeOnFace(edge:face:)` on a null shape (#2812),
`Surface.bsplineFill(curves:style:)` and `bezierFill(_:_:_:_:style:)` on four boundary curves that
do not close a loop (#2829), `Surface.extrema(to:)` on two parallel surfaces (#2831),
`SewingBuilder.deletedFace(at:)` (#2856), and the `Document` naming lookups `sameShapeCount`,
`sameShapeLabels`, `namingFindLabel` and `namingValidUntil` on a document that never recorded
naming (#766). A crash is not a contract a caller can have depended on. Since the first assembly:
`HatchBuilder.nbIntervals` returns `0` for an index outside the line table, where it read out of
bounds (#3070, issue #3057), a fillet blend over an empty obstacle returns `nil` (patch `0054`,
#3071), `Shape.filleted` at a radius of half the face width answers a result (patch `0059`), and on
wasm the parallel `direction`/`xDirection` pair `gp_Ax3` does not refuse is refused (#3024).

**WebAssembly.** `Exporter.writeDXF` and `Exporter.writeSVG` work on `wasm32-unknown-wasip1`, where
every export threw (#2793). The module is about 37 percent smaller: #2839 moved the Swift layer to
`FoundationEssentials` and took it from 26.98 MB to about 16.9 MB brotli, a frozen measurement of
2026-09-29 with byte-identical geometry output. The saving is all or nothing per linked module, so a
consumer keeps it only by making the same import change in its own sources, and the checklist is in
[`guides/wasm-consumer-setup.md`](guides/wasm-consumer-setup.md). The consumer-visible API is
unchanged on every platform, which was checked rather than assumed.

**How the beta.5 set was checked.** Every stated impact was read, and every MAJOR and MINOR was read
against its diff. The public Swift declarations (`Sources/OCCTSwift`) and the C declarations
(`Sources/OCCTBridge/include`) were also parsed at `v4.0.0-beta.4` and at the release commit and
compared, keyed by container, name and argument labels, so that a break nobody declared would show
as a changed declaration with no MAJOR attached. No declaration was removed and no enum case was
added or removed, `SheetMetal.BuildError` included, and every changed Swift declaration traces to a
MAJOR below, apart from the second `bsplineFill` overload (#2888), which is additive. **That
statement was true of the 2026-10-03 assembly and is not true of the release**: the changes since
(everything after `714f71019`) were re-screened on 2026-10-10 by comparing the removed `public`
lines of `git diff v4.0.0-beta.4 HEAD -- Sources/OCCTSwift` against the table, and exactly one
declaration was removed that no earlier MAJOR covers, `Shape.isEmptyShape` (#3062), which is now a
row. That
comparison is a screen over declarations and not a `swift-api-digester` run, and
it cannot see a changed value behind an unchanged signature: those are the PRs' own statements, read
against their diffs.

**What the C comparison found that the PR bodies did not say.** Several bridge functions changed
signature in PRs that state only their Swift half, and the C structs behind those results gained
fields. They are tabulated at the end of the beta.5 breaks. `OCCTBridge` is a target and not a
product, and it is reachable anyway (#967), so they are breaks for a direct caller and not for one
that goes through `OCCTSwift`.

**Where the assembly disagreed with a PR's own grade.** PRs #2836 (per-face volume integrals),
#2834 (`findNode` on a placed instance), #2868 (the OCAF array setters), #3017 (cone area and
volume), #3022 (a stepped sheet-metal seam) and #3031 (the repin, whose effects are the by-plane,
cone and Bezier bullets above) stated PATCH for a change a caller can observe in a returned value.
They are recorded above as MINOR, because the same shape (#2845, #2808, #2870, #2877) was stated
MINOR by its own authors and one shape should not carry two grades; #2836 said so itself ("MINOR
would be defensible"). A PR that states PATCH for an additive public C function (#2953) is recorded
with #2969, which states MINOR for the same thing. None of this moves the version, since v4.0.0 is a
major already.

**The same exercise for the PRs merged after the first assembly.** #3077, #3078, #3080, #3119,
#3120, #3122, #3151, #3175, #3177, #3185, #3199 and #3231 state PATCH for a change a caller can
observe in a returned value or a refusal, and are recorded above as MINOR by the same rule. #3089
and #3086 state MAJOR for a changed value behind an unchanged signature, and #3062 states MAJOR for
a removed alias; all three are in the break table, and the first two were weighed against the
authors' own invitation to downgrade (#3089 says a reviewer "may reasonably downgrade it to
MINOR"). They stay MAJOR: a returned value or a verdict (`isHealthy`) that a caller branched on
changes, and the rule is that a wrong MINOR costs a consumer's build. The other PRs merged
since are tests, test reorganisation (#3147, #3202), tooling, CI and documentation, state NONE
(or PATCH for documentation only) and change nothing a consumer compiles against; every one of the
PRs examined carries a `## SemVer impact` section.

**Pull requests with no `## SemVer impact` section.** #2883, #2886, #2922, #2942, #2955, #2973,
#2980, #3001, #3016 and #3023 carry none, and no statement was written for their authors. Each was
read against its diff instead. All but #2886 change no public declaration and nothing a consumer can
reach: a bridge-internal deletion (#2883), documentation, policy and CI only (#2922, #2955, #2973,
#2980, #3001, #3023), tests only (#2942), and the kernel patches `0045` and `0046` (#3016) that
#3031 has since pinned, whose effect reaches a consumer through the repin and is recorded there.
#2886 changes behaviour: its body grades the change MINOR under a "Behaviour change" heading and
not under the required one, and it is recorded above as the `edgePolyline` refusal (issue #2872).

Everything else in this release is internal: the bridge and Swift correctness sweeps (#1413,
#1551), the data-exchange thread-safety series (#1403), the #766 test-quality lift, and the gate
work. Read the entries in [`CHANGELOG.md`](CHANGELOG.md) marked "Internal only" as exactly that.

**What `v4.0.0-beta.6` adds to the picture.** About 156 pull requests merged since
`v4.0.0-beta.5`, of which 126 carry a `No-Changelog` trailer because they are tests, test
reorganisation, tooling or documentation.
The consumer-visible set is a kernel repin, one compile-breaking API change (#3291), two silent value
changes and a group of correctness fixes in the Swift and bridge layers. Its breaks are in
[their own table](#new-in-v400-beta6-every-break-and-what-a-caller-does) below, each with a
migration. Nothing was removed. The other kinds of change are not compile errors and are listed here,
because a consumer upgrading from beta.5 should read them.

**Additive API, MINOR.**

- `Matrix4x4F` and `Matrix3x3D`, plain column-major value types with `zero`, `identity`, `columns`,
  `subscript`, `columnMajorElements` and `determinant` (#3291), which replace Apple's `simd` matrix
  types on the public surface. They are the reason for the one compile break below.
- `DrawingDimension.Angular.isValid` (#3291).
- `OffsetAncestors.offsetWire`, the offset wire the ancestry is keyed on, so `hasAncestor(_:)` and
  `ancestor(of:)` can be given an edge of it (#3436).
- In the C bridge, `OCCTBRepFillOffsetAncestorsOffsetWire` (#3436), `OCCTBlendResultIsSane` (#3462)
  and `OCCTDocumentLoadOCAFUnguarded` (#3468, a test seam with no Swift wrapper). `OCCTBridge` is not
  a product, and the one C signature that changed is in the break table.

**Values, MINOR: a wrong answer becomes the documented one.** No signature moves in any of these.

- `CoordinateSystem3D.direction` is the unit main direction of the `gp_Ax3`, where it echoed the
  caller's vector, and reads `.zero` for a failed construction (#3430).
- `Shape.faceCopy(_:)` returns the copied face where it returned `nil` for every face (#3433), and
  `Shape.faceRestrictAlgo(faceIndex:)` returns the number of result faces where it returned `0` for
  every face (#3437).
- `Shape.solidFromShells(_:)` orients an extra shell as a cavity, so a plain second shell gives the
  valid hollow solid where it gave an invalid one (#3438).
- A triangulation-only face (the result of `Shape.readSTL(from:)`) is moved by the transform family
  where the call returned a shape whose bounds were unchanged (#3431).
- `Shape.orientClosedSolid()` reorients an inward solid in the receiver, as documented, where the
  reversed solid was never written back (#3434).
- `Shape.connectedEdges` and `Shape.fixEdgeConnect()` leave the receiver untouched and valid, where
  each could return, or leave behind, an invalid shape for a corrupted input (#3429, #3263).
- `Selector.pick(at:camera:viewSize:)`, `pick(rect:...)` and `pick(polygon:...)` return the hits they
  document, where the headless selectable's void bounding box made every pick answer `[]` (#3264).
  Code that treated the empty answer as "nothing under the cursor" now sees non-empty arrays.
- `isSelfIntersecting(hardTimeout:)` answers `nil` at once for a non-positive bound, where the call
  raced its own deadline and sometimes answered (#3265).
- Kernel changes that arrive with the repin to `v4.0.0-kernel.7`: an arc-join `thickSolid` that
  removes the floor of a blind hole is a valid solid where it was inside out (patch `0066`, #3464,
  #3466), and a chamfer is declined (`nil`) where its two spine tangents are parallel (patch `0065`,
  #3350, #3461).

**Refusals, MINOR: input that was answered with garbage is refused.** The return type already
allowed the refusal in each case, so nothing stops compiling.

- Every fillet and chamfer entry point answers `nil` for a result the kernel reported done and valid
  but that is the input unchanged (a cube chamfered at `d == edge / 2`) or has a different solid
  count (both rims of a cylinder at `r == R == H / 2`), and `FilletBuilder.build()` and
  `ChamferBuilder.build()` apply the same check (#3462). It is a refusal and not a correction: the
  kernel answers the tie with a tolerance comparison and cannot be made to build it.
- `FilletBuilder.build()` returns `nil` after `resetContour(_:)` left a contour with no radius, and
  `FilletBuilder.setParams` leaves the tolerances unchanged when any of the six is zero, negative or
  not finite (#3463).
- `Shape.offset(by:joinType:)` and `Shape.offset(by:)` return `nil` for a NaN or infinite distance or
  tolerance, and `Shape.shelled(thickness:)` for a non-finite thickness (#3467).
- `Shape.offsetPerFace` returns `nil` for entries OCCT would merge into one offset but that ask for
  different distances, where the value depended on the process (#3440).
- The evolved builders return `nil` for the inputs that never returned and for the empty compound
  (zero faces, reported valid) they answered for others (#3442).
- `Document.loadOCAF(from:)` returns `(nil, .driverFailure)` for an empty file, a non-OCAF file or a
  damaged header (#3331), and a damaged binary OCAF file that gets past that guard reports a reader
  status where the kernel faulted (patch `0069`, #3330, #3468).

**Crash to refusal, PATCH.** Calls that killed the process on malformed input now return their
documented failure value, so no caller can have depended on the old behaviour: `Shape.shell(from:)` on
a half-infinite surface (#3441), the BRepGraph supplement vertex attach with an out-of-range index
(#3439), `Shape.evolvedAdvanced` on a circular spine with a profile that leaves the circle's axis
(patch `0068`, #3449, #3465), and fillets whose ends meet in the merge, which read a list node
`BRep_Builder::Remove` had freed (patch `0064`, #3335, #3460). Raw-handle arrays are held across the
OCCT call at 77 sites, which is an internal lifetime fix that also removes a release-build crash in
threaded holes (#3266, #3274, #3267).

**Internal.** The package no longer depends on Apple's `simd` anywhere in `Sources/OCCTSwift` or in
`Tests/`, and the WASI stand-in for it is deleted (#3291 through #3296, #3328). The rest is the #766,
#2983, #3332 and #3445 test-quality lift, test files named for what they cover, issue numbers taken
out of test names, and CI and census tooling. None of it changes anything a consumer compiles
against.

**How the beta.6 set was checked.** Every `## SemVer impact` statement was read, and every statement
of anything above NONE was read against its diff. The public declarations of
`git diff v4.0.0-beta.5 HEAD -- Sources/OCCTSwift` (45 files) were compared line by line: the only
changed or removed declarations are the five matrix-typed properties and the failable initialiser of
#3291, which are the breaks below, and the additions are `Matrix4x4F`, `Matrix3x3D`,
`DrawingDimension.Angular.isValid` and `OffsetAncestors.offsetWire`. The C headers under
`Sources/OCCTBridge/include` were compared the same way: `OCCTAx3Create` and `OCCTAx3CreateFromNormal`
gain three output parameters (#3430), three functions are added, and two doc comments describe a
behaviour change (#3434, #3437). This is a screen over declarations and not a `swift-api-digester`
run, and it cannot see a changed value behind an unchanged signature: those are the PRs' own
statements, read against their diffs.

**Where the assembly disagreed with a PR's own grade.**

- #3432 and #3436 state MINOR for the `Shape.offsetWire(face:offset:)` and
  `OffsetAncestors.create(face:offset:joinType:)` sign flip, and #3435 states MINOR for the changed
  `circularPattern` spacing while asking the assembler to confirm it. All three are recorded MAJOR
  and are in the break table. The result changes silently behind an unchanged signature, and a
  caller who compensated (negated the offset, or passed `angle * (count - 1) / count`) now gets the
  opposite wire or the wrong spacing. The rule is that a wrong MINOR costs a consumer's build.
- #3430 states MINOR for `CoordinateSystem3D.direction`, and is kept MINOR. The old value was the
  caller's own input echoed back, not a measurement, and a caller who needs the input keeps a copy.
  The three-parameter change to `OCCTAx3Create` is in the bridge row of the table.
- #3263, #3264, #3265, #3429, #3431, #3433, #3434, #3437, #3438 and #3469 state PATCH for a change a
  caller can observe in a returned value or a refusal, and are recorded above as MINOR by the same
  rule beta.5 used. #3331, #3439, #3441, #3461, #3266 and #3274 are crash-to-refusal or internal and
  stay PATCH.

**Pull requests with no `## SemVer impact` section.** Forty-three merged without the required
heading: #3290, #3307, #3309 through #3315, #3317, #3328, #3333, #3363, #3373, #3376 through #3378,
#3380, #3382, #3389, #3390, #3398, #3401, #3406, #3411, #3416, #3418 through #3427, #3460, #3462,
#3463, #3465 through #3468. (#3331 carries a `## SemVer` heading with PATCH.) Each was read against
its diff. All but seven change nothing a consumer can reach: tests, test fixtures, tooling, CI and
documentation. The exceptions are #3462, #3463, #3467 and #3468, graded MINOR above, and the kernel
patch PRs #3460, #3465 and #3466, whose effect reaches a consumer through the repin and is recorded
there. #3415 states NONE and touches `Sources/OCCTSwift/Shape+Surface.swift`: the one hunk is a test path in a
`///` comment renamed with its file, so no declaration changes.

**What `v4.0.0-beta.7` adds to the picture.** Fourteen pull requests merged since
`v4.0.0-beta.6`, counting the repin (#3504), of which four carry a `No-Changelog` statement because
they are CI, tooling or documentation (#3480, #3482, #3484, #3499). No public Swift declaration was
added, changed or removed. The consumer-visible set is a kernel repin, a run of crash-to-refusal
fixes for damaged BREP and binary OCAF files, and one input the BREP text readers now refuse that
they used to load, which has [its own table](#new-in-v400-beta7-every-break-and-what-a-caller-does)
below with a migration. Nothing was removed.

**Additive API, MINOR.** None in Swift. In the C bridge, `OCCTDocumentOCAFDeclaredSizesFit` (#3485),
a test seam with no Swift wrapper. `OCCTBridge` is not a product.

**Crash to refusal, PATCH.** Calls that killed the process, hung, exhausted memory or overflowed the
stack on a damaged file now return their documented failure value, so no caller can have depended
on the old behaviour.

- `Shape.loadBREP(from:)`, `Shape.loadBREP(fromPath:)` and `Shape.fromBREPString(_:)` throw
  `ImportError.importFailed` or return `nil` for a BREP that ends early, such as one cut short by an
  interrupted write, and for a text word of 255 bytes or more (#3492, #3487). The one input that
  went from loading to refused is in the break table.
- `Document.loadOCAF(from:)` returns `(nil, .driverFailure)` for a binary OCAF file whose storage
  sections declare a string length or a section count larger than the bytes the file holds (#3485,
  #3477), and for one that declares a type, root or reference index outside its tables or a table
  name of 512 bytes (#3488, #3486). Each of those faulted or aborted before, or loaded after an
  out-of-range access.

**Through the repin to `v4.0.0-kernel.8` (#3504)**, the same class of refusal reaches the kernel's
own readers. A consumer on `v4.0.0-beta.6` or earlier, which pins `v4.0.0-kernel.7` or an older
kernel, sees none of it.

- Binary OCAF, patches `0070`, `0071`, `0072` and `0078` (#3489; PRs #3491 and #3498): an array or
  list span the record cannot hold, a tag count that overflows, a table name longer than the
  reader's buffer and a label nested past 512 levels are refused with a reader status, where the
  file hung the reader, exhausted memory or overflowed the stack of the thread that opened it.
- Text and binary BREP, patches `0073`, `0074`, `0075` and `0076` (#3490, #3495, #3496; PRs #3493,
  #3494, #3497 and #3500): a token longer than the buffer, a failed stream, a count the stream
  cannot supply, a reference outside its table, a position reference that leaves the stream and a
  trim parameter that is not a number are refused, and the reader returns `nil` or throws
  `ImportError` where it faulted or spun. A trimmed curve or surface record with a NaN or infinite
  parameter is dropped and the rest of the file reads as before.
- `BRepCheck_Analyzer` reports `NoCurveOnSurface` for a face with no surface, or an edge with only a
  curve on a surface, where it faulted (patch `0077`, #3490, PR #3500).

**Internal.** The macOS CI jobs run on `macos-latest` (#3482), the code-style job pins swift-format
and SwiftLint (#3484), the release-mode scribble job sets `MallocMediumZone=0` against a libmalloc
crash on macOS 15 (#3480), and the upstream-process pages, skills and policies under `okf/` and
`.claude/` are rewritten around OCCT's own AI instructions (#3499). None of it changes anything a
consumer compiles against.

**How the beta.7 set was checked.** Every `## SemVer impact` statement was read, and every statement
of anything above NONE was read against its diff. The public declarations of
`git diff v4.0.0-beta.6 HEAD -- Sources/OCCTSwift` (3 files, 45 changed lines) were compared line by
line: no declaration is added, changed or removed. The changes are doc comments and one internal
test helper, `Document.ocafDeclaredSizesFit`. The C headers under `Sources/OCCTBridge/include` were
compared the same way: one function is added (`OCCTDocumentOCAFDeclaredSizesFit`, #3485) and none
changes. This is a screen over declarations and not a `swift-api-digester` run, and it cannot see a
changed value behind an unchanged signature: those are the PRs' own statements, read against their
diffs.

**Where the assembly disagreed with a PR's own grade.**

- #3492 states PATCH. It is recorded PATCH for everything it refuses that used to crash or spin, and
  MAJOR for the one edge its own statement names: a complete BREP whose trailing whitespace was
  stripped used to load and is now refused. The signatures are unchanged and the result is not, so a
  caller that trims a stored BREP string before loading it gets `nil` from the same call. The rule is
  that a wrong MINOR costs a consumer's build. It is in the break table below.
- #3488 also refuses a file that used to load after an out-of-range access. It stays PATCH, since
  the access was outside the tables the file itself declares.
- #3485, #3491, #3493, #3494, #3497, #3498 and #3500 state PATCH or None for a reader or kernel
  change that alters behaviour only for damaged input, and stay PATCH.

**Pull requests with no `## SemVer impact` section.** One merged without the heading: #3499, which
touches skills, agent definitions, `CLAUDE.md`, a script under `Scripts/occt-staging` and pages under
`okf/`, and no file under `Sources/`. #3480, #3482 and #3484 state None and touch CI workflows,
scripts, a test file and policy pages.

**What `v4.0.0-rc.1` adds to the picture.** No beta was cut after `v4.0.0-beta.7`, so this
assembly covers fifteen pull requests merged since it (#3507, #3508, #3510, #3513, #3515, #3517,
#3520, #3521, #3528, #3530, #3532, #3533, #3542, #3546 and #3547): eight state NONE, six state PATCH
and one states MINOR. It also records the kernel move from `V8_0_1` to `V8_0_2`, which no pull
request graded, since #3547 defers it to this assembly, and the result of a mechanical comparison of the public
API against `v4.0.0-beta.6` and against `v3.0.0` (#3539), which found breaks the register above did
not list. Those are in
[their own table](#found-by-the-mechanical-api-comparison-3539-breaks-the-register-did-not-list)
below, each with a migration. The public Swift declarations added since `v4.0.0-beta.6` are
`Kernel` and two methods that return a history, `Shape.splitWithFullHistory(atPlane:normal:)` (#3561)
and `Shape.fuseAllWithFullHistory(_:)` (#3562); none is removed or changed since then.

**Additive API, MINOR.**

- `Kernel`, `Kernel.Flavour` (`carry`, `vanilla`, `unlabelled`), `Kernel.flavour`,
  `Kernel.occtVersion` and `Kernel.hasFix(_:)`: which OCCT kernel the build links against, which
  OCCT version it was built from, and whether it holds the fix for a row of the kernel-fix ledger
  (#3547). `hasFix(_:)` answers `nil` for an id the kernel cannot speak to, which is not `false`.
- `Shape.splitWithFullHistory(atPlane:normal:) -> (pieces: [Shape], history: ShapeHistoryRef, cuttingFace: Shape)?`
  (#3561): `split(atPlane:normal:)`'s pieces in the same order, with the splitter's history and the
  bounded plane face it cut with, the one input the caller did not build.
- `Shape.fuseAllWithFullHistory(_:) -> (result: Shape, history: ShapeHistoryRef)?` (#3562): `fuseAll(_:)`'s
  result with the General Fuse history of every argument.
- In the C bridge, `OCCTKernelFlavour`, `OCCTKernelOCCTVersion` and `OCCTKernelHasFix` (#3547),
  and `OCCTShapeGetEdges` and `OCCTFreeEdgeArrayOnly` (#3528), the last two with no Swift declaration
  of their own, and `OCCTShapeSplitByPlaneWithHistory` (#3561) and `OCCTShapeFuseMultiWithHistory` (#3562),
  the bridge halves of the two methods above. `OCCTBridge` is not a product.

**The move to OCCT 8.0.2, MINOR at most: no signature moves, and results do.** `docs/occt-upgrades.md`
("8.0.1 to 8.0.2") records no public OCCT header added, removed or renamed and no deprecation added.
The changes a consumer can see are values. The rows marked measured were measured by this tree's tests
or by the parity run of #3552 (still open) against `kernel-8.0.2-c1`; the rows marked surveyed come from the 8.0.2 survey
(#3542) and were not measured here.

| What moves | From, to | Cause | Basis |
|---|---|---|---|
| The coarse triangulation of the test sphere at deflection 0.2 | 273 nodes and 516 triangles, to 276 and 522; the STL sphere's face count 514 to 520; the fine mesh at deflection 0.1 stays at 976 triangles | `BRepMesh_Delaun` (OCCT#1741) | measured |
| A sphere-and-box intersection volume | 955.41968829692473 to 955.41968829692485 | `BRepMesh_CircleTool` (OCCT#1741) | measured |
| `hlrPolyEdges` counts on the thread model viewed along +X | at deflection 0.05, visible sharp 1873 to 1851 and visible outline 17041 to 9597 (down 44 percent); at 0.8, 2089 to 2170 and 3578 to 3656 | HLR changes OCCT#1634 and OCCT#1640, not bisected to one of the two | measured |
| A point-projection HLR probe's hidden edge extent, same edge count | `(9.99452306, -0.316756843)..(10.0000001, 9.99999976e-08)` to `(9.99452306, -1.00000002e-07)..(10.0000001, 0.316756843)` | `BRepMesh_CircleTool.cxx` (OCCT#1741) alone reproduces it | measured |
| Volumes and areas that depend on an approximated curve: fillet, offset, shell, Boolean chain and pipe-shell fixtures | between 1e-16 and 1e-8 relative, for example a fillet volume 3951.5634099876793 to 3951.5634099531976 | OCCT commit `36d7686389` (`AppCont_LeastSquare`, "Center least-squares equations to retain accuracy for translated curves") | measured, 10 transcripts re-recorded in #3552 |
| A filling surface's area and `G0Error` | 1038.9910066176521 to 1038.991011958994 (5e-9 relative), 1.0162211e-4 to 1.0162360e-4 | OCCT#1512 and OCCT#1741 together, neither alone | measured |
| A line-only fillet in the contour-selection fixture | 10273.238348 to 10273.221977 (1.6e-6 relative); two slab fillet volumes move 1.2e-8 absolute (5e-11 relative) | fillet and spine-closure changes OCCT#1501, OCCT#1708, OCCT#1710 | measured |
| A fillet whose blend reaches a vertex with no edge to follow | refused (`faultyContourCount` 1, not done) where it was done and invalid: OCCT#1421's model went from two solids with 139 `bopcheck` faults to a refusal; the other 42 cases of the open-set corpus are identical | OCCT#1708 sets `ChFiDS_StartsolFailure` and throws, replacing carried patch `0054` | measured |
| A circular wire offset that collapses, closed-loft history, an unbounded loft section, a null pipe-shell auxiliary spine, Boolean section splits, STEP writer field kinds and PMI units, long reals in BREP text | not done, kept, refused, thrown and caught, limited to common vertices, and so on | OCCT#1453, OCCT#1783 to OCCT#1785, OCCT#1620, OCCT#1470, OCCT#1514, OCCT#1611, OCCT#1647, OCCT#1644, OCCT#1786 | surveyed; #3550 read every bridge site that now throws and found each inside a function-level catch |

A caller that asserts an exact triangle count, an exact HLR edge count or a volume to more than eight
digits will see these, and the retest is the migration. The ten retired patches change nothing for a
caller except where upstream's form differs from ours: `0054` (above), `0044`, where upstream's
`Extrema_ExtCS::Points` and `Extrema_ExtSS::Points` throw `StdFail_NotDone` when not done (OCCT#1596)
and the bridge reads only after `IsDone()` and not parallel, so the Swift answers are unchanged
(measured in #3550), and `0064`, where upstream advances the iterator before removing an edge
(OCCT#1787) and the suites pass on both forms.

**Crash to refusal, PATCH.** Calls that killed the process or never returned now return their
documented failure value, so no caller can have depended on the old behaviour.

- `Shape.isValid`, and every entry that runs `BRepCheck_Analyzer` first, returns `false` for a shape
  whose face has a wire holding a line and a pcurve circle of no radius (a radius of 0 or 1e-20 or
  less, an ellipse minor radius of 1e-300 or less, an infinite domain parameter), where it never
  returned. `BRepTools::Read` builds such a circle from a well-formed BREP (patch `0079`, #3506,
  PR #3530).
- `Shape.isBooleanValid` and `isBooleanValidWith` answered `false` for a face with no surface through
  a bridge guard, because `BRepAlgoAPI_Check` died on it in `IntTools_FaceFace`. The kernel now
  answers the same (patch `0080`, #3509, PR #3530), and the guard is retired (#3533). The answers do
  not change.
- `FilletBuilder.surfaceCount` answers `0` unless the last build completed, where it faulted on a
  builder that never built, had no contour or was declined (#3516, PR #3517).
  `simulatedSurfaceCount(contour:)` answers `0` for a contour with no surface data, where it faulted
  (#3519, PR #3520).
- Sixteen `FilletBuilder` contour accessors answer their refusal for a contour index past the last
  one, where `edgeCount(contour:)`, `stripeStatus(contour:)` and others faulted the process (#3518,
  PR #3521). What it changes for an index of `0` or below, and for `surfaceCount` after `reset()`, is
  in the break table below.

**Speed, PATCH.** `Shape.edges()` and `Shape.measure()` map the shape once instead of once per edge,
so enumeration is linear (#3526, #3527, PR #3528). The same array and the same values.

**Internal.** The BREP readers' documentation caveat is retired on `kernel.8` (#3507), the native and
wasm build scripts share one patch-apply helper (#3508), the analyzer guards whose answer is the
kernel's own are retired (#3510, no answer changes at a retired site), the repin to `kernel.9` is
superseded by the repin to `kernel-8.0.2-c1` (#3532, #3547), and the plan, the upgrade survey and two
policy pages under `okf/` record the move to 8.0.2 and the state of the upstream pull requests (#3513,
#3515, #3542, #3546). None of it changes anything a consumer compiles against.

**Merged after this section was first assembled, on 2026-11-26.** #3550, #3552, #3553, #3556 and #3557
were read here against their diffs before they merged, and the code that merged is the code that was
read (compared by patch id over `Sources` and `Tests`). #3561 and #3562 merged without that read and were
read afterwards, against what merged. Anything that merges before the tag is assessed at that point.

- #3550 states NONE. Its diff touches no declaration: doc comments on `FilletBuilder.simulate(contour:)`,
  `simulatedSurfaceCount(contour:)` and `Surface.extrema`, a bridge comment and a new test. What it
  documents is a behaviour of OCCT 8.0.2 that is in the break table below: a simulation that fails
  partway keeps its surfaces and sets `stripeStatus(contour:)` to 3.
- #3552 states NONE. It re-records probe transcripts and touches no file under `Sources/`.
- #3553 (#3523, #3524) states PATCH. No declaration changes: its Swift edits are doc comments,
  `Int32(clamping:)` conversions and one reformatted `guard`, and its header edits are comments. It
  carries behaviour changes under that grade, recorded in the break table below with #3521's:
  eighteen `ChamferBuilder` bridge functions refuse a contour index outside `1...contourCount`
  where they faulted or read contour 1, three chamfer setters answer `false` for a write that never
  happened where they answered `true`, and `FilletBuilder`'s `setRadius(_:contour:vertex:)`,
  `setTwoRadii` and the two `addEdge` overloads, for an edge already in a contour, answer `false`
  once the fillet is done or the contour holds surfaces, including a non-analytic blend where they
  used to succeed.
- #3556 (#3522) states PATCH. No declaration changes: its Swift edits are `Int32(clamping:)`
  conversions and its header edits are comments. `ChamferBuilder.simulatedSurfaceCount(contour:)`
  answers `0` where it crashed, and for one input answers a different number: an index past
  `contourCount`. It is in the break table below.
- #3557 (#3529) states PATCH. No declaration changes: its Swift edits are doc comments and it touches
  no header. Fifteen STEP reader entry points skip a leading UTF-8 byte order mark, so a file that was
  refused is read. It is in the break table below.
- #3561 (#3559) states MINOR. Read against its diff, the statement holds, and it names the one behaviour
  change. One method is new, `Shape.splitWithFullHistory(atPlane:normal:)`. `split(atPlane:normal:)`
  keeps its declaration and its piece gathering (solids, else shells, else the result, as before), but
  its cutting face is now centred on the projection of the shape's bounding-box centre onto the plane,
  where it was centred on the point passed in. A shape whose projection lay farther from that point than
  twice its bounding-box diagonal came back whole and is now cut. The PR measured 23 inputs, every
  existing caller's fixture among them: 21 identical, and the two that change are the two the old face
  could not reach. Recorded MINOR for the method, and as a PATCH-grade behaviour row for the answer it
  changes, in the break table below.
- #3562 (#3560) states MINOR. Read against its diff, the statement holds: one new static method,
  `Shape.fuseAllWithFullHistory(_:)`. `fuseAll(_:)` now calls the helper the new method calls, with the
  same builder, arguments and options, so it answers as before; the diff moves that code and changes a
  sentence dash in a comment. No behaviour row.

**How the rc.1 set was checked.** Every `## SemVer impact` statement was read, and every statement
of anything above NONE was read against its diff. Then the public API was compared mechanically, in
three ways. `swift package diagnose-api-breaking-changes v3.0.0 --products OCCTSwift` reports 190
breaking changes, of which 74 lines were already in the register above and 116 were not (104
distinct declarations, grouped into the rows of the next table). The same command against
`v4.0.0-beta.6` reports none. An independent run of `swift-api-digester` over the modules compiled
directly from each tree reproduced the SwiftPM list for `v3.0.0` line for line, and reports 13 for
`v4.0.0-beta.5` (all of them the `simd` types and `CuttingPlaneLine.init` of #3291, which the beta.6
table lists). And a comparison of the public symbol graphs by name, which sees what the digester does
not: against `v3.0.0` it found 139 symbols no longer present under the same name (94 after
collapsing the members of eight removed types; the difference from the digester's count is members
that moved to a base class under #1178, the synthesized members of an enum that lost its raw type,
and two structs that became one alias under #1185), 72 whose declaration text changed, four changes
of default value under an unchanged signature, in five functions (`Shape.distanceSS`,
`Shape.encodingRegularity`, `Shape.isBooleanValidWith`, `EdgeAnalysis.checkVerticesWithCurve3d` and
`checkVerticesWithPCurve`), two tuple labels that moved (already registered under #2901), and 672
symbols added; against `v4.0.0-beta.6` it found none gone, none changed and 14 added, all of them
`Kernel`. (That run was taken before #3561 and #3562 merged; each adds one method and changes no
signature, and the run is repeated on the tagged tree.) This is a screen over declarations and cannot see a
changed value behind an unchanged signature: those are the pull requests' own statements, read
against their diffs.

**Where the assembly disagreed with a PR's own grade.**

- #3521 states PATCH. It is recorded PATCH for what it stops from crashing, and as a behaviour row
  for what it changes the answer of: a contour index of `0` or below used to read, and in the setters
  to write, contour 1, and the three radius setters answered `true` for a write that did not happen.
  The signatures are unchanged and the result is not. The old documentation said "1-based", but
  `contour(for:)` answers `0` for an edge that is in no contour, so passing its result straight in was
  an easy mistake the old code answered with contour 1's value.
- #3517 states PATCH and names its one behaviour change beyond the fault: after a completed build and
  a `reset()`, `surfaceCount` answered the stale count and now answers `0`. It is in the same row.
- #3553 and #3556 state PATCH. They are recorded PATCH for the crashes they stop and as
  behaviour rows for the answers they change, as #3521 is. #3557 states PATCH and is a
  behaviour row, since a refusal becomes a success, with no signature change.
- #3520 and #3528 state PATCH and stay PATCH. #3547 states MINOR, which holds for `Kernel`; the kernel
  move it mentions is the table above.
- #3530 and #3532 state PATCH, and #3533 states NONE, for kernel and guard changes whose only visible
  effect is a call that could not return returning, or an answer that stays the same.

**Pull requests with no `## SemVer impact` section.** None: all fifteen carry the heading.

##### Every break, and what a caller does

| Break | Kind | Detail |
|---|---|---|
| `SAWireAnalysis.checkOuterBound(wire:face:)` returns `Bool?` | compile error | [#1096](#v400-a-refused-check-is-no-longer-a-clean-verdict-1096) |
| `Edge.adjacentFaces(in:)` returns `[Face]?`, was `(Face, Face?)?` | compile error | [#1116](#v400-edgeadjacentfacesin-returns-every-adjacent-face-1116) **undeclared** |
| `PaperSize` cases renamed `.A0`...`.A4` to `.a0`...`.a4` | compile error | [#1103](#v400-papersize-cases-are-lowercased-1103) **undeclared** |
| `WireOrder.Status` drops `.closed`/`.open`/`.gaps`, adds four | compile error | [#1607](#v400-wireorderstatus-reports-what-the-kernel-actually-returns-1607) |
| `AssemblyGraph.NodeType` case names and raw values change | compile error, and wrong data if raw values were stored | [#1604](#v400-two-enums-raw-values-now-match-the-occt-enum-they-mirror-1604-1605) |
| `ViewObject.ProjectionType` raw values change meaning | wrong data if raw values were stored | [#1605](#v400-two-enums-raw-values-now-match-the-occt-enum-they-mirror-1604-1605) |
| `Surface.extremaSSPoint(other:index:)` returns a new type | compile error | [#1530](#v400-extremasspoint-stops-discarding-the-v-parameter-1530) |
| `bsplineMovePointAndTangent(...poleRange:)` retyped on `Curve2D` and `Curve3D` | compile error | [#1561](#v400-bsplinemovepointandtangents-polerange-was-mislabelled-1561) |
| `Shape.fixSmallCurves(tolerance:)` and `.fixSmallBezierCurves(tolerance:)` removed | compile error | [#1526](#v400-two-no-op-entry-points-are-removed-1526) |
| `EdgeCurve` and `WireCurve` lose `@unchecked Sendable` | compile error across a concurrency boundary | [#1406](#v400-edgecurve-and-wirecurve-lose-unchecked-sendable-1406) |
| `OCCTDatumInfo.name` removed from the C header | compile error, C consumers only | [#1084](#v400-the-datum-names-length-is-answerable-1084) |
| GD&T tables move to the `0:1:4` document label | data written by an older version is unreadable | [#1112](#v400-gdt-tables-move-to-the-document-tool-label-1112) |
| `Shape.featFuse(with:)` and `.featCut(with:)` return real geometry | different result, no signature change | [#1467](#v400-four-functions-stop-returning-a-wrong-answer-1467-1471-1526) |
| `BoundSortBox.compare(...)` returns 0-based indices | different result, no signature change | [#1471](#v400-four-functions-stop-returning-a-wrong-answer-1467-1471-1526) |
| `Shape.dividedByNumber(_:)` divides, where it always returned `nil` | different result, no signature change | [#1526](#v400-four-functions-stop-returning-a-wrong-answer-1467-1471-1526) |

##### v4.0.0: a refused check is no longer a clean verdict (#1096)

`SAWireAnalysis.checkOuterBound(wire:face:)` returned `Bool`, and returned `false` both when the
wire was clean and when the check could not be evaluated at all. Those are different answers and a
caller could not tell them apart. It now returns `Bool?`, where `nil` means refused.

The other fourteen `SAWireAnalysis` checks still return plain `Bool` and are unaffected, despite
what #1138's body claims. See the note above.

**Migration.** `if check(...)` no longer compiles. Decide what the call should do for `nil`, which
is new information rather than a renamed old answer:

```swift
// before
if SAWireAnalysis.checkOuterBound(wire: w, face: f) { … }

// after, handling refusal explicitly
switch SAWireAnalysis.checkOuterBound(wire: w, face: f) {
case true?:  // a problem was found
case false?: // no problem
case nil:    // the check could not be evaluated
}

// after, reproducing the old conflation deliberately rather than by accident
if SAWireAnalysis.checkOuterBound(wire: w, face: f) ?? false { … }
```

##### v4.0.0: `Edge.adjacentFaces(in:)` returns every adjacent face (#1116)

**Undeclared by its PR and re-derived from the diff.** The return type changes from
`(Face, Face?)?` to `[Face]?`. The tuple could express at most two faces, and an edge in a
non-manifold shape has more.

**Migration.** Destructuring stops compiling; index or iterate instead.

```swift
// before
if let (a, b) = edge.adjacentFaces(in: shape) { … }

// after
if let faces = edge.adjacentFaces(in: shape) {
    let a = faces.first
    let b = faces.count > 1 ? faces[1] : nil
}
```

##### v4.0.0: `PaperSize` cases are lowercased (#1103)

**Undeclared by its PR and re-derived from the diff.** `PaperSize.A0` through `.A4` are renamed
`.a0` through `.a4`, matching Swift's lower-camel convention for enum cases.

This one is worth reading as a process finding as well as a break. The rename landed inside a merge
PR with no `## SemVer impact` statement, and `docs/reference/Drawing.md` went on restating the old
spelling for months, which seeded seven wrong examples. Nothing caught either half until #2145 added
a gate comparing a restated enum's case list against its declaration.

**Migration.** Lowercase the case name. The raw values are unchanged, so persisted data is not
affected.

##### v4.0.0: `WireOrder.Status` reports what the kernel actually returns (#1607)

`.closed`, `.open` and `.gaps` are removed; `.unchanged`, `.reordered`, `.reversed` and `.shifted`
are added. The old cases were a misreading of `ShapeAnalysis_WireOrder`'s status codes, so an
exhaustive `switch` was switching on meanings the kernel never had.

**Migration.** An exhaustive `switch` over `WireOrder.Status` stops compiling. There is no mapping
from the old cases, because they did not correspond to real states.

##### v4.0.0: two enums' raw values now match the OCCT enum they mirror (#1604, #1605)

`AssemblyGraph.NodeType` changes both case names and raw values. `ViewObject.ProjectionType`
changes raw values and gains the case `.noCamera` (found by the mechanical comparison, #3539, and
listed in the table at the end of this section). Both previously disagreed with the OCCT enum they
mirror.

**This is the one break in this release that can corrupt data rather than fail a build.** A raw
value persisted by an earlier version, or exchanged with another tool, means something different
now. A caller that only passes the enum around is unaffected.

**Migration.** Re-read any stored raw values through the current API rather than trusting the
number. For `NodeType`, update case names at the call site.

##### v4.0.0: `extremaSSPoint` stops discarding the V parameter (#1530)

`Surface.extremaSSPoint(other:index:)` returned `Curve3D.ExtremaPointPair`, which carries one
parameter per point. A point on a surface needs two, so the V parameter was being dropped. It now
returns `Surface.ExtremaSurfacePointPair`.

**Migration.** `.param1` becomes `.u1`, `.param2` becomes `.u2`, and `.v1` and `.v2` are now
available. An explicit type annotation of `Curve3D.ExtremaPointPair` must change.

##### v4.0.0: `bsplineMovePointAndTangent`'s `poleRange` was mislabelled (#1561)

On both `Curve2D` and `Curve3D`, `poleRange:` is replaced by `startingCondition: Int,
endingCondition: Int`. The two values were never a pole range: they are OCCT's independent
condition codes, and the label was wrong rather than merely unclear.

**Migration.** Same two values, same positions, corrected labels:

```swift
// before
curve.bsplineMovePointAndTangent(…, poleRange: a...b)

// after
curve.bsplineMovePointAndTangent(…, startingCondition: a, endingCondition: b)
```

##### v4.0.0: two no-op entry points are removed (#1526)

`Shape.fixSmallCurves(tolerance:)` and `Shape.fixSmallBezierCurves(tolerance:)` are removed. Both
were confirmed no-ops, so there is no correct behaviour to lose.

**Migration.** Use `Shape.fixSmallEdges(tolerance:dropSmall:limitAngle:)`.

##### v4.0.0: `EdgeCurve` and `WireCurve` lose `@unchecked Sendable` (#1406)

The claim was audited against what the types actually hold and did not survive. Removing it is
source-breaking for any consumer capturing either type across a concurrency boundary: a `Task {}`,
an `async` call, or storage in another `Sendable` type.

**Migration.** There is none beyond the pattern that was already correct: construct one instance per
thread or task, or serialise access with `OCCTSerial.withLock { }`. Code that compiled before was
relying on an unchecked claim, not a checked guarantee.

##### v4.0.0: the datum name's length is answerable (#1084)

C consumers only; no public Swift signature moves. The `name` field is removed from
`OCCTDatumInfo`, because a fixed buffer cannot report that it truncated.

**Migration.** `OCCTDocumentGetDatumName(doc, index, buffer, sizeof(buffer))` returns the length of
the whole identifier, so `>= sizeof(buffer)` means the copy is a prefix and is also the size to
allocate for a second call. `NULL` with `0` asks for the length alone.

Two behaviours change for a Swift consumer, both a wrong answer becoming a correct one. `Datum.name`
returns identifiers longer than 63 characters whole, so code that adapted to the truncation sees
longer strings. `createDimension(...)` returns `nil` for a tolerance pair the document will not
store, where it used to return an index, so a caller that force-unwrapped it now traps instead of
proceeding with a dimension whose tolerance was silently dropped.

##### v4.0.0: GD&T tables move to the document tool label (#1112)

Datums, dimensions and tolerances move from the `0:1` label to `0:1:4`. **Datums in an OCAF document
written by an earlier version of this package become unreadable by the new write path.** The read
path searches both labels, so existing documents stay readable, but anything written now is on the
new label only.

**Migration.** Re-save affected documents with this version to move their datums onto the new label.

##### v4.0.0: four functions stop returning a wrong answer (#1467, #1471, #1526)

No signature changes, so nothing stops compiling. Each returns a different value than it did:

- `Shape.featFuse(with:)` and `.featCut(with:)` never called `BRepFeat_Builder::Perform()`, so every
  call in the library's history silently returned an empty result or the unchanged input. They now
  return the real union and difference.
- `BoundSortBox.compare(...)` returned OCCT's native 1-based indices against a documented 0-based
  contract, which was off by one everywhere and out of bounds for the highest-indexed box. It could
  also truncate silently past 1000 hits. **A caller working around the off-by-one must remove the
  workaround.**
- `Shape.dividedByNumber(_:)` always returned `nil` and now divides.

These are listed as breaks because a caller's output changes, not because their code stops
compiling. There was no correct behaviour to depend on in any of the four.

##### New in v4.0.0-beta.5: every break, and what a caller does

Breaks recorded after beta.4. The table above is unchanged. Each row links to its section.

| Break | Kind | Detail |
|---|---|---|
| `Shape.FaceFaceExtrema`: `face1UV`, `face2UV`, `pointOnFace1` and `pointOnFace2` become Optional, and `isParallel` is added | compile error | [#2249](#v400-three-results-stop-reporting-zeros-as-witness-points-2249-2251-2993) |
| `Shape.CommonPart.point` becomes Optional, and its value changes | compile error, and a different value | [#2251](#v400-three-results-stop-reporting-zeros-as-witness-points-2249-2251-2993) |
| `ExtremaResult.point1` and `.point2` become Optional, and `isParallel` is added | compile error | [#2993](#v400-three-results-stop-reporting-zeros-as-witness-points-2249-2251-2993) |
| `Shape.CommonPart.param1Range` and `param2Range` change value for a `.vertex` part | silent value change | [#3012](#v400-commonpartparam1range-and-param2range-keep-the-kernels-ranges-for-a-vertex-part-3012) |
| `Shape.isSubShapeValid(type:at:)` returns `Bool?` | compile error | [#2755](#v400-shapeissubshapevalidtypeat-can-say-it-did-not-check-2755) |
| `Shape.computeNormals()` returns `Int?` | compile error where the result is a condition | [#2905](#v400-shapecomputenormals-reports-what-it-computed-2905) |
| `GeomDirection.init(x:y:z:)` and `init(simd:)` are failable | compile error | [#2331](#v400-geomdirection-refuses-a-vector-it-cannot-normalise-2331) |
| `MathMatrix.value(row:col:)`, `MathMatrix.determinant`, `IntfTool.beginParam(segment:)` and `endParam(segment:)` become Optional | compile error | [#2857, #2860](#v400-four-accessors-gain-a-refusal-channel-2857-2860) |
| `EdgeAnalysis.checkSameParameter` and `checkVertexTolerance` rename a tuple element | compile error for a caller reading the label | [#2901](#v400-two-tuple-labels-were-the-opposite-of-what-they-said-2901) |
| `Shape.BeanFaceIntersection.minSquareDistance` becomes Optional, and the ranges change | compile error, and a different result | [#2943](#v400-beanfaceintersectionminsquaredistance-is-nil-when-nothing-was-measured-2943) |
| `Document.layerCount` and `layerNames` read the real layer table | silent value change | [#2413](#v400-documentlayercount-and-layernames-read-the-real-layer-table-2413) |
| `Shape.isEmptyShape` removed, use `Shape.isNull` | compile error | [#3062](#v400-the-isemptyshape-alias-is-removed-3062) |
| `Shape.analyze(tolerance:)`: `gapCount`, `totalProblems` and `isHealthy` change for every shape with an unordered wire | silent value change | [#3086](#v400-shapeanalyze-orders-each-wire-before-counting-gaps-3086) |
| `Shape.solid(from:)` and `solidWithFullHistory(from:)` return the repaired face of a body that stays open | silent value change | [#3089](#v400-solidfrom-and-solidwithfullhistory-return-the-repaired-face-3089) |
| Bridge functions change signature or nullability | compile error, direct callers of `OCCTBridge` only | [#2331, #2755, #2857, #2860, #2905, #2943](#v400-the-bridge-signatures-that-moved-with-them-2331-2755-2857-2860-2905-2943) |

##### v4.0.0: three results stop reporting zeros as witness points (#2249, #2251, #2993)

Three result types carried values that read as measurements and were never computed. The fields are
now `Optional`, and `nil` is the kernel saying it computed none. The changes are PR #2805
(`FaceFaceExtrema` and `CommonPart`) and PR #3020 (`ExtremaResult`).

- **`Shape.FaceFaceExtrema`** (#2249): `face1UV`, `face2UV`, `pointOnFace1` and `pointOnFace2` become
  optional and the struct gains `isParallel`. `BRepExtrema_ExtFF` appends a square distance and no
  points when the two surfaces are parallel, and the bridge handed the half-written struct over, so
  the four fields arrived as zeros beside a real `distance`. `distance` is kept, because OCCT's own
  callers read it, and on that branch it is the distance between the underlying surfaces rather than
  between the trimmed faces; `minDistance(to:)` answers for the trimmed region.
- **`Shape.CommonPart.point`** (#2251) becomes `SIMD3<Double>?`, **and its value changes.** It was the
  midpoint of `IntTools_CommonPrt::BoundingPoints`, which only `IntTools_EdgeFace` ever sets, so every
  part from `edgeEdgeIntersection(with:)` reported `(0, 0, 0)` and an edge part from
  `edgeFaceIntersection(with:)` reported the chord midpoint, which for a semicircular overlap is the
  circle's centre. It is now the first edge's curve at the representative parameter of `param1Range`,
  a point on the intersection. The `nil` case is a part with no first edge, which neither entry point
  produces today.
- **`ExtremaResult`** (#2993): `point1` and `point2` become `SIMD3<Double>?` and the struct gains
  `isParallel`, on every entry point of `ExtremaElC`, `ExtremaElCS`, `ExtremaPointCurve` and
  `ExtremaPointSurface` that returns it. `Extrema_ExtElC`'s parallel branches set a distance and no
  points, and the zeros that stood in for them were, for a line along a circle's own axis, the
  circle's centre, a point a radius away from every point of the circle. `squareDistance` is real on
  every branch.

**Migration.** Bind the optionals. `nil` means "no witness point for this pair", which the old zeros
were standing in for, and `isParallel` says why:

```swift
// before
let p = result.point1

// after, where the pair cannot be parallel and a nil should stop the program
let p = result.point1!

// after, where it can
if let p = result.point1 { … } else if result.isParallel { /* the gap is result.squareDistance */ }
```

A caller that worked around the zeros must remove the workaround. The C structs behind these gain
matching fields, listed under the bridge signatures below.

##### v4.0.0: `CommonPart.param1Range` and `param2Range` keep the kernel's ranges for a vertex part (#3012)

PR #3043. On a `.vertex` part the bridge overwrote `IntTools_CommonPrt::Range1()` and `Ranges2()(1)` with
`VertexParameter1()` and `VertexParameter2()`, so `param1Range` and `param2Range` reported `(t, t)`
whatever the kernel held. A transversal crossing lost the tolerance window OCCT puts round it, and a
tangential overlap that `IntTools_EdgeEdge::MergeSolutions` types `.vertex` (#2994) lost the overlap
itself: two arcs of one circle sharing a quarter of it reported a single point, `(3pi/4, 3pi/4)`, where
the kernel held `(pi/2, pi)`. **No signature changes and the values do.** Both ranges are now the
kernel's own, for either part type, and the window is not small: 3e-7 across for two lines at right
angles, 3.4e-5 at one degree, 3.4e-3 at one hundredth of a degree.

`CommonPart` also gains `vertexParameter1` and `vertexParameter2`, the parameters at which OCCT places
the new vertex of a `.vertex` part, resolved the way `BOPAlgo_PaveFiller::PerformEE` and `PerformEF`
resolve them. They are `nil` for an `.edge` part, which OCCT never gives one, and always `nil` for the
second edge of an edge-face part, where `param2Range` stays the documented `(0, 0)` (#1399). `point`
follows them, and moves by 8.7e-4 along the curve in one measured corner, a tangent contact at a
closed edge's seam.

**Migration.** A caller that read `param1Range.first` as the crossing parameter of a `.vertex` part
reads `vertexParameter1` instead:

```swift
// before
let t = part.param1Range.first

// after
if part.type == .vertex, let t = part.vertexParameter1 { … }
```

`param1Range` is now the true overlap, or the crossing window, under either part type, which is what
#2994's documentation already claimed.

##### v4.0.0: `Shape.isSubShapeValid(type:at:)` can say it did not check (#2755)

The return type changes from `Bool` to `Bool?` (PR #2837). `BRepCheck_Analyzer::Perform()` walks the
whole parent shape whichever sub-shape the caller asks after, so a parent carrying a shape the
analyzer cannot survive, a face edge with no valid 3D curve and a pcurve (#2746) or a face with no
surface that carries a wire (#2789), has to be refused before the analyzer is built. The old
`false` for that refusal claimed the sub-shape was invalid, which nothing had measured. `nil` is that
case and only that case; an index that names no sub-shape of that type still answers `false`.

**Migration.** `if shape.isSubShapeValid(type: .edge, at: 0)` stops compiling. For a caller that wanted
a verdict and does not care about the distinction it is one comparison, `== true`, which is what the
call sites in this repository's own tests became.

##### v4.0.0: `Shape.computeNormals()` reports what it computed (#2905)

The return type changes from `Bool` to `Int?` (PR #2920) and `@discardableResult` stays. The `Bool`
was `true` whenever any face carried a triangulation, whether or not the call computed anything, and
since #2337 every face the package meshes already carries normals, so it was unconditionally `true` on
any shape a caller could reach it with. The `Int` is the number of faces whose triangulation gained
normals in this call: `0` is a success that found nothing to do, and `nil` is an empty shape or an OCCT
failure.

**Migration.** A call whose result is discarded compiles unchanged. A caller using the result as a
condition stops compiling: `if shape.computeNormals()` becomes `if let n = shape.computeNormals(), n > 0`
to ask "did it write anything", or `shape.computeNormals() != nil` to ask "did it run". The old `true`
answered neither.

##### v4.0.0: `GeomDirection` refuses a vector it cannot normalise (#2331)

`GeomDirection.init(x:y:z:)` and `init(simd:)` become failable (PR #2799). A zero vector used to
succeed and hand back `(nan, nan, nan)`, because `Geom_Direction`'s zero-length check is an
out-of-line kernel member that the Release kernel compiles away. The refusal and both thresholds are
OCCT's own, from its STEP importer (`StepToGeom::MakeDirection`): a component at or beyond `1e100`,
which takes in `NaN` and infinity, or a squared magnitude at or below `gp::Resolution()` squared.
`setCoordinates(x:y:z:)` now returns a `@discardableResult Bool` and leaves the direction untouched
when it refuses, so existing calls compile unchanged, and `crossed(with:)` on a parallel pair returns
the `nil` it has always been documented to return.

**Migration.** Every construction site unwraps:

```swift
// before
let d = GeomDirection(x: 1, y: 0, z: 0)

// after
guard let d = GeomDirection(x: 1, y: 0, z: 0) else { return }
```

No correct behaviour is removed: the value it used to return for a zero vector was `NaN`. One input
that used to give a usable direction is refused as well, a component at or beyond `1e100`, because
OCCT's own importer refuses it.

##### v4.0.0: four accessors gain a refusal channel (#2857, #2860)

PR #2871. Each returned a bare `Double` that could not say "out of range" or "no answer", and every
`Double` in range is a legitimate value, so no sentinel could have been added without lying.

- `MathMatrix.value(row:col:)` returns `Double?`. An out-of-range 1-based index was an uncatchable
  SIGABRT.
- `MathMatrix.determinant` returns `Double?`. A non-square matrix has no determinant, and the old
  answers were a confident `-1` for a 3x2 and `nan` with the heap corrupted behind it for a 100x1. A
  0x0 is refused too, because OCCT reports its determinant as 1.
- `IntfTool.beginParam(segment:)` and `endParam(segment:)` return `Double?`, `nil` outside
  `1...segmentCount`. On a one-segment clip, `segment: 7` returned segment 1's end parameter as the
  begin parameter of a segment that does not exist, and a large index was a SIGBUS or SIGSEGV.

**Migration.** `m.value(row: r, col: c)` becomes `m.value(row: r, col: c) ?? <your fallback>`, or an
`if let`, and the others take the same shape. There is no non-breaking form: `0`, the bridge's
old refusal for a null handle, is also a legitimate curve parameter, which was the defect, and #640
settled the same argument for `MathGauss.determinant`.

##### v4.0.0: two tuple labels were the opposite of what they said (#2901)

`EdgeAnalysis.checkSameParameter(_:)` returned `(ok:, maxDeviation:)` and
`EdgeAnalysis.checkVertexTolerance(_:face:)` returned `(ok:, toler1:, toler2:)` (PR #2925). In both,
`true` meant a problem was found, which is `ShapeAnalysis_Edge`'s own convention (its methods end in
`return Status(ShapeExtend_DONE)`, and `DONE` on a `ShapeAnalysis_*` class means a defect was
detected), so `ok` read as the reverse of the truth. The elements are now `problemFound` and
`needsIncrease`. **No value changes.**

**Migration.** Positional destructuring compiles unchanged. A caller reading the label stops
compiling, and was reading it backwards, so the corrected condition is the same expression under the
new name:

```swift
// before
let result = EdgeAnalysis.checkSameParameter(edge)
if result.ok { … }              // meant "a problem was found"

// after
let result = EdgeAnalysis.checkSameParameter(edge)
if result.problemFound { … }    // and checkVertexTolerance's element is `needsIncrease`
```

##### v4.0.0: `BeanFaceIntersection.minSquareDistance` is `nil` when nothing was measured (#2943)

`Shape.BeanFaceIntersection.minSquareDistance` becomes `Double?` (PR #2971).
`IntTools_BeanFaceIntersector` initialises its minimum to `RealLast()` and leaves it there on every
path that never evaluates a distance, which on the pinned kernel is every path, so callers were handed
`1.797e308` as a measurement. **The ranges `Shape.beanFaceIntersect(edge:face:)` returns also change,
for every input:** the search covered an empty interval, and now covers the edge's own parameter range,
which both of OCCT's own callers pass.

**Migration.** Bind the distance; `nil` is what `1.797e308` already meant. The ranges have nothing to
migrate to, because the old ones came from searching nothing.

##### v4.0.0: `Document.layerCount` and `layerNames` read the real layer table (#2413)

No signature moves, and the answer changes for every document (PR #2799). Both read a layer tool
attached to the document's `Main()` label, which enumerates the XCAF tool labels as though they were
layers, while the write-side functions use the layer table at `0:1:3`. So both were wrong for every
document: a fresh one reported `9` layers named after tool labels, a layer that had been set
never appeared, and the count depended on which tool labels happened to exist. They now read the table
the write side writes: `0` and `[]` for a fresh document, and the real layers for one that has them.

**Migration.** There is none, because the old list held no layers and code reading it was reading
something else. A caller that branched on `layerCount > 0` or displayed `layerNames` sees different
behaviour with no compiler warning, which is why this is listed as a break.

##### v4.0.0: the `isEmptyShape` alias is removed (#3062)

`Shape.isEmptyShape` was a deprecated alias of `Shape.isNull` through the betas ("until the next
major"), and is removed (#1034). A grep of 38 sibling repositories found no use of it. **Migration:**
rename to `Shape.isNull`, the same predicate (`TopoDS_Shape::IsNull`). `Shape.nullified` stays and is
no longer deprecated, because it is the only public way to build a null shape.

##### v4.0.0: `Shape.analyze` orders each wire before counting gaps (#3086)

`Shape.analyze(tolerance:)` counted `gapCount` on wires whose edges are stored out of connection
order, which is every face of a primitive, so a 10 mm box read `gapCount == 24` and
`isHealthy == false` at every tolerance. Each wire is now ordered first, as `ShapeFix_Wire` does, and
a box, a cylinder and a sphere read `0` and `true`. `totalProblems` drops by the same amount, and a
wire with a real gap still reports it. **Migration:** none unless the old numbers were pinned or
branched on; they were never a measurement of the shape.

##### v4.0.0: `solid(from:)` and `solidWithFullHistory(from:)` return the repaired face (#3089)

Both read the body from `ShapeFix_Solid::Solid()`, which the open-shell branch never assigns. For a
body the fixer repairs but cannot close, the returned solid held the unrepaired face while the
history reported it replaced. They now read the fixer's shared context, so the result holds the face
the history reports; identity and wire order of that face differ. A body that closes, and an open
body with nothing to repair, are unchanged. **Migration:** a caller that compared against the
original face should compare against `history.record(of:).modified`.

##### v4.0.0: the bridge signatures that moved with them (#2331, #2755, #2857, #2860, #2905, #2943)

`OCCTBridge` is a target and not a product, and it is reachable all the same (`import OCCTBridge`
compiles in a consumer, #967), so a C or Swift caller of the bridge directly sees these. **None of the
PRs that made them said so**: each states its Swift half only, and #2837 mentions
`OCCTBRepCheckSubShapeValid` alone. They were found by comparing the C headers at `v4.0.0-beta.4` and
at the release commit.

| Function | Was | Is |
|---|---|---|
| `OCCTGeomDirectionCreate` | returns a non-null `OCCTGeomDirectionRef` | returns `_Nullable`, null for a vector it cannot normalise |
| `OCCTGeomDirectionSetCoord` | `void` | `bool`, `false` when it refused |
| `OCCTBRepCheckSubShapeValid` | `bool` | `int32_t`, an `OCCTSubShapeValidity`: `1` valid, `0` invalid, `-1` not checked |
| `OCCTBRepLibComputeNormals` | `bool` | `int32_t`, the faces that gained normals, `-1` on failure; **a C caller testing it as a condition now reads `-1` as true** |
| `OCCTIntToolsBeanFaceIntersect` | five parameters | gains a sixth, `bool* outHasMinSquareDist` |
| `OCCTMathMatrixGetValue`, `OCCTMathMatrixDeterminant` | return `double` | return `bool`, the value through a trailing `double*` |
| `OCCTMathMatrixSetValue`, `OCCTMathMatrixTranspose` | `void` | `bool` |
| `OCCTIntfToolBeginParam`, `OCCTIntfToolEndParam` | return `double` | return `bool`, the value through a trailing `double*` |

`OCCTCommonPart` gains `hasPoint`, `vertexParam1`, `vertexParam2`, `hasVertexParam1` and
`hasVertexParam2`, and `OCCTFaceFaceExtremaResult` and `OCCTExtremaElResult` gain `hasWitnessPoints`
and `isParallel`. That is additive for a reader of the struct, and a Swift caller that builds one
with its imported memberwise initialiser gains parameters.

**Migration.** Read the new return and the out-parameter. The Swift wrappers in `Sources/OCCTSwift` are
the worked examples.

##### New in v4.0.0-beta.6: every break, and what a caller does

Breaks recorded after beta.5. The tables above are unchanged. Each row links to its section.

| Break | Kind | Detail |
|---|---|---|
| `AssemblyNode.transform`, `Camera.projectionMatrix` and `Camera.viewMatrix` are `Matrix4x4F`, not `simd_float4x4` | compile error | [#3291](#v400-the-package-stops-depending-on-apples-simd-3291) |
| `GProps.matrixOfInertia`, `ShapeProperties.momentOfInertia` and its memberwise `init` are `Matrix3x3D`, not `simd_double3x3` | compile error | [#3291](#v400-the-package-stops-depending-on-apples-simd-3291) |
| `DrawingAnnotation.CuttingPlaneLine.init` is failable | compile error where the result is not unwrapped | [#3291](#v400-the-package-stops-depending-on-apples-simd-3291) |
| `Shape.offsetWire(face:offset:)` and `OffsetAncestors.create(face:offset:joinType:)` offset outward for a positive offset | silent value change | [#3364, #3366](#v400-shapeoffsetwire-and-offsetancestorscreate-offset-outward-for-a-positive-offset-3364-3366) |
| `circularPattern` and `circularPatternWithFullHistory` step `angle / (count - 1)` for a partial angle | silent value change | [#3356](#v400-circularpattern-spans-a-partial-angle-3356) |
| `OCCTAx3Create` and `OCCTAx3CreateFromNormal` gain three output parameters | compile error, direct callers of `OCCTBridge` only | [#3371](#v400-occtax3create-and-occtax3createfromnormal-return-the-unit-direction-3371) |

##### v4.0.0: the package stops depending on Apple's simd (#3291)

`Sources/OCCTSwift` no longer imports `simd`, so the package builds without Apple's framework on
every platform (#2759). Four public declarations that were typed with a `simd` matrix take the
package's own column-major value types, and one initialiser became failable. `SIMD3<Double>` and
the other stdlib vector types are unchanged.

| Declaration | Was | Is |
|---|---|---|
| `AssemblyNode.transform` | `simd_float4x4` | `Matrix4x4F` |
| `Camera.projectionMatrix`, `Camera.viewMatrix` | `simd_float4x4` | `Matrix4x4F` |
| `GProps.matrixOfInertia` | `simd_double3x3` | `Matrix3x3D` |
| `ShapeProperties.momentOfInertia` and `ShapeProperties.init(volume:surfaceArea:mass:centerOfMass:momentOfInertia:)` | `simd_double3x3` | `Matrix3x3D` |
| `DrawingAnnotation.CuttingPlaneLine.init` | non-failable | `init?`, `nil` for a zero or non-finite `arrowDirection` |

**Migration.** `node.transform.columnMajorElements` is the flat `[Float]` of 16 elements the known
callers wanted, and `simd_float4x4(t.column0, t.column1, t.column2, t.column3)` rebuilds the `simd`
type for code that keeps it. `Matrix3x3D` has the same `column0` to `column2` and
`columnMajorElements`. Matrix multiplication needs the consumer's own type, since neither new type
defines it. A `.cuttingPlaneLine(.init(...))` unwraps first. Known sibling consumers are `OCCTMCP`
(`AssemblyTools.flatten`) and `OCCTSwiftScripts` (`InspectAssembly.flatten4x4`,
`Import.flatten4x4`); the rest of the ecosystem uses none of the five properties.

Not a break, and recorded because the PR measured it: `normalizedVector` and `vectorLength` can
differ from the old Apple build in the last bit, the drawing entry points that took a zero or
non-finite vector return empty output where they returned NaN-valued geometry, and
`BRepGraph.resolve` of an `.absolute` plane or axis with such a vector fails with `.degenerate`
where it succeeded with NaNs.

##### v4.0.0: `Shape.offsetWire` and `OffsetAncestors.create` offset outward for a positive offset (#3364, #3366)

No signature moves, and the wire changes (PRs #3432 and #3436, both stated MINOR). The bridge
function behind them gave the documented opposite sign: a positive `offset` offset inward and a
negative one answered a compound of segments rather than a wire. A positive offset is now outward and
a negative one inward, as the doc comment and header always said, and a negative offset is a real
wire. `OffsetAncestors.create(face:offset:joinType:)` follows the same sign, and its `isDone` is
`true` where it was `false`.

**Migration.** A caller that compensated by negating the offset to get the outward wire should stop
negating; left alone it now gets the inward wire. A caller that never set a sign and took whatever
came back gets the other wire for the same call.

##### v4.0.0: `circularPattern` spans a partial angle (#3356)

For a partial `angle`, the copies were stepped by a spacing that put the last copy short of `angle`
(PR #3435, stated MINOR, with a note that it is arguably MAJOR). The last copy now lands at `angle`:
`count - 1` steps of `angle / (count - 1)`. `circularPatternWithFullHistory` follows. A full circle
(`angle == 0`, the common case) is untouched.

**Migration.** To keep the old positions, pass `angle * Double(count - 1) / Double(count)`.

##### v4.0.0: `OCCTAx3Create` and `OCCTAx3CreateFromNormal` return the unit direction (#3371)

`OCCTBridge` is a target and not a product, and it is reachable all the same. Both functions gain
three trailing output parameters, `nDx`, `nDy` and `nDz`, which receive the unit main direction
(`gp_Ax3::Direction()`). The Swift half is `CoordinateSystem3D.direction`, which is the unit vector
where it echoed the caller's input, and `.zero` for a failed construction (graded MINOR, see above).
**Migration.** Pass three `double*` and read the direction from them; the Swift wrapper in
`Sources/OCCTSwift` is the worked example.

##### New in v4.0.0-beta.7: every break, and what a caller does

Breaks recorded after beta.6. The tables above are unchanged. Each row links to its section.

| Break | Kind | Detail |
|---|---|---|
| `Shape.loadBREP(from:)`, `Shape.loadBREP(fromPath:)` and `Shape.fromBREPString(_:)` refuse a BREP whose trailing whitespace was stripped | different result, no signature change | [#3487](#v400-a-brep-whose-trailing-whitespace-was-stripped-is-refused-3487) |

##### v4.0.0: a BREP whose trailing whitespace was stripped is refused (#3487)

`BRepTools::Read` faults on a BREP that ends early, and no check on the text tells a cut file from a
whole one except by its last byte: a written BREP ends in a space (`+1 0 `), so a token that the end
of the file ends is the mark of a cut. `Shape.loadBREP(from:)`, `Shape.loadBREP(fromPath:)` and
`Shape.fromBREPString(_:)` now refuse every strict prefix of a written BREP (PR #3492, stated
PATCH). A complete BREP whose trailing whitespace was removed (`+1 0` where the writer wrote
`+1 0 `) is a strict prefix of itself, so it is refused with them: the loaders throw
`ImportError.importFailed` and `fromBREPString` returns `nil`, where they returned the shape.
Admitting it would admit a prefix that cuts inside a multi-digit root location and parses as the
wrong location without saying so.

**Migration.** The output of `toBREPString()` and of the BREP writers loads as before. A pipeline
that trims a stored BREP (a text field, a JSON or database value, an editor that removes the last
space) should stop trimming it, or append a newline or a space after the root reference before
loading: the reader accepts any whitespace there.

##### New in v4.0.0-rc.1: every break, and what a caller does

Breaks recorded after beta.7. The tables above are unchanged. Each row links to its section, or to the
paragraph above that records it.

| Break | Kind | Detail |
|---|---|---|
| `FilletBuilder`'s contour accessors answer a refusal for an index of `0` or below, where they read or wrote contour 1; its three radius setters answer `false` for a write that did not happen; `surfaceCount` answers `0` after a completed build and `reset()` | different result, no signature change | [#3518, #3516](#v400-filletbuilder-answers-a-refusal-for-an-index-or-a-state-it-used-to-misread-3518-3516) |
| `FilletBuilder.simulate(contour:)` for a simulation OCCT declines partway keeps the surfaces it computed and sets `stripeStatus(contour:)` to `3`, where it read `0` | different result, no signature change | [#3550](#v400-a-simulation-occt-declines-partway-keeps-its-surfaces-3550-occt1708) |
| Mesh triangle counts, HLR edge counts and volumes that depend on an approximated curve move with OCCT 8.0.2 | different result, no signature change | "The move to OCCT 8.0.2" above, measured in #3552 |
| `ChamferBuilder`'s eighteen contour accessors and setters refuse an index outside their range, where they faulted or read contour 1, and `setDistance`, `setDistances` and `setDistAngle` answer `false` for a write that never happened (#3553) | different result, no signature change | [#3523](#v400-blend-builder-indices-radii-on-a-built-contour-and-a-step-byte-order-mark-3553-3556-3557) |
| `FilletBuilder.setRadius(_:contour:vertex:)`, `setTwoRadii` and `addEdge` for an edge already in a contour answer `false` once the fillet is done or the contour holds surfaces, where they faulted or, for a non-analytic blend, succeeded (#3553) | different result, no signature change | [#3524](#v400-blend-builder-indices-radii-on-a-built-contour-and-a-step-byte-order-mark-3553-3556-3557) |
| `ChamferBuilder.simulatedSurfaceCount(contour:)` answers `0` for an index past `contourCount`, where it read a corner stripe as a contour (#3556) | different result, no signature change | [#3522](#v400-blend-builder-indices-radii-on-a-built-contour-and-a-step-byte-order-mark-3553-3556-3557) |
| A STEP file that starts with a UTF-8 byte order mark loads in every STEP reader, where it was refused (#3557) | different result, no signature change | [#3529](#v400-blend-builder-indices-radii-on-a-built-contour-and-a-step-byte-order-mark-3553-3556-3557) |
| `Shape.split(atPlane:normal:)` cuts a shape whose projection onto the plane lies farther than twice its bounding-box diagonal from the point passed in, where it returned the shape whole (#3561) | different result, no signature change | [#3559](#v400-splitatplanenormal-cuts-a-shape-far-from-the-planes-point-3559) |

##### v4.0.0: `FilletBuilder` answers a refusal for an index or a state it used to misread (#3518, #3516)

OCCT's `ChFi3d_Builder::Value(I)` walks its list of contours `I - 1` times and uses the node it ends
on, so an index of `1` or less runs no steps and answers contour 1, and an index past the end
steps onto a null node. The bridge passed the caller's integer straight through. PR #3521 (stated
PATCH) gates sixteen accessors on `1 <= index <= contourCount`, and answers the refusal each one
already used for a failed call, or OCCT's own documented sentinel where it documents one. Past the
end that is a crash becoming a refusal and needs no migration. For `0` and the negatives it is not:
those indices read contour 1's value and, in the setters, wrote it.

| Swift method | outside the range now | before, an index of `0` or below |
|---|---|---|
| `edgeCount(contour:)` | `0` | contour 1's count |
| `stripeStatus(contour:)` | `-1` | faulted |
| `edge(contour:index:)` | `nil` | contour 1's edge |
| `radius(contour:)`, `length(contour:)`, `abscissa(contour:vertex:)`, `relativeAbscissa(contour:vertex:)` | `-1` | contour 1's value |
| `isConstant(contour:)`, `isClosed(contour:)`, `isClosedAndTangent(contour:)` | `false` | contour 1's flag |
| `firstVertex(contour:)`, `lastVertex(contour:)` | `nil` | contour 1's vertex |
| `setRadius(_:contour:edge:)`, `setRadius(_:contour:vertex:)`, `setTwoRadii(_:_:contour:edgeInContour:)` | `false`, nothing written | wrote contour 1 |
| `resetContour(_:)` | no effect | reset contour 1 |

The three setters also answered `true` for an index past the last contour, where nothing was
written. They now answer `false`. Separately, `surfaceCount` after a completed build and a
`reset()` answered the stale count of the build that no longer exists (#3516, PR #3517, stated
PATCH) and now answers `0`, as it does for a builder that never built.

**Why this is recorded as a break and not as a crash fix.** The signatures do not change, and the
digester and the symbol-graph comparison both report nothing for these methods. What changes is an
answer, in a pattern a caller can reach by accident: the previous documentation said "1-based", but
`contour(for:)` answers `0` for an edge that is in no contour, so `radius(contour: builder.contour(for: edge))`
for a declined edge answered contour 1's radius and now answers `-1`. v4.0.0 is a major, so the grade
does not move the version number, and a reader who disagrees can downgrade the row to a note without
touching a signature.

**See also.** The same refusal reaches `ChamferBuilder` and the radius setters (#3553), and the chamfer's
simulated-surface count (#3556): see the section after #3550's, below.

**Migration.** Pass a 1-based contour index within `1...contourCount`, and an edge index within
`1...edgeCount(contour:)`. A caller that passed `0` expecting the first contour, which the old
behaviour allowed by accident, should pass `1`. A caller that treated `true` from a radius setter as
proof that the radius was set can now rely on it: `false` means nothing was written. Read
`surfaceCount` after `build()` has completed and before `reset()`.

##### v4.0.0: a simulation OCCT declines partway keeps its surfaces (#3550, OCCT#1708)

OCCT 8.0.2 made `ChFi3d_Builder::StartSol` set the spine's `ChFiDS_StartsolFailure` status and throw
`Standard_Failure("StartSol: no matching obstacle edge")` where it returned `false`. `build()` runs
inside `Compute`, which catches it around every stripe and reports the contour as faulty, as before.
`BRepFilletAPI_MakeFillet::Simulate` has no such catch, so the exception reaches the bridge, where
`OCCTFilletBuilderSimulate`'s function-level `catch (...)` returns normally. What a caller sees
is that a simulation that fails partway keeps the surfaces it had computed (4 to 7 on the eight
declined edges of the OCCT#1568 model at radius 1.5, measured) and sets `stripeStatus(contour:)` to
`3`, where `simulatedSurfaceCount(contour:)` read `0` and `stripeStatus(contour:)` read `0`. The owner
accepted this and the behaviour is documented, not hidden (#3550). OCCT resets the status only in
`Compute`, never on `reset()` or on a later `simulate(contour:)`, so after one declined simulation a
later successful one on the same builder reads `0` surfaces; that is read from the source and was not
probed.

**Migration.** Read `stripeStatus(contour:)` before `simulatedSurfaceCount(contour:)`: a status of `3`
means the simulation was declined and the count is partial. A caller that treated a nonzero
`simulatedSurfaceCount(contour:)` as a completed simulation should test the status as well.

##### v4.0.0: blend-builder indices, radii on a built contour and a STEP byte order mark (#3553, #3556, #3557)

Three pull requests carry behaviour changes under a PATCH statement. None changes a Swift or C
declaration: their Swift edits are doc comments, `Int32(clamping:)` conversions and one reformatted
`guard`, and their header edits are comments. Read here from their diffs at the heads of 2026-11-26
(#3553 at `90a9e8f6`, #3556 at `168a3eb9`, #3557 at `96979464`). They merged as `e4bcd4ea8`, `5a7ef3c21`
and `42b93b55e`, and the code each carried at merge is the code read here (compared by patch id over
`Sources` and `Tests`).

**`ChamferBuilder`, #3553 (#3523).** Eighteen bridge functions are gated on `1 <= IC <= NbContours()`,
and `Edge` also on `1 <= J <= NbEdges(IC)`, and answer the value the header documents for each: `0`
for `edgeCount(contour:)`; `-1` for `length`, `getDistance`, `getDistances`, `getDistAngle`,
`abscissa` and `relativeAbscissa`; `false` for `isDistanceAngle`, `isClosed`, `isClosedAndTangent`,
`isSymmetric`, `isTwoDistances` and the three setters; and `nil` for `edge`, `firstVertex` and
`lastVertex`. Past the end, and on a builder with no contour, that is a crash becoming a refusal. For
`0` and the negatives the old answer was contour 1's value, or a write to contour 1. And
`setDistance`, `setDistances` and `setDistAngle` returned `true` unconditionally after the call, so an
index past the end answered `true` for a write that never happened and now answers `false`.

**`FilletBuilder`, #3553 (#3524).** `setRadius(_:contour:vertex:)`, `setTwoRadii(_:_:contour:edgeInContour:)`,
`addEdge(_:radius:)` and `addEdge(_:radius1:radius2:)` for an edge that already belongs to a contour
answer `false`, and change nothing, when the fillet is done (`IsDone()`) or the contour has computed
surfaces (`NbComputedSurfaces(IC) > 0`). They faulted the process for an analytic blend (a box edge, a
cylinder's rim), because OCCT replays the radius law on elementary spines that are empty there. For a
non-analytic blend (measured on a BSpline-edged prism) they used to succeed after a build and now answer
`false` until `reset()`, because the refusal does not depend on the geometry. An edge in no contour
opens a new one and is not refused; `setRadius(_:contour:edge:)` is not refused; a contour whose build
or simulation was declined holds no surfaces, so changing its radii still works. Because `IsDone()` is
part of the test, a contour added after a completed build is refused too until `reset()`.

**`ChamferBuilder.simulatedSurfaceCount(contour:)`, #3556 (#3522).** It answers `0`, where it faulted,
for a contour never built or simulated, after `reset()`, and for a contour that another contour's
simulation never reached, and keeps every count it answered before. One answer changes: for an index
past `contourCount`. With three chamfers meeting at a vertex, OCCT keeps a fourth stripe with no
spine, and `NbSurf(4)` read it as a contour and answered `1` where `contourCount` is 3; it now answers
`0`. `FilletBuilder.simulatedSurfaceCount(contour:)` and `ChamferBuilder.simulate(contour:)` convert
the index with `Int32(clamping:)`, so an `Int` past 32 bits is an ordinary out-of-range index where it
trapped. The PR reaches the count through an explicit instantiation that names a private member of
`BRepFilletAPI_MakeChamfer`, and leaves the choice of that over a state flag to the owner; it has no
effect on the API.

**The STEP readers, #3557 (#3529).** Fifteen reader entry points (fourteen in the STEP format file of
the bridge, one in the document lifecycle file) read through one helper. It opens the file, and when the
first three bytes are `EF BB BF` it reads with `ReadStream` from the byte after them; any other file
goes through `ReadFile` as before. So `Document.load(from:)`, every spelling of `Document.loadSTEP`,
`Shape.load`, `Shape.loadSTEP` with and without a unit, and the per-root, robust and diagnostics
loaders read a file that starts with a UTF-8 byte order mark, which they refused with `Incorrect
syntax: unexpected QUID, expecting STEP`. Only one UTF-8 mark is skipped: a UTF-16 mark and a second
UTF-8 mark are still refused. A refusal becoming a success has no signature to change, so it is a
behaviour row and not a compile error.

**Migration.** For the chamfer, pass a contour index within `1...contourCount` and an edge index within
`1...edgeCount(contour:)`, and treat `false` from a setter as "nothing was written". For a fillet, call
`reset()` before changing the radii of a contour that has been built or simulated, which is what
`BRepFilletAPI_MakeFillet.hxx` says to do. `simulatedSurfaceCount(contour:)` needs no migration beyond
the index range. A caller that strips a byte order mark before loading a STEP file can stop, and
nothing breaks if it does not; a caller that relied on a thrown `ImportError` as the sign of a
marked file will see it load.

##### v4.0.0: `split(atPlane:normal:)` cuts a shape far from the plane's point (#3559)

`Shape.split(atPlane:normal:)` trimmed its cutting face to a square reaching twice the shape's bounding-box
diagonal each way around the point passed in. The point only fixes the plane, so a shape whose projection
onto it lay farther than that reach from the point was never touched by the face and came back whole: a
4 x 4 x 4 box at X = 100 against the plane z = 0.5 through the origin returned one piece. The face is now
centred on the projection of the bounding-box centre onto the plane, with the same reach, so the same call
returns two. The plane keeps the caller's point as its origin, so a cap face's surface and UV
parametrisation are unchanged. A shape the old face already reached splits as before: on the PR's 23
measured inputs, 21 are identical in every face's bounds, UV range and normal, in order.

The signature is unchanged and the result is not, for a shape in that far region only. It is a defect
fix, graded PATCH-grade in a major release, so it does not move the version number.

**Migration.** None is needed. A caller that passed a point near the shape to work around the old reach
gets the same pieces. A caller that relied on a far plane point returning the shape whole is relying on
the defect.

##### Found by the mechanical API comparison (#3539): breaks the register did not list

Found by `swift package diagnose-api-breaking-changes v3.0.0` and a comparison of the public symbol
graphs by name, and checked against the source and `docs/CHANGELOG.md`, where every row but the
`TrigRoots` labels has an entry with its migration. None was in the register. The assembly reads each
pull request's own statement, and a statement that does not name a signature change cannot reveal
one, which is the failure mode [`semver-at-release.md`](../okf/policies/semver-at-release.md)
names. Nothing here is new in this candidate: all of it is already in `v4.0.0-beta.6`, and the
comparison against `v4.0.0-beta.6` finds none. A consumer pinned to `v4.0.0-beta.6` has met these
already, and one moving from `v3.0.0` meets them now. The first rows are the likeliest to be written
by a caller.

| Break | Kind | Detail |
|---|---|---|
| `DimensionInfo`, `GeomToleranceInfo` and `DatumInfo` removed; `Document.dimension(at:)`, `geomTolerance(at:)`, `datum(at:)`, `dimensions`, `geomTolerances` and `datums` return `Document.Dimension`, `Document.GeomTolerance` and `Document.Datum`; `typedDimension(at:)`, `typedGeomTolerance(at:)`, `typedDatum(at:)`, `typedDimensions`, `typedGeomTolerances` and `typedDatums` removed; `Document.Dimension.value`, `lowerTolerance` and `upperTolerance` are `Double?` | compile error | #996, #1004. Drop the `typed` prefix, name the nested types, unwrap `value` and the tolerances, and read `bounds` for a range dimension, which used to read back as `value` equal to its lower bound with zero tolerances. The four flat accessors survive as `lowerBound`, `upperBound`, `lowerTolerance` and `upperTolerance`, each `Double?` |
| `Shape.splitDrafts(faceIndex:wire:direction:planeOrigin:planeNormal:angle:)` removed | compile error | #1393. Every valid call returned `nil`, and OCCT deleted `LocOpe_SplitDrafts` upstream (OCCT#1442). No replacement |
| `DraftInfo` removed | compile error | #1000. Its six members never read the caller's input, so each had a fixed answer, and no OCCT API exposes `Draft_*Info`. No replacement; delete the calls |
| `Shape.revolutionToElementary()` removed | compile error | #1634. It ran `ShapeCustom::ConvertToRevolution`, the inverse of its name. Use `withSurfacesAsRevolution()` for what it ran, and `sweptToElementary()` for what its name promised |
| `ExtremaElSS.planeToSphere` and `sphereToSphere` removed; `planeToPlane` returns `(isParallel: Bool, squareDistance: Double?)` where it returned `results: [ExtremaResult]` | compile error | #1632. `Extrema_ExtElSS` implements only plane to plane and throws `Standard_NotImplemented` for the rest. Use `Surface.extremaSS(other:)` for either pair, and read `squareDistance` for planes |
| `Surface.plateErrors(points:tolerance:maxDegree:maxSegments:)` removed | compile error | #999. Every value it returned was uninitialised memory. No replacement |
| `Surface.nlPlateDeformedG2` and `nlPlateDeformedG3` lose `maxIterations`; `nlPlateDeformed` and `nlPlateDeformedG1` rename it `resolutionOrder`, and an order outside `[2, 9]` returns `nil` | compile error, and `nil` where an undeformed surface came back | #999, #1017, #1019, #1020. The parameter was never an iteration count. `nlPlateDeformedIncremental` is the incremental solver |
| `Curve2D.toBSpline(tolerance:)` is `toBSpline(_:)` taking a `Curve2D.Parameterisation`; `Curve2D.bisector(withPoint:origin:side:)` is `bisector(withPoint:maxDistance:side:)` with a `Double`; `MedialAxis.init?(of:tolerance:)` is `init?(of:)`; `ExtremaElC.lineToEllipse` and `Curve3D.locateNearestPoint` drop `tolerance` | compile error | #999. None of the underlying OCCT calls accepts the dropped argument. `maxDistance` trims the bisector and defaults to OCCT's 500 |
| `Color.toHex(sRGB:)` and `toHexRGBA(sRGB:)` are `toHex(includeHashPrefix:)` and `toHexRGBA(includeHashPrefix:)` | compile error for a caller passing the label | #1571. The old parameter was OCCT's prefix switch, negated on the way in: the default answered `#FF0000` and `sRGB: true` stripped the prefix. A caller passing `sRGB: true` now passes `includeHashPrefix: false`; one on the default sees the same string |
| `Geom2dEval`'s `D0` and `D1` evaluators (eight) and the ten `GeomEval` evaluators return optionals | compile error | #1646, #1669. Unwrap. `nil` means the call was refused, which used to read as the origin |
| `GeneralTransform2D.affinity(axisOrigin:axisDirection:ratio:)` returns `GeneralTransform2D?` | compile error | #1407. Unwrap; `nil` is an `axisDirection` shorter than `gp::Resolution()`, which used to abort the process |
| `Document.assemblyItemCount(maxDepth:)` returns `Int?` | compile error | #964. Unwrap; `nil` means the walk stopped at 100,000 items and the number would be a floor |
| `Curve3D.extremaCSPoint(range:surface:index:)` returns `Curve3D.CurveSurfaceExtremaPoint`; `Shape.fixedFreeBounds` returns `Shape.FreeBoundsRepair?` where it returned `(shape:, fixedCount:)?`; `Shape.updateEdgeTolerance(edge:tolerance:)` returns `Shape.EdgeToleranceUpdate?` and takes `maxToleranceToCheck` | compile error | #1514, #1636, #1639. Read `u2` and `v2` for the surface side of an extremum; read `shape` of the repair for the repaired shape (it used to be a compound of the free-bound wires); read the update's fields for what moved |
| `MathSolver.eigenvalues(diagonal:subdiagonal:)` and `eigenvaluesAndVectors(diagonal:subdiagonal:)` take `offDiagonal:`, and the array holds `n - 1` entries where it held `n` | compile error, and a wrong-length array if only the label is renamed | #1643. Pass the `n - 1` off-diagonal entries in matrix order; the first entry of the old array was discarded |
| `TrigRoots.solve` and `hasInfiniteRoots` take `a:` to `e:` where they took `A:` to `E:` | compile error | #1103, undeclared, the swift-format rollout, with `PaperSize` above. Lowercase the labels |
| `Drawing.ProjectionType.perspective` is `.perspective(focus:)`, and the enum is no longer `RawRepresentable`, so `rawValue`, `init(rawValue:)` and `RawValue` are gone | compile error | #999. Pass the focal distance the perspective constructor needs; store the case with your own encoding |
| `DrawingAnnotation.ArcSegment` removed, `DrawingAnnotation.cosmeticThreadEndView(centre:majorDiameter:pitch:)` returns `[DrawingAnnotation]`, and `DrawingAnnotation` gains `.arc` | compile error, and an exhaustive `switch` over `DrawingAnnotation` | #1179. Use `DrawingAnnotation.Arc`, and add a `.arc` arm |
| `DrawingAnnotation.TextLabel` is `DrawingAnnotation.DrawingTextLabel` | compile error | #1175. Rename the type; the `.textLabel` case and `Drawing.addTextLabel()` are unchanged |
| `DrawingDimension.Radial` and `.Diameter` are aliases of one `DrawingDimension.Circular`, and their struct-level `value` is removed | compile error where `Radial.value` or `Diameter.value` is read, or where the two are extended or overloaded separately | #1185. Read `DrawingDimension.value`, which still computes `radius` and `2 * radius` |
| `DrawingLineStyle.boldWidth` and `defaultWidth` removed | compile error | #1170. They were unused; the writers take line widths from the ISO 128-20 table internally. No replacement |
| `DXFError.drawingEmpty` and `PDFError.drawingEmpty` removed | compile error in an exhaustive `switch` | #1229. Neither writer ever threw it; delete the arm |
| `ImportError.readFailed(path:status:)`, `Exporter.ExportError.writeFailed(path:status:)` and `DocumentError.exchangeFailed(url:status:)` added; `ViewObject.ProjectionType.noCamera` added | compile error in an exhaustive `switch` | #1644, #1574. The STEP and IGES loaders and the STEP writers throw the new cases, with an `IOStatus`, where they threw `importFailed` or `exportFailed`. Add arms. `ViewObject.ProjectionType`'s raw-value change (#1605, above) also adds `.noCamera = 0`, which that row does not say |
| `BRepGraph.setCoEdgeUVBox`, `setVertexRefLocalLocation`, `setCoEdgeRefLocalLocation`, `setWireRefLocalLocation`, `setFaceRefLocalLocation`, `setShellRefLocalLocation`, `setSolidRefLocalLocation` and `repSetPolygonOnTriTriangulationId` removed | compile error | #1652. Each was a no-op on the pinned kernel, so deleting a call changes no behaviour. Use `setOccurrenceRefLocalLocation(_:matrix:)` or `setChildRefLocalLocation(_:matrix:)` to place topology, `coEdgeSetPCurve` or `coEdgeAddPCurve` to move UV endpoints, and `setFaceTriangulationRep(_:triRepId:)` for a polygon-on-triangulation |
| `Shape.distanceSS(to:deflection:)` defaults `deflection` to `1e-7`, not `100`; `Shape.encodingRegularity(toleranceDegrees:)` defaults to `1.0e-10 * 180 / Double.pi`, not `1e-10`; `Shape.isBooleanValidWith(_:operation:...)` defaults `operation` to `5`, not `0`; `EdgeAnalysis.checkVerticesWithCurve3d` and `checkVerticesWithPCurve` default `precision` to `-1.0`, not `1e-6` | silent value change, no signature change the digester sees | #1544, #1545, #1540, #1577. Each old default was the wrong constant for what the parameter means in OCCT. A caller that relied on the old behaviour passes the old value explicitly; a caller on the default gets OCCT's own default |

**Added parameters with a default value are not rows above**, because a call site compiles unchanged.
The digester reports each as a rename, and it is a break only for a caller that takes the method as a
function value or overrides it: `Shape.bsplineRestriction(...parameters:)` (#1637),
`circularPatternCut(...timeout:)` (#1067), `composeShell(precision:uPatches:vPatches:)` (#1638),
`hlrEdges(direction:category:nbIso:)` and `hlrCompoundOfEdges(...nbIso:)` (#1500),
`HatchPattern.generate(...islands:)` (#1172), `EdgeAnalysis.checkOverlapping(_:_:tolerance:)`
(#1438) and `Shape.fillet2dEdges(...planeOrigin:...)` (#1459). Likewise the four dimension classes
(`LengthDimension`, `RadiusDimension`, `AngleDimension` and `DiameterDimension`) now inherit `value`,
`geometry`, `isValid` and `setCustomValue(_:)` from a shared `DimensionMeasurement` (#1178), which a
by-name comparison reports as removed and which no caller can see. `Sheet.render(into:)`,
`StandardLayout.render(into:)` and `ProjectionSymbol.render(_:at:into:)` gain `PDFWriter` and
`SVGWriter` overloads through a new `DrawingWriter` protocol, which is additive.

##### Added by the audit of 2027-01-02 (#3539): what the published register still missed

The register was compared once more, after release, against the two tags themselves: `v3.0.0` and
`v4.0.0`. `swift-api-digester` over modules compiled from each tag reports the same 190 breaking
changes the release candidate's run did (40 removed, 33 renamed, 100 type changes, 12 added enum
cases, 5 conformance changes), and every one of them is in a row above. The digester does not see a
default value, a tuple label or an enum raw value, so three more comparisons were made from compiler
output: the two `.swiftinterface` files line by line (five changed defaults and two renamed tuple
labels, all above), the raw values the compiler synthesises for every `RawRepresentable` enum, and
the C declarations of `Sources/OCCTBridge/include` as `clang` parses them. The last two found what
follows. Every function below had already changed by `v4.0.0-beta.4`; the bridge tables above start
their comparison at that tag, which is why the earlier range was never listed.

| Break | Kind | Detail |
|---|---|---|
| `Shape.BooleanOperation` raw values: `.common` is `0` and `.fuse` is `1`, where `.fuse` was `0` and `.common` was `1` | wrong data if raw values were stored | #1082. Added by this audit, 2027-01-02. The third enum of the kind #1604 and #1605 describe above. `Shape.analyzeBoolean(_:_:operation:)` answers the same for each case, because the bridge used to swap the two back; only a raw value persisted or exchanged by an earlier version changes meaning. Store the case, or re-read stored values through the current enum. `cut`, `cut21` and `section` keep `2`, `3` and `4` |
| Twenty-seven bridge functions removed: `OCCTBRepGraphRepSetPolygonOnTriTriangulationId`, `OCCTBRepGraphSetCoEdgeRefLocalLocation`, `OCCTBRepGraphSetCoEdgeUVBox`, `OCCTBRepGraphSetFaceRefLocalLocation`, `OCCTBRepGraphSetShellRefLocalLocation`, `OCCTBRepGraphSetSolidRefLocalLocation`, `OCCTBRepGraphSetVertexRefLocalLocation`, `OCCTBRepGraphSetWireRefLocalLocation`, `OCCTDraftEdgeInfoNewGeometry`, `OCCTDraftEdgeInfoSetTangent`, `OCCTDraftFaceInfoFromSurface`, `OCCTDraftFaceInfoNewGeometry`, `OCCTDraftVertexInfoAddParameter`, `OCCTDraftVertexInfoGeometry`, `OCCTExtremaElSSPlaneSphere`, `OCCTExtremaElSSSphereSphere`, `OCCTGeomPlateErrors`, `OCCTLocOpeSplitDrafts`, `OCCTShapeBooleanCheck`, `OCCTShapeRevolutionToElementary`, `OCCTShapeUpgradeClosedFaceDivide`, `OCCTShapeUpgradeFixSmallBezierCurves`, `OCCTShapeUpgradeFixSmallCurves`, `OCCTShapeUpgradeSplitSurfaceAngle`, `OCCTShapeUpgradeSplitSurfaceArea`, `OCCTWireMakePolygonFromPoints`, `OCCTWireMakeWireFromEdges` | compile error, direct callers of `OCCTBridge` only | Added by this audit, 2027-01-02. Each is the bridge half of a Swift declaration the tables above list as removed, or a function the Swift layer stopped calling. Call the Swift API |
| Thirty-three STEP and IGES bridge functions gain a trailing `OCCTReturnStatus* _Nullable` parameter: `OCCTDocumentLoadSTEP`, `OCCTDocumentLoadSTEPProgress`, `OCCTDocumentLoadSTEPWithModes`, `OCCTDocumentLoadSTEPWithModesProgress`, `OCCTDocumentWriteSTEP`, `OCCTDocumentWriteSTEPProgress`, `OCCTDocumentWriteSTEPWithModes`, `OCCTExportSTEP`, `OCCTExportSTEPCleanDuplicates`, `OCCTExportSTEPProgress`, `OCCTExportSTEPWithMode`, `OCCTExportSTEPWithModeAndTolerance`, `OCCTExportSTEPWithModeProgress`, `OCCTExportSTEPWithName`, `OCCTIGESReaderNbRoots`, `OCCTIGESReaderNbShapes`, `OCCTImportIGES`, `OCCTImportIGESProgress`, `OCCTImportIGESRobust`, `OCCTImportIGESRobustProgress`, `OCCTImportIGESRoot`, `OCCTImportIGESVisible`, `OCCTImportSTEP`, `OCCTImportSTEPProgress`, `OCCTImportSTEPRobust`, `OCCTImportSTEPRobustProgress`, `OCCTImportSTEPRoot`, `OCCTImportSTEPWithDiagnostics`, `OCCTImportSTEPWithUnit`, `OCCTImportSTEPWithUnitProgress`, `OCCTSTEPReaderNbRoots`, `OCCTSTEPReaderNbShapes`, `OCCTStepTidyOptimize` | compile error, direct callers of `OCCTBridge` only | #1644. Added by this audit, 2027-01-02. Pass `NULL` to keep the old behaviour, or a pointer to read the status the Swift layer now throws |
| Nineteen bridge evaluators return `bool` where they returned `void`: `OCCTGTrsf2dAffinity`, `OCCTGeom2dEvalArchimedeanSpiralD0`, `OCCTGeom2dEvalArchimedeanSpiralD1`, `OCCTGeom2dEvalCircleInvoluteD0`, `OCCTGeom2dEvalCircleInvoluteD1`, `OCCTGeom2dEvalLogSpiralD0`, `OCCTGeom2dEvalLogSpiralD1`, `OCCTGeom2dEvalSineWaveD0`, `OCCTGeom2dEvalSineWaveD1`, `OCCTGeomEvalCircularHelicoidD0`, `OCCTGeomEvalCircularHelixD0`, `OCCTGeomEvalCircularHelixD1`, `OCCTGeomEvalCircularHelixD2`, `OCCTGeomEvalEllipsoidD0`, `OCCTGeomEvalHypParaboloidD0`, `OCCTGeomEvalHyperboloidD0`, `OCCTGeomEvalParaboloidD0`, `OCCTGeomEvalSineWaveD0`, `OCCTGeomEvalSineWaveD1` | none at a call site, since a C result may be ignored in C and in Swift; compile error only where the function is used as a typed function value | #1407, #1646, #1669. Added by this audit, 2027-01-02. Listed because the result is now worth reading: `false` means the call was refused and the output parameters were not written |
| Thirty-three more bridge functions change their parameters or return type: `OCCTBRepGraphHistoryGetRecordInfo`, `OCCTBRepLibUpdateEdgeTolerance`, `OCCTChFi2dFilletEdges`, `OCCTCurve2DBisectorPC`, `OCCTCurve2DIsLinear`, `OCCTCurve2DToBSpline`, `OCCTCurve2DTransform`, `OCCTCurve3DBSplineGetKnotSequence`, `OCCTDocumentAssemblyItemCount`, `OCCTDocumentGetLayerName`, `OCCTDrawingCreate`, `OCCTDrawingCreatePoly`, `OCCTDrawingGetEdges`, `OCCTEdgeCheckOverlapping`, `OCCTExtremaElCLinElips`, `OCCTExtremaElSSPlanePlane`, `OCCTExtremaExtCSPoint`, `OCCTExtremaExtSSPoint`, `OCCTExtremaLocateOnCurve`, `OCCTHLRCompoundOfEdges`, `OCCTHLRGetEdgesByCategory`, `OCCTHatchLines`, `OCCTMedialAxisCompute`, `OCCTShapeCustomBSplineRestriction`, `OCCTShapeFixComposeShell`, `OCCTShapeFixFreeBounds`, `OCCTShapeIntersectEx`, `OCCTShapeSubtractEx`, `OCCTShapeUnionEx`, `OCCTSurfaceNLPlateG2`, `OCCTSurfaceNLPlateG3`, `OCCTUnicodeConvertFromUnicode`, `OCCTWireCheckOuterBound` | compile error, direct callers of `OCCTBridge` only | Added by this audit, 2027-01-02. Each is the bridge half of a Swift change in the tables above (a dropped, added or retyped parameter, or a refusal channel). Read the declaration in the header; the Swift wrapper shows the intended call |
| `OCCTExtremaElResult`, `OCCTDimensionInfo`, `OCCTGeomToleranceInfo`, `OCCTCommonPart`, `OCCTQuadQuadGeoResult` and `OCCTFaceFaceExtremaResult` gain fields | compile error for a Swift caller of the memberwise initialiser, and a wrong field for a positional C initialiser | Added by this audit, 2027-01-02. No field is removed or retyped; `OCCTDatumInfo` is the exception and has its own row (#1084). The first, fourth and last gained theirs after `v4.0.0-beta.4`, with #2993, #2251 and #2249. Initialise by field name |

No C enum constant was removed or renumbered between the two tags. Three parameters were relaxed
from `_Nonnull` to `_Nullable` (`OCCTBoundSortBoxCompare`, `OCCTMathEigenValues` and
`OCCTMathEigenValuesAndVectors`), which breaks no caller. One row above describes a declaration
`v3.0.0` never had: `GProps.matrixOfInertia` was added and then retyped inside the v4.0.0 betas, so
it is a break for a consumer of a beta and not for one moving from `v3.0.0`.

#### v3.0.0

**A major by Rule 2, on a much smaller set than v2.0.0.** OCCT does not move in this release: the
kernel stays at `V8_0_1`, rebuilt as `v3.0.0-kernel.1` to carry two patches the v2.0.0 asset was
missing (#905, #913), which is a MINOR trigger at most and forces nothing. What forces the major is
Rule 2, carried by two changes: an enum rename (#844) and six bounding-box accessors becoming
Optional (#943). The second is the one a consumer is most likely to hit, because `bounds`, `size`
and `center` are read casually.

Almost everything else in this release is internal: duplication passes, refman-coverage audits, and
bridge deduplication, all of which are deliberately non-breaking. Read the entries in
[`CHANGELOG.md`](CHANGELOG.md) marked "Internal only" as exactly that.

##### Every break, and what a caller does

| Break | Kind | Detail |
|---|---|---|
| `Selector.SubShapeType.compsolid` renamed `.compSolid` | compile error | [#844](#v300-selectorsubshapetypecompsolid-is-renamed-compsolid-844) |
| `Shape.ShapeFilterType.RawValue` changes `Int32` → `Int` | compile error *if* the raw type is named | [#844](#v300-selectorsubshapetypecompsolid-is-renamed-compsolid-844) |
| `Shape.bounds`, `Shape.size`, `Shape.center`, `Wire.bounds`, `Edge.bounds`, `Face.bounds` become Optional | compile error | [#943](#v300-bounds-size-and-center-become-optional-943) |

##### v3.0.0: `Selector.SubShapeType.compsolid` is renamed `.compSolid` (#844)

Four independent Swift mirrors of `TopAbs_ShapeEnum` existed with no shared source of truth, and
their casing had already drifted: `ShapeType` spelled it `compSolid`, `Selector.SubShapeType`
spelled it `compsolid`. Consolidating them onto `ShapeType` picks one spelling, and `.compsolid` is
the one that goes.

`Shape.ShapeFilterType` becomes a `ShapeType` typealias in the same change, so its `RawValue` moves
from `Int32` to `Int`. Code that only passes the enum around is unaffected; code that names the raw
type, or stores it, is not.

**Migration.** Rename `.compsolid` to `.compSolid`. If you depend on `ShapeFilterType`'s raw value
being `Int32`, convert explicitly at the boundary:

```swift
// before
let raw: Int32 = filterType.rawValue

// after
let raw = Int32(filterType.rawValue)
```

A third consolidated type, `Shape.TopAbs_ShapeEnum`, is **not** a break: it was briefly deleted
outright, which the aggregate review caught as inconsistent with the compatibility path the other
three got, and it now stands as
`@available(*, deprecated, renamed: "ShapeType") public typealias TopAbs_ShapeEnum = ShapeType`.
Existing code compiles with a warning.

##### v3.0.0: `bounds`, `size` and `center` become Optional (#943)

Six accessors fabricated `(0,0,0)-(0,0,0)` for a shape with no bounding box, which is
indistinguishable from a genuine zero-size shape sitting at the world origin. `Shape.boundingBox`
never had this defect, so the two disagreed about the same `Bnd_Box`.

They now return `nil`, and the verdict is OCCT's own `Bnd_Box::IsVoid()` carried across the bridge
as a `Bool` rather than inferred from the coordinates. Inferring it would have been the same
fabrication relocated: a vertex at the world origin measures exactly `(0,0,0)-(0,0,0)` through
`BRepBndLib::AddOptimal`, so a value-based test cannot tell it from void.

| accessor | was | is |
|---|---|---|
| `Shape.bounds` | `(min: SIMD3<Double>, max: SIMD3<Double>)` | `(min: SIMD3<Double>, max: SIMD3<Double>)?` |
| `Shape.size` | `SIMD3<Double>` | `SIMD3<Double>?` |
| `Shape.center` | `SIMD3<Double>` | `SIMD3<Double>?` |
| `Wire.bounds` | `(min:max:)` | `(min:max:)?` |
| `Edge.bounds` | `(min:max:)` | `(min:max:)?` |
| `Face.bounds`, `Face.exactBounds` | `(min:max:)` | `(min:max:)?` |

**Migration.** Unwrap at the call site:

```swift
// before
let span = shape.bounds.max - shape.bounds.min

// after
guard let b = shape.bounds else { return nil }   // or `shape.bounds?.max`
let span = b.max - b.min
```

`Shape.boundingBox` and `boundingBoxOptimal(_:)` already returned Optional and are unchanged, so
code already using them needs nothing. `AAG` now drops a face with no bounding box instead of
force-unwrapping it, which is a behaviour change only for input that previously crashed.

##### Deliberately not breaks

Recorded because each looks like one and is not, and because answering that question is what this
file is for.

- **`ThruSectionsBuilder.setCriteriumWeight(w1:w2:w3:)` returns `Bool` where it returned `Void`
  (#919).** The method is `@discardableResult`, so existing call sites compile unchanged with no
  warning. Only a code path that forms a reference to the method itself
  (`let f = builder.setCriteriumWeight`) sees a different type, which no shipped consumer does.
- **Three bridge orientation setters stop relying on undefined behaviour (#793).** `OCCTShapeSetOrientation`,
  `OCCTShapeComposed` and `OCCTShapeOriented` used to `static_cast` the caller's raw `Int` to
  `TopAbs_Orientation`, so a value outside `0...3` produced an out-of-range enum. They now saturate
  to `TopAbs_FORWARD`. This changes behaviour only for input that was previously undefined, and the
  Swift surface does not expose a way to pass such a value.
- **`OCCTShapeClean`/`OCCTShapeUpdate` and their `BRepTools`-named twins (#792).** Both names in each
  pair survive; one now forwards to the other. Nothing calling either changes.

#### v2.0.0

**A major by Rule 2, not by Rule 1.** OCCT moved 8.0.0p1 to 8.0.1 in this release, which is a MINOR
trigger on its own and does not force a major (#654). What forces it is the accumulated set of
breaking changes to the public Swift API, listed here in full.

This section replaces the "Held for the next major" list that stood while the work was in flight.
Nothing was deferred out of the release: every entry that was held is below, and the entries that
were taken as recorded exceptions inside the branch are now simply part of the major.

##### Every break, and what a caller does

| Break | Kind | Detail |
|---|---|---|
| 51 public declarations removed, every one previously `@available(*, deprecated)` | compile error | [#784](#v200-51-deprecated-declarations-removed-784) |
| The whole mass-property surface: 12 named signature changes | compile error | #609, [CHANGELOG](CHANGELOG.md) |
| `VinertGKResult.absoluteError` removed | compile error | [#732](#v200-three-fields-removed-rather-than-given-a-second-wrong-value-732-763-771) |
| `ShapeAnalysisResult.selfIntersectionCount` removed | compile error | [#763](#v200-three-fields-removed-rather-than-given-a-second-wrong-value-732-763-771) |
| `BisectorPoint` removed | compile error | [#771](#v200-three-fields-removed-rather-than-given-a-second-wrong-value-732-763-771) |
| `PathParser` removed; `fileExtension`/`trek` had already changed format | compile error | [#499, #784](#v200-pathparser-forwards-to-osdpath-then-is-removed-499-784) |
| `nbEdges`/`nbFaces`/`nbVertices` removed; their values had already been corrected | compile error | [#651, #784](#v200-nbedgesnbfacesnbvertices-forward-to-the-deduplicated-count-then-are-removed-651-784) |
| `continuityOrder` / `surfaceContinuityOrder` are `@available(*, unavailable)` | compile error | [#619](#v200-continuityorder-is-retired-rather-than-reinterpreted-619) |
| `ContinuityAnalysis`'s `isC0`/`isG1`/`isC1`/`isG2`/`isC2` become `Bool?` | compile error | [#495](#v200-junction-analysis-flags-become-optional-495) |
| One meaning for a face index: 0-based, deduplicated, across seven entry points | silent value change | [#541](#v200-one-meaning-for-a-face-index-541) |
| Seven more entry points join the one sub-shape enumeration | silent value change | [#613](#v200-the-last-seven-entry-points-join-the-one-sub-shape-enumeration-613) |
| `wires`/`shells`/`solids` and their counts deduplicate | silent value change | [#502](#v200-the-wiresshellssolids-enumerations-join-the-deduplicated-map-502) |
| An unresolvable sub-shape index refuses the call instead of skipping it | behaviour change, `nil` | [#568](#v200-an-unresolvable-sub-shape-index-refuses-the-call-568) |
| `buildCurves3d`'s default tolerance loosens | silent value change | [#498](#v200-buildcurves3ds-default-tolerance-loosens-498) |
| AAG builds nodes from face occurrences | silent value change | [#642](#v200-aag-builds-nodes-from-face-occurrences-642) |
| AAG adjacency and convexity are scoped to one solid | silent value change | [#699](#v200-aag-adjacency-and-convexity-are-scoped-to-one-solid-699) |
| `chamfer2D` refuses a repeated edge pair instead of crashing | behaviour change, `nil` | [#705](#v200-chamfer2d-refuses-a-repeated-edge-pair-instead-of-crashing-705) |

Each row has its own section below with the measurement and the migration. Additive changes are not
listed here; they are in [`CHANGELOG.md`](CHANGELOG.md).

##### One thing assembly changed about the record

**Two entries below were softened inside the branch and then hardened again by #784.** #499
(`PathParser`) and #651 (`nbEdges`/`nbFaces`/`nbVertices`) were each recorded as a *deprecation*:
both spellings compiled, the call site got a warning naming the change, and `renamed:` pointed at
the replacement. #798 then removed every `@available(*, deprecated)` symbol in the package, those
among them. **As released they are compile errors, and no released version ever contained the
warning.**

This is exactly what [`semver-at-release.md`](../okf/policies/semver-at-release.md) predicts and why
the assessment is made here rather than per PR: a PR cannot see the release it lands in, and neither
of those two PRs was wrong at the time. Their reasoning is kept in place, with a supersession note,
rather than rewritten to match the outcome.

##### v2.0.0: 51 deprecated declarations removed (#784)

Every `@available(*, deprecated)` symbol in `Sources/OCCTSwift` was adjudicated and removed: 51
public declarations, covering 61 deprecated symbols once typealiases and an enum case that were not
independently counted are included, plus one internal bridge function with no Swift-visible surface.

Each carried a `renamed:` or a message with its migration, so a consumer on an older release sees a
compile error naming the replacement rather than a silent behaviour change. The migration table is
in [`CHANGELOG.md`](CHANGELOG.md#61-deprecated-symbols-plus-one-bridge-deprecation-adjudicated-and-removed-784).

Verified as shipped: `grep -r '@available(\*, deprecated' Sources/OCCTSwift` matches nothing. The
four `@available(*, unavailable)` markers that remain are #619's, and they are deliberate: they turn
a retired spelling into an error carrying its migration rather than an unresolved-symbol message.

##### v2.0.0: three fields removed rather than given a second wrong value (#732, #763, #771)

Three public declarations were removed outright rather than repaired, because in each case there was
no correct value to give them:

| Removed | Was | Why not repaired |
|---|---|---|
| `VinertGKResult.absoluteError` | always `0.0`, never computed | A plausible replacement (`errorReached * mass`) reproduces it in the common case and returns the wrong number in OCCT's own near-zero-mass branch. `errorReached` stays, and now carries a real value instead of `0.0` |
| `ShapeAnalysisResult.selfIntersectionCount` | always `0`, never computed | There is no value to migrate to. Use `isSelfIntersecting(timeout:)` for a real check, or delete the read. `analyze(tolerance:selfIntersectionTimeout:)` adds the check opt-in (#772) |
| `BisectorPoint` | a public struct with no public initializer and no in-package factory | No consumer could hold or construct one. Use `bisectorIntersections(a:b:c:d:)` / `BisectorIntersection` |

All three are compile errors for any source naming them. This is the "silent zero" class this
codebase tracks under #605/#609/#522/#726: a value returned as a measurement that was never
measured. Removing it is preferred to inventing a replacement, which is [#726](https://github.com/SecondMouseAU/OCCTSwift/issues/726)'s
whole finding.

#### v2.0.0: junction-analysis flags become optional (#495)

**One source break, taken under the same terms as v1.17.0 above and recorded here before the tag is cut:**

| Break | Issue | What a caller does |
|---|---|---|
| `Curve3D.ContinuityAnalysis` / `Surface.ContinuityAnalysis` expose `isC0`/`isG1`/`isC1`/`isG2`/`isC2` as `Bool?`, not `Bool` | #495 | Compare explicitly (`if a.isG1 == true`), or use `holds(_:)`. Then check the *order*: the value was only ever meaningful for the classes that order measured, and `nil` is now how the API says so |

It is a compile error at every call site, never silent. The exception was taken because:

- It cannot be shimmed. Swift does not overload a property on its type, so the old `Bool` spelling cannot coexist with the new one under the same name, the alternative was leaving five public properties that report `true` for a class nothing measured (a sharp 90° corner reported `isC2 == true`), which is a silent wrong answer, exactly what a SemVer promise is not meant to protect.
- The compile error is the migration prompt. A caller reading `isG1` at the default `.c2` order was reading an uninitialised member; being made to write `== true` is the moment they find out the order has to ask for G1.
- The major version stays reserved for OCCT 9.0.
- Named in [`CHANGELOG.md`](CHANGELOG.md) with before/after code, and to be named in the release notes.

Also in #495, and *not* breaking: `continuityWith`'s `order:` parameter and `Shape.continuityOfFaces` both changed type, and both kept a deprecated overload with the old signature.

#### v2.0.0: `PathParser` forwards to `OSDPath`, then is removed (#499, #784)

> **Superseded at assembly.** The reasoning below describes the state this change shipped in
> *within the branch*: a deprecation, a warning at each call site, and both spellings still
> compiling. **#784/#798 then removed every `@available(*, deprecated)` symbol in the package,
> `PathParser` among them.** As released, this is a compile error, not a warning, and the migration
> is to `OSDPath` directly rather than to a forwarder. The two format changes below are still the
> substance of what a caller must adjust; only the prompt changed, from a warning naming the format
> to an error naming the type. Kept rather than rewritten because the reasoning is the record of why
> the softer option was chosen at the time, and #798 unmade the premise rather than the argument.

**Two behaviour changes, and at the time these were *not* compile errors.** Recorded before the tag was cut:

| Break | Issue | What a caller does |
|---|---|---|
| `PathParser.fileExtension(_:)` returns `".step"`, not `"step"` | #499 | Drop the caller's own dot, or strip the leading `.` |
| `PathParser.trek(_:)` returns `"/home/user/"`, not `"/home/user"` | #499 | Nothing, if the result is joined with a separator; otherwise trim the trailing `/` |

Both spellings still compile and still return a value; the deprecation attribute on each method raises a warning at every call site naming the exact format change, and `renamed:` points at the `OSDPath` method that now does the work. The exception was taken because:

- The disagreement *is* the bug. `PathParser.fileExtension` and `OSDPath.fileExtension` answered the same question in two formats, each pinned by its own test, neither compared to the other. Keeping both formats (by having `PathParser` strip what `OSDPath` returns) would have deduplicated the implementation while preserving the divergence the issue was filed about.
- The same forwarding fixes four cases where `TDocStd_PathParser` was wrong rather than differently formatted: an extension-less path parsed to an empty name *and* empty directory, a dotfile inside a directory returned `nil` from every accessor, a dot in a directory name was read as the file's extension, and non-ASCII paths came back mangled. Those four are ordinary PATCH-class fixes ("a method that returned `nil` when it shouldn't"); only the two formats above are a break.
- A warning, not an error, is the weaker prompt, stated plainly here rather than claimed otherwise. It is what the API allows: Swift cannot overload on return *value*, only on type, so there is no spelling in which the old format survives alongside the new one.
- Named in [`CHANGELOG.md`](CHANGELOG.md) with before/after code, and to be named in the release notes.

#### v2.0.0: one meaning for a face index (#541)

**Six silent behaviour changes, none a compile error.** Every one moves an index toward the single contract now stated on `Shape.faceCount`: a sub-shape index into a shape is a 0-based position in the enumeration `faces()` / `faceCount` / `face(at:)` all read. Recorded here before the tag is cut:

| Break | What a caller does |
|---|---|
| `Shape.faces()` returns one entry per *distinct* face, not per occurrence | Nothing on any shape that shares no face. On one that does, the result of a split, an imprint, a compound of a shape with itself, the array is shorter and the surplus `Face.index` values are gone. They named faces `face(at:)` could not address, and past the duplicate they named the *wrong* face |
| `adjacentFaces(forEdge:)` / `adjacentEdges(forVertex:)` return 0-based indices | Drop the caller's own `- 1`. A caller who never subtracted was reading the neighbouring sub-shape |
| `splitByWireOnFace(_:faceIndex:)` takes 0-based, so its domain is `0..<faceCount` not `1...faceCount` | Subtract 1 from a hand-written index |
| `buildWires(faceIndex:)` takes 0-based; the "every edge" sentinel is any negative value, was `0` | Nothing if the default is used, it changed from `0` to `-1` and still means every edge. A caller passing `0` explicitly now gets face 0's edges |
| `offsetPerFace(defaultOffset:faceOffsets:)` keys are 0-based, and an out-of-range key fails the call instead of being skipped | Subtract 1 from hand-written keys. A call that silently ignored a bad key now returns `nil` |
| `EvolvingFilletEdge.edgeIndex` is 0-based; `Selector.PickResult.subShapeIndex` is 0-based with `-1`, not `0`, for the whole shape; `meshTriangleAdjacency`/`meshNodeTriangle`/`meshNodeTriangleCount` take a 0-based `faceIndex` (their triangle and node indices stay `Poly_Triangulation`-native 1-based, as do the triangle indices they return) | Subtract 1 from hand-written indices; compare `subShapeIndex` against `-1` rather than `0` |

The exception was taken because:

- **The disagreement is the bug, and it was not only cosmetic.** Measured on the pinned kernel (`Scripts/repro/541-face-index-contract/`): one `BRepAlgoAPI_Splitter` run cutting a box with a plane leaves 12 face occurrences over 11 distinct faces, and because the duplicate is not last, `faces()` and `face(at:)` named **different faces** from index 10 onwards. A caller selecting a face from `faces()` and passing it to `drafted(faces:)`, `shelled(openFaces:)` or `withoutFeatures(faces:)`, all map-backed, operated on a face it had not selected, with no error. Preserving any of the old conventions would have preserved that.
- **There is no spelling in which both survive.** These are index *values*, not types or names, so Swift cannot overload on them and a deprecation attribute has nothing to attach to. The alternative to changing them is documenting that five different meanings of "face index" coexist and leaving callers to track which is which per method.
- **On every shape that shares no sub-shape, nothing moves.** The probe checks the enumeration order face-by-face rather than by count across ten such fixtures: identical at every index. The `faces()` change is invisible to a caller whose shapes are primitives, booleans, sewn sheets or compsolids.
- Named in [`CHANGELOG.md`](CHANGELOG.md) with the measurement, and to be named in the release notes.

#### v2.0.0: an unresolvable sub-shape index refuses the call (#568)

**Five silent behaviour changes, none a compile error.** A sub-shape index naming nothing now rejects the whole request, finishing the sweep #520 began for the fillet family and #541 for `offsetPerFace`:

| Break | What a caller does |
|---|---|
| `drafted(faces:direction:angle:neutralPlane:)` returns `nil` when a `Face.index` names no face of the receiver | Pass only faces taken from this shape, or filter against `faces().count`. A call that drafted the faces that resolved now returns `nil` |
| `shelled(thickness:openFaces:)` likewise | Same. A call that opened fewer faces than asked for now returns `nil` |
| `chamferedWithFullHistory(distance:edges:)` returns `nil` on an edge index outside `0..<edges().count` | Same as `filletedWithFullHistory`, which already behaved this way after #520 |
| `fillet2D(vertexIndices:radii:)` returns `nil` on a vertex index the first face does not have | Filter against that face's `vertices().count` |
| `chamfer2D(edgePairs:distances:)` returns `nil` when *either* half of a pair is out of range | Filter against that face's `edgeCount` |

The exception was taken because:

- **The old answer was unobservable.** Measured on the pinned kernel (`Scripts/repro/568-index-skip-idiom/`), every builder behind these five reports an ordinary success for a batch it was never told was short: `IsDone`, non-null, `BRepCheck_Analyzer`-valid. A partial chamfer of a 20mm box measures 7922.666667 against the complete 7885.333333, and nothing but re-measuring the geometry distinguishes them.
- **One of the five did not honour any of the request.** `BRepOffsetAPI_DraftAngle` handed no faces at all still reports `IsDone()` and returns the input unchanged, so `drafted(faces:)` with a list of foreign faces succeeded and drafted nothing.
- **There is no spelling in which both survive.** As with #541, this is a *value* contract, not a type or a name: Swift cannot overload on it and a deprecation attribute has nothing to attach to. A caller who wants the old best-effort behaviour can filter its own indices, which is the same work done deliberately instead of silently.
- **A request naming only valid indices is unaffected**, which is pinned by a positive-control test per entry point.
- Named in [`CHANGELOG.md`](CHANGELOG.md) with the measurements, and to be named in the release notes.

#### v2.0.0: the last seven entry points join the one sub-shape enumeration (#613)

**Eight silent behaviour changes, none a compile error.** #541 put sub-shape indexing on the deduplicated `TopExp::MapShapes` enumeration and #568 settled what an unresolvable index does; seven entry points were left counting `TopExp_Explorer` *occurrences*. A plain 10 mm box has **24 edge occurrences over 12 edges** and **48 vertex occurrences over 8 vertices**, so each of these answered for indices `edge(at:)` refuses, and named a different sub-shape past the first repeat:

| Break | What a caller does |
|---|---|
| `edgeConcavities(angle:)` labels are realigned onto `edges()` | Nothing to change, but the answers move. Measured on an L-bracket: the one concave edge (index 27) was labelled convex and `concaveEdges()` returned `[]`. It now returns `[27]`. A caller who had worked around the old labels by hand should drop the workaround |
| `edgeConcavityCount(_:angle:)` counts edges, not occurrences | Expect roughly half the previous number. A 12-edge box reported **24** convex edges and now reports 12. A caller comparing it against `edgeCount` was always failing |
| `edgeEdgeExtrema(edgeIndex1:other:edgeIndex2:)` indexes `edges()` | Nothing on indices `0..<edgeCount` up to the first repeat; past it the answer now describes the edge the caller named. Indices `edgeCount..<24` return `nil` instead of an answer about some other edge |
| `checkEdge(at:)`, `checkWire(at:)`, `checkShell(at:)`, `checkVertex(at:)` | Same domain as `edge(at:)` / `subShapeCount(ofType:)` now. `checkEdge(at: 12)` on a box reported a valid edge and now reports invalid, matching `isSubShapeValid(type:at:)`, which has been map-backed since #541 |
| `splitEdge(at:parameter:)` splits the edge `edges()` names | Indices `0..<9` on a box are unchanged; 9, 10 and 11 now split the edge asked for rather than a different one, and 12…23 return `nil` |
| `edgesInFace(at:)` and `commonEdges(with:)` return a real `Edge.index` | The `index` on every returned `Edge` changes value. It was the position in the result array, so it addressed a different edge, or none. `edgesInFace(at: 3)` on a box handed back 0, 1, 2, 3 for edges whose indices are 2, 6, 10 and 11, so all four named a different edge. A caller that used the old value as an array subscript into its *own* parallel array must switch to enumerating the result |
| `biTgteBlend(edgeIndices:radius:tolerance:nubs:)` indexes `edges()`, and refuses an unresolvable index | Both a #541-class and a #568-class change in one site. Measured on an L-bracket: no index blended the concave edge at all, and index 27 now does. An index naming no edge used to be dropped and the rest blended; the batch is refused (`nil`) now |
| `Mesh.Triangle.faceIndex` is an index into `faces()` | Nothing on a shape that shares no face. On one that does, the value changes: on a two-solid split compound the indices ran 0…11 over an 11-face shape, and both sides of the shared wall now carry the one index that names it |

The exception was taken because:

- **Every one of them is paired with a consumer on the other enumeration**, which is what makes the disagreement a wrong answer rather than a second convention. The sharpest case is `OCCTBRepExtremaExtCC`, which sits in the same file as `ExtPC`, `ExtCF` and `ClassifyPoint2D`, all converted by #541, so `edgeIndex` meant one thing in one function and another in its neighbour. `checkEdge(at:)` disagreed with `isSubShapeValid(type: .edge, at:)`, and `splitEdge(at:)` with `splitFace(at:with:)` driving the same `LocOpe_SplitShape`.
- **The end-to-end failure is the one the API's own documentation recommends.** `Shape.filleted(edges:radius:)`'s doc snippet is `bracket.filleted(edges: bracket.concaveEdges(), radius: 3)`. With the concavity labels desynchronised `concaveEdges()` returned `[]`, so the snippet filleted an empty list and returned **`nil`**, measured, not inferred. It reported *failure*, not success; the harm is that a `nil` from a fillet is indistinguishable from an ordinary fillet failure, so nothing pointed at the selection as the cause. It now returns a shape (28034.3 mm³ against the bracket's 28000.0).
- **There is no spelling in which both survive**, for the same reason as #541 and #568: these are index *values*, so Swift cannot overload on them and a deprecation attribute has nothing to attach to.
- **On every shape that shares no sub-shape, nothing moves** for the face-indexed and mesh entry points. The edge- and vertex-indexed ones do move on ordinary solids, because every edge of every solid is shared between two faces, that is exactly the gap #613 closes, and it is why these are recorded rather than treated as internal.
- **One site was deliberately NOT converted.** `OCCTPolyMergeNodes` walks face occurrences to set per-face triangle winding; deduplicating it would drop a shared wall's second side. It is unchanged, documented as such, and pinned by a test that fails if a later sweep converts it.
- **This did not finish the idiom on its own.** `Shape.nbEdges` / `nbVertices` / `nbFaces` still returned per-occurrence counts (**24** and **48** on a box against `edgeCount` 12 and `vertexCount` 8) and were filed as **#651**. That gap is closed below.
- Named in [`CHANGELOG.md`](CHANGELOG.md) with the measurements, and to be named in the release notes.

#### v2.0.0: `nbEdges`/`nbFaces`/`nbVertices` forward to the deduplicated count, then are removed (#651, #784)

> **Superseded at assembly.** As with #499 above, this shipped inside the branch as a deprecation
> with a `renamed:` forwarder, and **#784/#798 then removed all three symbols outright**. As
> released, `Shape.nbEdges`/`nbFaces`/`nbVertices` do not exist: a caller naming one gets a compile
> error pointing at `edgeCount`/`faceCount`/`vertexCount`, and never observes the corrected value
> through the old spelling at all. The whole "the exception was taken over `unavailable` because the
> risk is lower" argument below is therefore about a state no released version contains. It is kept
> because it records why the value was repointed rather than the name left in place, which is still
> the decision that shaped the replacement API.

**One silent behaviour change, not a compile error, layered on a deprecation.** `Shape.nbEdges`,
`Shape.nbFaces` and `Shape.nbVertices` counted bare `TopExp_Explorer` occurrences, exactly the gap
#613 closed for its seven entry points, but these three name no index and drive no consumer: each is
a pure duplicate of `edgeCount`/`faceCount`/`vertexCount`, confirmed by the Cluster A census
(`Scripts/repro/cluster-a-subshape-enumeration/`) across every fixture it measured. This project's
own reference docs already documented the deduplicated answer for all three (`box.nbEdges // 12`,
`box.nbVertices // 8`), so the contract and the implementation disagreed from the day these shipped:

| Break | What a caller does |
|---|---|
| `Shape.nbEdges` returns `edgeCount`'s value, not a `TopExp_Explorer` occurrence count | A box now reports 12, not 24. Deprecated, `renamed: "edgeCount"` |
| `Shape.nbFaces` returns `faceCount`'s value | Nothing on a shape that shares no face (a plain box agreed already, 6 either way). On a shape with a shared face, 11 instead of 12. Deprecated, `renamed: "faceCount"` |
| `Shape.nbVertices` returns `vertexCount`'s value | A box now reports 8, not 48. Deprecated, `renamed: "vertexCount"` |

The decision was to retire the duplicate spelling rather than repoint its implementation and leave
both names standing, following the precedent #536 set for `removeFeatures(faces:)`/`defeature(faces:)`
(two public names driving one operation, the newer one deprecated with a forwarding body) rather than
#541/#568/#613's own precedent (repoint the value in place, because those sites address an index with
no existing correctly-named sibling to forward to). The alternative considered and rejected:

- **Repointing `nbEdges`/`nbFaces`/`nbVertices` in place, keeping both names.** This was rejected
  because, unlike #613's seven sites, there is nothing left to distinguish the two names once the
  value agrees: no index, no orientation, no consumer that reads one and not the other. Two API
  entry points answering the identical question forever is the exact duplication #490/#491/#492 and
  #536 diagnosed and fixed elsewhere in this codebase; leaving it here after having just fixed the
  value would recreate the pattern this SemVer document's own #536 entry retired.
- **The exception was taken (over `unavailable`, #619's approach) because the risk is lower.**
  #619 forced a compile error because a silently reinterpreted ordinal fed a comparison
  (`continuityOrder >= 2`) that would silently take the wrong geometric branch. A raw count has no
  such branch to mislead: a caller comparing it to `edgeCount` was already failing before this
  change (the two never agreed), and a caller using it as a scale factor gets a smaller, still
  plausible number, the same shape of change #613 already recorded above as a warning rather than a
  break.
- **There is a name to forward to**, unlike #613's index values, so `@available(*, deprecated,
  renamed:)` has somewhere to point: matching #499's `PathParser` precedent (deprecated, and the
  value changes on the way) rather than #541/#568/#613's (no spelling survives).
- The now-orphaned bridge functions `OCCTShapeNbEdges`/`OCCTShapeNbFaces`/`OCCTShapeNbVertices` are
  deleted rather than kept, following #506's precedent for an orphan with no remaining Swift call
  site (`OCCTBridge` is a target, not a product, so there is no external ABI to hold stable).
- Named in [`CHANGELOG.md`](CHANGELOG.md) with the measurements, and to be named in the release notes.

#### v2.0.0: `continuityOrder` is retired rather than reinterpreted (#619)

**Three compile errors, deliberately, this exception is taken to *convert* a silent behaviour change into a break.** Recorded here before the tag is cut:

| Break | What a caller does |
|---|---|
| `Curve3D.continuityOrder` is `@available(*, unavailable)` | Replace with `continuityClass.satisfies(_:)` for a floor, `continuityClass == .cN` for the analytic fast path, or `continuity` for a raw ordinal, re-checking the constant compared against |
| `Curve2D.continuityOrder` likewise | Same |
| `Surface.surfaceContinuityOrder` likewise | Same |

The values these three reported already changed, in #485, from a hand-invented `C0=0, C1=1, C2=2, C3=3, CN=99, G1=-2, G2=-3` to the real `GeomAbs_Shape` ordinal `C0=0, G1=1, C1=2, G2=3, C2=4, C3=5, CN=6`. That change was correct and is not reverted. The exception was taken because:

- **A warning was not enough, because a warning does not stop compilation.** #485 shipped the encoding change with a deprecation attribute carrying the exact before/after in its `message:`, and `if curve.continuityOrder >= 2 { useAsC2Spline() }` still built and still ran. `2` went from meaning C2 to meaning C1, so a merely tangent-continuous curve reached a path that assumes curvature continuity, a wrong geometric answer, produced silently, in a build that succeeded. Symmetrically `continuityOrder == 99`, the analytic-geometry fast path, became unreachable: dead code rather than a wrong answer. Neither outcome is one a warning prevents.
- **There is no spelling in which both survive.** As with #541 and #568 this is a *value* contract, and Swift cannot overload on return value. But unlike those two, a name is available to attach a diagnostic to, so the break can be made loud instead of silent, which is the whole point of taking it.
- **Both replacements already exist and neither is new API.** `continuity` (raw ordinal, unchanged in value since before the refactor) and `continuityClass` (named cases, `Comparable`, with `satisfies(_:)`) both predate this change. Nothing was added; the operation count drops by 3, which is `Scripts/count-operations.py` correctly declining to count a retired spelling as a wrapped operation.
- **`unavailable` rather than deletion**, following `EvolvingFilletEdge.init(edgeIndex:)` (#520): deleting gives `value of type 'Curve3D' has no member 'continuityOrder'`, which says nothing about the encoding. The retained declaration puts the whole migration in the compiler's own error text.
- Named in [`CHANGELOG.md`](CHANGELOG.md) with the before/after table, and to be named in the release notes.

#### v2.0.0: the `wires`/`shells`/`solids` enumerations join the deduplicated map (#502)

**Six silent behaviour changes, none a compile error.** Recorded here on the #619 sweep. #541 recorded the *face* half of the explorer→`TopExp::MapShapes` conversion and #613 the last seven entry points; these six were converted by #502 and documented only in their own `///` comments, never in this file. The criterion for recording is the one this document already applies: a change a consumer can absorb without a diagnostic belongs in the table a consumer reads before upgrading blindly.

| Break | What a caller does |
|---|---|
| `Shape.solids` / `solidCount` count *distinct* solids, not occurrences | Nothing on a shape that shares no sub-shape. On one that does, the count is lower and the array shorter, `Shape.compound([box, box]).solidCount` is `1`, and was `2` |
| `Shape.shells` / `shellCount` likewise | A shell reused by two solids (what `solidFromShells` produces when handed the same shell twice) is now one shell |
| `Shape.wires` / `wireCount` likewise | A wire used to build two faces counts once, being one wire seen from two parents |

On `origin/main` each of these called its own explorer-backed bridge function (`OCCTShapeGetSolidCount` and siblings, a `TopExp_Explorer` occurrence walk); each is now a named spelling of `subShapeCount(ofType:)` / `subShapes(ofType:)`, which read `TopExp::MapShapes`. `MapShapes` keys on `TopoDS_Shape::IsSame`, which ignores orientation, so duplicate occurrences collapse and the surviving entry carries the first occurrence's orientation.

The exception was taken because:

- **The disagreement is the bug.** These six and `subShapeCount(ofType:)` answered the same question about the same shape with different numbers, neither cross-checked against the other. That is the #502 finding, and it is the same defect class as #541's face indices.
- **There is no spelling in which both survive.** As with #541 and #568 these are *values*, so Swift cannot overload on them and a deprecation attribute has nothing to attach to.
- **On every shape that shares no sub-shape, nothing moves**: primitives, booleans, sewn sheets and compsolids are unaffected.
- Documented in each property's `///` comment; recorded here so the guarantee paragraph above is complete.

#### v2.0.0: `buildCurves3d`'s default tolerance loosens (#498)

**One silent behaviour change, not a compile error.** Recorded here on the #619 sweep, which asked of every "a value changed under an unchanged signature" site whether the change was decided or merely happened:

| Break | What a caller does |
|---|---|
| `Shape.buildCurves3d(tolerance:)`'s default moves from `1e-7` to `1e-5`, a 100× loosening | Nothing, unless the tighter curve was being relied on, then pass `tolerance: 1e-7` explicitly. The value is also written onto the rebuilt edge as its tolerance, so a caller who cared about edge tolerance downstream should re-check it |

**Decision: keep `1e-5`.** The alternatives considered were reverting to `1e-7`, and removing the default outright so every caller must choose (the response #541 took for `defeature(faces:tolerance:)`). Both were rejected:

- **`1e-5` is OCCT's own default, and `1e-7` was OCCTSwift's invention.** `BRepLib::BuildCurves3d(const TopoDS_Shape&)` is literally `return BRepLib::BuildCurves3d(S, 1.0e-5);` (`BRepLib.cxx:463`), and `BRepLib::BuildCurve3d`'s header declares `Tolerance = 1.0e-5`. Reverting would restore a number no upstream API asks for.
- **The old default over-claimed.** OCCT writes this tolerance onto the edge as a floor rather than the deviation actually achieved, so `1e-7` had every rebuilt edge asserting a tightness the approximation may not hold on hard geometry. Measured on a helix, `1e-5` deviates 2.6e-6 and `1e-7` deviates 9.0e-8, the tighter fit is real, but it costs a pole or two and it is a claim the caller should make deliberately.
- **Removing the default is disproportionate here.** Unlike the index rebases of #541/#568, the two values do not mean *different things*, both are tolerances, in the same units, ordered the obvious way. A caller reading `1e-5` is not misled about what it is; a caller reading a 0-based index as 1-based is. The break is a precision change, not a semantic one, so a recorded decision plus the doc note is the proportionate response.
- Named in [`CHANGELOG.md`](CHANGELOG.md) with the measurement, and to be named in the release notes.

#### v2.0.0: AAG builds nodes from face occurrences (#642)

**One silent behaviour change, not a compile error.** Shares its root mechanism with #614 and the
Cluster A census (#664): a value derived from a face's normal loses information across `faces()`'s
dedup collapse, here `AAG`'s node set rather than `horizontalFaces()`/`upwardFaces()`. Recorded here
before the tag is cut:

| Break | What a caller does |
|---|---|
| `Shape.buildAAG().nodes` and `Shape.detectPocketsAAG()` can return more entries on a shape with a face shared between two solids in a compound | Nothing on a shape that shares no face, which includes every single-solid shape. On one that does, `nodes.count` matches `orientedFaces().count` rather than `faces().count`, and `detectPocketsAAG()` can report an additional pocket for the shared face's other side. A caller indexing `AAGNode.faceIndex` against `Shape.faces()` should index `Shape.orientedFaces()` instead, or read the new `AAGNode.distinctFaceIndex` field to recover the old, distinct-face identity |
| `PocketFeature.floorFaceIndex`, `PocketFeature.wallFaceIndices` and `AAG.detectHoles()`'s `faceIndex` now index `orientedFaces()` too | These are built from node array positions, so they inherited the change without their own code edit, which is why they are called out separately. `detectPocketsAAG()` returns `PocketFeature`, so this is the output type of the API the headline break is about: a caller doing `shape.faces()[pocket.floorFaceIndex]` on a shared-face compound gets the wrong face or an out-of-range index, silently. Use `shape.orientedFaces()[...]`, or `aag.nodes[pocket.floorFaceIndex].distinctFaceIndex` for the old identity |

Before this fix, `AAG.buildGraph()` read `Shape.faces()`, the deduplicated enumeration that keeps
only the first orientation a shared face is reached in. `AAGNode.isHorizontal`/`isUpward`/
`isDownward`/`isVertical`/`zLevel` are all derived from that node's normal, so which orientation
survived the collapse silently decided the answer: the same compound, compounded in the opposite
member order, produced a different node set and a different `detectPocketsAAG()` result for
identical geometry. Measured on an origin-centred 10mm box cut through z=4 and recompounded in both
member orders: `detectPocketsAAG().count` was 2 in one order and 1 in the other, for the same shape.

The exception was taken because:

- **The disagreement is the bug, and it produced a different answer for identical geometry
  depending only on argument order to `Shape.compound(_:)`.** That is a correctness defect, not a
  second convention to document alongside the first.
- **There is no spelling in which both survive.** As with #502 and #613, `AAG`'s node identity is a
  design choice about what a node *means*, not a value that can be deprecated in place: a node
  built from `faces()` and one built from `orientedFaces()` disagree about how many nodes a shared
  face contributes at all, which no overload or default parameter can paper over.
- **On every shape that shares no face, nothing moves.** Every single-solid shape, and every
  compound whose members share nothing, produces the identical node set before and after, since
  `orientedFaces()` is documented to equal `faces()` exactly whenever nothing is shared.
- **`AAGNode.distinctFaceIndex` is new, additive API** that gives a caller who needs the old,
  one-node-per-distinct-face view a way back to it, without reintroducing the order-dependence.
- Named in [`CHANGELOG.md`](CHANGELOG.md) with the measurement, and to be named in the release
  notes.

#### v2.0.0: AAG adjacency and convexity are scoped to one solid (#699)

**One further silent behaviour change on the same public APIs #642 already named, not a compile
error.** Found measuring #642's own fix: `AAG.buildGraph()`'s pairwise adjacency check had no
concept of solid membership, so two face occurrences from *different* solids in a compound that
happened to share a B-Rep edge were reported adjacent, and the convexity of that shared edge was
computed with no reference to which solid was asking. Recorded here before the tag is cut:

| Break | What a caller does |
|---|---|
| `Shape.buildAAG().edges`, `AAG.neighbors(of:)`, `AAG.concaveNeighbors(of:)` and `AAG.convexNeighbors(of:)` no longer report a cross-solid pair as adjacent | Nothing on a shape with zero or one solid, which includes every single-solid shape. On a multi-solid compound, a caller relying on a cross-solid adjacency edge (there is no documented use for one: every consumer wants same-solid adjacency) sees fewer edges and fewer neighbors |
| `Shape.detectPocketsAAG()` can return a different count on a multi-solid compound, in **both** directions from before this fix: a spurious cross-solid pocket disappears, or two orders that used to disagree now agree at a value neither order reported before | Nothing on a single-solid shape. On a multi-solid compound, re-measure rather than assume the pre-#699 count: #642's own horizontal-cut fixture moved from `2` (agreeing across order) to `1` (agreeing across order, at a lower count), because one of the two pockets `2` counted was itself built from the cross-solid mechanism #699 removes |

Before this fix, `AAG.buildGraph()`'s pairwise loop tested every pair of face occurrences with
`OCCTFacesAreAdjacent`/`OCCTEdgeGetConvexity`, neither of which has any notion of solid membership:
both compare two `TopoDS_Face` values purely on their own edge geometry. On a vertical two-solid
split, the shared wall borders two half-faces of the box's original top face that also border each
other along the cut line, so one edge is common to three face occurrences; the pairwise loop
compared all three regardless of which solid each belonged to. Measured on a plain 10mm box split
by an X-normal plane through x=4: `detectPocketsAAG().count` was `1` in one compound member order
and `2` in the other, for identical geometry: the same class of order-dependence #642 fixed, from
a different mechanism, on a fixture #642's own does not exercise (its shared wall's normal is
horizontal-axis, never reaching `isHorizontal()`/`isUpward()`).

The exception was taken because:

- **The disagreement is the bug, and it produced a different answer for identical geometry
  depending only on argument order to `Shape.compound(_:)`**, the same standard #642's own
  exception was taken under, for a different mechanism.
- **There is no spelling in which both survive.** A graph edge either represents same-solid
  adjacency or it doesn't; there is no default parameter or overload that lets a caller opt into
  the old, solid-blind comparison, and no consumer of this library was found wanting one (an audit
  of `OCCTFacesAreAdjacent`/`OCCTEdgeGetConvexity` found exactly one Swift call site each, both
  inside `AAG.buildGraph()`, so no other caller could be relying on the unscoped behavior).
- **On every shape with zero or one solid, nothing moves.** `AAG.buildGraph()` falls back to the
  pre-#699 unrestricted comparison whenever there is no cross-solid pair to restrict, so a single
  solid's own graph, and every test built on one, is byte-for-byte unaffected.
- **This is a correction to #642's own recorded exception, not a new consumer-visible surface.**
  `Shape.detectPocketsAAG()` and `Shape.buildAAG()` are the identical two APIs #642 already listed;
  #699 changes what they return further rather than opening a second name for the same contract.
- Named in [`CHANGELOG.md`](CHANGELOG.md) with the measurement, and to be named in the release
  notes.

#### v2.0.0: `chamfer2D` refuses a repeated edge pair instead of crashing (#705)

**One behaviour change, not a compile error, and not really a break at all: the old answer was an
uncatchable process crash.** `chamfer2D(edgePairs:distances:)` SIGSEGVs when the same edge pair
appears twice, confirmed in a separate process before this fix (raw exit code 139), because of an
upstream OCCT defect: `BRepFilletAPI_MakeFillet2d::AddChamfer` looks up the pair's shared vertex and
dereferences the edges that lookup returns without checking its status first, and the repeat call's
lookup fails because that vertex was already consumed chamfering the pair the first time. Recorded
here before the tag is cut:

| Break | What a caller does |
|---|---|
| `chamfer2D(edgePairs:distances:)` returns `nil` when the same pair (in either order) appears more than once in `edgePairs` | Nothing on a call with no repeated pair, which includes chamfering every corner of a polygon (adjacent pairs legitimately share one edge, e.g. `(0, 1), (1, 2)`; only the identical pair repeated is refused). A caller building `edgePairs` from a selection or a loop that can produce an exact duplicate now gets `nil` instead of a crash, and should dedupe before calling |

The exception was taken because:

- **This is a crash fix, not a contract redesign.** There was no prior "answer" to disagree with:
  the process went down. `nil` is strictly more information than a SIGSEGV, and every existing
  caller that never produced a duplicate pair is unaffected.
- **It matches the sibling contract already on this builder.** `fillet2D(vertexIndices:radii:)`,
  the other entry point on the same `BRepFilletAPI_MakeFillet2d`, already rejects a duplicated
  vertex index (#568) rather than doing anything with it. `chamfer2D` could not fail the same
  incidental way, since its duplicate crashes inside OCCT before `Build()`/`IsDone()` ever run, so
  an explicit guard was required either way, and reject is the answer already established one call
  away.
- **Reject, not first-wins or last-wins.** #633 is open on the wider fillet/chamfer family's
  duplicate-index direction (fillet is last-wins, chamfer is first-wins, measured by
  `Scripts/repro/cluster-b-fillet-edge-contract/`), and this entry point is deliberately left out
  of that debate: picking a "wins" direction here would still require silently discarding one of
  two distances with no signal to the caller, the same ambiguity #568 already refused to resolve
  by guessing. This is a data point for #633, not an attempt to settle it.
- **Reusing one edge across two different pairs is unaffected**, which is pinned by a positive
  test chamfering every corner of a rectangle (`(0, 1), (1, 2), (2, 3), (3, 0)`, each edge shared
  by two pairs) that must keep succeeding.
- Named in [`CHANGELOG.md`](CHANGELOG.md) with the measurement, and to be named in the release
  notes.

#### v2.0.0: six curvature getters return `Double?` instead of `Double` (#595)

**Six compile errors.** The following curvature getters used to return `Double`, with `0` meaning "undefined" (cusp, degenerate, etc.). They now return `Double?`, where `nil` means undefined and a value means defined. This is a compile error for any caller, the migration is to unwrap or provide a default:

| Break | Issue | What a caller does |
|---|---|---|
| `Curve2D.curvature(at:)` returns `Double?` | #595 | `if let k = curve.curvature(at: t) { … }` or `curve.curvature(at: t) ?? 0` |
| `Curve3D.curvature(at:)` returns `Double?` | #595 | `if let k = curve.curvature(at: t) { … }` or `curve.curvature(at: t) ?? 0` |
| `Curve3D.localCurvature(at:)` returns `Double?` | #595 | `if let k = curve.localCurvature(at: t) { … }` or `curve.localCurvature(at: t) ?? 0` |
| `Surface.gaussianCurvature(atU:v:)` returns `Double?` | #595 | `if let k = surface.gaussianCurvature(atU: u, v: v) { … }` or `surface.gaussianCurvature(atU: u, v: v) ?? 0` |
| `Surface.meanCurvature(atU:v:)` returns `Double?` | #595 | `if let k = surface.meanCurvature(atU: u, v: v) { … }` or `surface.meanCurvature(atU: u, v: v) ?? 0` |
| `Shape.edgeCurvatureLP(at:)` returns `Double?` | #595 | `if let k = shape.edgeCurvatureLP(at: edge) { … }` or `shape.edgeCurvatureLP(at: edge) ?? 0` |

The exception was taken because:

- **This is a correctness fix, not a cosmetic change.** The old API spelled "undefined" as `0`, which is a valid curvature (straight line, flat surface). A caller checking `k == 0` could not distinguish "flat" from "undefined at a cusp", the two are geometrically opposite. Returning `nil` for undefined makes the distinction observable at compile time.
- **There is no spelling in which both survive.** Swift cannot overload on return type alone (`Double` vs `Double?`); a deprecation attribute has nothing to attach to. The break is unavoidable and loud, which is the intended outcome.
- **The default fallback `?? 0` preserves the old numeric behaviour exactly** for callers who want it. A caller who knows their geometry never produces undefined curvature (e.g. circles, ellipses, cylinders) can coalesce `nil` to `0` without semantic change.
- **This completed a family sweep.** #495, #490, #520 and #639 already moved related geometry queries to optionals; #595 was the last batch. The milestone `v2.0.0` on the issue confirms it was intended for this release.
- Named in [`CHANGELOG.md`](CHANGELOG.md) with the before/after table, and to be named in the release notes.

#### Recorded exception: v1.17.0 (2026-07-29)

**v1.17.0 is a minor release that breaks source compatibility in two places.** It is the only exception to the rule above, and it is recorded here rather than left for a consumer to discover at the compiler:

| Break | Issue | What a caller does |
|---|---|---|
| `Surface.drawMesh` / `Surface.evaluateGrid` return `SurfaceGrid`, not `[[SIMD3<Double>]]` | #404 | Index via `at(u:v:)`; check index order when migrating `evaluateGrid`, whose old shape was `[v][u]` |
| `Curve3D.interpolate(points:startTangent:endTangent:)` overload removed | #400 | Nothing, unless the overload was referenced as a value: the three-argument call now resolves to the tolerance-aware sibling with the same `1e-6` default |

Both are compile errors, never silent. The decision was to take the exception rather than spend the major version, because:

- Neither break can be shimmed into an additive change. Swift does not overload on return type alone, so a deprecated `drawMesh` returning the old type is ambiguous at every call site that binds the result. Preserving compatibility would have meant reverting #404 outright and reintroducing the `[u][v]` vs `[v][u]` hazard it removed.
- The major version stays reserved for OCCT 9.0, so the cohort does not have to major together for a two-call-site change in one package.
- Both are named at the top of [`CHANGELOG.md`](CHANGELOG.md)'s v1.17.0 entry with before/after code, and in the GitHub release notes.

This exception does not amend the rule. A breaking change still triggers a major bump by default; taking an exception requires the same treatment given here, which is naming every break with a migration, in the release notes and in this file, before the tag is cut.

#### #639: additive fillet decline reporting, not an exception

**Recorded here per #664's own rule of writing a public-API change down in this file before the
tag, not because this one is a recorded exception.** `filleted(edges:radius:)`,
`filleted(edges:startRadius:endRadius:)` and `filletEvolving(_:)` each gained a `WithReport`
sibling (`filletedWithReport(edges:radius:)`, `filletedWithReport(edges:startRadius:endRadius:)`,
`filletEvolvingWithReport(_:)`) returning a new `Shape.FilletResult`: the edges OCCT declined to
fillet, alongside the shape, for a caller who wants to know (#639).

This does **not** move the recorded-exceptions count above (checked against the current count of
thirteen at the time of this edit, re-verified rather than assumed, since it has drifted before):
no existing method's signature or behaviour changed. `filleted(edges:radius:)` and its two
siblings still return exactly what they always did, for exactly the same inputs; a caller who
never calls the three new methods sees no difference at all. This is the **MINOR**, additive Swift
API, case the quick reference table already names, not the MAJOR-avoided,
compile-error-or-silent-behaviour-change case every entry above it is. It is recorded here anyway,
rather than left to the release's own `CHANGELOG.md` entry, because #664 asks for every public-API
change in this cluster of work to be written down at the same time it lands, and distinguishing
"additive, no exception" from "exception" is itself information a reviewer of this file benefits
from having next to the ones that are.

Two of the issue's own named members (`filletedWithFullHistory(radius:edges:)`,
`FilletBuilder.contour(for:)`) needed no new API at all: both already carry a way to answer the
same question, documented in this PR with a runnable recipe rather than given new bridge code. See
[`CHANGELOG.md`](CHANGELOG.md#the-fillet-family-could-not-report-a-declined-edge-only-skip-it-silently-639)
for the full measurement and the reasoning against converging fillet's SKIP behaviour onto reject.

#### #633: additive blend-duplicate reporting, not an exception

**Recorded here for the same reason #639 immediately above is: a public-API change written down
now, not because this one is a recorded exception.** `blendedEdges(_:)` gained a `WithReport`
sibling, `blendedEdgesWithReport(_:)`, returning the same `Shape.FilletResult` #639 introduced,
now carrying a second field: `overwrittenDuplicateIndices`, the 0-based edge indices whose radius a
later entry in the same request silently overwrote (#633).

This does **not** move the "thirteen recorded exceptions" count above, checked and confirmed
unchanged by this entry, for the same reason #639's did not: no existing method's signature or
behaviour changed. `blendedEdges(_:)` still returns exactly what it always did, for exactly the
same inputs (last-wins, silently, on a duplicated edge index), and a caller who never calls
`blendedEdgesWithReport(_:)` sees no difference at all. This is the **MINOR**, additive Swift API
case the quick reference table already names.

Adding `overwrittenDuplicateIndices` to the existing `FilletResult` struct, rather than a second
result type, follows #639's own recommendation for this issue and the standing lesson #490 already
drew from a family of near-identical continuity mappers: one struct, extended, not a parallel
encoding of the same idea started fresh. It is a purely additive struct change: a `let` property
with a default is not exposed on Swift's synthesized memberwise init (only a `var` with a default
is), so `FilletResult` now carries an explicit `public init` with the new field defaulted to `[]`,
and every existing call site (`filletedWithReport(edges:radius:)`,
`filletedWithReport(edges:startRadius:endRadius:)`, `filletEvolvingWithReport(_:)`) compiles
unchanged and reads an empty array for a field none of the three has a duplicate axis to populate.

**The fillet/chamfer first-wins/last-wins asymmetry itself is unchanged and not addressed here.**
`Scripts/repro/cluster-b-fillet-edge-contract/` measured the wider family as internally consistent
but split in *opposite* directions (fillet last-wins, chamfer first-wins). Converging the two onto
one direction was considered and rejected for the same reason #639 rejected reject-over-skip:
it would change what an existing call returns for every input that currently succeeds, which is a
bigger and more disruptive decision than this issue's own defect (a silent discard with no
signal). See
[`CHANGELOG.md`](CHANGELOG.md#blendededges-reports-which-duplicate-entries-were-overwritten-633)
for the full measurement and the injection matrix proving the new report.

### Second number, `x.Y.0`

A release moves the second number when it holds at least one breaking change. Each such release has
a heading here with its break set: every break, marked as a compile error or a changed answer, with
its migration. The set is assembled at release from the `## SemVer impact` statement of every
merged pull request, per
[`semver-at-release.md`](../okf/policies/semver-at-release.md).

The test for a break is whether it breaks a consumer who takes the update blindly. A fix to an
answer that was plainly wrong (a crash, a nil where a solid was documented, a measurement that was
off) is not a break, though the release notes name it.

#### v4.1.0

**The first release numbered `UPSTREAM.BREAKING.COMPATIBLE`.** The kernel does not move:
`Package.swift` pins `kernel-8.0.2-c2`, as v4.0.1 and v4.0.2 do. The second number moves because
the release holds the breaks below. Change the dependency line to
`.upToNextMinor(from: "4.1.0")` when you take it.

**One compile error.**

| Change | What a consumer sees | Migration |
|---|---|---|
| `DrawingAnnotation` gains the case `.filledPolygon` (#3662) | compile error in a `switch` over `DrawingAnnotation` with no `default` | add a `.filledPolygon` arm |

Two functions gain a defaulted parameter and compile unchanged at every call: `Wire.arc`,
`Curve2D.arcOfCircle` and `Curve2D.arcOfEllipse` take `clockwise:` (#3612), and `Wire.helix` and
`Wire.helixTapered` take `leftHanded:` (#3618). A caller that holds one of them as a function value
of the old type wraps it in a closure.

**The same call returns a different kind of shape.**

| Change | What a consumer sees | Migration |
|---|---|---|
| `Shape.sweep(profile:along:)` sweeps a closed planar profile to a solid, as documented (#3679) | a solid with end caps where an open shell came back, and `nil` for a profile that crosses itself or a solid that would be invalid or flat | for the shell, take the solid's shell, or sweep with `pipeShell(solid: false)` |

**The same call draws a different picture.**

| Change | What a consumer sees | Migration |
|---|---|---|
| `Drawing.frontView` looks from -Y, with +X across the page and +Z up it; `Drawing.sideView` looks from +X with +Y across and +Z up (#3641). They are OCCT's `V3d_TypeOfOrientation_Zup_Front` and `Zup_Right` | different 2D coordinates for the same shape, and the front view shows the opposite side | convert coordinates placed by hand, or keep the old picture with `Drawing.project(shape, direction: SIMD3(0, 1, 0))` for the front and `direction: SIMD3(1, 0, 0)` for the side |
| `Drawing.isometricView` and `fastIsometricView` look from (1, -1, 1) with +Z up the page, OCCT's `Zup_AxoRight` (#3655) | a different view of the same shape | convert coordinates placed by hand and pass `SIMD3(1, -1, 1)` as the view direction |
| `Sheet.standardLayout` places the side view on the side the projection method requires (#3642) | on a third-angle sheet the front and side views change columns | read `front.offset` and `side.offset` and do not assume a column |
| Dimensions are drawn with filled arrowheads, and the datum triangle is filled (#3662) | exported DXF, PDF and SVG gain filled polygons on `DIMENSION`, and a short dimension has its heads outside with tails | none; a consumer that counts or matches entities re-captures |
| The projection symbol's end view matches its cone and has centre lines (#3643) | a new shape and size, and three more lines on `CENTER` from every `Sheet.render` | none |
| `collectFromDrawing` writes each silhouette edge once (#3638) | nothing collected from a `Drawing` is on the `OUTLINE` layer | read `Drawing.outlineEdges` |
| A dimension collected at a scale states the size of the part (#3637) | dimension text on a view collected at a scale other than 1 changes from the paper length to the part length | remove a `label` set to compensate |
| Auto centre marks, centre lines and diameter dimensions need arcs covering more than half a turn (#3640, #3654) | none on fillets, rounds or slot ends, one for a rim split into arcs, and the `auto-dia-N` ids number only the ones kept | add a mark to an arc with `addCentermark` |
| A through hole seen along its axis is annotated once (#3677) | one diameter and one centre mark where there were two on top of each other | none |
| `datumFeature` stands its triangle's base on the feature (#3685) | the triangle is turned round, and the leader runs from the frame's edge to the apex | none |
| PDF and SVG draw the geometry on `TEXT` and on layers outside the fixed list (#3644) | output gains geometry that was staged and not written | none |

**A request that was accepted is now refused.** Each return type already allowed the refusal.

| Change | What a consumer sees | Migration |
|---|---|---|
| Fillet and chamfer entry points refuse a negative, NaN or infinite value, and a constant zero (#3613) | `false` from the builders' add and set calls where they answered `true`; a NaN that OCCT dropped silently now leaves that edge out | check the `Bool` |
| `FilletBuilder.addEdge` refuses an edge OCCT makes no contour of, and `chamferedWithFullHistory` refuses a list holding one (#3617) | `false`, and `nil`, where the request was partly ignored | drop the edges `ChamferBuilder.addEdge` answers `false` for |
| A chamfer measures from the face it is given, or refuses it (#3608) | `false` or `nil` for a face on neither side of the contour, for two entries on one chain asking for different chamfers, and for `setDistAngle` on the other side | pass a face of the edge |
| `RunoutStyle` is honoured (#3623) | `.tapered(turns:)` fades the groove where it filleted by half a pitch, and `.filleted` with a radius the kernel cannot build, or a turn count that is not positive, returns `nil` where it returned the plain thread | pass `.none`, or a smaller radius |
| A multi-start `threadedHole` cuts its starts at the lead (#3622), an external faceted cut with a covered groove is refused (#3621) | `nil` where a thread with a start missing, or a skinned solid, was returned | fall back to a single start |
| An arc too short to build is refused (#3606) | `nil` where a whole circle or ellipse came back for a sliver | none |
| `PDFWriter.write(to:)` and `Exporter.writePDF` throw for a character the fonts cannot show (#3645) | a thrown `PDFError.writeFailed` where garbled text was written; the diameter sign and the GD&T symbols are drawn | restrict text to WinAnsi and those symbols |
| `pipeShell`, `pipeShellMultiSection`, `pipeShellWithLaw` and `helicalSweep` check a solid result (#3680) | `nil` where OCCT reported success for an invalid solid: a cornered spine under `.transformed`, a profile wider than the bend, a spine that leaves free edges | use `.rightCorner` or `.roundCorner`, or `withContact: true` between sections of different size; `solid: false` is unchanged |
| The thread cut path refuses a custom profile with more than one groove per pitch (#3669) | `nil` from `threadedHole`, and from `threadedShaft` on the cut path, where one summed trapezoid was cut | use the direct rod build, or one groove per pitch |
| `Shape.loft`, `ThruSectionsBuilder.build()`, the three `pipeShell` sweeps and `PipeShellBuilder.makeSolid()` refuse a solid that encloses nothing (#3627, #3705, #3700, #3721) | `nil`, or `false` and a `nil` `shape` from the builders, where a flat `Solid` without volume came back: sections all in one plane, a stack that goes out and comes back, or a profile edge-on to the spine. A thin solid and a shell are still built | ask for a shell, or check the result |
| `PipeShellBuilder.makeSolid()` checks the solid with `BRepCheck_Analyzer`, as the `pipeShell` sweeps do (#3721) | `false`, and a `nil` `shape`, where `true` and an invalid solid came back | check the `Bool` |
| `DXFWriter.write(to:)` throws for a text with a character above U+FFFF (#3663) | a thrown `DXFError.writeFailed` where the character was written as UTF-8 | keep text within the Basic Multilingual Plane |

**An answer changes because the old one was wrong.** These are fixes, named here because the value
moves.

| Change | What a consumer sees |
|---|---|
| `threadedHole` cuts the internal basic profile (#3620) | the pitch diameter of an ISO or Unified hole drops by about 0.2 P, to the standard's D2 |
| `threadedHole` cuts buttress and knuckle grooves to the profile's own outline (#3624) | flank angles and rounding of the form, where a symmetric trapezoid was cut |
| The faceted thread cutter shares its chord sag (#3621) | faceted threads reach their nominal diameters |
| `Shape.volume`, `properties`, `centerOfMass` and `volumeInertia` on a solid with a BSpline face of many knot spans (#3625) | a threaded hole's volume moves by up to 2.2%, and a thread solid takes longer to measure |
| The same four on a solid bounded by a many-span BSpline curve, or with an extruded or revolved side over one (#3628) | a prism over a many-lobed outline read 5% to 183% off; it now reads correctly |
| `Exporter.writeSTEP(name:)` writes the name as given (#3650) | the `PRODUCT` is `name`, where it was `name 1`, and a name no longer carries into a later export that gives none |
| `threadedShaft` reads a meshed blank's geometry (#3633) | the same thread whether or not the blank was meshed first |
| `Wire.orderedEdgePoints(at:)` runs a reversed edge's points in traversal order (#3607) | the opposite order for reversed edges; a caller that reversed them itself stops |
| A fault outside OCCT ends the process by its signal (#3584) | exit status 139, 138, 132, 136 or 140 in a shell where it was 1, and a handler the host installed first now runs |
| `FilletBuilder.simulate` returns on a contour with no radius, and `build()` takes a radius set on part of a contour (#3590, #3604) | a result where there was a crash or `nil` |
| The PDF millimetre matrix is 72 / 25.4 (#3646), and PDF text is written as WinAnsi bytes (#3645) | page content 0.0016% larger, and the diameter sign reads correctly |
| `Shape.surfaceArea` on faces over many-span BSpline curves (#3671) | areas that read 6.7% to 88% low now read correctly; a threaded solid's area moves by less than 1e-5 and takes about 0.8 s to measure where it took 0.04 s |
| `DXFWriter` writes R12 that R12 readers load (#3663) | `POLYLINE` with `VERTEX` and `SEQEND` where `LWPOLYLINE` was written, and an ASCII file: `%%d`, `%%p` and `%%c` for the degree, plus-minus and diameter signs, `\U+XXXX` for other characters; a consumer that searched the file for either changes its search |
| Auto dimensions measure a meshed part from its geometry (#3670) | the overall dimensions of a shape that was meshed first change to its true size |
| A faceted thread cut is not bounded by the 120 s boolean limit on its last candidate (#3687) | an external knuckle thread that came back `nil` on a loaded machine is returned |
| A very large `timeout:` is no bound, where it gave up at once (#3648) | a result where `nil` came back for a limit past about 9.2e9 s |
| `AssemblyNode.materialCount` and `materials` report the materials a document holds (#3649) | values where they reported none |

**Additive.** `SketchProfile` and `Sketch.buildExactProfile(in:graph:)` (#3598), and
`addFilledPolygon(_:layer:)` on `DXFWriter`, `PDFWriter`, `SVGWriter` and `DrawingWriter` (#3647),
`boundingBoxOptimal(useShapeTolerance:useTriangulation:)` (#3633) and
`STEPWriterModes.metadata` (#3652), `Shape.selfIntersectionFaults(timeout:)` (#3658) and
`AssemblyNode.setPhysicalMaterial(name:description:density:densityName:densityValueType:)` (#3649).

### Third number, `x.y.Z`

Everything that is not a break:

- **A fix.** A method that returned `nil` when it should not, a constant whose value was wrong, a missing switch case (`NodeKind.product` was missing the raw value 10, this was OCCTSwift v1.0.1), an internal refactor that changes no public behaviour.
- **An additive public API.** A new `Shape.foo()` method, a new static factory, a new type: anything that adds to the surface without removing or changing what is there. Under the earlier numbering this moved the second number.
- **A kernel rebuild on the same OCCT line.** OCCT ships a patch release, or the set of carried patches changes, the xcframework is rebuilt, and the binary URL and checksum in `Package.swift` move. If the rebuild changes what a call returns in a way that breaks a consumer, the release holds a break and moves the second number instead.
- **A dependency floor bump** in `Package.swift`, and documentation-only releases.

The number does not distinguish a release that adds API from one that only fixes. The CHANGELOG
does.

#### v4.0.1

A patch: no public API change. `Package.swift` pins `kernel-8.0.2-c2` where v4.0.0 pinned
`kernel-8.0.2-c1`. It is the same OCCT `V8_0_2`, the same fifty-one carried patches and the same
defined symbols, built so that it does not carry the path of the machine that built it (#3577).

**One effect reaches consumers of earlier versions, and it is not an API change.** Every earlier
kernel and bridge asset was deleted because of that path, so a version that downloads its kernel from
one of them, in any major line, no longer resolves unless SwiftPM already has the file cached. Update
to 4.0.1; from v1.x, v2.x or v3.x that means reading the break sets above first.

#### v4.0.2

A patch: no public API change, and `Package.swift` pins the same kernel as v4.0.1,
`kernel-8.0.2-c2`. The fixes are in the bridge. Calls that crashed now return, and some answers
change because the old ones were wrong:

- `edgesInFace(at:)`, `commonEdges(with:)` (#3594) and `Document.referenceArray(tag:)` (#3582) no
  longer end the process on input they could not handle.
- `FilletBuilder` and `ChamferBuilder` can build again after `reset()` and after changes (#3588).
  Code that relied on a second `build()` returning `nil` gets the solid instead.
- `isDeleted` in fillet and chamfer history (#3575, #3347) changes from `true` to `false` for edges
  and vertices the operation leaves in the result, and from `false` to `true` for an edge a chamfer
  removes without replacement.

The LTS preview `v4.0.1-lts.1` is cut on v4.0.1 and does not carry these fixes.

#### v4.1.1

A third-number release: no break set. `Package.swift` pins `kernel-8.0.2-c3`, a rebuild on OCCT
`V8_0_2` with twenty-eight more carried patches, and every answer it changes replaces a crash, a
refusal or a plainly wrong result. Three merged pull requests state a corrected answer that a
consumer comparing against a stored value may notice:

| Change | What a consumer sees |
|---|---|
| Buttress pitch diameter is d - 0.75 P, per DIN 513 (#3734) | buttress shafts and holes are 0.0123 P larger at the pitch line, and `ThreadProfile.buttress.vertices` moves by up to 0.004 P |
| `FilletBuilder.radius(contour:)` on a contour with no single radius (#3554) | `-1`, the documented refusal, where it returned `0`; test for `< 0`, not `== 0` |
| A thread cut whose volume cannot be read (#3735) | `nil`, where it returned an unverified shape |

One additive API: `ThreadSpec` takes an optional crest clearance (#3653).

No LTS preview is cut on v4.1.0 or v4.1.1: `v4.0.1-lts.1` stays the latest, on the vanilla `kernel-8.0.2`
asset, and carries none of the fixes in v4.0.2, v4.1.0 or v4.1.1.

## Cohort coordination

The OCCTSwift ecosystem is a layered family. Coordination rules:

### Lockstep on the first number

When OCCTSwift moves its first number (next event: the OCCT release line after 8.0), every package in the cohort that links the kernel moves to a release built against it, in coordinated fashion. Pre-1.0 history showed this: ~170 OCCTSwift point releases tracked the OCCT 7.8 → 8.0 RC sequence, and the whole public cohort graduated to v1.0.0 on the same day OCCT GA tagged.

The mechanism: a single tracker issue on OCCTSwift (e.g. [#96](https://github.com/gsdali/OCCTSwift/issues/96) was the v1.0.0 inbound), referenced by per-repo tracker issues, all closed on the cohort cut day.

### Independent otherwise

Between those events each package versions on its own cadence and by its own repository's policy. This page governs OCCTSwift's number. A package that depends on OCCTSwift states the dependency as `.upToNextMinor(from:)`, so that a second-number release of OCCTSwift reaches it only when its floor is moved on purpose.

In practice this means:
- Sibling features (e.g. `PointConverter` in Tools) bump that sibling's minor without touching OCCTSwift's version.
- Bug fixes in one package don't ripple version numbers elsewhere unless those fixes change a public API the dependent reads.

### Floors in `Package.swift` and `ecosystem.md`

When a sibling ships a feature a downstream consumer needs, bump the declared dep floor in `Package.swift` of the consumer **even if SPM would resolve forward automatically under SemVer**. The bumped floor signals intent: "the consumer needs at least this version."

Same for the [compatibility matrix in `ecosystem.md`](ecosystem.md#compatibility-matrix-v100-cohort-may-2026), keep the floors there at the latest patch each consumer should be using. A floor bump is a PATCH-level change in the consuming package (it doesn't change *its* public API). Moving a floor across a second number of OCCTSwift is done after reading that release's break set.

## Examples

Drawn from the v1.0 cohort's actual history, and numbered by the earlier scheme, in which additive API moved the second number and a break moved the first:

| Release | Bump | Why |
|---------|------|-----|
| OCCTSwift v2.0.0 | MAJOR | Rule 2: the accumulated public-API breaks listed under [v2.0.0](#v200). The OCCT 8.0.0p1 to 8.0.1 re-pin rode along and would have been MINOR on its own |
| OCCTSwift v1.0.0 | MAJOR | OCCT 8.0.0 GA pin (cohort bump from v0.x) |
| OCCTSwift v1.0.1 | PATCH | `NodeKind.product` raw-value fix, `rootNodes` had been silently returning `[]` for assembly graphs. No API change. |
| OCCTSwift v1.0.2 | (would have been MINOR going forward) | Added `unionWithFullHistory` / `subtractedWithFullHistory` / `intersectionWithFullHistory` / `splitWithFullHistory` + `ShapeHistoryRef` class + `ShapeHistoryRecord` struct. **Additive, should have bumped minor under this policy.** Tagged as patch before this policy was formalized. |
| OCCTSwift v1.0.3 | (would have been MINOR going forward) | Tier 2 modification ops + `BuildResult.histories` field. **Additive, should have bumped minor.** |
| OCCTSwift v1.0.4 | (borderline; PATCH was acceptable) | Wired `applyFillet` / `applyChamfer` through `*WithFullHistory`; `BuildResult.histories[id]` now populates for fillet / chamfer specs. The public surface didn't change, only the *behavior* of an existing field changed (more ids show up in the map than before). PATCH was defensible; under a strict reading, MINOR would have been more accurate. |
| OCCTSwiftTools v1.0.1 | (would have been MINOR going forward) | Added `PointConverter.pointsToBody`, a new public type and method. Tagged as patch. |
| OCCTSwiftTools v1.0.2 | PATCH | Bumped `OCCTSwiftViewport` floor `0.55.0` → `1.0.1` and `OCCTSwift` floor `1.0.1` → `1.0.3`. Pure dep-floor bump. |
| OCCTMCP v1.1.1 | PATCH | Fixed a hard-stale Viewport pin (`from: "0.55.2"` couldn't resolve to 1.0.x). |

### Retroactive note

Releases prior to this policy (v1.0.2, v1.0.3, OCCTSwiftTools v1.0.1) under-counted minor bumps for additive Swift APIs, they shipped as patches. We don't renumber history. **Effective from this document's commit, additive public-Swift-API releases bump minor.** The next OCCTSwift release that adds new wrapped operations will be **v1.1.0**, not v1.0.5.

## Decision flow

```
        ┌─────────────────────────────────┐
        │  What changed in this release?  │
        └────────────┬────────────────────┘
                     │
         ┌───────────┼────────────────┐
         ▼           ▼                ▼
   New upstream   A breaking       Anything else:
   OCCT release   change to the    fix, additive API,
   line           public Swift     same-line kernel
   (8.1, 9.0)     API              rebuild, floor bump
         │           │                │
         ▼           ▼                ▼
       FIRST       SECOND           THIRD
       (cohort)
```

If a release combines several categories, the highest applicable number moves, once: one release, one version increment.

If a release is ambiguous (the v1.0.4 case, a behaviour change with no surface change), ask whether a consumer who takes it blindly is broken. If they might be, it is a break and moves the second number.

## Tooling expectations

- `.upToNextMinor(from: "4.1.0")` resolves to the range `[4.1.0, 4.2.0)`. Take any update inside it blindly; pin `exact:` only if you have a specific reason. `from: "4.1.0"` resolves to `[4.1.0, 5.0.0)` and crosses breaks.
- Swift Package Index updates per-package pages from each repo's tags. It requires tags that are fully qualified three-part semantic versions and states no rule about what a number means, so every tag under this scheme is listed.
- The xcframework asset is attached to OCCTSwift releases that include a binary rebuild. Other releases reuse the previous binary URL, no asset attached, `Package.swift` URL/checksum unchanged.

## When in doubt

- "Did OCCTSwift move to a new upstream OCCT release line?", yes → first number.
- "Will this break a consumer's build, or their results, if they take it blindly?", yes → second number.
- Otherwise → third number.

Document the choice in the changelog. The version number is a contract with consumers about what they will have to do (or not do) when they update.
