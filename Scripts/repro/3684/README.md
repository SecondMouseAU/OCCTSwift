# #3684: `Shape.mesh` does not return on a closed auxiliary-spine sweep

Not a mesher hang and not a choice of mesh parameters. The sweep builds a badly wrong surface, and
the mesher spends its time refining it. The surface is wrong because the trihedron law behind the
auxiliary-spine mode, `GeomFill_GuideTrihedronPlan`, returns the wrong intersection at some
parameters. Both are kernel code at `V8_0_2`. No patch is carried and nothing is changed in the
bridge or the Swift layer.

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

## What would fix it

A kernel change in `GeomFill_GuideTrihedronPlan`: check the root `math_FunctionRoot` returns against
the plane and against the neighbouring samples, or bracket it. Not written here.
