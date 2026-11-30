#!/usr/bin/env python3
"""ulpsweep.py BIN K0 K1 OUT : run the 64 shifts of #1824's widened test (aStep*5e-5 for aStep=-30..30, plus the three
collapsed extras) with every shift moved by k ulps, for k in K0..K1, one process per k. Prints the failing shifts per k."""
import math, subprocess, sys
b, k0, k1, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
base = [i * 5.e-5 for i in range(-30, 31)] + [-0.00246, -0.00227, -0.00336]
def mv(x, k):
    for _ in range(abs(k)):
        x = math.nextafter(x, math.inf if k > 0 else -math.inf)
    return x
rows = []
for k in range(k0, k1 + 1):
    vals = [mv(x, k) for x in base]
    r = subprocess.run([b, "vals"] + [repr(v) for v in vals], capture_output=True, text=True, timeout=600)
    lines = [l for l in r.stdout.splitlines() if l.startswith("shift=")]
    assert len(lines) == len(base), (k, len(lines), r.stderr[-200:])
    bad = [f"{base[i]:+.5f}" for i, l in enumerate(lines) if " valid=1 " not in l]
    rows.append((k, bad))
    print(k, len(bad), " ".join(bad), flush=True)
open(out, "w").write("".join(f"{k}\t{len(b)}\t{' '.join(b)}\n" for k, b in rows))
