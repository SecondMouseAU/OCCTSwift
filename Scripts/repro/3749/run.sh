#!/bin/bash
# #3749: fillet corner on a sphere's seam.
#
# Usage, from the repository root:
#   Scripts/repro/3749/run.sh <OCCT.xcframework> [object files to link ahead of the kernel...]
#
# results-pinned.txt is that run on kernel-8.0.2-c3 with no objects. results-experiment.txt is the
# same probe with experiment.diff override-linked: compile ChFi3d_Builder_0.cxx,
# ChFi3d_Builder_2.cxx (unchanged, it calls ChFi3d_IntTraces), ChFi3d_Builder_C2.cxx and
# LocalAnalysis_SurfaceContinuity.cxx from a patched tree, the patched ChFi3d_Builder_0.hxx ahead
# on the include path. results-ir.txt is probe.cxx linked against a static build of upstream IR at
# 1575cce2cd with no carried patches.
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
