# OCCTSwift#3590 ground truth: `Simulate` and `Build` on a fillet contour with no radius

`occt_3590_simulate_without_radius.mm` runs each case in its own forked child, so a SIGSEGV is a line
of output and not the end of the probe. `probe-output.txt` is its full output on the pinned kernel
(OCCT V8_0_2 plus the carried patches, `macos-arm64`). The input is a 10 mm box, or the same box with
its vertical edges filleted at 2, whose top is a closed chain of eight tangent edges. `radii=[...]`
is `Radius(1, E)` for each edge of contour 1, read before the call.

## Compile and run

```bash
XC=Libraries/OCCT.xcframework      # or .build/artifacts/<package>/OCCT/OCCT.xcframework
clang++ -std=c++17 -ObjC++ -w -I"$XC/macos-arm64/Headers" -L"$XC/macos-arm64" -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ \
  Scripts/repro/3590/occt_3590_simulate_without_radius.mm -o /tmp/occt_3590
/tmp/occt_3590 > Scripts/repro/3590/probe-output.txt
```

## What it shows

| Contour 1 holds | `Simulate(1)` | `Build()` |
|---|---|---|
| no radius: `ResetContour`, or `Add(E)` alone | SIGSEGV | SIGSEGV |
| a radius at one vertex only | returns, 1 surface | done |
| a radius on one edge of the chain only | returns, 8 surfaces | done |
| a radius at a vertex that is not on the contour | returns | done |
| radius 0 or -1 | throws | not done |

So the crash condition is a contour with no radius at all. A per-edge test is not the same
condition: a chain given one radius answers 0 for seven of its eight edges, and both calls take it.
`Build`'s guard was such a test until #3604 (`Scripts/repro/3604/`).

`BRepFilletAPI_MakeChamfer::ResetContour` leaves the distance in place, and both calls succeed.

## Where it faults

Both calls stop in `ChFiDS_FilSpine::Reset(bool)`, reached from
`ChFi3d_Builder::PerformSetOfKPart` under `Simulate` and from `ChFi3d_Builder::Reset` under
`Build`. With `AllData` false it "completes" the radius list:

```cpp
gp_XY FirstUandR = parandrad.First();
gp_XY LastUandR  = parandrad.Last();
```

with no test for an empty list.
