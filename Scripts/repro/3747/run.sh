#!/bin/bash
# #3747: isSelfIntersecting on a helical pipe climbs steeply with the turns one face covers.
#
# Usage, from the repository root:
#   Scripts/repro/3747/run.sh <OCCT.xcframework> [patched-object.o ...]
#
# To measure the carried patch without a kernel rebuild, compile the one patched file against the
# kernel's headers and pass the object (it links ahead of the archive):
#   F=<patched tree>/src/ModelingAlgorithms/TKGeomAlgo/IntPatch/IntPatch_PrmPrmIntersection.cxx
#   clang++ -std=c++17 -w -O2 -I <xcf>/macos-arm64/Headers -c $F -o PrmPrm.o
#
# PROBE_TURNS overrides the turn counts (default "2 4"; 8 takes minutes unpatched).
set -u

XCF="${1:?usage: run.sh <OCCT.xcframework> [patched-object.o ...]}"
shift
K="$XCF/macos-arm64"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
LINK=(-L "$K" -lOCCT-macos -framework Foundation -framework AppKit -lz -lc++)

clang++ -std=c++17 -w -O2 -I "$K/Headers" "$HERE/probe.cxx" "$@" "${LINK[@]}" -o "$WORK/probe" \
  || exit 1
# shellcheck disable=SC2086
"$WORK/probe" ${PROBE_TURNS:-}
rm -rf "$WORK"
