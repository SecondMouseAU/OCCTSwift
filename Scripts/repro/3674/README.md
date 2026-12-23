# OCCTSwift#3674 ground truth: `BiTgte_Blend` rolls past the edge it is given

`probe.mm` calls `SetEdge` with one edge and `Perform`, on a box, an L shaped solid and a box with a
square pocket, with and without stopping faces on every face that does not border the edge.
`probe-output.txt` is its output on the pinned kernel (OCCT V8_0_2 plus the carried patches,
`macos-arm64`). `vol` is `BRepGProp::VolumeProperties` of the returned shell, which means little
where `freeEdges` is not 0.

## Run

```bash
L=Libraries/OCCT.xcframework/macos-arm64
clang++ -std=c++17 -ObjC++ -w -I$L/Headers -L$L Scripts/repro/3674/probe.mm -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ -o /tmp/probe3674 && /tmp/probe3674
```

## What it shows

- The ball does not stop at the edge it starts on. A box, one edge, radius -1: 20 blend surfaces,
  26 faces, every edge and corner. The pocket, one floor or wall edge, radius 1: 16 blend surfaces.
  So it is not a matter of the sign.
- The sign picks the side. Positive rounds a concave edge and does nothing on a convex one,
  negative the reverse.
- Stopping faces (`SetStoppingFace`) keep the blend to one surface, but the shell then has 6 free
  edges: the faces at the ends of the edge are not trimmed to it. So the bridge cannot add them on
  the caller's behalf.
- `BiTgte_Blend.hxx` gives `SetStoppingFace` as "a face on which the fillet must stop", so rolling
  on is the class's design. Its only other caller in OCCT, the DRAW `rollingball` commands
  (`BRepTest_FilletCommands.cxx`), passes stopping faces through from the user.

The behaviour is documented on `Shape.biTgteBlend` and pinned by `BiTgteBlendTests`.
