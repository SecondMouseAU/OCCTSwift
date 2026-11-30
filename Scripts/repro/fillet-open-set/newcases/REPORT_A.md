# Batch A: eight upstream issues replayed on IR (agent report, saved by the caller, condensed)

Probe: `fillets/matrix/snap/ir` (OCCT 8.1.0 dev libs, macOS arm64). Host load average was 170 to 300 throughout, so wall times are inflated up to about 5x; crash and validity results are not affected.
Reporters' scripts were read as text only. `cases_A.py` holds 26 dprobe cases plus `prog_cases(prog, att)` with 35 program cases. 1775 and 1769 use `.brep` files dumped by the agent's own programs (`att/1775/pyramid_{16,17,24}.brep`, `att/1769/shell_*.brep`), not reporter data; regenerate them as the `cases_A.py` docstring says.

| Issue | Claimed symptom | IR result | Class |
|---|---|---|---|
| 1822 | crash with oversized fillet | SIGSEGV inside Build, 6 of 6 runs (`ChFi3d_FilBuilder::PerformTwoCorner` <- `PerformFilletOnVertex` <- `Compute`, same chain as the issue) | REPRODUCES |
| 1821 | self-intersections in all 5 cases | 4 of 5 invalid or self-intersecting; script 3 valid | REPRODUCES (4 of 5) |
| 1808 | crash with fillet on all edges | no crash; clean `done=0 faultyContours=4` | NOT REPRODUCED |
| 1775 | write past Edge[]/Face[] with 17+ faces at the end vertex | crash for N>=17, fine for N=16, fillet and chamfer; faulting thread in `PerformIntersectionAtEnd` | REPRODUCES |
| 1774 | SIGSEGV for a specific 6-edge combination | no crash; `done=1 valid=0`, 2 faces lost, about 8 percent volume lost | DIFFERENT |
| 1769 | IsDone true but invalid for small tilts | two invalid bands, one with the fillet face missing | REPRODUCES |
| 1761 | false "too big radiuses" depending on edge order | `IsDone` true in all 49 orders; result BRepCheck-invalid | DIFFERENT |
| 1746 | fillet time grows with the square of the edge count | log-log slope 1.93 total, 1.98 for Add | REPRODUCES |

## Notes per issue
- 1822: `blend 35:4 35:7 35:21 35:10` on `model.brep` gives `CRASH signal 11`. Controls on the same edges: r=15 `done=1 valid=1 faces=27`; r=34 `done=1 valid=0 bopfaults=8` (no crash).
- 1821: `model.brep` is byte-identical to the 1430 model. `prog/occt1821.cxx` uses the reporter's own checks (BRepCheck for checkshape, CheckerSI level 9 for bopcheck). Scripts 1 and 2 (r=2, edges 2,5 and 51,54) no longer crash in Build on IR: they return a BRepCheck-invalid two-solid shape (348 and 347 interferences). The dprobe CRASH for those two is dprobe's own bopcheck stage (`BOPAlgo_ArgumentAnalyzer::Perform` -> `TestSmallEdge` -> `BOPTools_AlgoTools::IsMicroEdge` -> `BRep_Tool::Parameter`), confirmed with a backtrace; expect the matrix to log those as CRASH on every variant. Scripts 4 and 5 (r=1.7 edges 2 and 51): `valid=0`, 179 interferences. Script 3 (r=1, edges 92,95,98,99): valid, 0 interferences.
- 1808: other radii on `blendall`: 0.1 and 0.25 valid; 0.5 invalid (bop 12); 0.75 and 0.9 invalid (bop 218, 2 solids); 1.1 to 5 `done=0 faultyContours=8`; 10 `faultyContours=12`. The reporter's crash was on Linux/GCC.
- 1775: `occt1775 N [op]`. N=16 fillet `done=1 valid=1 faces=18 vol=12730.4`; N=17, 18, 20, 24, 32 killed by a signal in Build (SIGSEGV or SIGBUS, N=17 gave both). Fillet r=2 also crashes. The issue's wasm32 build "fails or corrupts silently"; on 64-bit native it crashes; the threshold matches.
- 1774: input `solids=1 faces=52 edges=138`; the issue text describes 95 faces and 255 edges, so the attachment is a reduced part and the crash may need the full part. Edges 16, 17, 20, 21 alone: valid; 78 and 85 alone: `done=0`.
- 1769: scan of 41 shifts, all `done=1`: -0.0015..-0.0011 invalid (area 803789, 3 faces); -0.00105..-0.0003 valid; -0.00025..-0.00005 invalid (area 332797.6, 2 faces, fillet face gone); 0..+0.0005 valid. The reporter also lists -0.00035 and -0.0003 as invalid (valid here; an FMA build may move a band edge, untested). The `.brep` round trip is not faithful at +0.0005 (excluded from `cases(att)`). dprobe's `vol` is meaningless for a shell.
- 1761: Y-rib `base.brep` is valid (133 faces); every one of 49 edge orders gives `done=1 valid=0 faces=145 vol=2546593.14` (Face:UnorientableShape=1, Wire:NotClosed=2). The reporter's reference for fixed code was valid, volume 2546285.32, so the failure is absent but the reference is not met.
- 1746: process CPU seconds, Add+Build: 20 edges 0.014, 68 0.096, 148 0.405, 260 1.181, 404 2.717, 580 5.915, 788 11.069. 77 percent of main-thread samples at n=14 are inside `ChFi3d::IsTangentFaces`. At n=14 the runner's 60 s wall timeout can trip under load: treat that case as a timing run on an idle machine only.

## Replay
`cases_A.cases(att)` needs `att` = `newcases/att`. Programs: `occt1775 N [fillet|chamfer]`, `occt1774`, `occt1769 SHIFT|scan`, `occt1761 [order]`, `occt1821`, `occt1746 N [chamfer]` (compile recipe in each header).
