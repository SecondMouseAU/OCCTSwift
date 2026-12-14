#!/bin/bash
# #3594: which inputs kill the two LocOpe edge finders, measured on OCCT alone, and whether handing
# them only the edges that have a 3D curve is enough.
#
# Usage, from the repository root:
#   Scripts/repro/3594-finder-null-geometry/run.sh [path/to/OCCT.xcframework/macos-arm64]
#
# With no argument it looks for the pinned asset SwiftPM resolved under .build/artifacts, and falls
# back to a checked-in Libraries/OCCT.xcframework if one is present.
#
# Every case runs in its OWN process, because a reproducing case is uncatchable.
#
# It also writes Tests/OCCTStressTests/Fixtures/degenerated-edge-on-planar-face.brep, which the Swift
# regression suite reads.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"

XCF="${1:-}"
if [ -z "$XCF" ]; then
  XCF="$(find "$ROOT/.build/artifacts" -type d -path '*OCCT.xcframework/macos-arm64' 2>/dev/null | head -1)"
fi
if [ -z "$XCF" ] && [ -d "$ROOT/Libraries/OCCT.xcframework/macos-arm64" ]; then
  XCF="$ROOT/Libraries/OCCT.xcframework/macos-arm64"
fi
if [ -z "$XCF" ] || [ ! -d "$XCF" ]; then
  echo "No OCCT.xcframework found. Run 'swift build' once to resolve the pinned asset, or pass"
  echo "the macos-arm64 slice as the first argument."
  exit 2
fi

WORK="${TMPDIR:-/tmp}/occt_3594"
mkdir -p "$WORK"
BIN="$WORK/probe"

echo "compiling..."
clang++ -std=c++17 -ObjC++ -g -O0 -w \
  -I"$XCF/Headers" \
  -L"$XCF" \
  -lOCCT-macos -framework Foundation -framework AppKit -lz -lc++ \
  "$HERE/probe.mm" -o "$BIN" || exit 1

for c in describe box-in-face cone-in-face cone-common surfaceless-face \
  degenerated-on-face cone-in-face-filtered cone-common-filtered; do
  echo
  echo "--- $c"
  "$BIN" "$c" 2>&1
  echo "[exit $?]"
done

echo
echo "--- write-fixture"
"$BIN" write-fixture "$ROOT/Tests/OCCTStressTests/Fixtures/degenerated-edge-on-planar-face.brep"
