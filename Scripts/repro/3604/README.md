# OCCTSwift#3604 ground truth: what `Build()` does with each state of a contour's radius list

`occt_3604_build_radius_states.mm` puts a fillet contour's radius list into one state per row, then
calls `Build()` in a forked child, so a SIGSEGV or a hang is a line of output and not the end of the
probe. `probe-output.txt` is its full output on the pinned kernel (OCCT V8_0_2 plus the carried
patches, `macos-arm64`).

Shapes:

| name | contour | input volume |
|---|---|---|
| `box-edge` | one edge of a 10 mm box | 1000 |
| `closed-8` | the top rim of a 20 mm box with all four upright edges rounded at 4 | 7725.310 |
| `open-5` | the same rim with two upright edges rounded, so the chain has two free ends | 7862.655 |
| `circle` | the top edge of a cylinder, radius 10, height 10 | 3141.593 |
| `two` | two parallel edges of a 10 mm box, one contour each | 1000 |

Each row also says what two guards decide: `per-edge` is the #3367 test, a positive radius on every
edge, and `contour` is the #3604 test, a radius somewhere on every contour and no constant radius at
or below zero.

## Compile and run

```bash
XC=Libraries/OCCT.xcframework      # or .build/artifacts/<package>/OCCT/OCCT.xcframework
clang++ -std=c++17 -ObjC++ -w -I"$XC/macos-arm64/Headers" -L"$XC/macos-arm64" -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ \
  Scripts/repro/3604/occt_3604_build_radius_states.mm -o /tmp/occt_3604
/tmp/occt_3604 > Scripts/repro/3604/probe-output.txt
```

## What it shows

303 cases. Five end in a signal, all of them a contour with no radius, and both guards refuse all
five. Nothing hangs. The `contour` test refuses nothing the `per-edge` test admits, and admits 180
cases it refuses.

| newly admitted state | `Build()` |
|---|---|
| one radius on one edge of a chain, any edge | the solid a constant radius gives |
| one radius at one vertex, any vertex | the solid a constant radius gives |
| radii at two vertices, or two radii on one edge | a variable fillet, or not done |
| explicit 0, -1, infinity or 1e300 on one edge or vertex among positive ones | not done, except the next row |
| explicit 0 on one edge of the open chain | done, `BRepCheck` invalid, which the bridge rejects |
| NaN on one edge or vertex among positive ones | the constant-radius solid; single edges did this already |

`Build()` called on a radius that is zero, negative or NaN all along the contour answers not done. The
bridge still refuses a constant radius at or below zero, or NaN, without calling it.

## Can the three reads miss a radius?

The bridge has no per-vertex reader: `BRepFilletAPI_MakeFillet` offers `IsConstant(IC)`, `Radius(IC)`
and `Radius(IC, E)`. The last section of the output assigns none, 0, 1 or 2 to every vertex of each
chain, in both write orders, 139304 states in all, and none has a radius the predicate misses or a
radius it reports where none was given. Every entry sits at the abscissa of a vertex of the contour,
so a list whose values differ has an edge that reads one of them or throws. That is why the setters
below must refuse anything off the contour.

## The two writes the per-edge test hid

`SetRadius(R, IC, E)` and `SetRadius(R, IC, V)` do not test that the contour holds the edge or the
vertex. `ChFiDS_FilSpine::Index(E)` answers 0 for an edge it does not hold, so the radius is written
at the abscissae 0 and 1, and `ChFiDS_Spine::Absc(V)` answers -1 for such a vertex and the radius is
stored there. Neither reports anything. The result can be a valid solid at the wrong radius
(`Add(1), foreign vertex=3` and `Add(1), foreign EDGE=3`), and on a single edge it was already
reachable before #3604. The bridge now refuses both.
