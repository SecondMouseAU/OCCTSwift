#!/usr/bin/env python3
"""scan.py PROBE LO HI N OUT : run the shift probe over N+1 evenly spaced shifts from LO to HI and list the failures.
invalid = Build() returned a shape that BRepCheck rejects (done=1 valid=0); refused = Build() did not complete (done=0)."""
import subprocess, sys
probe, lo, hi, n, out = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), int(sys.argv[4]), sys.argv[5]
vals = [lo + (hi - lo) * i / n for i in range(n + 1)]
def run(chunk):
    r = subprocess.run([probe, "vals"] + [repr(v) for v in chunk], capture_output=True, text=True, timeout=3600)
    return [l for l in r.stdout.splitlines() if l.startswith("shift=")]
rows = []
B = 100
for i in range(0, len(vals), B):
    chunk = vals[i:i + B]
    lines = run(chunk)
    if len(lines) != len(chunk):  # the probe died inside the batch: redo one by one
        lines = []
        for v in chunk:
            l = run([v])
            lines.append(l[0] if l else "shift=CRASH done=0 valid=0")
    rows += list(zip(chunk, lines))
invalid = [(v, l) for v, l in rows if " done=1 valid=0 " in l]
refused = [(v, l) for v, l in rows if " done=0 " in l]
crashed = [(v, l) for v, l in rows if "CRASH" in l]
with open(out, "w") as f:
    f.write(f"# {len(rows)} shifts in [{lo}, {hi}]: invalid {len(invalid)}, refused {len(refused)}, crashed {len(crashed)}\n")
    for tag, lst in (("invalid", invalid), ("refused", refused)):
        for v, l in lst:
            f.write(f"{tag}\t{v!r}\n")
print(f"{len(rows)} shifts in [{lo}, {hi}]: invalid {len(invalid)}, refused {len(refused)}, crashed {len(crashed)}")
if invalid:
    print("  invalid at:", " ".join(f"{v:+.7f}" for v, _ in invalid[:40]) + (" ..." if len(invalid) > 40 else ""))
