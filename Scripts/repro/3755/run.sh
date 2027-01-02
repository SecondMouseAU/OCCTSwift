#!/bin/bash
# #3755: a fillet that is done and BRepCheck-valid with most of the body gone, and the bound the
# bridge refuses it by.
#
# Usage, from the repository root:
#   Scripts/repro/3755/run.sh <OCCT.xcframework> [object files to link ahead of the kernel...]
#
# probe.cxx fillets 383 solids, one line each: validity, face count, the volume before, the change,
# the measured reach of the blend, the blended length and contour count, the bound, the share of the
# bound the change takes, the largest tolerance, and REFUSED where the share is over 1. check.h is
# the measurement, restated from Sources/OCCTBridge/src/OCCTBridge_Internal.h against OCCT alone.
#
# void.cxx is a second result the bound refuses: a cube less its inscribed sphere, whose void
# touches the six faces, filleted into a cube with no void.
#
# results-pinned.txt and results-void-pinned.txt are the two on kernel-8.0.2-c4.
set -eu

XCF="${1:?usage: run.sh <OCCT.xcframework> [objects...]}"
shift
K="$XCF/macos-arm64"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

for NAME in probe void; do
  clang++ -std=c++17 -w -O1 -I "$K/Headers" "$HERE/$NAME.cxx" "$@" \
    -L "$K" -lOCCT-macos -framework Foundation -framework AppKit -lz -lc++ -o "$WORK/$NAME"
  "$WORK/$NAME"
done
