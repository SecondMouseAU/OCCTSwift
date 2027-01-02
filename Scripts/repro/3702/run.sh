#!/bin/bash
# #3702: BRepSweep_Rotation gives a horn torus a face of the wrong extent at some bearings.
#
# Usage, from the repository root:
#   Scripts/repro/3702/run.sh <OCCT.xcframework> [patched-object.o ...]
#
# To measure patch 0082 without a kernel rebuild, pass the patched file compiled against the
# kernel's headers (the object links ahead of the archive):
#   clang++ -std=c++17 -w -O2 -I <xcf>/macos-arm64/Headers -c \
#     <patched tree>/src/ModelingAlgorithms/TKPrim/BRepSweep/BRepSweep_Rotation.cxx -o rot.o
set -u

XCF="${1:?usage: run.sh <OCCT.xcframework> [patched-object.o ...]}"
shift
K="$XCF/macos-arm64"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"

clang++ -std=c++17 -ObjC++ -w -O1 -I "$K/Headers" "$HERE/probe.mm" "$@" -L "$K" -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ -o "$WORK/probe" || exit 1
"$WORK/probe"
rm -rf "$WORK"
