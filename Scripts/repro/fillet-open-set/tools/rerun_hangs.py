#!/usr/bin/env python3
"""rerun_hangs.py FILLETS_DIR TIMEOUT WORKERS : re-run, with a long timeout, every HANG verdict that is not just IR's own (all of ir's and c1's, plus any variant's new ones)."""
import sys, os, re, glob, subprocess, importlib.util
from concurrent.futures import ThreadPoolExecutor
F, T, W = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]); M, R, N = F + "/matrix", F + "/newres", F + "/newcases"; ATT, TOOLS = F + "/attachments", F + "/tools"
def load(path):
    s = importlib.util.spec_from_file_location(os.path.basename(path)[:-3], path); m = importlib.util.module_from_spec(s); s.loader.exec_module(m); return m
rc = load(TOOLS + "/run_cases.py"); ca, cb, cc = (load(f"{N}/cases_{t}.py") for t in "ABC")
dp = {}
for mod, att in ((rc, ATT), (ca, N + "/att"), (cb, N + "/att"), (cc, N + "/att")):
    for cid, label, src, op, specs in mod.cases(att): dp[(f"#{cid}", label)] = (src, op, specs)
src_run_new = open(TOOLS + "/run_new.py").read().split("for v in variants:")[0]
def manifest(bindir):
    g = {"__file__": TOOLS + "/run_new.py"}; sys.argv_backup = sys.argv; sys.argv = ["x", M, N, R]
    exec(src_run_new, g); sys.argv = sys.argv_backup
    return {(f"#{i}", l): argv for i, l, argv in g["prog_manifest"](bindir)}
def parse(path):
    out = {}
    if os.path.exists(path):
        for l in open(path).read().splitlines():
            m = re.match(r"(#\d+)\s+(.*?)\s{2,}(\S.*)$", l)
            if m: out[(m.group(1), m.group(2).strip())] = m.group(3)
    return out
def results(v):
    d = {}
    d.update({k: ("dprobe", r) for k, r in parse(f"{M}/{v}/cases.txt").items()})
    for t in "ABC": d.update({k: ("dprobe", r) for k, r in parse(f"{R}/{v}/dprobe_{t}.txt").items()})
    d.update({k: ("prog", r) for k, r in parse(f"{R}/{v}/prog.txt").items()})
    return d
variants = sorted(os.path.basename(p) for p in glob.glob(M + "/snap/*"))
res = {v: results(v) for v in variants}
jobs = []
SECOND = len(sys.argv) > 4 and sys.argv[4] == "second"
done_before = set(); real = set()
if os.path.exists(F + "/rerun/hangs.tsv"):
    for l in open(F + "/rerun/hangs.tsv").read().splitlines():
        v0, c0, l0, o0 = l.split("\t", 3); done_before.add((v0, c0, l0))
        if "NO RETURN" in o0: real.add((c0, l0))
for v in variants:
    for k, (kind, r) in res[v].items():
        if "NO RETURN" not in r: continue
        if SECOND:
            if (v, k[0], k[1]) not in done_before and k not in real: jobs.append((v, k, kind))
            continue
        base = res.get("ir", {}).get(k, (None, ""))[1]
        if v in ("ir", "c1") or "NO RETURN" not in base: jobs.append((v, k, kind))
print(len(jobs), "hang verdicts to re-run", flush=True)
def run(j):
    v, k, kind = j
    snap = f"{M}/snap/{v}"
    if kind == "dprobe":
        src, op, specs = dp[k]; argv = [snap + "/dprobe", src, op] + specs
    else:
        argv = manifest(f"{R}/{v}/bin").get(k)
        if not argv: return v, k, "no recipe"
    try:
        p = subprocess.run(argv, capture_output=True, text=True, timeout=T)
        line = [x for x in p.stdout.splitlines() if x.startswith("RESULT")]
        out = line[-1][7:] if line else f"NO RESULT exit={p.returncode}"
        if p.returncode < 0: out = f"CRASH signal {-p.returncode}"
    except subprocess.TimeoutExpired: out = f"NO RETURN in {T}s (serial rerun)"
    return v, k, out
os.makedirs(F + "/rerun", exist_ok=True)
with ThreadPoolExecutor(W) as ex, open(F + ("/rerun/hangs2.tsv" if SECOND else "/rerun/hangs.tsv"), "w") as f:
    for v, k, out in ex.map(run, jobs):
        f.write(f"{v}\t{k[0]}\t{k[1]}\t{out}\n"); f.flush()
print("done", flush=True)
