# Batch C: seven upstream OCCT issues replayed against IR (agent report, saved by the caller)

Probe: `fillets/matrix/snap/ir/` (OCC_VERSION_COMPLETE 8.1.0, dev1-89ed87794). Programs in `prog/` were compiled against the
same `inc/` and `lib/`. Each case ran as its own process with a 60 s limit. The reporters ran 8.0.1 (1639 also 7.8.1, 1632 7.9.3,
1673 an IR build at 53706f78a8), so a difference from their numbers is a difference between builds, not evidence of a fix.

| Issue | Claimed symptom | Result on IR | Class |
| --- | --- | --- | --- |
| 1702 | plate crossed by a bar, r=1.3 on two edges: BRepCheck invalid (self-intersecting wire) | BRepCheck valid, 0 self-intersecting wires, over 21 bar radii and 21 fillet radii | NOT REPRODUCED |
| 1701 | r=1.3 equal to the neighbouring fillet: vertex tolerance 4.83, later box cut wrong | maxtol 4.827; the cut removes 76.46 instead of 100 and is invalid | REPRODUCES |
| 1695 | two-edge corner: success, huge vertex tolerance, bad curve on surface | success, BRepCheck valid, edge tolerance 6.2e4 with the 3D curve 5.8e4 from its pcurve; second solid has a face of area -5.1e9 | REPRODUCES (BOPAlgo's own curve-on-surface check says nothing) |
| 1639 | result depends on the order of the shell's faces | side wall first: vol 10559 and an edge reaching z 189; top face first: 29799.8675; 360 and 360 of 720 orders | REPRODUCES |
| 1632 | API request: faulty contours/vertices on MakeChamfer | the five accessors are still absent from `BRepFilletAPI_MakeChamfer.hxx` | NOT EXPRESSIBLE (as a defect) |
| 1631 | external radius law: Build() throws `NCollection_Sequence::First` | Build() dies with SIGSEGV, 3 of 3 runs, no exception | REPRODUCES (as a crash, not the exception) |
| 1673 | three-edge corner of a ThruSections loft: SIGSEGV at r=1.0 and 1.3 | SIGSEGV at exactly r=1.0 and 1.3; normal return at the other radii listed | REPRODUCES |

## Data provenance
- 1702: gist d05cda2d8b479af7e72ae21eb045ffb3 (`bar_plate_r1.5.brep`, `bar_plate_r1.6.brep`, unmodified).
- 1701: gist e34fdd0907ca07d03c69258fff13dafd (`prefillet.brep`, unmodified).
- 1695 solid 1: gist 2d2af250bdd1593a91d7cfdff14f3512 holds only a script with the solid as a base64+zlib literal. The agent cut the literal out as text,
  decoded it to a BinTools binary BREP (`att/1695/input_solid.bbrep`) and rewrote it as text BREP (`att/1695/input_solid.brep`, 22 edges) with `occt1695 convert`.
  The RESULT is identical from the `.bbrep`, the `.brep` and a C++ port of the reporter's path. This file is DERIVED, all other data files are unmodified downloads.
- 1695 solid 2: gist 12a3d875b81659ef7280f81c8ee1d997 (`att/1695/second/prefillet.brep`, 69 edges, unmodified).
- 1639: `fillet_face_order.zip` (user-attachments/files/33558952), `prism_as_built.brep` and `prism_reversed.brep`, unmodified.
- 1631, 1673: the issue bodies carry complete C++, transcribed into the programs (1631 spells `TopTools_IndexedMapOfShape` as the same NCollection type).
- 1632: nothing to download.

## Per issue (IR result lines)
- 1702: dprobe `blend 1.3:11 1.3:21` on r1.6: `done=1 valid=1 bopfaults=5 solids=1 faces=22 vol=4720.23`; occt1702: `selfint=0[]`; r1.5 control `bopfaults=3`.
  The BOP self-interference mode fires on the "good" r1.5 result too, so it does not separate the cases; that is a different check from the issue's.
- 1701: dprobe `blend 1.3:6`: `done=1 valid=1 bopfaults=33 ... vol=277.212` (controls 1.35, 1.299, 1.301: bopfaults=0).
  occt1701: `maxtol=4.827 removed=76.4626 cutvalid=0`; controls `maxtol=0.0001 removed=100.0000 cutvalid=1`. The issue thread itself quotes 76.46 for IR; the 8.0.1 figure was 197.96.
  dprobe's RESULT does not print tolerances; its bopfaults 33 vs 0 is what separates the radii there.
- 1695 solid 1 r=1.3: dprobe `bopfaults=220` (r=1.25: 0); occt1695 `maxtol=6.203e+04 cos=0 minarea=2.769`, worst edge (49.238,-46.255,-1.743)-(48.619,-45.482,-1.900) `dev3d_vs_pcurve=5.827e+04`.
  Solid 2 r=1.05: dprobe `bopfaults=1390` (1.03: 0; 1.07: 3); occt1695 `maxtol=9.177e+04 minarea=-5.123e+09 dev3d_vs_pcurve=1.448e+04` (the comment's 1.45e4).
  Manifestation differs from the report: BOPAlgo CurveOnSurface mode reports no fault (cos=0) where the reporter had 29766.9 / 1.45e4; the tolerances are 6.2e4 and 9.2e4.
- 1639: as built `done=1 valid=1 bopfaults=78 faces=9 vol=10559.1`, reversed `bopfaults=0 vol=29799.9`. Scales 0.1, 1, 10, 1000 of the as-built file: 29935.7, 10559.1, 29782.6, 29799.9
  (reported 29935.6, 10596.3, 29782.6, 29799.9). 720 orders: 360 give ~10.6k-10.7k and 360 give the right volume. The wrong volume is not the reported number (10559/10703 vs 10596/10759); not investigated.
- 1632: on a box with d=2.5 `ChFi3d_ChBuilder` reports `faultyContours=8`, every stripe status 3 (StartsolFailure), the same eight 10 mm edges that fail alone; at d=1.0 done with 0 faulty contours.
  The five accessors are still absent from MakeChamfer. The failing input (distance > thickness) is not claimed to be wrong.
- 1631: `setradius`, `addlaw`, `setradiusfirst`: `CRASH signal 11`, 3 of 3 runs; control (constant radius 2) `done=1 valid=1 vol=7965.66`. Where it faults was not traced.
- 1673: r=1.0 and r=1.3 `CRASH signal 11` (3 of 3). r=0.95, 1.05, 2: `done=1 valid=1`. Single-run sweep: 0.8, 0.9, 1.1, 1.5 `done=1 valid=1`; 0.25, 0.5, 1.2, 3, 6 `done=0`; none crash.
  At r=1 singles and pairs return (edge 0 alone done=0; edges 1 and 2 alone done=1 valid=0; pair (1,2) done=1 valid=1). Whether it is stack exhaustion or NaN trim bounds was not examined.

## Replay
```
python3 -B -I <tools>/par_cases.py <newcases>/cases_C.py <ir>/dprobe <newcases>/att 1
```
Use `-B` so `-I` does not leave a `__pycache__` next to `cases_C.py`. `cases_C.py` holds 19 dprobe tuples (1702, 1701, 1695, 1639) and defines `TIMEOUT = 60`; the program-only issues are
in `prog/occt1631.cxx occt1632.cxx occt1639.cxx occt1673.cxx occt1695.cxx occt1701.cxx occt1702.cxx` (each has its compile line in a header comment and prints one `RESULT` line).
Caveat: dprobe sets up the fillet as DRAW `blend` does; the reporters use plain `MakeFillet(shape)`. In occt1695, 1701, 1702 and 1639 both were run with identical results.
