# Fillet and chamfer: the open set (#3334)

Evidence for the tracking issue SecondMouseAU/OCCTSwift#3334: every open upstream fillet, chamfer and blend report
(Open-Cascade-SAS/OCCT, with the FreeCAD reports linked from them) replayed through raw OCCT on the pinned kernel
(`v4.0.0-kernel.6`) and on upstream `IR`. Nothing here is posted upstream; the scripts only read public attachments.

| file | what |
| --- | --- |
| `dprobe.cxx` | replays DRAW's `blend` / `chamf` (same parameters), edges numbered as `explode s e`, prints `BUILD`, `STAGE` and a `RESULT` line |
| `run_cases.py` | the 43 reproducer cases of the open issues and PRs, one process each; says which stage a non-returning case is in |
| `sweep-edges.py` | every edge of every model at one radius, both kernels |
| `pr_ports.cxx` | the GTests of OCCT PR#1537 and PR#1592 as plain programs |
| `occt1371.cxx`, `occt1431.cxx`, `occt1494.cxx` | the issues' own programs (reporters' code, quoted for replay) |
| `volcheck.cxx` | the volume of a fillet result by fixed-order and adaptive `BRepGProp` and by a mesh sum, to tell a moved solid from a moved integral (the #3336 re-measure below) |
| `offprobe.cxx`, `histprobe.cxx` | OCCT#1106 / #1107 (arc-join offset) and OCCT#1036 (IsDeleted) |
| `fetch-attachments.sh` | downloads the reporters' BREPs and the two PR data files; nothing of theirs is committed |
| `build-probe.sh` | builds the programs against a macOS slice of an `OCCT.xcframework` |
| `freecad-pool.txt` | the 116 open FreeCAD fillet and chamfer reports, 26 of them linked from OCCT |
| `results/` | the runs behind #3334: `kernel6.txt`, `ir.txt`, `sweep-r0.5.txt`, `programs-*.txt`; and the #3336 re-measure on the 8.0.2 repin, `kernel9.txt` and `kernel-8.0.2-c1.txt` |

```bash
Scripts/repro/fillet-open-set/fetch-attachments.sh attachments
Scripts/repro/fillet-open-set/build-probe.sh <OCCT.xcframework>/macos-arm64 probes     # pinned kernel
python3 Scripts/repro/fillet-open-set/run_cases.py probes/dprobe attachments
```

For IR, compile `dprobe.cxx` against a shared build and pass that binary the same way. The `occt1371.cxx` program needs
`TColStd_*` / `TColgp_*` aliases for the 8.1 headers.

## What to read first

`Build` returns in 15 to 450 ms on every model here. The cases `run_cases.py` reports as `NO RETURN` are results on which
the next step (`BOPAlgo_ArgumentAnalyzer`, the check `bopcheck` runs) does not finish; the line says after which stage.
An earlier pass that timed the whole process read this as "Build hangs", which is wrong, and the stage output is what
corrects it.

## Re-measure on `kernel-8.0.2-c1` (#3336)

`results/kernel9.txt` and `results/kernel-8.0.2-c1.txt` are `run_cases.py` over the same 43 cases, the same
`dprobe.cxx` and the same attachments, built against the macOS slice of the `v4.0.0-kernel.9` asset (zip checksum
`13b866e1`) and of the `kernel-8.0.2-c1` asset that `Package.swift` pins (zip checksum `729937d3`, OCCT `V8_0_2` plus 51
carried patches), on one machine, one after the other. Read them with the `ms=` field removed.

- OCCT#1421's model (`example.brep`, r=1, edge 22) was `done=1 valid=0 bopfaults=139 solids=2 faces=14` and is now
  `done=0 faultyContours=1 faultyVertices=0`: refused, where the caller used to be handed a broken solid. That is upstream's
  form of the fix (OCCT#1708, `ChFi3d_Builder_2.cxx`) replacing carried patch `0054`.
- The other 42 cases agree on `done`, `valid`, `bopfaults`, `solids` and `faces`. Four of them report a different `vol` (the
  default fixed-order `BRepGProp`): OCCT#1570 r=29 (4.09725e6 to 6.58541e6), OCCT#1571 with two edges (5152.99 to 5155.76),
  OCCT#737 r=1 (1597.49 to 1631.58) and OCCT#1619 r=1.25 (2017.79 to 2018.23). Each of those results has `bopcheck` faults on both
  kernels (45, 70, 13 and 141 of them), and an independent mesh sum of the result's volume agrees between the two kernels to
  0.1 percent or better, so the solids agree to within that sum's accuracy and what moved is the fixed-order integral of a
  result that already carried faults. The mesh sum is `BRepMesh_IncrementalMesh` (deflection 0.01, 0.3 for OCCT#1570) and a
  signed-tetrahedron total over the result's triangulations.
  Linking only `ProjLib_CompProjectedCurve.cxx.o`, compiled from OCCT commit `be4e040483` (`V8_0_1` plus the #1741 hunk of that
  file) into the `kernel.9` archive, reproduces all four.

## Re-measure on IR plus the queued upstream PRs (2026-11-30)

What it answers: with the 28 open fillet and chamfer PRs on upstream `IR` (11 of ours, 16 from other contributors, plus #1623 reduced to a
test), which reproducers do they fix, which do they break, and which of our carried patches still matter. Nothing here is posted upstream.

**Variants** (every one built from source, Release, shared, Ninja, `IR` = `89ed87794f`): `ir` (bare), each PR alone on `IR` (`pr<N>`),
our re-cut chain 1666 -> 1667 -> 1668 -> 1669 -> 1670 (`chain1669`, `chain1670`), `t1623` (the test-only form of #1623), `t1623r` (the same
with upstream #1708 reverted), and `collect` (all 28 merged, the fork branch `fillet/collect-ir`). Two kernels run through the same probes
for comparison: `c1` (the shipped `kernel-8.0.2-c1`, V8_0_2 + 51 carried patches) and `v802` (vanilla `kernel-8.0.2`).
`results/ir-queue/variants.tsv` has the commits, `merge-order-and-resolutions.tsv` how each PR was merged and what was resolved.

**Cases**: the 43 of `run_cases.py` plus 110 distinct new ones from 21 newer issues (`newcases/`, see `REPORT_A.md`, `REPORT_B.md`,
`REPORT_C.md`): 153 in all, as dprobe cases and as standalone programs. The reporters' data is fetched, never committed.

**Result, 153 cases** (`results/ir-queue/analysis.md` has every case on every variant):

| variant | OK | refused | SUSPECT | INVALID | CRASH | HANG |
|---|---|---|---|---|---|---|
| v802 (vanilla 8.0.2) | 43 | 32 | 20 | 33 | 20 | 3 |
| c1 (shipped, 51 patches) | 51 | 27 | 18 | 31 | 21 | 3 |
| ir (bare) | 42 | 18 | 21 | 41 | 24 | 4 |
| chain1670 (our five) | 42 | 55 | 21 | 11 | 20 | 2 |
| collect (all 28) | 52 | 48 | 22 | 10 | 16 | 3 |

SUSPECT is done and valid but with BOP self-interference faults or several solids; INVALID is done but BRepCheck-invalid (or a symptom
metric is bad: vertex tolerance, volume, curve on surface); HANG is a case whose post-build `bopcheck` did not return in 300 s run alone
(#1570 r=5.5, #1571 four edges, #1507 all 34 edges, #1430 edge 67 on IR).

What the measurements say:
- **The validity gate is the big lever.** Bare `IR` returns `done` with a BRepCheck-invalid result on 41 of 153 cases. The chain (#1669's "a result
  that is not a valid solid is a failure") turns 30 of those into refusals and worsens none of the 153.
- **Sixteen of the 28 PRs change none of the 153 reproducers** (#1432, #1522, #1537, #1666, #1667, #1668, #1714, #1728, #1730, #1732, #1737, #1763,
  #1794, #1797, #1809, #1825); their evidence is their own GTests, which all pass on `IR` alone.
- **#1754 and #1772 fix exactly the same six cases** (#691, #692, #694, #899, #900, #1569): one defect, two PRs. #1824 improves nine cases and its own
  widened test, `CollapsedFreeBoundarySectionSharesEndpoint` (64 shifts; `IR` has three), fails at one of them, +0.0014, with #1824 alone and in #1824's
  upstream CI (the macOS GTest job, named "x64" but run on an arm64 runner). See "Corrections" below: an earlier version of this line said #1824 broke an existing `IR` test, which was wrong. #1642 turns the valid #737 chamfer result invalid; #1823 alone turns the #1533 corner case invalid.
- **#1642 and #1669 conflict.** `FilletCornerExtendedAlongSeam` (#1642's own test) passes with #1642 alone and fails with #1642 + #1669. On `IR` + #1642
  its first case builds a BRepCheck-invalid result (also invalid after SameParameter). The test says so itself ("along the seam the result is still
  invalid") and checks `IsDone` and the volume only (`results/ir-queue/seam-1642-first-case-probe.cxx`, `interaction-1642-combinations.log`). Resolved on
  the fork branch, see "Completing the fork branch" below.
- **#1623's source change is obsolete**: upstream #1708 (2026-11-21) is the same two lines. `t1623` (the test alone) passes on `IR`; `t1623r` (#1708
  reverted) dies in the test with a signal.
- **`IR` is not a strict improvement over 8.0.2 for fillets**: vanilla 8.0.2 is better than bare `IR` on 20 cases and worse on 5. Our carried patches
  help on 12 cases against vanilla 8.0.2 (#1177, #1533, #1673, #1761) and are worse on 3 (#737, #1720, #1775). #737 is built correctly on the completed fork branch; #1720 and #1775 (pyramid, N = 32) were not examined, and
  patch 0059 is the candidate for both.
- 12 of 28 PRs touch `ChFi3d_Builder_C1.cxx`; the end intersection (`PerformIntersectionAtEnd`) has four PRs by title (#1754, #1772, #1797, #1728) and two issues (#1738, and #1775, which crashes
  there for 17 or more faces at the end vertex, fillet and chamfer).

**Method, and what went wrong on the way** (so the next run does not repeat it):
- Re-run CMake before every variant, or the variant's new GTest files are never compiled (the GTest count looks plausible and is wrong).
- Tests that read data need `CSF_OCCTDataPath=<src>/data`.
- Do not trust a 60 s timeout on a loaded machine: 71 of the 78 "hang" verdicts that were re-run alone finished (the other 7 are the real ones above).
  `tools/rerun_hangs.py` re-runs them serially with a 300 s limit.
- Two PRs with a conflicting hunk: keep the branch's whole file for the overlap; half-merging two hunks does not compile (#1772). A line-union merge of
  appended GTests drops closing braces; `tools/gtest_merge.py` merges at the level of top-level blocks.
- The header copies in `_build/include` go stale between variants; compile the probes against a flat copy of the checked-out `src` headers.

**Running it** (work directory layout the tools assume: `<work>/{tools,attachments,newcases,matrix,newres}`; set `BUILDSRC` in `tools/matrix.py` to a
detached worktree of the OCCT clone with a configured `_build`):
```bash
Scripts/repro/fillet-open-set/fetch-attachments.sh <work>/attachments          # the reporters' data for the 43 cases
python3 -I tools/matrix.py <work>/matrix <work>/variants.tsv ir collect pr1642  # build, snapshot, run the 43 cases and the fillet GTests
python3 -I tools/run_new.py <work>/matrix <work>/newcases <work>/newres ir      # the 110 newer cases, programs rebuilt per variant
python3 -I tools/rerun_hangs.py <work> 300 3                                     # re-run hangs one at a time
python3 -I tools/report.py <work> <work>/analysis.md
```

## Completing the fork branch (2026-12-01)

`fillet/collect-ir` on the fork (`SecondMouseAU/OCCT`) held the 28 queued PRs, with two failing GTests and three chamfer results that came back done and
BRepCheck-invalid. Two commits on top of the 28 merges (`results/ir-queue/completion-commits.tsv`) take it to the state measured as `ch3`:

1. **`27f20018c` a chamfer result that is not a valid solid is a failure.** `BRepFilletAPI_MakeChamfer::Build` had no gate, so the chamfer cases kept
   coming back `done=1 valid=0` after #1669 (a gate in `MakeFillet::Build` only). On a 10-cube a chamfer of d = 10 was done and invalid for 9 of the 12
   edges (`completion/boxchamfer-d10-*.txt`). This is the third part of carried patch 0065 plus its two crash guards (a spine extension of infinite length
   for parallel tangents, a walk over a non-finite range), ported to `IR` by hand; the logic hunks applied, the include hunks did not. GTest
   `ChamferAsLongAsItsEdgeIsNotReturnedInvalid` fails without the change (variant `ch0`) and passes with it.
2. **`3f74c5f0e` repair a face BRepCheck cannot orient before refusing the result.** `ChFi3d_ValidResult` is shared by both `Build()`s. A result that is
   invalid, and stays invalid under SameParameter, is repaired with `ShapeFix_Shape` on a copy. The repair is accepted only if the copy is valid, has the
   volume (the area, for a shell) of the result to 1e-6 relative, and has no BOP self-interference. Otherwise the result is refused, as before.

**Why the self-interference test is there.** The first form (`ch2`) tested the volume only and failed an existing GTest,
`OCCT1568_OppositeFilletsMeetingWithinToleranceAreNotInvalid`: two fillets that overlap by 1e-7 give a raw result of volume 256.5 for a 240 box, ShapeFix makes
it valid with the same wrong volume, and only the BOP self-interference check (1 to 3 faults, before and after the repair) tells it from a good repair
(`completion/healcheck-box-overlap-and-1824.txt`). A repair that agrees with the raw result is not a proof that the raw result is right.

**Results, 153 cases** (`analysis.md`, per-case column `ch3`; `tools/cmp.py <work> <variant> <variant>` lists the differences of any two):

| | OK | refused | SUSPECT | INVALID | CRASH | HANG |
|---|---|---|---|---|---|---|
| `IR` | 42 | 18 | 21 | 41 | 24 | 4 |
| shipped kernel (`c1`) | 51 | 27 | 18 | 31 | 21 | 3 |
| 28 PRs (`collect`) | 52 | 48 | 22 | 10 | 16 | 3 |
| completed branch (`ch3`) | 54 | 49 | 23 | 7 | 16 | 2 |

Against `IR` the completed branch is better on 51 cases and worse on 1: #1507's first-24-edges case, OK to SUSPECT, which is #1507's own effect and is listed below (`tools/cmp.py` shows 49 of the 51 and lists the two that hang on `IR`, #1430 edge 67 and #1507 on all 34 edges, as timing rows). Against the shipped kernel it is better on 38, worse on 9, the same on 105, with one timing row.
Against `collect` it changes #737 (fillet and chamfer: refused and done-invalid, now valid with no BOP faults), #1177 chamfer d = 10 and #1576 (done-invalid,
now refused). GTests: 184 pass and 1 fails at `ch3`, `CollapsedFreeBoundarySectionSharesEndpoint` at shift +0.0014; with the #1824 fix below (`ch4`) all 185 pass. HANG verdicts are 60 s limits under
host load; the same cases differ between variants only by timing.

- **#737 is the clearest gain.** For its own file, vanilla 8.0.2, the shipped kernel and `IR` all return 10 faces with 12 to 13 BOP faults and a volume of
  1629 to 1659; the branch returns 8 faces, no BOP faults and 1728.07, for an input of 1731.61 (about 3.5 removed, against 3.7 for r = 1 on a right-angle convex edge of radius 3; the edge's
  dihedral angle was not measured).
- **Three families end in the same BRepCheck status.** #1642's seam case (`SelfIntersectingWire` and `UnorientableShape` on one face), #1761's Y rib
  (`UnorientableShape` on one face) and #1824's residual shift (`UnorientableShape` on two faces) are geometrically right or nearly so and rejected for one
  face wire. ShapeFix repairs the first (same volume, no BOP faults), repairs the second with 1 self-interference fault and 2 small-edge faults it did not
  have before (so the guard refuses it), and does not repair the third (`completion/*.txt`).
- **#1642's test now demands a valid result in both cases**, where it accepted an invalid one for the seam case. It passes with the repair and fails
  with #1669's gate alone.

**Corrections to the 2026-11-30 text above and to the first version of this section.**
- #1824 does not break an existing `IR` test. `IR`'s test has three shifts (0, +-0.0005) and passes with #1824. #1824's own version has 64 and fails at +0.0014.
  Over those 64 shifts `IR` is wrong at 26 (20 invalid, 6 refused or thrown), `IR` + #1824 at 1, `collect` at 1 (refused by #1669's gate)
  (`completion/shift1824-*.txt`). The remaining one is deterministic and only at `28 * 5.e-5`: its neighbours pass, and so does a shift that differs from it in the last
  bits (reached by adding 5e-5 repeatedly). Upstream's macOS CI job (named "x64", an arm64 runner) and my macOS arm64 build fail it; the Linux and Windows "x64" jobs pass. ShapeFix does not repair it (the raw result has 2 BOP faults). The cause and a fix are in "#1824's isolated failures" below.
- #1642's test did not "never check" validity: it says the seam result is invalid and does not require otherwise.
- This section first said the completed branch was worse than `IR` on none of the 153 cases. #1507's first-24-edges case is worse (OK to SUSPECT). `tools/cmp.py` had counted any HANG verdict as timing and did not apply the serial re-runs that `report.py` applies, so it hid the case; it now applies them.
- The upstream macOS GTest job is named "(x64)" but is arm64: its runner image is `macos-15-arm64` (job log), the workflow says `runs-on: macos-15`, and the vcpkg triplet is
  `arm64-osx-dynamic`. Earlier text here, and an earlier reply, treated it as x86_64 and called Apple's x86_64 libm what it uses; that was wrong. The failing CI job and the local
  arm64 build are the same architecture. Only the Linux and Windows "x64" jobs, which pass, are x86_64.
- `gtest-summary.tsv` showed one failure too many for every variant with a failing GTest: `matrix.py` counted the "N tests, listed below:" line as a failure. Fixed, and the column recomputed from the raw logs.

**Still open, and not on the branch.**
- **#1761 (7 cases): refused here, built and valid on the shipped kernel.** Carried patch 0059 is not portable: the chain handles stripes that meet exactly by
  merging their contact curves (`MergeEquivalentCurves`), so no zero-width face is left for 0059's `FixStripFace`, which changes nothing on this result
  (`completion/healcheck-1761-y-rib.txt`). The defect is one unorientable face, and needs a fix in the building of that face and not a repair after it.
- #1507's own case (first 24 edges: OK on the shipped kernel, BOP faults with #1507) and #1695 edges 5 + 4: worse than the shipped kernel, not examined.
- #1720 and #1775 (N = 32): the shipped kernel is worse than vanilla 8.0.2; not examined.
- The crash class is untouched: #1631 (3), #1716 (3), #1719, #1727 direct, #1775 (7), #1822 are 16 of 153 on the completed branch (24 on `IR`, 21 on the shipped kernel).
- `Modified()` and `Generated()` name the faces from before the repair, for the faces ShapeFix replaces.
- The DRAW regression grids (`tests/blend`, `tests/chamfer`, `tests/bugs/modalg_*`) were not run locally; upstream CI runs them on a PR.

## #1824's isolated failures: cause and a fix (2026-12-01)

**Symptom.** `CollapsedFreeBoundarySectionSharesEndpoint` fails at one of its 64 shifts, in the macOS GTest job only (named "x64", but an arm64 runner; "Why it shows on macOS" below). Over 601 shifts at 1e-5 steps (`i * 1e-5`, i = -300..300) the
same build fails at two isolated points, +0.00146 and +0.00223, and passes at their neighbours. A failing result has 9 vertices where every passing one has 8
(`completion/collapse-1824-neighbours.txt`): the section end where the fillet collapses onto the arc is two vertices 4e-4 apart instead of one, with overlapping
tolerance spheres, and the two faces that meet there are not orientable.

**Cause.** The end is merged by `isCollapsedSection`, which compares the two end points with the sum of their tolerances when they lie on one arc. Those tolerances are
enlarged or not by earlier steps, so the allowance ranged from 2e-4 to 5.5e-3 over the sweep. The gap between the two ends is the error of a crossing of two pcurves at a
small angle and stays under 4.9e-4 whatever the allowance. Of 1088 decisions 1084 merged; the 4 that did not (two shifts, counted twice) had a gap 3 to 5 percent over
the allowance, and at the test's own shift (aStep = 28) 4.3e-4 over 2.0e-4 because neither point's tolerance had been enlarged (`completion/collapse-gap-sweep.txt`).
`CompParam` is not at fault: it finds one crossing at every shift. The point on the arc is the one that is placed correctly (y = 5 x the shift); the other end is
off by the near-tangent error.

**Why it shows on macOS and not on the other jobs.** On #1824's head only the macOS GTest job fails (named "(x64)" but built and run on arm64: its log says `Image: macos-15-arm64`, the workflow `runs-on: macos-15`, the vcpkg triplet `arm64-osx-dynamic`; `BRepCheck_Analyzer(aFillet.Shape()).IsValid()` is false at shift
0.0014, `BRepFilletAPI_MakeFillet_Test.cxx:922`). The GTest jobs on Linux Clang, Ubuntu GCC (Debug) and Windows MSVC pass, and the other macOS jobs (build, regression, test)
do not run this test. The defect is not specific to macOS. The result is a deterministic function of the exact bits of the shift, and neighbouring doubles disagree:
- `28 * 5e-5`, the test's shift, fails and `140 * 1e-5`, the sweep's 0.0014, one ulp (2.2e-19) higher, passes. That is why the test's failing shift is not among the
  sweep's two. Around 0.0014, 7 of the 25 doubles within 12 ulps are invalid, scattered (`completion/ulp-1824-pr1824-fresh.txt`, rows k = -12..12; the same values in one
  process give the same result, `completion/ulp-1824-pr1824.txt`, so no state is carried between runs).
- Moving all 64 shifts of the test by the same k ulps, for k = -12..12, leaves at least one shift invalid for 8 of the 25 offsets, always at +0.0013 or +0.0014
  (`completion/ulpsweep-test-pr1824.txt`, from `completion/ulpsweep.py`). With the fix none of the 25 does (1600 runs, `completion/ulpsweep-test-fix1824.txt`).
- Arithmetic that differs between platforms in the last bit (math library, compiler, instruction selection) is the same kind of perturbation, so each platform has its own
  set of failing shifts and about a third of them, in this model, include one of the test's 64. The model was first measured on one build (macOS arm64); the other platforms
  are measured in "Across platforms" below.

**Pinned to one libm result (`completion/libm/`).** A dyld interposer (`libmshim.c`) wraps the 23 libm symbols the fillet libraries import, including Apple's paired
sin/cos routine `__sincos_stret`, and can return the correctly rounded result (MPFR, 53 bits) for any of them. On shift 28 of IR + #1824, macOS arm64 (`results-matrix.txt`,
reproduced by `run-matrix.sh`):
- The shim in pass-through mode fails as the unshimmed build does. With every function correctly rounded it passes. With only `__sincos_stret` correctly rounded it passes. With
  everything except `__sincos_stret` correctly rounded it fails. `exp`, `asin`, `acos`, `sin`, `cos`, `hypot` or `pow` alone each fail.
- Apple's libm differs from correct rounding by 1 ulp, never more, on 401 of 394270 `exp` calls, 13 of 394908 `asin`, 42 of 809 `acos`, and 269 sines and 312 cosines of 13141
  `__sincos_stret` calls in that run (calls, not distinct arguments).
- Delta-debugging the 393 distinct differing sincos results (`ddmin.py`) ends at one: `__sincos_stret(2.418807905980401)` returns a cosine of -0.74996659656832487 where the
  correctly rounded value is -0.74996659656832476 (`keycall-results.txt`). Correcting only that result makes shift 28 pass. It is not the only result with that effect:
  trying each of the 393 alone (`singles.py`, `singles-idx28.txt`), 13 flip the outcome (8 cosines, 5 sines) and 380 do not.
- Apple's x86_64 libm, run under Rosetta, returns the same wrong cosine for that argument through `__sincos_stret` and through `cos()`. glibc 2.39 returns the correctly rounded
  one, and so does its `sincos`. Over the whole run glibc is not correctly rounded either (`replay-idx28-glibc.txt`, distinct calls: 11 of 8145 sincos sines, 4 of 8145 cosines,
  192 of 394265 `exp`).
- On Linux (Docker, aarch64, clang 18, glibc 2.39, the same source and cmake options; `linux/`) shift 28 is valid and so are all 64 shifts. The run calls `cos` with that argument
  exactly once. Forcing Apple's value for that one result (`linux/applekey.c`, LD_PRELOAD) makes shift 28 invalid. With the macOS result this is a test from both sides: the
  failure at shift 28 follows that result.

**What it does not show.** A correct libm is not a fix. With every function correctly rounded the test still fails on this build, at +0.0013 instead of +0.0014 (Apple's libm passes
+0.0013). Linux fails too when the shift is moved by a few ulps: 6 of the 25 offsets of the sweep above leave one shift invalid, at +0.0014 (`linux/ulpsweep-test-linux.txt`),
against 8 of 25 on macOS. With the allowance floor all 64 shifts are valid under Apple's libm and under the correctly rounded one. So Apple's libm is why shift 28 fails on macOS,
but the fragility is in the collapse test: one-ulp differences in the math library (and, for all this shows, other platform differences) decide which shifts fall on the wrong
side. Not run in this section: the upstream CI job itself (arm64 like this build, so probably the same trajectory, but it was not shown to reach this argument). The other platforms,
compilers and flags are in "Across platforms" below.
`/usr/bin/timeout` is a protected binary and strips `DYLD_INSERT_LIBRARIES`, so a probe started through it runs on Apple's libm whatever `LIBM_MODE` says; start the probe directly.

The consequence for the fix does not depend on the cause: the same failure, at other shifts, is measured below on Linux, Windows and Intel macOS, so the allowance is not a macOS
workaround, and #1824's test passing on those jobs is not evidence that the collapsed end is handled there.

**Across platforms (GitHub runners, 2026-12-01).** The same probe ran on 14 builds: Apple clang 17 on macOS 15 (arm64 and Intel), clang 18 and gcc 13 on Ubuntu 24.04 (x86_64 and
aarch64), MSVC 19.52 on Windows (x64 and ARM64), and variants of flags and toolchain. Each job builds the fillet libraries from IR + #1824, runs shift 28 alone, the 64 shifts in one
process, the 25 ulp offsets of the sweep above and a scan of 4001 shifts evenly spaced in [-0.004, 0.004] (`completion/ci/probe/scan.py`), then applies the allowance floor, rebuilds
`TKFillet` and runs it again. Raw output is in `completion/ci/runs/`; the tables are made from it by `python3 -I completion/ci/consolidate.py --markdown` (TSV: `consolidated.tsv`).
Actions do not dispatch on the fork (cause not found), so the jobs ran from scratch branches of this repository whose one workflow file checks out the fork commit
(`completion/ci/probe/workflows/`). These are Release builds with the options in the workflows. Upstream's own jobs differ (its GCC job is a Debug build) and were not run.

Before the floor (columns: shift 28 alone; invalid shifts among the test's 64; offsets of 25 that leave one invalid; the scan of 4001; and the scan with the floor, where "crashed" means
the probe process died):

| job | compiler | flags | shift 28 | the 64 shifts | ulp offsets (of 25) | scan: invalid | scan: crashed | with the floor: invalid / crashed |
|---|---|---|---|---|---|---|---|---|
| macos-15-arm64-appleclang | Apple clang 17.0.0 |  | invalid | 1 | 8 | 11 | 1 | 0 / 1 |
| macos-15-intel-appleclang | Apple clang 17.0.0 |  | valid | 0 | 1 | 12 | 3 | 0 / 3 |
| ubuntu-24.04-x64-clang | clang 18.1.3 |  | valid | 0 | 0 | 10 | 0 | 0 / 0 |
| ubuntu-24.04-x64-gcc | gcc 13.3.0 |  | valid | 0 | 0 | 10 | 0 | 0 / 0 |
| windows-11-arm-arm64-msvc | MSVC 19.52.37029 |  | valid | 0 | 0 | 9 | 1 | 0 / 1 |
| windows-2025-x64-msvc | MSVC 19.52.37029 |  | valid | 0 | 0 | 8 | 1 | 0 / 1 |
| macos-15-arm64-contract-off | Apple clang 17.0.0 | `-ffp-contract=off` | valid | 0 | 0 | 10 | 1 | 0 / 1 |
| macos-15-intel-mfma | Apple clang 17.0.0 | `-mfma` | valid | 0 | 3 | 11 | 2 | 0 / 2 |
| ubuntu-24.04-arm-clang18-contract-off | clang 18.1.3 | `-ffp-contract=off` | valid | 0 | 0 | 10 | 0 | 0 / 0 |
| ubuntu-24.04-arm-clang18-default | clang 18.1.3 |  | valid | 0 | 6 | 8 | 0 | 0 / 0 |
| ubuntu-24.04-arm-gcc13-default | gcc 13.3.0 |  | valid | 0 | 0 | 10 | 0 | 0 / 0 |
| ubuntu-24.04-arm-llvm-latest-default | clang 22.1.8 |  | valid | 0 | 6 | 8 | 0 | 0 / 0 |
| ubuntu-24.04-x64-clang18-mfma | clang 18.1.3 | `-mfma` | valid | 1 | 2 | 8 | 1 | 0 / 1 |
| ubuntu-24.04-x64-gcc13-mfma | gcc 13.3.0 | `-mfma` | valid | 0 | 0 | 14 | 0 | 0 / 0 |

- **Every build has failing shifts, 8 to 14 of 4001 (0.2 to 0.35 percent), and none has them with the floor.** Platform, architecture, libm, compiler and flags change which shifts fail
  and change the count only a little. 81 distinct shifts fail over the 14 builds and 27 of them fail on two or more.
- **The test's own 64 shifts show it on 2 builds of 14**: macOS arm64 (+0.0014) and x86_64 clang with `-mfma` (+0.0013). Moving all 64 by the same few ulps finds an invalid shift on 6
  builds. A pass of #1824's test on a platform therefore says little.
- **+0.002606 is invalid on 10 of the 14 builds**, on Apple clang, clang, gcc and MSVC, on x86_64 and arm64, including every default-flag job of the first six rows. The four that pass it
  are the three aarch64 Linux builds with default flags and gcc 13 with `-mfma`. It is the exact double of the literal `0.002606` (the scan writes a value as its shortest round-trip
  form, and 0.002606 is its own), so it can go into the test as written. Without the floor a test that carries it fails on every row of the first six.
- **libm**: at the key argument `cos(2.418807905980401)` Apple's libm (arm64 and Intel) and the Windows UCRT (x64 and ARM64) return -0.74996659656832487, glibc 2.39 returns the correctly
  rounded -0.74996659656832476 (`results-orig.txt`, section "cos(...)"). Shift 28 is valid on Intel macOS and on both Windows builds all the same, so the libm result alone does not decide it.
- **Fused multiply-add on the failing macOS arm64 build**: with `-ffp-contract=off` (the same Apple clang and libm) shift 28 is valid, all 64 shifts are valid and 0 of 25 offsets leave an
  invalid shift, so on that build the failure at shift 28 needs both Apple's cosine (previous section) and contraction. The scan with contraction off still has 10 invalid shifts and 1 crash.
  `-mfma` on x86_64 moves the set and does not clear it: clang gets 1 invalid of the 64 and 2 offsets (0 and 0 without), gcc's scan goes from 10 to 14, Intel macOS gets 3 offsets (1 without).
  The fused-instruction census of those `-mfma` rows reads 0 because its pattern did not match x86 mnemonics (fixed in `ci-probe/run.sh` for later runs); that the flag took effect is shown by the
  changed results, and the census was not rerun on them.
- **Toolchain**: clang 18 and clang 22.1.8 (apt.llvm.org) on aarch64 Linux fail the same 8 shifts of the scan and the same 6 offsets. gcc 13 on the same machine fails 10 shifts of the scan, none of them
  in common with clang 18's 8, and `-ffp-contract=off` gives 10 with 1 in common. A different compiler family or flag changes the set; a newer release of the same family did not. OCCT's build
  pins no compiler (`adm/cmake/occt_defs_flags.cmake` adds `/fp:precise` for MSVC and `-O3 -fomit-frame-pointer` for GNU and Clang, and no contraction option), so the choice is the user's.
- **Compiler age**: the instruction chosen for `a * b + c` at -O2 on aarch64 (`completion/ci/contraction-probe/`): clang 10 (Ubuntu 20.04) emits `fmul` and a separate add, clang 14 and 18
  and gcc 9, 11 and 13 emit `fmadd`. An older clang therefore does not fuse on aarch64, so it would not show the failure at shift 28 on that architecture, and the scan would still find
  invalid shifts there (the `-ffp-contract=off` row has 10). The default moved between clang 10 and 14 and newer releases do not move it back (clang 22.1.8 above). Neither an older nor a
  newer toolchain removes the defect.
- **Crashes**: with the floor alone the probe process still dies at some shifts (last column): +0.002274 on macOS arm64 and on x86_64 clang with `-mfma`; +0.00335, +0.00356 and +0.003678 on
  Intel macOS; +0.00256 and +0.003374 on Intel macOS with `-mfma`; +0.002638 on macOS arm64 with contraction off; +0.00365 on both Windows builds. None on the Linux default builds. On macOS arm64 at
  +0.002274 a debug build with a SIGSEGV handler (`completion/crash/`) stops in `ChFi3d_FilBuilder::SplitSurf` reading `Line->Point(ii)` with `ii` = 41 for a line of 40 points
  (`completion/crash/splitsurf-debug-run-arm64.txt`): the loop that skips points whose parameter is within `PConfusion` of the previous one can end with `ii` = `Nbpnt` + 1, and the line after it indexes the line without a check. The guard
  (`completion/1824-splitsurf-guard.patch`) breaks out of the loop when `ii > Nbpnt`. IR alone throws at +0.002274 on macOS arm64 (`completion/crash/ir-vs-collect-at-0.002274-arm64.txt`); the other shifts
  and platforms were not checked on IR, and on the other platforms the cause was not traced (no stack trace was taken there).

With the allowance floor and the `SplitSurf` guard both applied before the build (`completion/ci/probe/workflows/probe-1824-final*.yml`), every job has 0 invalid and 0 crashed
shifts of 4001, shift 28 and all 64 shifts valid, and 0 of 25 offsets with an invalid shift:

| job | compiler | shift 28 | the 64 shifts | ulp offsets (of 25) | scan of 4001: invalid | scan of 4001: crashed |
|---|---|---|---|---|---|---|
| macos-15-arm64-appleclang | Apple clang 17.0.0 | valid | 0 | 0 | 0 | 0 |
| macos-15-intel-appleclang | Apple clang 17.0.0 | valid | 0 | 0 | 0 | 0 |
| ubuntu-24.04-arm-clang | clang 18.1.3 | valid | 0 | 0 | 0 | 0 |
| ubuntu-24.04-x64-clang | clang 18.1.3 | valid | 0 | 0 | 0 | 0 |
| ubuntu-24.04-x64-gcc | gcc 13.3.0 | valid | 0 | 0 | 0 | 0 |
| windows-11-arm-arm64-msvc | MSVC 19.52.37029 | valid | 0 | 0 | 0 | 0 |
| windows-2025-x64-msvc | MSVC 19.52.37029 | valid | 0 | 0 | 0 | 0 |

**Fix.** The allowance for two ends on one arc is at least ten times the 3D tolerance (`completion/1824-collapse-allowance.patch`, four lines in
`ChFi3d_Builder_2.cxx`, plus 0.00223 among the shifts of the test that collapse). 1e-3 is about twice the largest gap seen. The floor is empirical: it covers the observed
scatter and not a derived bound, and a section whose ends lie on one arc and within 1e-3 of each other is collapsed at the 3D resolution the builder works to, to within a factor of ten. A derived bound would
need the angle between the pcurve and the arc at the end, which the common points do not carry.

**Second change, from the scan: a guard in `SplitSurf`** (`completion/1824-splitsurf-guard.patch`, five lines in `ChFi3d_FilBuilder.cxx`). At some shifts #1824 gets the builder as far as
`ChFi3d_FilBuilder::SplitSurf` where IR throws earlier (`completion/crash/ir-vs-collect-at-0.002274-arm64.txt`, one shift on one build). There, step (1.2) skips the points whose parameter is
within `PConfusion` of the previous one and can end with `ii` = `Nbpnt` + 1, and `Line->Point(ii)` is read without a check. The skip loop and that read are IR's own code, which #1824 does not
touch; #1824 only makes the path reachable. The guard leaves the loop when `ii > Nbpnt`. The floor alone leaves these crashes (the last column of the first table); `ch5` has both.

**The test** gets one more shift, 0.002606, which is invalid without the floor on 10 of the 14 builds (the first table), among them the four platform and compiler pairs of upstream's GTest jobs (as Release builds here). The shifts the fork's
test already had were found on macOS arm64. The scan values are exact doubles, so the literal reproduces what the scan ran.

**Measured** (variants `fix1824`: IR + #1824 + the fix; `ch4`: the fork branch tip; `ch4t`: the extra shift and no fix; `ch5`, `ch5t`, `ch6`, `ch6t`: the guard and the new test shift, below):
- the 64 shifts of the test: 64 valid (IR + #1824: 63, one invalid); the 601-shift sweep: 601 valid (2 invalid before);
- `ch4t` fails on both 0.0014 and 0.00223, `ch4` and `fix1824` pass: the GTests are 185 of 185 on `ch4` and 84 of 84 on `fix1824`;
- the 153 reproducers: no case changes between IR + #1824 and `fix1824` (the four that read as HANG are 60 s timeouts at a host load of 200 or more, and #1746 is a timing
  curve), and none between `ch3` and `ch4` (its six HANG rows are 60 s timeouts at a host load of about 350; two are #1761, whose repair step runs a BOP check that takes seconds);
- `ch5t` (`ch4` + the shift 0.002274, no guard): the GTest process dies inside `CollapsedFreeBoundarySectionSharesEndpoint`, with no result line (`by-variant/ch5t/gtest-summary.txt`). `ch5`
  (the guard): 185 of 185. Over the 153 reproducers `ch5` equals `ch4` on 151 and the other two are #1761 rows that read HANG (60 s, host load) on `ch4` and refused on `ch5`: none better, none worse.
  A scan of 4001 shifts on `ch5`'s libraries on macOS arm64: 0 invalid, 0 refused, 0 crashed (`completion/crash/scan-guarded-arm64.txt`);
- `ch6t` (IR + #1824 + only the shift 0.002606): the collapsed-section test fails at 0.0014 and at 0.0026059999999999998, and the other 83 tests of the filter pass
  (`by-variant/ch6t/`). `ch6` (`ch5` + that shift in the test): the test passes and the filter is 185 of 185 (`by-variant/ch6/`). `ch6` differs from `ch5` in the test file only, so the 153
  reproducers were not rerun for it;
- the final candidate on 7 jobs: 0 invalid and 0 crashed of 4001 on every one (the second table above). Each job built IR + #1824 with `fix.patch` and `1824-splitsurf-guard.patch` applied and
  nothing else of the fork branch (`completion/ci/probe/fix.patch` is the source hunk of the floor), and ran the probe, which replays the test's construction shift by shift; none of them ran the GTest binary.

**Debug prints** that produced the diagnosis: `completion/1824-debug-prints.patch` (the collapse decision, `CompParam`, the on-arc positions), driven by
`completion/collapse-1824-diag.cxx` (`idx N`, `fine LO HI STEP`, `vals X Y`, `VERTS=1` for the vertex list).
