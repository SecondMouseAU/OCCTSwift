#!/usr/bin/env python3
"""report.py FILLETS_DIR OUT.md : every case on every variant -> status table, per-PR effects, GTest summary."""
import sys, os, re, glob, collections
F, OUT = sys.argv[1], sys.argv[2]
M, R = F + "/matrix", F + "/newres"
RANK = {"OK": 0, "refused": 1, "SUSPECT": 2, "UNCHECKED": 2, "INVALID": 3, "CRASH": 4, "HANG": 4, "NOBUILD": 4, "OTHER": 2}
def status(cid, label, res):
    if "CRASH" in res: return "CRASH"
    if "NO RETURN" in res or "NOT BUILT" in res: return "HANG" if "NO RETURN" in res else "NOBUILD"
    kv = {k.lower(): v for k, v in re.findall(r"(\w+)=([^\s;]+)", res)}
    num = lambda k: float(kv[k]) if k in kv and re.fullmatch(r"-?[0-9.]+(e[+-]?\d+)?", kv[k]) else None
    iss = cid.lstrip("#")
    if iss == "1639" and num("vol") is not None: return "OK" if abs(num("vol") - 29799.87) < 5 else "INVALID"
    if iss == "1727" and "maxradiusdev" in kv: return "OK" if (num("maxradiusdev") or 0) < 0.1 else "INVALID"
    if re.search(r"isdone=0|done=0", res.lower()) and not re.search(r"done=1|isdone=1", res.lower()): return "refused"
    if "isdone=0" in res.lower() and ";;" in res: return "SUSPECT"
    if kv.get("checkshape_valid") == "0": return "INVALID"
    if "isdone=1" in res.lower() and not any(k in kv for k in ("valid", "cutvalid", "checkshape_valid", "bopfaults", "maxtol", "selfint")): return "UNCHECKED"
    bad = (kv.get("valid") == "0") or (kv.get("cutvalid") == "0") or ((num("maxtol") or 0) > 1) or ((num("minarea") or 0) < 0) or (kv.get("selfint", "0") not in ("0", "0[]"))
    if bad: return "INVALID"
    if "done" in kv or "isdone" in kv:
        bf = int(float(kv.get("bopfaults", "0").split("[")[0] or 0)); so = kv.get("solids")
        return "SUSPECT" if bf > 0 or (so not in (None, "1")) else "OK"
    return "OTHER"
def parse(path):
    out = {}
    if not os.path.exists(path): return out
    for l in open(path).read().splitlines():
        m = re.match(r"(#\d+)\s+(.*?)\s{2,}(\S.*)$", l)
        if m: out[(m.group(1), m.group(2).strip())] = (status(m.group(1), m.group(2), m.group(3)), m.group(3))
    return out
variants = sorted({os.path.basename(d) for d in glob.glob(M + "/*") if os.path.isdir(d) and os.path.basename(d) != "snap"} | {os.path.basename(d) for d in glob.glob(R + "/*") if os.path.isdir(d)})
data = {}
for v in variants:
    d = {}
    d.update(parse(f"{M}/{v}/cases.txt"))
    for f in ("dprobe_A", "dprobe_B", "dprobe_C", "prog"): d.update(parse(f"{R}/{v}/{f}.txt"))
    if d: data[v] = d
# serial re-runs (300 s, one at a time) replace a 60 s HANG verdict that was only host load
for rr in (F + "/rerun/hangs.tsv", F + "/rerun/hangs2.tsv"):
    if not os.path.exists(rr): continue
    for l in open(rr).read().splitlines():
        v, cid, lab, res = l.split("\t", 3)
        if v in data and (cid, lab) in data[v] and "NO RETURN" not in res: data[v][(cid, lab)] = (status(cid, lab, res), res + "  [serial re-run]")
keys = []
for v in ("ir", "c1", "collect"):
    for k in data.get(v, {}):
        if k not in keys: keys.append(k)
order = lambda k: (int(k[0][1:]), k[1])
keys.sort(key=order)
single = [v for v in data if v.startswith("pr")] ; chains = [v for v in ("chain1669", "chain1670", "t1623") if v in data]
L = []; w = L.append
w("# Fillet and chamfer: every case on the shipped kernel, IR, the re-cut chain and the full collection\n")
w("Statuses: OK (done, valid, no BOP faults), refused (done=0), SUSPECT (valid but BOP faults, or several solids), INVALID (done but BRepCheck-invalid or a symptom metric is bad), CRASH (signal), HANG (60 s limit; unverified under load), NOBUILD.\n")
w("## Summary per variant\n"); w("| variant | cases | OK | refused | SUSPECT | INVALID | CRASH | HANG |"); w("|---|---|---|---|---|---|---|---|")
for v in ["v802", "c1", "ir"] + chains + ["collect"] + [x for x in ("ch0", "ch1", "ch2", "ch3", "ch4", "ch4t", "ch5", "ch5t", "fix1824") if x in data] + sorted(single):
    if v not in data: continue
    c = collections.Counter(s for s, _ in data[v].values()); w(f"| {v} | {len(data[v])} | " + " | ".join(str(c.get(s, 0)) for s in ("OK", "refused", "SUSPECT", "INVALID", "CRASH", "HANG")) + " |")
w("\n## Per case\n"); w("| case | v802 (vanilla 8.0.2) | c1 (shipped 8.0.2 + 51 patches) | ir | chain1670 | collect | ch3 (collect + chamfer gate + repair) | single PRs that CHANGE it vs ir (better+ / worse-) |"); w("|---|---|---|---|---|---|---|---|")
for k in keys:
    row = [data.get(v, {}).get(k, ("-", ""))[0] for v in ("v802", "c1", "ir", "chain1670", "collect", "ch3")]
    base = data.get("ir", {}).get(k)
    eff = []
    if base:
        for v in sorted(single + ["chain1669", "chain1670"]):
            s = data.get(v, {}).get(k)
            if not s or s[0] == base[0]: continue
            d = RANK.get(s[0].split("(")[0], 2) - RANK.get(base[0].split("(")[0], 2)
            eff.append(f"{v}{'+' if d < 0 else '-'}:{s[0]}")
    w(f"| {k[0]} {k[1][:60]} | " + " | ".join(row) + " | " + (" ".join(eff) if eff else "") + " |")
w("\n## Regressions and improvements by variant (versus ir; HANG verdicts are unverified under load; #1746 is a timing case)\n")
rk = lambda s: RANK.get(s.split("(")[0], 2)
for v in ["v802", "c1", "chain1669", "chain1670", "collect", "ch1", "ch2", "ch3", "ch4", "ch5"] + sorted(single):
    if v not in data or v == "ir": continue
    worse = [(k, data["ir"][k][0], data[v][k][0]) for k in keys if k in data["ir"] and k in data[v] and rk(data[v][k][0]) > rk(data["ir"][k][0])]
    better = [(k, data["ir"][k][0], data[v][k][0]) for k in keys if k in data["ir"] and k in data[v] and rk(data[v][k][0]) < rk(data["ir"][k][0])]
    w(f"### {v}: {len(better)} better, {len(worse)} worse")
    for (c, l), a, b in worse: w(f"- WORSE {c} {l[:58]}: {a} -> {b}")
    for (c, l), a, b in better: w(f"- better {c} {l[:58]}: {a} -> {b}")
open(OUT, "w").write("\n".join(L) + "\n"); print(f"wrote {OUT}: {len(keys)} cases, {len(data)} variants")
