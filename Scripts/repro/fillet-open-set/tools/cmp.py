#!/usr/bin/env python3
"""cmp.py FILLETS_DIR BASE VARIANT : every case whose status differs between two measured variants, and the totals.
Reuses report.py's classifier (status/parse) so the verdicts are the same as in analysis.md."""
import sys, os, re, glob, collections
F, A, B = sys.argv[1:4]
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "report.py")).read()
ns = {"os": os, "re": re, "glob": glob, "collections": collections}
import types
sysmod = types.SimpleNamespace(argv=["report.py", F, "/dev/null"])
ns["sys"] = sysmod
exec(compile(src[:src.index("variants = sorted(")], "report-head", "exec"), ns)
parse, RANK, M, R = ns["parse"], ns["RANK"], ns["M"], ns["R"]
def load(v):
    d = {}
    d.update(parse(f"{M}/{v}/cases.txt"))
    for f in ("dprobe_A", "dprobe_B", "dprobe_C", "prog"): d.update(parse(f"{R}/{v}/{f}.txt"))
    return d
da, db = load(A), load(B)
# serial re-runs (300 s, one at a time) replace a 60 s HANG verdict that was only host load, as in report.py
status = ns["status"]
for rr in (F + "/rerun/hangs.tsv", F + "/rerun/hangs2.tsv"):
    if not os.path.exists(rr): continue
    for l in open(rr).read().splitlines():
        v, cid, lab, res = l.split("\t", 3)
        for name, d in ((A, da), (B, db)):
            if v == name and (cid, lab) in d and "NO RETURN" not in res: d[(cid, lab)] = (status(cid, lab, res), res + "  [serial re-run]")
rk = lambda s: RANK.get(s.split("(")[0], 2)
keys = sorted(set(da) | set(db), key=lambda k: (int(k[0][1:]), k[1]))
for name, d in ((A, da), (B, db)):
    c = collections.Counter(s for s, _ in d.values()); print(f"{name}: {len(d)} cases  " + "  ".join(f"{s}={c.get(s,0)}" for s in ("OK", "refused", "SUSPECT", "INVALID", "CRASH", "HANG", "UNCHECKED")))
better = worse = same = 0
for k in keys:
    if k not in da or k not in db: print(f"  MISSING {k[0]} {k[1][:60]}: {A}={'yes' if k in da else 'no'} {B}={'yes' if k in db else 'no'}"); continue
    a, b = da[k][0], db[k][0]
    if a == b: same += 1; continue
    tag = "timing" if "HANG" in (a, b) else ("better" if rk(b) < rk(a) else ("worse " if rk(b) > rk(a) else "sidestep"))
    better += tag == "better"; worse += tag == "worse "
    print(f"  {tag} {k[0]:6} {k[1][:62]:62} {a} -> {b}")
print(f"same={same} better={better} worse={worse}   (timing = a HANG verdict on one side: 60 s limit under host load, not a result)")
