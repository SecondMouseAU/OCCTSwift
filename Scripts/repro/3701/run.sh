#!/bin/bash
# #3701: the unit STEPCAFControl_Writer::writeMaterials writes for a material density.
#
# Usage, from the repository root:
#   Scripts/repro/3701/run.sh <OCCT.xcframework> [patched-object.o ...]
#
# With only the xcframework it measures that kernel. To measure carried patch 0113 without a kernel
# rebuild, pass the patched translation unit compiled with the kernel's own flags, which links
# ahead of the archive (the override-link technique of okf/policies/upstream-occt-patch-process.md):
#   git -C <occt clone> show V8_0_2:src/DataExchange/TKDESTEP/STEPCAFControl/STEPCAFControl_Writer.cxx \
#     > <tree>/src/DataExchange/TKDESTEP/STEPCAFControl/STEPCAFControl_Writer.cxx
#   (cd <tree> && git apply <repo>/Scripts/patches/0113-*.patch)
#   clang++ -std=c++17 -w -O3 -DNDEBUG -DNo_Exception -arch arm64 -I <xcf>/macos-arm64/Headers \
#     -c <tree>/src/DataExchange/TKDESTEP/STEPCAFControl/STEPCAFControl_Writer.cxx \
#     -o STEPCAFControl_Writer.cxx.o
set -u

XCF="${1:?usage: run.sh <OCCT.xcframework> [patched-object.o ...]}"
shift
K="$XCF/macos-arm64"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"

clang++ -std=c++17 -w -g -I "$K/Headers" "$HERE/probe.cxx" "$@" -L "$K" -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ -o "$WORK/probe" || exit 1
"$WORK/probe" "$WORK/density.step"
