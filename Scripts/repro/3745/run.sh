#!/bin/sh
# Usage: run.sh <OCCT.xcframework/macos-arm64> [patched objects...]
# With a patched BRepLib.o ahead of the library this is the "after" run (override link).
set -e
here=$(cd "$(dirname "$0")" && pwd)
kernel=$1
shift
out=${TMPDIR:-/tmp}/probe-3745
clang++ -std=c++17 -O2 -w -I"$kernel/Headers" "$here/probe.cxx" "$@" -o "$out" \
  -L"$kernel" -lOCCT-macos -framework Foundation -framework AppKit -lz -lc++
"$out"
