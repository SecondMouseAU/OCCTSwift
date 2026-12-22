# OCCTSwift#3614 ground truth: a chamfer add for an edge that gets no contour

`occt_3614_chamfer_no_contour.mm` makes the adds `ChamferBuilder.addEdge` and
`Shape.chamferedTwoDistances` / `chamferedDistAngle` make, for an edge OCCT makes no chamfer contour
of, and prints what the maker holds and what `Build` does. `probe-output.txt` is its output on the
pinned kernel (OCCT V8_0_2 plus the carried patches, `macos-arm64`).

## Compile and run

```bash
XC=Libraries/OCCT.xcframework      # or .build/artifacts/<package>/OCCT/OCCT.xcframework
clang++ -std=c++17 -ObjC++ -w -I"$XC/macos-arm64/Headers" -L"$XC/macos-arm64" -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ \
  Scripts/repro/3614/occt_3614_chamfer_no_contour.mm -o /tmp/occt_3614
/tmp/occt_3614 > Scripts/repro/3614/probe-output.txt
```

## What it shows

The fixture is a 10 mm box whose four upright edges are rounded at 2 (volume 965.6637). The line
where a round meets a side plane joins two tangent faces.

- `Add(1,2,e,f)`, `AddDA(1,30,e,f)` and `Add(1,e)` for that edge leave `Contour(e)` at 0 and
  `NbContours()` at 0, and throw nothing. `Build` throws "There are no suitable edges for chamfer or
  fillet".
- Added after the front rim edge, the same three calls change nothing: `Build` is done with the
  volume of the rim alone (931.1917 for two distances, 955.7125 for distance and angle), and
  `Contour(tangent)` is still 0.
- An edge of another box behaves the same way: `Contour` 0, no throw, and the rim alone builds
  (948.4277).

`ChFi3d_ChBuilder::Add` does its work inside `if (!Contains(E) && myEFMap.Contains(E))` and only
when `PerformElement` answers true, so a declined edge or one the shape does not hold falls through
with no result for the caller to read except `Contour(E)`.

The bridge reads that: an add that leaves `Contour(edge)` at 0 is refused and not recorded.
