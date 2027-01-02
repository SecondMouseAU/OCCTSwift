---
name: ground-truth-probe
description: Compile and run a ground-truth C++ probe against the OCCT xcframework, and verify an OCCT symbol exists in the static library. Use before wrapping a new OCCT class.
---

## Compile a Ground Truth C++ Test

```bash
clang++ -std=c++17 -ObjC++ -w \
  -I"Libraries/OCCT.xcframework/macos-arm64/Headers" \
  -L"Libraries/OCCT.xcframework/macos-arm64" \
  -lOCCT-macos -framework Foundation -framework AppKit -lz -lc++ \
  Scripts/repro/<issue>/probe.mm -o /tmp/occt_probe
/tmp/occt_probe
```

Put the probe under `Scripts/repro/<issue>/` rather than `/tmp`, so the evidence survives the
session that produced it.

## Verify OCCT Symbols

```bash
nm -C Libraries/OCCT.xcframework/macos-arm64/libOCCT-macos.a 2>/dev/null | grep "ClassName" | head -5
```


Moved out of `CLAUDE.md` so it loads on demand rather than in every session.
