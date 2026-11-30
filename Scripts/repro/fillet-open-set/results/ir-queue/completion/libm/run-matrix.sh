#!/bin/bash
# run-matrix.sh PROBE_ORIG PROBE_FIX SHIM OUT : every macOS result about libm and shift 28, in one run.
#   PROBE_ORIG, PROBE_FIX: shift1824 probes built against IR + #1824 and against IR + #1824 + the allowance floor (tools/bp.sh)
#   SHIM: libmshim.dylib (clang -O2 -dynamiclib libmshim.c -lmpfr -lgmp)
# Do not wrap a probe in /usr/bin/timeout: it is a protected binary, dyld strips DYLD_INSERT_LIBRARIES from its environment
# and the probe it starts then runs on Apple's libm whatever LIBM_MODE says (this cost an hour of wrong results once).
set -u
PO=$1; PF=$2; SH=$3; OUT=$4
run() { DYLD_INSERT_LIBRARIES=$SH "$@"; }
v() { awk '{print $4}'; }
{
echo "# shift 28 (idx 28), IR + #1824, one fresh process per line"
printf "%-46s: " "no shim";                                  $PO idx 28 | v
printf "%-46s: " "shim, pass-through (Apple libm)";           env DYLD_INSERT_LIBRARIES=$SH LIBM_MODE=pass $PO idx 28 | v
printf "%-46s: " "every function correctly rounded";          env DYLD_INSERT_LIBRARIES=$SH LIBM_MODE=cr LIBM_FUNCS=all $PO idx 28 | v
printf "%-46s: " "only __sincos_stret correctly rounded";     env DYLD_INSERT_LIBRARIES=$SH LIBM_MODE=cr LIBM_FUNCS=sincos_stret $PO idx 28 | v
printf "%-46s: " "all but __sincos_stret correctly rounded";  env DYLD_INSERT_LIBRARIES=$SH LIBM_MODE=cr LIBM_FUNCS=sin,cos,tan,asin,acos,atan,atan2,sinh,cosh,tanh,asinh,acosh,atanh,exp,exp2,exp10,log,log10,pow,hypot $PO idx 28 | v
for f in exp asin acos sin cos hypot pow; do
  printf "%-46s: " "only $f correctly rounded";              env DYLD_INSERT_LIBRARIES=$SH LIBM_MODE=cr LIBM_FUNCS=$f $PO idx 28 | v
done
echo
echo "# Apple libm against correct rounding on every call of that run (calls, differing, by 1 ulp, by more)"
env DYLD_INSERT_LIBRARIES=$SH LIBM_MODE=check $PO idx 28 2>&1 >/dev/null | grep '^LIBMSHIM'
echo
echo "# the 64 shifts of #1824's test, one process; the shifts that are invalid"
for p in "IR + #1824:$PO" "IR + #1824 + allowance floor:$PF"; do
  for m in pass cr; do
    printf "%-34s libm %-5s: " "${p%%:*}" "$m"
    env DYLD_INSERT_LIBRARIES=$SH LIBM_MODE=$m LIBM_FUNCS=all ${p#*:} | awk '{ if ($4!="valid=1") printf "%s ", $1 } END { print "(of " NR ")" }'
  done
done
} > "$OUT"
cat "$OUT"
