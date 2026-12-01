#!/usr/bin/env python3
"""ddmin.py PROBE SHIM DIFFLIST IDX OUT : smallest subset of the (function, argument) pairs in DIFFLIST that, when the shim
returns the correctly rounded result for exactly those pairs (mode set), makes `PROBE idx IDX` valid."""
import os, subprocess, sys, tempfile
probe, shim, difflist, idx, out = sys.argv[1:6]
items = [l.strip() for l in open(difflist) if l.strip()]
cache, runs = {}, [0]
def test(sub):
    key = frozenset(sub)
    if key in cache:
        return cache[key]
    with tempfile.NamedTemporaryFile("w", suffix=".set", delete=False, dir=os.path.dirname(out)) as f:
        f.write("\n".join(sub) + ("\n" if sub else ""))
        sp = f.name
    env = dict(os.environ, DYLD_INSERT_LIBRARIES=shim, LIBM_MODE="set", LIBM_SET=sp)
    try:
        r = subprocess.run([probe, "idx", idx], env=env, capture_output=True, text=True, timeout=180)
        ok = " valid=1 " in r.stdout
    except subprocess.TimeoutExpired:
        ok = False
    os.unlink(sp)
    runs[0] += 1
    cache[key] = ok
    print(f"run {runs[0]:3d} |set|={len(sub):3d} -> {'PASS' if ok else 'fail'}", flush=True)
    return ok
print("empty set:", "PASS" if test([]) else "fail (Apple's results unchanged)")
print("all differing:", "PASS" if test(items) else "fail")
assert test(items) and not test([]), "need: all differing passes, none fails"
n = 2
while len(items) >= 2:
    size = max(1, len(items) // n)
    chunks = [items[i:i + size] for i in range(0, len(items), size)]
    done = False
    for c in chunks:
        if test(c):
            items, n, done = c, 2, True
            break
    if not done:
        for i in range(len(chunks)):
            comp = [x for j, c in enumerate(chunks) if j != i for x in c]
            if comp and test(comp):
                items, n, done = comp, max(n - 1, 2), True
                break
    if not done:
        if n >= len(items):
            break
        n = min(len(items), n * 2)
open(out, "w").write("\n".join(items) + "\n")
print("MINIMAL SET", len(items), "runs", runs[0])
for x in items:
    print(" ", x)
