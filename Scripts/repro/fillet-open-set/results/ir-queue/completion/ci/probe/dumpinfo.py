#!/usr/bin/env python3
"""dumpinfo.py CALLS.BIN DIFFLIST : read a libmshim check-mode dump ({f,a,b,apple,cr} as raw double bits, 40 bytes each),
write the sincos results that differ from correct rounding to DIFFLIST (input of ddmin.py and singles.py), and report
whether the run called sin/cos with the argument 0x400359b7f59befc0 (the call that decides shift 28 on macOS arm64)."""
import struct, sys
NAMES = ["sin", "cos", "tan", "asin", "acos", "atan", "atan2", "sinh", "cosh", "tanh", "asinh", "acosh", "atanh", "exp",
         "exp2", "exp10", "log", "log10", "pow", "hypot", "sincos_stret.sin", "sincos_stret.cos"]
d = lambda u: struct.unpack("<d", struct.pack("<Q", u))[0]
data = open(sys.argv[1], "rb").read()
recs = [struct.unpack_from("<5Q", data, i) for i in range(0, len(data), 40)]
sc = [r for r in recs if r[0] in (20, 21)]
diff = [r for r in sc if r[3] != r[4]]
print(f"distinct calls {len(recs)}; distinct sincos results {len(sc)}; sincos results differing from correct rounding {len(diff)}")
open(sys.argv[2], "w").write("".join(f"{r[0]} {r[1]:x} {r[2]:x}\n" for r in diff))
KEY = 0x400359b7f59befc0
hits = [r for r in recs if r[1] == KEY and r[0] in (0, 1, 20, 21)]
print(f"calls with the key argument {KEY:#x}: {len(hits)}")
for r in hits:
    print(f"  {NAMES[r[0]]}({d(r[1])!r}): libm {d(r[3])!r}  correct {d(r[4])!r}  {'SAME' if r[3] == r[4] else 'DIFFERENT'}")
