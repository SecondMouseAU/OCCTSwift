#!/bin/bash
# Tests Scripts/check-kernel-build-paths.sh and Scripts/lib/file-prefix-map.sh (#3577).
#
# usage: Scripts/test-check-kernel-build-paths.sh      (run it under /bin/bash, which is 3.2 on macOS)
#
# Writes small files that stand in for built libraries and checks the verdict for each, then
# compiles one file from a directory with a space in its name using the flags the lib prints and
# reads the result back. Needs bash and grep; the compile step needs clang++ and is skipped without
# it. Exits 1 if any expectation fails.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$HERE/check-kernel-build-paths.sh"
WORK="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$WORK"' EXIT

failures=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; failures=$((failures + 1)); }

# expect_exit <want> <description> <check args...>
expect_exit() {
    local want=$1 what=$2 got
    shift 2
    "$CHECK" "$@" >/dev/null 2>&1
    got=$?
    if [ "$got" -eq "$want" ]; then ok "$what"; else bad "$what (exit $got, wanted $want)"; fi
}

# --- the verdicts -------------------------------------------------------------------------------
mkdir -p "$WORK/libs" "$WORK/empty" "$WORK/headers" "$WORK/tree/Headers" "$WORK/tree/lib"
printf 'plain text with no path\n' > "$WORK/clean.a"
printf 'ab\0/Users/someone/Projects/x/occt-src/a.cxx\0cd' > "$WORK/users.a"
printf 'ab\0/home/runner/work/x/occt-src/a.cxx\0cd' > "$WORK/home.a"
printf 'x /opt/ws/build/a.cxx y\n' > "$WORK/root.a"
printf 'ab\0/private/tmp/w/Libraries/occt-src/src/a.cxx\0cd' > "$WORK/unmapped-src.a"
printf 'ab\0/Volumes/disk/Libraries/occt-build-ios/include/a.hxx\0cd' > "$WORK/unmapped-build.a"
printf 'ab\0/occt-ws/occt-src/src/a.cxx\0/occt-ws/occt-build-ios/include/a.hxx\0../occt-src/a.cxx\0cd' > "$WORK/mapped.a"
printf 'x /srv/me/checkout/a.cxx y\n' > "$WORK/homevar.a"
printf '//! theDocument=myApplication->Retrieve("/home/cascade","box.dsg");\n' > "$WORK/headers/CDF_Application.hxx"
cp "$WORK/headers/CDF_Application.hxx" "$WORK/tree/Headers/"
cp "$WORK/clean.a" "$WORK/tree/lib/libclean.a"
cp "$WORK/clean.a" "$WORK/libs/clean.a"
cp "$WORK/users.a" "$WORK/libs/users.a"
: > "$WORK/archive.zip"

expect_exit 0 "a file with no path passes" "$WORK/clean.a"
expect_exit 1 "/Users/ in a file with NUL bytes around it fails" "$WORK/users.a"
expect_exit 1 "/home/ fails" "$WORK/home.a"
expect_exit 0 "a root not passed with --root is not searched for" "$WORK/root.a"
expect_exit 1 "--root finds a root outside /Users/ and /home/" --root /opt/ws "$WORK/root.a"
expect_exit 1 "an unmapped path into occt-src fails under any root" "$WORK/unmapped-src.a"
expect_exit 1 "an unmapped path into a build tree fails under any root" "$WORK/unmapped-build.a"
expect_exit 0 "mapped and relative source paths pass" "$WORK/mapped.a"
"$CHECK" "$WORK/homevar.a" >/dev/null 2>&1
before=$?
HOME=/srv/me "$CHECK" "$WORK/homevar.a" >/dev/null 2>&1
after=$?
if [ "$before" -eq 0 ] && [ "$after" -eq 1 ]; then ok "\$HOME is searched for"; else bad "\$HOME is searched for ($before, $after)"; fi
expect_exit 1 "a directory with one leaking file fails" "$WORK/libs"
expect_exit 0 "several paths, all clean, pass" "$WORK/clean.a" "$WORK/libs/clean.a"
expect_exit 0 "a header that names /home/ is not read, a clean library beside it passes" "$WORK/tree"
expect_exit 2 "a directory holding only headers is refused" "$WORK/headers"
expect_exit 1 "a header named on the command line is read" "$WORK/headers/CDF_Application.hxx"
expect_exit 2 "a zip is refused, not read" "$WORK/archive.zip"
expect_exit 2 "a directory with no file is refused" "$WORK/empty"
expect_exit 2 "an empty --root is refused" --root "" "$WORK/clean.a"
expect_exit 2 "a bare / --root is refused" --root / "$WORK/clean.a"
expect_exit 2 "a missing path is refused" "$WORK/nothing-here"
expect_exit 2 "no path is refused"

# --- the flags the build passes -----------------------------------------------------------------
# shellcheck source=lib/file-prefix-map.sh
SCRIPT_DIR="$HERE"
mkdir -p "$WORK/real dir/Libraries"
ln -s "$WORK/real dir" "$WORK/link"

LIBRARIES_DIR="$WORK/real dir/Libraries"
source "$HERE/lib/file-prefix-map.sh"
flags="$(file_prefix_map_flags)"
n=$(printf '%s' "$flags" | grep -o -e '-ffile-prefix-map=' | wc -l | tr -d ' ')
if [ "$n" -eq 1 ]; then ok "a real Libraries/ gets one map"; else bad "a real Libraries/ gets one map ($n)"; fi

LIBRARIES_DIR="$WORK/link/Libraries"
flags="$(file_prefix_map_flags)"
n=$(printf '%s' "$flags" | grep -o -e '-ffile-prefix-map=' | wc -l | tr -d ' ')
if [ "$n" -eq 2 ]; then ok "a symlinked Libraries/ gets both spellings"; else bad "a symlinked Libraries/ gets both spellings ($n)"; fi

CXX="$(command -v clang++ || true)"
if [ -z "$CXX" ]; then
    echo "skip compile step: no clang++"
else
    mkdir -p "$LIBRARIES_DIR/occt-src/src"
    printf 'const char* m() { return __FILE__ ": no faces"; }\n' > "$LIBRARIES_DIR/occt-src/src/probe.cxx"
    # By absolute path, as cmake hands it over: __FILE__ is the path the compiler was given. The
    # shell the build's Makefile runs reads the quotes in the flag string, and so does eval.
    eval "\"$CXX\" $flags -c \"$LIBRARIES_DIR/occt-src/src/probe.cxx\" -o \"$LIBRARIES_DIR/probe.o\"" 2>/dev/null
    expect_exit 0 "an object built with the flags has no build path" --root "$LIBRARIES_DIR" "$LIBRARIES_DIR/probe.o"
    if grep -a -q -F '/occt-ws/occt-src/src/probe.cxx' "$LIBRARIES_DIR/probe.o"; then
        ok "the path reads /occt-ws/... for a root with a space in it"
    else
        bad "the path reads /occt-ws/... for a root with a space in it"
    fi
    "$CXX" -c "$LIBRARIES_DIR/occt-src/src/probe.cxx" -o "$LIBRARIES_DIR/unmapped.o" 2>/dev/null
    expect_exit 1 "the same object built with no flags is caught" --root "$LIBRARIES_DIR" "$LIBRARIES_DIR/unmapped.o"
fi

if [ "$failures" -ne 0 ]; then
    echo "$failures expectation(s) failed"
    exit 1
fi
echo "all expectations met"
