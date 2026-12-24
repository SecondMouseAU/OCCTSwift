#!/bin/bash
# #3720: BRepOffsetAPI_MakePipeShell with several sections misses them on a spine edge whose
# parameter is not proportional to its length.
#
# Usage, from the repository root:
#   Scripts/repro/3720/run.sh <OCCT.xcframework> [patched-object.o ...]
#
# To measure patch 0081 without a kernel rebuild, pass the two patched files compiled against the
# kernel's headers with the patched BRepFill_SectionPlacement.hxx ahead of them (the objects link
# ahead of the archive):
#   B=<patched tree>/src/ModelingAlgorithms/TKBool/BRepFill
#   mkdir hdr && cp $B/BRepFill_SectionPlacement.hxx hdr/
#   for f in BRepFill_SectionPlacement BRepFill_PipeShell; do
#     clang++ -std=c++17 -w -O2 -Ihdr -I <xcf>/macos-arm64/Headers -c $B/$f.cxx -o $f.cxx.o
#   done
set -u

XCF="${1:?usage: run.sh <OCCT.xcframework> [patched-object.o ...]}"
shift
K="$XCF/macos-arm64"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
LINK=(-L "$K" -lOCCT-macos -framework Foundation -framework AppKit -lz -lc++)

clang++ -std=c++17 -ObjC++ -w -I "$K/Headers" "$HERE/probe.mm" "$@" "${LINK[@]}" -o "$WORK/probe" \
  || exit 1
clang++ -std=c++17 -w -O1 -I "$K/Headers" "$HERE/closed-spline.cxx" "$@" "${LINK[@]}" \
  -o "$WORK/closed" || exit 1
"$WORK/probe"
"$WORK/closed"
rm -rf "$WORK"
