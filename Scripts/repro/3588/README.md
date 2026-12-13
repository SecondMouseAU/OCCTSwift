# OCCTSwift#3588 ground truth: a `BRepFilletAPI_MakeFillet` or `MakeChamfer` that has already run

`occt_3588_reused_blend_maker.mm` runs each case in its own forked child, so a SIGSEGV is a line of
output and not the end of the probe. `probe-output.txt` is its full output on the pinned kernel
(OCCT V8_0_2 plus the carried patches, `macos-arm64`). The input is a 20 mm box, volume 8000.

## Compile and run

```bash
XC=Libraries/OCCT.xcframework      # or .build/artifacts/<package>/OCCT/OCCT.xcframework
clang++ -std=c++17 -ObjC++ -w -I"$XC/macos-arm64/Headers" -L"$XC/macos-arm64" -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ \
  Scripts/repro/3588/occt_3588_reused_blend_maker.mm -o /tmp/occt_3588
/tmp/occt_3588 > Scripts/repro/3588/probe-output.txt
```

## What it shows

| Calls on one maker | Result |
|---|---|
| build, build, 9 to 12 edges | SIGSEGV |
| build, build, 1 to 8 edges, or with `Reset()` between | the input box, `IsDone()` true |
| build, `Reset()`, `SetRadius(3, 1, edge)`, build | radius ignored, the input box |
| build, `SetRadius(3, 1, edge)`, `Radius(1)` | throws `Spine is not constant` |
| build, `SetRadius` at a vertex | SIGSEGV |
| corner blend built, `Add` a fourth edge | `NbContours()` unchanged, `Contour(edge)` 0 |
| corner blend built, `Remove` an edge in no contour | SIGSEGV |
| `ResetContour(1)`, `Reset()` | SIGSEGV |

A new maker given the same calls is correct in each of them. The bridge therefore records the calls
that change a builder and makes a new maker from the record instead of touching one that has run
(`OCCTBlendBuilderState`, `Sources/OCCTBridge/src/OCCTBridge_Internal.h`).

`Simulate` on a built maker is safe and is left on it: history, surface counts and status read the
same afterwards.

## The kernel

`ChFi3d_Builder::Compute` calls `UpdateTolesp()`, which reads the spine of every stripe, before
`Reset()`, which removes the spineless corner stripes a previous run left. And the builder keeps one
`TopOpeBRepBuild_HBuilder` from its constructor, of whose state `Perform` clears only part. Those are
the causes of the first two rows. Neither is patched here.
