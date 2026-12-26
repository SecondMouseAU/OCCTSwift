#!/bin/bash
# #3746: a circle swept with the Frenet trihedron along one edge whose curvature vector turns at a
# knot comes out narrowed there, with no error. The same curve as one edge per piece is right.
#
# Usage, from the repository root:
#   Scripts/repro/3746/run.sh <OCCT.xcframework>
#
# probe.cxx: the issue's line on a cylinder (five edges against one edge, with the approximation's
# tolerance and segment count raised), worst distance of the swept face from the spine against the
# radius 1, and the volume. spines.cxx: planar and straight-plus-bend spines, one edge against one
# edge per piece against the split the bridge applies, under both Frenet trihedrons.
set -u

XCF="${1:?usage: run.sh <OCCT.xcframework>}"
K="$XCF/macos-arm64"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
LINK=(-L "$K" -lOCCT-macos -framework Foundation -framework AppKit -lz -lc++)

for f in probe spines; do
  clang++ -std=c++17 -w -O2 -I "$K/Headers" "$HERE/$f.cxx" "${LINK[@]}" -o "$WORK/$f" || exit 1
  "$WORK/$f"
done
rm -rf "$WORK"
