#!/bin/bash
# #3749: fillet corner on a sphere's seam.
#
# Usage, from the repository root:
#   Scripts/repro/3749/run.sh <OCCT.xcframework> [object files to link ahead of the kernel...]
#
# results-pinned.txt is that run on kernel-8.0.2-c3 with no objects (kernel-8.0.2-c4 gives the same
# numbers). results-ir.txt is probe.cxx linked against a static build of upstream IR at 1575cce2cd
# with no carried patches.
#
# Carried patches 0119 and 0120, measured without a kernel rebuild by linking the files they change
# ahead of the kernel. From a V8_0_2 tree with every patch in Scripts/patches applied, with the
# flags of the release build:
#   T=<patched tree>/src/ModelingAlgorithms
#   F="-std=c++17 -w -O3 -DNDEBUG -DNo_Exception -mmacosx-version-min=12.0"
#   for f in ChFi3d_Builder_0 ChFi3d_Builder_2 ChFi3d_Builder_6; do   # 0119; _2 calls ChFi3d_IntTraces
#     clang++ $F -I $T/TKFillet/ChFi3d -I <xcf>/macos-arm64/Headers -c $T/TKFillet/ChFi3d/$f.cxx -o $f.o
#   done
#   clang++ $F -I <xcf>/macos-arm64/Headers \
#     -c $T/TKGeomAlgo/LocalAnalysis/LocalAnalysis_SurfaceContinuity.cxx -o LocalAnalysis.o   # 0120
# results-0119.txt is the three ChFi3d objects, results-0119-0120.txt all four, and
# results-0120-alone.txt the LocalAnalysis object only, which is the state 0120's header forbids.
#
# controls.cxx is the wider set: 383 fillets of boxes, cylinders, cones, spheres, tori, concave and
# mixed selections and posts on a sphere, one line each. Build it the same way and compare two runs:
#   clang++ -std=c++17 -w -O1 -I <xcf>/macos-arm64/Headers Scripts/repro/3749/controls.cxx [objects] \
#     -L <xcf>/macos-arm64 -lOCCT-macos -framework Foundation -framework AppKit -lz -lc++ -o controls
# controls-pinned.txt and controls-0119-0120.txt are those two runs.
#
# experiment.diff and results-experiment.txt are the investigation that preceded the patches, kept
# as its record: the experiment is not what is carried.
set -eu

K="${1:?usage: run.sh <OCCT.xcframework> [objects...]}/macos-arm64"
shift
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

for NAME in continuity probe; do
  clang++ -std=c++17 -w -O1 -I "$K/Headers" "$HERE/$NAME.cxx" "$@" -L "$K" -lOCCT-macos \
    -framework Foundation -framework AppKit -lz -lc++ -o "$WORK/$NAME"
  "$WORK/$NAME"
done
