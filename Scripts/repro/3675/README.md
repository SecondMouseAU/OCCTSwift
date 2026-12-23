# #3675: `isSelfIntersecting` on closed ring lofts and a folded loft

Both wrong answers are what `BOPAlgo_ArgumentAnalyzer` itself records for these shapes. Nothing in
the Swift layer or the bridge changes them, and there is no carried patch.

## Where the answer comes from

`BOPAlgo_ArgumentAnalyzer::TestSelfInterferences` runs `BOPAlgo_CheckerSI`, whose
`CheckFaceSelfIntersection` calls `IntTools_FaceFace::Perform(F, F)` for every B-spline face, which
in turn calls the single-surface `IntPatch_Intersection::Perform(S, domain)`. A face with any line
or point is recorded as `BOPAlgo_SelfIntersect` (read at `V8_0_2`).

OCCT's other callers read the result the same way. The DRAW command `bopargcheck`
(`BOPTest_CheckCommands.cxx`) and `BRepAlgoAPI_Check::Perform` both take each entry of
`GetCheckResult()` as a fault, so following OCCT means reporting what it records.

## Measured, on the pinned kernel (`kernel-8.0.2-c2`)

`probe.mm` is the analyzer as `OCCTShapeSelfIntersectsBounded` configures it, with
`StopOnFirstFaulty` off. `probe_face.mm` calls `IntTools_FaceFace` on each face against itself and
prints each line's two parameter curves.

| case | analyzer | what `FaceFace(F, F)` returns |
|---|---|---|
| open loft, three sections | clean | not run through `probe_face.mm` |
| ring closed on its first wire | 1 face | 1 line, the closing seam, `(u, v=0)` paired with `(u, v=1)` |
| torus, 3 sections | 2 faces | 3 and 2 lines, all `(u, v=0)` paired with `(u, v=1)` |
| torus, 4 sections | 3 faces | not run through `probe_face.mm` |
| torus, 8 sections | 2 faces | 2 and 1 lines, all `(u, v=0)` paired with `(u, v=1)` |
| fold, z = 0 to 10 back to 5 | clean | 0 lines, 0 points |

- **The ring cases.** Each face is closed in `v` without being periodic. Every line returned joins
  `v = v0` to `v = v1`: the two parameter values name the same points, so the line is the seam met
  with itself. Modulo the period, the parameter separation along the torus lines is at most `1.4e-11`
  and the 3D gap at most `5.1e-11`. The ring's one line is the same seam; its approximated parameter
  curve overshoots near the end of the circle, which is why its sampled maximum is larger (`0.043`).
- **Converting the surface to periodic form does not help.** `SetUPeriodic` / `SetVPeriodic` on a
  copy (drift at most `1.3e-14`) still returns lines.
- **The fold.** The wall rises to `z = 10.208` and returns to `z = 5`, so it covers `z` in `[5, 10]`
  twice. The overlap is two coincident sheets of one surface, for which the intersection returns no
  line and no point, and the analyzer records nothing.

## Run

The compile line is at the top of `probe.mm`. `PROBE_VERBOSE=1 ./probe_face` prints 21 samples of
each line.
