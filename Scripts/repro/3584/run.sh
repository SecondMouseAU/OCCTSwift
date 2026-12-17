#!/bin/bash
# #3584: runs every probe case under both installs and checks each exit status.
#
# The exit status is half of it. Measured on macOS 27, arm64: a `bridge` case that dies of a
# hardware fault leaves a report in ~/Library/Logs/DiagnosticReports with the original exception
# (EXC_BAD_ACCESS and its address, or EXC_BAD_INSTRUCTION) and the faulting frames, a raise() case
# leaves EXC_CRASH with the raise() frames, and a `direct` case, which leaves through exit(1),
# writes none. macOS throttles reports, so not every case in a run gets one.
#
# Usage, from the repository root:
#   Scripts/repro/3584/run.sh [path/to/OCCT.xcframework/macos-arm64]
#
# With no argument it looks for the pinned asset SwiftPM resolved under .build/artifacts, and falls
# back to Libraries/OCCT.xcframework. It compiles the working tree's OCCTBridge.mm and links it, so
# `bridge` is the bridge's own code. `direct` is OSD::SetSignal(false), what the bridge did before.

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

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
FIXTURE="$ROOT/Tests/OCCTStressTests/Fixtures/brepcheck-incontext-pcurve-only-edge.brep"

echo "compiling OCCTBridge.mm and the probe against $XCF"
# As SwiftPM compiles it: no OCC_CONVERT_SIGNALS.
clang++ -std=c++17 -ObjC++ -g -O0 -w -DOCCT_NO_DEPRECATED -I"$XCF/Headers" \
  -I"$ROOT/Sources/OCCTBridge/include" \
  -c "$ROOT/Sources/OCCTBridge/src/OCCTBridge.mm" -o "$WORK/OCCTBridge.o" || exit 1
clang++ -std=c++17 -ObjC++ -g -O0 -w -fblocks -DOCC_CONVERT_SIGNALS -I"$XCF/Headers" \
  -c "$HERE/probe.mm" -o "$WORK/probe.o" || exit 1
clang++ "$WORK/probe.o" "$WORK/OCCTBridge.o" -L"$XCF" -lOCCT-macos \
  -framework Foundation -framework AppKit -lz -lc++ -o "$WORK/probe" || exit 1

FAILED=0
# case, expected status for `direct`, expected status for `bridge`.
# 129 SIGHUP, 130 SIGINT, 131 SIGQUIT, 132 SIGILL, 133 SIGTRAP, 136 SIGFPE, 138 SIGBUS, 139 SIGSEGV,
# 140 SIGSYS; 1 is exit(1).
run() {
  local CASE="$1"
  for MODE in direct bridge; do
    local WANT="$2"
    [ "$MODE" = bridge ] && WANT="$3"
    echo
    echo "--- $MODE $CASE"
    (cd "$WORK" && exec ./probe "$MODE" "$CASE" "$FIXTURE") 2>&1
    local RC=$?
    if [ "$RC" = "$WANT" ]; then
      echo "[exit $RC, as expected]"
    else
      echo "[exit $RC, EXPECTED $WANT]"
      FAILED=1
    fi
  done
}

# No OCCT handler on the thread: exit(1) before, the signal now.
run null-read 1 139
run null-call 1 139
run readonly-write 1 138
run undefined-instruction 1 132
run raise-segv 1 139
run kill-bus 1 138
run raise-fpe 1 136
run bad-syscall 1 140
run raise-on-gcd-thread 1 139
run fault-while-another-thread-is-in-try 1 139

# An OCCT-style handler on the thread: unchanged.
run try-null-read 0 0
run try-readonly-write 0 0
run try-raise-segv 0 0
run try-twice-then-outside 1 139
run kernel-try 0 0
run thread-pool-worker 0 0

# A host action installed before the first bridge call: replaced before, honoured now.
run host-handler 1 42
run host-handler-try 0 0
run host-recovers 1 43
run host-ignores-fault 1 139
run host-ignores-raise 1 0

# Not faults. OCCT's handlers took them: SIGHUP and SIGQUIT ended the process with exit(1), and
# SIGINT was swallowed. The action the host had before the first bridge call stays: the default
# ends the process by the signal (129, 130, 131), a host handler runs (42), SIG_IGN stays ignored.
run raise-hup 1 129
run raise-int 0 130
run raise-quit 1 131
run host-handler-hup 1 42
run host-handler-int 0 42
run host-handler-quit 1 42
run host-ignores-hup 1 0

echo
if [ "$FAILED" = 0 ]; then
  echo "all cases as expected"
else
  echo "SOME CASES DIFFER"
fi
exit "$FAILED"
