#!/bin/bash
# #3612: compile and run probe.mm against the kernel SwiftPM resolved. From the repo root, after one
# `swift package resolve` or `swift build`. Output in transcript.txt.
set -eu
XCF=$(echo .build/artifacts/*/OCCT/OCCT.xcframework/macos-arm64)
out=$(mktemp -d)/occt_probe
clang++ -std=c++17 -ObjC++ -w \
  -I"$XCF/Headers" -L"$XCF" \
  -lOCCT-macos -framework Foundation -framework AppKit -lz -lc++ \
  Scripts/repro/3612/probe.mm -o "$out"
"$out"
