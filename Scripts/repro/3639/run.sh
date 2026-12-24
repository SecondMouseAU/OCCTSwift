#!/bin/bash
# #3639: HLRBRep_Algo gives the outline of a torus as hidden where it lies on the seam.
#
# Usage, from the repository root:
#   Scripts/repro/3639/run.sh <OCCT.xcframework> [patched-object.o ...]
#
# To measure patch 0083 without a kernel rebuild, compile the patched file against the kernel's
# headers and pass the object (it links ahead of the archive):
#   B=<patched tree>/src/ModelingAlgorithms/TKHLR/Contap
#   clang++ -std=c++17 -w -O2 -I <xcf>/macos-arm64/Headers -c $B/Contap_Contour.cxx -o Contap_Contour.cxx.o
#
# probe.mm   the edges of every compound for the reported case
# sweep.cxx  per-compound edge count, length and extent: "seam" (seamed surfaces at 0, 0.001 and
#            30 degrees from four sides) and "plain" (boxes and the rest from six directions).
#            Run it with and without the object and diff the two.
# union.cxx  with compare.py, the sampled visible and hidden points against the same solid turned
#            30 degrees: "lost" and "extra" points. A revolution looks the same at every turn, so
#            only the reference's own seam may differ. Takes several minutes; set COMPARE=1.
set -u

XCF="${1:?usage: run.sh <OCCT.xcframework> [patched-object.o ...]}"
shift
OBJS=()
for o in "$@"; do OBJS+=("$(cd "$(dirname "$o")" && pwd)/$(basename "$o")"); done
K="$(cd "$XCF/macos-arm64" && pwd)"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
CXX=(clang++ -std=c++17 -w -O1 -I "$K/Headers")
LINK=(-L "$K" -lOCCT-macos -framework Foundation -framework AppKit -lz -lc++)

"${CXX[@]}" -ObjC++ "$HERE/probe.mm" ${OBJS[@]+"${OBJS[@]}"} "${LINK[@]}" -o "$WORK/probe" || exit 1
"${CXX[@]}" "$HERE/sweep.cxx" ${OBJS[@]+"${OBJS[@]}"} "${LINK[@]}" -o "$WORK/sweep" || exit 1
"$WORK/probe"
"$WORK/sweep" seam
"$WORK/sweep" plain
if [ -n "${COMPARE:-}" ]; then
  "${CXX[@]}" "$HERE/union.cxx" "${LINK[@]}" -o "$WORK/union_b" || exit 1
  "${CXX[@]}" "$HERE/union.cxx" ${OBJS[@]+"${OBJS[@]}"} "${LINK[@]}" -o "$WORK/union_a" || exit 1
  (cd "$WORK" && python3 "$HERE/compare.py")
fi
rm -rf "$WORK"
