# Batch B: six upstream issues replayed on IR (agent report, saved by the caller, condensed)

Probe: `fillets/matrix/snap/ir`. Host load average 250 to 320 during measurement, so wall times are 5 to 8x CPU times; this matters only for the 60 s runner limit on 1665 and 1720.
`cases_B.py` holds 12 dprobe cases (1 control for 1706, 11 for 1665). Programs `prog/occt1727 1716 1706 1719 1720 1704 .cxx`, helpers `step2brep_1665.cxx` and `edges1665.cxx`. Built binaries are in `<scratchpad>/newcases_bin/`.

| Issue | Class |
|---|---|
| 1727 SetLaw discarded after Simulate | REPRODUCES |
| 1716 NbSurfaces dereferences null after a failed Build | REPRODUCES (shape rebuilt from the prose; the reporter's file is missing) |
| 1706 fillet then offset gives invalid geometry | REPRODUCES (BRepCheck-invalid, reported done with NoError) |
| 1704 STEP writer FACE_BOUND sense on a toroidal fillet face | NOT EXPRESSIBLE (needs DataExchange, absent in this build) |
| 1720 MakeThickSolidByJoin on a chamfered solid | REPRODUCES for Arc+Intersection=true (intermittent) and Arc+false; DIFFERENT for Intersection+false |
| 1719 segfault in BRepOffset_BuildOffsetFaces::UpdateIntersectedEdges | REPRODUCES (SIGSEGV every run; call confirmed, named crash site not confirmed) |
| 1665 fillet failure on a simple solid | REPRODUCES, but for edge choices of the agent's own (the issue names no edges) |

## Notes per issue
- 1727: `RESULT mode=sim done=1 valid=1 vol=3833.982222 expected_vol=3836.154335 maxradiusdev=0.4000` (volume matches the reporter's to 10 digits). Controls: `r1r2` (Add(0.8,1.6,edge)) `vol=3836.120379 maxradiusdev=0.0429`; `nosim` throws `ChFiDS_FilSpine::ChangeLaw : the limits are not up-to-date`; `direct` (Add(law,edge) with an untrimmed Law_Linear) segfaults inside Build (probably the 1631 family).
- 1716: hub R=17 `IsDone=0 faultyContours=1` then SIGSEGV in `NbSurfaces()`; R=40 `IsDone=0 faultyVertices=6` then SIGSEGV; R=15 builds and returns 6. Control without reconstruction: `occt1716 box 100 nbsurf` (10-cube, one edge, R=100) `IsDone=0` then SIGSEGV; `box 10` returns 2. So the crash does not depend on the shape.
- 1706: `RESULT offset=1 join=a inter=c done=1 error=0 valid=0 invalid_faces=1 ... faces=26 vol=23574.9` (BRepCheck_BadOrientationOfSubshape); the result has the input's face count, volume and bbox. The fillet half is fine (dprobe `box:50,50,10 blendall 4` valid). The FreeCAD model and screenshots were not compared.
- 1704: after fillet the toroidal face is valid; after `ShapeCustom::DirectFaces` orientation flips (0 to 1) and it stays valid. Matches the issue's steps 1 and 2; the STEP writer itself was not run.
- 1720: Arc/true: 5 of 400 runs `IsDone=0 error=1`, 395 valid vol 2094.3861 (rate varied 0 to 4 percent between runs; the Windows "every attempt" cannot be tested here). Arc/false: returns the input's volume 3409.3333, 50 faces, NoError, valid. Intersection/false: `IsDone=0 error=1` in 20 of 20 runs, the reported invalid shape with volume 2950.0812 does not appear.
- 1719: SIGSEGV in the call on every run, rebuilt solid and attached BREP; no backtrace taken.
- 1665: the agent converted `s5.step` to `s5.brep` with Homebrew OCCT 7.9.3 (this build has no STEP reader): 1 solid, 10 faces, 24 edges, volume 7435.55; the input alone already has 2 bopcheck faults. 17 creased edges, 7 tangent joins, edges 3 and 23 are 0.13 mm slivers. Single-edge results at r=1 and r=1.4: valid on edges 5 and 22; `done=0` on 3, 10, 12, 14, 15, 16, 17, 23; done but invalid on 13 (both), 1 and 8 (r=1), 24 (r=1.4); five near-90-degree edges together and all 17 creased edges `done=0`. Several results could not be resolved because the bopcheck stage exceeded 60 s under load. Edge numbers are those of the converted file, not the reporter's.

## Replay
Programs: `occt1727 [sim|r1r2|direct|nosim]`; `occt1716 hub|box R nbsurf|ncomp|csurf|none`; `occt1706 [offset] [a|i] [c|p] [face]`; `occt1719`, `occt1720 [src [a|i 1|0 [N]]]`; `occt1704`.
