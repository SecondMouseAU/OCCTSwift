# #3684: `Shape.mesh` does not return on a closed auxiliary-spine sweep

Not a mesher hang and not a choice of mesh parameters. The sweep builds a badly wrong surface, and
the mesher spends its time refining it. The surface is wrong because the trihedron law behind the
auxiliary-spine mode, `GeomFill_GuideTrihedronPlan`, returns the wrong intersection at some
parameters. Both are kernel code at `V8_0_2`. The kernel change that fixes it is written and
measured (`proposed-GeomFill_GuideTrihedronPlan.patch`, below) and is not yet carried, because
carrying it takes a kernel rebuild. Until then the bridge refuses the folded sweep.

## The same shape as the issue's

The issue's Swift, run on `main`, gives the surfaces the probes measure: 2 x 1004 poles, 101 V
knots, clustered at 0.00718. Its `volume` reads 1280.86 there and the probe's integral 1281.24; the
issue, on 4.0.1, read 1313.40.

## The mesher is working, not stuck

A `sample` of the meshing process is entirely inside
`BRepMesh_DelaunayDeflectionControlMeshAlgo::optimizeMesh` and `BRepMesh_Delaun::AddVertices`,
under `BRepMesh_IncrementalMesh`: the deflection control loop, inserting nodes. On the pinned
kernel (`kernel-8.0.2-c2`), one run each:

| requested (linear, angular) | result |
|---|---|
| 0.5, 0.5 | 0.5 s, 7346 triangles, achieved 0.36 to 0.45 |
| 0.2, 0.3 | 9 s, 65626 triangles, achieved 0.34 to 0.45 |
| 0.1, 0.2 | stopped at 60 s |
| 0.05, 0.1 | stopped at 60 s, about 480 MB and growing |

The achieved deflection does not fall as the requested one does.

## The surface is wrong

`probe_mesh.mm`:

- `IsDone` is true and the solid passes `BRepCheck_Analyzer`, but `ErrorOnSurface()` is `0.276`,
  against the `1e-4` the sweep asks for.
- Each face is degree 11 with 1004 poles across 101 knots, the segment limit. The approximator
  bisected toward `v = 0.00718` until it ran out, which leaves single spans over `[0.25, 0.5]` and
  `[0.5, 1]`.
- A corner rail of the square profile turns back on itself (3.04 rad between neighbouring samples)
  at `v = 0.00775`.
- Raising `SetMaxSegments` to 400 leaves `ErrorOnSurface` and the fold unchanged.

Controls on the same spine and profile: Frenet mode gives `ErrorOnSurface` `9e-5` and meshes at
0.05 / 0.1 in 0.4 s. `CurvilinearEquivalence = true` (`GeomFill_GuideTrihedronAC`, no plane
intersection) has no fold and meshes in 1.3 s, though its own `ErrorOnSurface` is `2.0`, so it is
not a substitute.

## The law is wrong at the same parameters

`GeomFill_GuideTrihedronPlan` defines the normal as pointing to where the plane normal to the spine
meets the guide, nearest the spine point. `Init` picks the nearest intersection at 20 samples; `D0`
and `D1` then call `math_FunctionRoot` from an interpolated guess, over the guide's range widened by
half on each side, and use whatever it returns. A closed guide meets the plane twice.

`probe_law.mm` moves the guide's origin as `BRepFill_PipeShell::Set` does, then compares `D0` at
4001 parameters with the root found by bisection:

- 122 samples are off by more than 0.1 degree, at most 14.3 degrees, all between `u = 0.00725` and
  `0.04375`, which is where the approximator bisects and the surface folds.
- 120 of them point at the **far** intersection, across the ring (20.9 away instead of 3.0).
- 2 point at a point that is not on the normal plane at all.

## Why the law takes the far intersection

`probe_law.mm` says where; this is why (read at `V8_0_2`, and measured with the private members of
the law made visible to a probe).

- `BRepFill_PipeShell::Set` passes the guide as a `BRepAdaptor_CompCurve`, after
  `BRepFill::SearchOrigin` has moved the origin of the closed guide wire to the point nearest the
  spine's start. `BRepAdaptor_CompCurve::IsPeriodic()` returns `false` for every wire.
- `GeomFill_GuideTrihedronPlan::Init` samples the spine at 20 parameters and stores, for each, the
  guide parameter of the nearest intersection with the normal plane. It brings neighbouring samples
  into one period only `if (myGuide->IsPeriodic())`, which is never true here.
- The point of the guide nearest the spine's start is not, in general, in the plane normal to the
  spine there. When the plane's intersection falls just before the new origin, sample 1 is at the
  end of the guide's range and sample 2 near its start. Here the samples read `2.000077` at
  `t = 0`, then `1.060237` at `t = 0.0526`, rising to `2.000077` at `t = 1`; the guide's range is
  `[0, 2]` and its second unit holds nearly the whole ring.
- `D0` and `D1` interpolate between the two samples around their parameter for the first guess of
  `math_FunctionRoot`. Between samples 1 and 2 that guess runs backwards through the whole ring, so
  from about `u = 0.008` to `0.044` Newton starts on the far side and converges there:

| `u` | guess | root found | distance from the spine |
|---|---|---|---|
| 0.0075 | 1.866 | 2.0103 | 3.000 |
| 0.0080 | 1.857 | 2.4635 | 20.922 |
| 0.0200 | 1.643 | 1.4863 | 21.031 |
| 0.0400 | 1.286 | 1.5279 | 21.122 |
| 0.0440 | 1.214 | 1.0518 | 3.000 |

The debug build of OCCT prints "Trihedron Plan Diff on Guide" for such a pair of samples and goes
on.

It does not take a spline. `probe_cases.mm` case 3 is a square swept round a circle of radius 12
with a concentric circle of radius 9 as the guide, the guide starting 0.05 rad after the spine:
`ErrorOnSurface` 1.1, and a 0.05 / 0.1 mesh that was stopped at 40 s. The same two circles starting
together, a quarter turn apart, or with the guide starting 0.05 rad before the spine, sweep
correctly, because the first pair of samples is then on one side of the origin.

Upstream is unchanged in this respect: `IR` at `2a8aecd51e` (2026-12-31) has replaced
`math_FunctionRoot` with `MathRoot::NewtonInBounds` in this file and kept the samples, the
interpolated guess and the non-periodic adaptor. That is read from the source, not measured.

## The proposed kernel change

`proposed-GeomFill_GuideTrihedronPlan.patch`, against `V8_0_2`. When the two samples around the
parameter differ by more than a sixth of the guide's range (the bound `Init` already tests, and
reports in a debug build), `D0` and `D1` take their guess from the intersection of the guide with
the normal plane, nearest the spine, which is how `Init` finds its samples. Everywhere else the
evaluation is as before. One file, no header change.

Measured without rebuilding the kernel: the patched `GeomFill_GuideTrihedronPlan.cxx` is compiled
against the pinned asset's headers and its object file is put on the link line before
`-lOCCT-macos`, so the probe takes the class from the object and everything else from the asset
(`kernel-8.0.2-c4`).

| | pinned | with the change |
|---|---|---|
| `probe_law`: normals off by more than 0.1 degree | 122 of 4001 | 0 |
| `ErrorOnSurface()` | 0.276 | 1.0e-4 |
| poles per face | 2 x 1004 | 2 x 102 |
| largest turn along a corner rail | 3.04 rad | 0.0009 rad |
| volume | 1281.24 | 1281.71 |
| `Build()` | 1.66 s | 0.36 s |
| mesh 0.5 / 0.5 | 0.57 s, 7346 triangles | 0.23 s, 314 triangles |
| mesh 0.05 / 0.1 | stopped at 40 s | 1.4 s, 1742 triangles |
| mesh 0.01 / 0.1 | not run | 3.6 s, 9776 triangles |

The Frenet control on the same spine meshes at 0.01 / 0.1 in 3.7 s.

`probe_cases.mm`, each case before and after, meshed at 0.05 / 0.1:

| case | pinned | with the change |
|---|---|---|
| 0, the issue | `ErrorOnSurface` 0.276, mesh stopped at 40 s | 1.0e-4, 1742 triangles |
| 1, circles starting together | 2.66e-5, volume 1206.372 | the same |
| 2, guide a quarter turn later | 2.66e-5, volume 1206.372 | the same |
| 3, guide 0.05 rad later | 1.1, volume 1210.320, mesh stopped at 40 s | 2.66e-5, volume 1206.372 |
| 4, guide 0.05 rad earlier | 2.18e-5, volume 1206.371 | 2.66e-5, volume 1206.372 |
| 5, open arcs | 1.91e-5, volume 768.000 | the same |
| 6, closed guide of 12 straight edges | 2.66e-5, volume 1206.372 | the same |

The true volume of cases 1 to 4 and 6 is `16 * 2 * pi * 12 = 1206.372`.

Not done: the change has not been built into a kernel, so no OCCTSwift test has run against it, and
it has not been offered upstream. On `IR` the two hunks in `D0` and `D1` need rebasing onto the new
solver call.

## What the bridge does until the kernel carries it

`occtGuidedSweepIsFolded` (`OCCTBridge_AdvancedModeling.mm`): a sweep steered by an auxiliary spine
whose `ErrorOnSurface()` is above `1e-2` is refused, so `Shape.pipeShell` and
`Shape.pipeShellMultiSection` return `nil` for it instead of a solid that cannot be meshed. The
measurements behind the bound are in the comment on that function: the folded sweeps read 0.276
and 1.1 in the probes and 1.5075 for the issue's Swift (14412 triangles at 0.5 / 0.5), and the
sound auxiliary-spine sweeps of the test suite read 9.97e-5 or less. OCCT's own caller does not do
this: DRAW's `buildsweep` reports `IsDone` and leaves the error to `errorsweep`
(`BRepTest_SweepCommands.cxx`).
