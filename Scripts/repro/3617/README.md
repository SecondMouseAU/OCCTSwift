# OCCTSwift#3617 ground truth: blend requests OCCT ignores without saying so

`occt_3617_dropped_requests.mm` makes the adds `FilletBuilder.addEdge` and
`Shape.chamferedWithFullHistory` make, and prints what the maker holds and what `Build` does.
`probe-output.txt` is its output on the pinned kernel (OCCT V8_0_2 plus the carried patches,
`macos-arm64`).

## Compile and run

```bash
XC=Libraries/OCCT.xcframework      # or .build/artifacts/<package>/OCCT/OCCT.xcframework
clang++ -std=c++17 -ObjC++ -w -I"$XC/macos-arm64/Headers" -L"$XC/macos-arm64" -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ \
  Scripts/repro/3617/occt_3617_dropped_requests.mm -o /tmp/occt_3617
/tmp/occt_3617 > Scripts/repro/3617/probe-output.txt
```

## What it shows

| Request | What OCCT does | Dropped |
|---|---|---|
| `addEdge`, edge between tangent faces | no contour, no throw | yes, refused |
| `addEdge`, edge of another shape | no contour, no throw | yes, refused |
| second `addEdge`, same edge of a contour | the new radius replaces the old one | no |
| second `addEdge`, another edge of the chain | sets a radius on that edge, the volume changes | no |
| `chamferedWithFullHistory`, tangent edge beside a good one | the good one is chamfered, the tangent one stays sharp | yes, refused |
| `chamferedWithFullHistory`, an edge twice, or two edges of one chain | one contour with the asked distance | no |

`BRepFilletAPI_MakeFillet::Add(R, E)` is `myBuilder.Add(E)` followed by `SetRadius(R, IC, IinC)`
when the edge is in a contour, which is why a second fillet add takes effect where a second chamfer
add (#3615) does not.
