#!/usr/bin/env python3
"""singles.py PROBE SHIM DIFFLIST IDX OUT WORKERS : for each differing (function, argument) pair alone, does correcting it make the shift pass?"""
import os, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
probe, shim, difflist, idx, out, workers = sys.argv[1:7]
items = [l.strip() for l in open(difflist) if l.strip()]
def one(it):
    with tempfile.NamedTemporaryFile("w", suffix=".set", delete=False, dir=os.path.dirname(out)) as f:
        f.write(it + "\n"); sp = f.name
    env = dict(os.environ, DYLD_INSERT_LIBRARIES=shim, LIBM_MODE="set", LIBM_SET=sp)
    try:
        r = subprocess.run([probe, "idx", idx], env=env, capture_output=True, text=True, timeout=300)
        res = "PASS" if " valid=1 " in r.stdout else ("fail" if " valid=0 " in r.stdout else "other")
    except subprocess.TimeoutExpired:
        res = "other"
    os.unlink(sp)
    return it, res
with ThreadPoolExecutor(int(workers)) as ex:
    rows = list(ex.map(one, items))
open(out, "w").write("".join(f"{r}\t{it}\n" for it, r in rows))
from collections import Counter
print(Counter(r for _, r in rows))
print("flipping singles:", [it for it, r in rows if r == "PASS"])
