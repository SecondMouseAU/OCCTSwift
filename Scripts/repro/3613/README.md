# OCCTSwift#3613 ground truth: bad blend radii and chamfer distances

`blend_radius_probe.swift` calls every fillet, blend and chamfer entry point with -1, 0, NaN and
+infinity and prints what came back. `probe-output.txt` is its output before the fix, on the pinned
kernel (OCCT V8_0_2 plus the carried patches, `macos-arm64`).

## Run

```bash
cp Scripts/repro/3613/blend_radius_probe.swift Tests/OCCTModelingTests/ZZProbe.swift
env -u OCCTSWIFT_BRIDGE_PREBUILT swift build --build-tests
PROBE=add swift test --skip-build --filter ZZProbe      # one case per process
rm Tests/OCCTModelingTests/ZZProbe.swift
```

`PROBE_CONTROL=1` replaces the four bad values with 1. The case names are the `switch` labels.

## What it shows

- `FilletBuilder` and `ChamferBuilder` adds and setters answered `true` for every bad value, and
  `build()` then answered nil.
- A NaN beside a good radius in `addEdge(_:radius1:radius2:)` and `setTwoRadii` built a solid.
- A 0 at one end of those two, and at a vertex, builds a valid solid, so it is kept.
- `filletedAll2D` returned the wire unchanged for NaN and infinity.
- `chamfer2dEdges` returned an edge for a negative distance.
- `biTgteBlend` returned a shape for a negative radius. OCCT uses the sign as the side to roll on
  (`BiTgte_Blend.cxx:1303`), so it is kept.
- `setLaw` never changes the build, whatever the law holds (documented on the method).
- The other free functions already answered nil.

## OCCT's own callers

`BRepTest_FilletCommands.cxx:184-190` (`blend`), `rollingball` in the same file, and
`BRepTest_Fillet2DCommands.cxx:119-143` pass the parsed number to the kernel unchecked and read
`IsDone` or `Status` afterwards.
