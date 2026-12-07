#!/bin/bash
# #3577: which flags keep the builder's path out of an object? A one-file probe that does what OCCT
# does (__FILE__ in a thrown message), compiled from a deep path with the Apple flags
# Scripts/build-occt.sh uses, five ways. Prints the number of strings in each object that hold the
# build root. Needs Xcode; writes only under a temporary directory.
#
#   Scripts/repro/3577/run.sh
set -eu
ROOT="$(cd "$(mktemp -d)" && pwd -P)/ws/deep/checkout"
mkdir -p "$ROOT/occt-src/src"
trap 'rm -rf "${ROOT%/ws/deep/checkout}"' EXIT
cat > "$ROOT/occt-src/src/probe.cxx" <<'CXX'
#include <stdexcept>
void probe() { throw std::runtime_error(__FILE__ ": target shape has no faces"); }
CXX
CXX="$(xcrun --find clang++)"
MAC="-arch arm64 -isysroot $(xcrun --sdk macosx --show-sdk-path) -mmacosx-version-min=12.0"
IOS="-arch arm64 -isysroot $(xcrun --sdk iphoneos --show-sdk-path) -miphoneos-version-min=15.0 -target arm64-apple-ios15.0"
MAP="-ffile-prefix-map=$ROOT=/occt-ws"
MARK="-fembed-bitcode-marker"

row() { # label, flags...
    local label=$1 n
    shift
    "$CXX" -O2 -std=c++17 "$@" -c "$ROOT/occt-src/src/probe.cxx" -o "$ROOT/probe.o"
    n=$(strings -a "$ROOT/probe.o" | grep -c -F "$ROOT" || true)
    printf '%-52s %s\n' "$label" "$n"
}
printf '%-52s %s\n' "flags" "strings holding the build root"
row "macOS, no map" $MAC
row "macOS + prefix map" $MAC $MAP
row "iOS + marker, no map" $IOS $MARK
row "iOS + marker + prefix map" $IOS $MARK $MAP
row "iOS, no marker, + prefix map (what the build uses)" $IOS $MAP
