# OCCTSwift#3608 ground truth: which side a chamfer measures its first distance on

`occt_3608_chamfer_reference_face.mm` runs every `BRepFilletAPI_MakeChamfer` call that takes a
reference face and measures the setback of the result from the chamfered edge on each of its two
faces. `probe-output.txt` is its full output on the pinned kernel (OCCT V8_0_2 plus the carried
patches, `macos-arm64`). It also reads the builder's private `myEdgeFirstFace`, the face of each
contour edge the first distance is measured on (the `first [...]` column).

## Compile and run

```bash
XC=Libraries/OCCT.xcframework      # or .build/artifacts/<package>/OCCT/OCCT.xcframework
clang++ -std=c++17 -ObjC++ -w -I"$XC/macos-arm64/Headers" -L"$XC/macos-arm64" -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ \
  Scripts/repro/3608/occt_3608_chamfer_reference_face.mm -o /tmp/occt_3608
/tmp/occt_3608 > Scripts/repro/3608/probe-output.txt
```

## What it shows

| Call | A face of the edge | A face beside another edge of the contour | A face on neither side |
|---|---|---|---|
| `Add` (two distances), `AddDA` | measured from it | silently the first face of the edge | the same, silently |
| `SetDists` | see below | see below | throws |
| `SetDistAngle` | the contour's first side, whichever face is named | the same | throws |
| `SetDist` | the distance is the same on both sides | the same | throws |

`PerformElement` (`ChFi3d_Builder_1.cxx`) takes the given face only when it is the edge's second
face, else the first face of the edge-face map. The side it holds as first is `myEdgeFirstFace`.

`SetDists` (`ChFi3d_ChBuilder.cxx`) swaps the two distances by comparing the named face with the
first face of the contour's first edge in the edge-face map, not with `myEdgeFirstFace`. The two
differ, and the distances come out exchanged:

- after an `Add` that named the edge's second face (box: `Add(1,2,e,B)` then `SetDists(1,2,1,B)`
  puts 1 on A);
- on an open tangent chain, where the contour's first edge is not the edge that was added, even
  after an add that named no face.

`SetDistAngle` finds the face, swaps its two local face variables, initialises the adaptors twice
and calls `SetDistAngle(Dis, Angle)` with neither. It was the same in upstream `master` on
2026-12-17, and no upstream issue or pull request was found for it.

The bridge therefore takes the side from `myEdgeFirstFace`: `Add` and `AddDA` are given the face of
the edge on the named face's side, `SetDists` is given the first face of the contour's first edge
and the distances in contour order, and `SetDistAngle` is refused for the other side. A face on no
edge of the contour, or on both sides of it, is refused everywhere.

## OCCT's own callers

The only callers of `BRepFilletAPI_MakeChamfer` in the OCCT tree are the DRAW `chamf` commands
(`BRepTest_ChamferCommands.cxx`), which pass the user's face through, and the GTests, which pass a
face of the edge. None calls a setter. The rule applied for what a reference face is comes from the
setters themselves, which accept a face "common to any of edges of the contour".
