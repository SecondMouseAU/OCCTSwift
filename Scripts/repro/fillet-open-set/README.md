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
- **#1754 and #1772 fix exactly the same six cases** (#691, #692, #694, #899, #900, #1569): one defect, two PRs. #1824 improves nine cases and also
  makes an existing `IR` test fail: `BRepFilletAPI_MakeFilletTest.CollapsedFreeBoundarySectionSharesEndpoint` passes on `IR` and fails with #1824 alone
  (the result becomes BRepCheck-invalid). #1642 turns the valid #737 chamfer result invalid; #1823 alone turns the #1533 corner case invalid.
- **#1642 and #1669 conflict.** `FilletCornerExtendedAlongSeam` (#1642's own test) passes with #1642 alone and fails with #1642 + #1669. On `IR` + #1642
  its first case builds a BRepCheck-invalid result (also invalid after SameParameter) that the test never checks, only the volume
  (`results/ir-queue/seam-1642-first-case-probe.cxx`, `interaction-1642-combinations.log`).
- **#1623's source change is obsolete**: upstream #1708 (2026-11-21) is the same two lines. `t1623` (the test alone) passes on `IR`; `t1623r` (#1708
  reverted) dies in the test with a signal.
- **`IR` is not a strict improvement over 8.0.2 for fillets**: vanilla 8.0.2 is better than bare `IR` on 20 cases and worse on 5. Our carried patches
  help on 12 cases against vanilla 8.0.2 (#1177, #1533, #1673, #1761) and are worse on 3 (#737, #1720, #1775, not examined).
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
