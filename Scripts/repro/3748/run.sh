#!/bin/bash
# #3748: what surface BRepFilletAPI_MakeFillet builds between a sphere and another face.
#
# Usage, from the repository root:
#   Scripts/repro/3748/run.sh <OCCT.xcframework>
#
# results-pinned.txt is that run on kernel-8.0.2-c3. results-ir.txt is the same probe.cxx linked
# against a static build of upstream IR at 1575cce2cd with no carried patches.
set -eu

K="${1:?usage: run.sh <OCCT.xcframework>}/macos-arm64"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

clang++ -std=c++17 -w -O1 -I "$K/Headers" "$HERE/probe.cxx" -L "$K" -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ -o "$WORK/probe"
"$WORK/probe"
