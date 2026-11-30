#!/usr/bin/env python3
"""par_cases.py ORIG_RUN_CASES PROBE ATTACHMENTS WORKERS : the cases of run_cases.py, run in parallel, same output lines in the same order."""
import sys, importlib.util, subprocess
from concurrent.futures import ThreadPoolExecutor
orig, exe, att, workers = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
spec = importlib.util.spec_from_file_location("rc", orig); rc = importlib.util.module_from_spec(spec); spec.loader.exec_module(rc)
def one(c):
    cid, label, src, op, specs = c
    n = 20 if label.endswith("(x20)") else 1
    outs = []
    for _ in range(n):
        try:
            p = subprocess.run([exe, src, op] + specs, capture_output=True, text=True, timeout=getattr(rc,'TIMEOUT',60))
            line = [x for x in p.stdout.splitlines() if x.startswith("RESULT")]
            res = line[0][7:] if line else f"NO RESULT exit={p.returncode}"
            if p.returncode < 0: res = f"CRASH signal {-p.returncode}"
        except subprocess.TimeoutExpired as e:
            got = e.stdout.decode() if isinstance(e.stdout, bytes) else (e.stdout or "")
            stages = [x for x in got.splitlines() if x.startswith(("BUILD", "STAGE"))]
            last = stages[-1].split()[1] if stages else "build"
            built = next((x for x in stages if x.startswith("BUILD")), None)
            res = f"NO RETURN in {getattr(rc,'TIMEOUT',60)}s after {last}" + (f" ({built})" if built else " (Build itself did not return)")
        outs.append(res)
    distinct = sorted(set(outs))
    shown = distinct[0] + (f" (x{n}, identical)" if n > 1 else "") if len(distinct) == 1 else " | ".join(f"{o} x{outs.count(o)}" for o in distinct)
    return f"#{cid:5} {label:55} {shown}"
with ThreadPoolExecutor(workers) as ex:
    for l in ex.map(one, rc.cases(att)): print(l, flush=True)
