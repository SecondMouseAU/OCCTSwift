# OCCTSwift#3615 ground truth: a chamfer add for an edge already in a contour

`occt_3615_chamfer_repeated_add.mm` makes a first add for an edge and then a second, and prints
the contour the maker holds and the volume `Build` removes. `probe-output.txt` is its output on the
pinned kernel (OCCT V8_0_2 plus the carried patches, `macos-arm64`).

## Compile and run

```bash
XC=Libraries/OCCT.xcframework      # or .build/artifacts/<package>/OCCT/OCCT.xcframework
clang++ -std=c++17 -ObjC++ -w -I"$XC/macos-arm64/Headers" -L"$XC/macos-arm64" -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ \
  Scripts/repro/3615/occt_3615_chamfer_repeated_add.mm -o /tmp/occt_3615
/tmp/occt_3615 > Scripts/repro/3615/probe-output.txt
```

## What it shows

The fixture is a 10 mm box and its edge 0, which is 10 mm long, so a symmetric chamfer of `d`
removes `5 d^2`.

- The second add changes nothing and throws nothing, whichever kind it is: after `Add(1,e)`, the
  calls `Add(3,e)`, `Add(1,2,e,f)` and `AddDA(2,30,e,f)` all leave the symmetric distance 1 and
  5.0 removed.
- It holds for the other first adds as well: `Add(1,2,e,f)` then `Add(3,e)` keeps the two
  distances (10.0 removed), and `AddDA(2,30,e,f)` then `Add(3,e)` keeps the distance and angle
  (11.547 removed).

`ChFi3d_ChBuilder::Add` does its work inside `if (!Contains(E) && myEFMap.Contains(E))`, so an edge
that is in a contour (or a chain's contour) falls through with nothing for the caller to read.

The bridge reads `Contour(edge)` first: the call stands only when that contour already measures
what it asks, and is refused otherwise. #3608 gave the three face-taking adds the same rule; this is
the symmetric add, which takes no face.
