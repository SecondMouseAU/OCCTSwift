#!/usr/bin/env python3
"""consolidate.py [--markdown] : one table over every CI probe run of #1824 (runs/<set>/<platform>/).

Phases in a results file: orig = IR + #1824 as is; fix = + the allowance floor (1824-collapse-allowance.patch);
final = + the floor and the SplitSurf guard (1824-splitsurf-guard.patch), both applied before the build.
Writes TSV to stdout, or with --markdown the two tables the README quotes. Run it from this directory.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SETS = [("default", "default build", ["orig", "fix"]),
        ("toolchain-fma", "toolchain and FMA matrix", ["orig", "fix"]),
        ("final-candidate", "final candidate", ["final"])]


def parse(results, scan, phase):
    out = {}
    txt = open(results, errors="replace").read()
    m = re.search(r"\[%s\] shift 28 alone[^\n]*\nshift=\S+ shellvalid=\d done=\d valid=(\d)" % phase, txt)
    out["shift28"] = ("valid" if m.group(1) == "1" else "invalid") if m else "?"
    m = re.search(r"\[%s\] the 64 shifts of #1824's test in one process; the invalid ones\n([^\n]*)" % phase, txt)
    if m:
        mm = re.match(r"(.*)\(of 64\)", m.group(1).strip())
        names = mm.group(1).split() if mm else []
        out["inv64"] = len(names)
    else:
        out["inv64"] = "?"
    m = re.search(r"\[%s\] every one of the 64 shifts moved.*\n\s*(\d+) of 25 offsets leave an invalid shift" % phase, txt)
    out["offs"] = int(m.group(1)) if m else "?"
    first = open(scan, errors="replace").readline() if os.path.exists(scan) else ""
    m = re.search(r"invalid (\d+), refused (\d+), crashed (\d+)", first)
    out["scan_inv"], out["scan_crash"] = (int(m.group(1)), int(m.group(3))) if m else ("?", "?")
    return out


def info(results, name):
    txt = open(results, errors="replace").read()
    d = {}
    # the platform line of a Windows job comes from MSYS bash and always says x86_64, so the architecture comes from the job name
    d["arch"] = "arm64" if re.search(r"arm", name) else "x86_64"
    m = re.search(r"^c\+\+: (.*)$", txt, re.M)
    if m:
        d["cc"] = m.group(1).strip()
    else:
        m = re.search(r"^cl: .*Version (\S+)", txt, re.M)
        d["cc"] = "MSVC " + m.group(1) if m else "?"
    m = re.search(r"PROBE_FLAGS='([^']*)'\)\n\s*TKMath: (\d+)\n\s*TKG3d: (\d+)", txt)
    d["flags"] = m.group(1) if m else ""
    d["fused"] = "%s+%s" % (m.group(2), m.group(3)) if m else ""
    return d


rows = []
for sub, group, phases in SETS:
    base = os.path.join(HERE, "runs", sub)
    for name in sorted(os.listdir(base)):
        p = os.path.join(base, name)
        row = {"set": group, "job": name, **info(os.path.join(p, "results-%s.txt" % phases[0]), name)}
        for ph in phases:
            for k, v in parse(os.path.join(p, "results-%s.txt" % ph), os.path.join(p, "scan-%s.txt" % ph), ph).items():
                row["%s_%s" % (ph, k)] = v
        rows.append(row)

cols = ["set", "job", "arch", "cc", "flags", "fused",
        "orig_shift28", "orig_inv64", "orig_offs", "orig_scan_inv", "orig_scan_crash",
        "fix_inv64", "fix_offs", "fix_scan_inv", "fix_scan_crash",
        "final_shift28", "final_inv64", "final_offs", "final_scan_inv", "final_scan_crash"]

if "--markdown" not in sys.argv:
    print("\t".join(cols))
    for r in rows:
        print("\t".join(str(r.get(c, "")) for c in cols))
    sys.exit(0)

short = lambda s: re.sub(r" \(.*\)", "", s.replace("Ubuntu clang version", "clang").replace("Apple clang version", "Apple clang").replace("g++", "gcc"))
print("| job | compiler | flags | shift 28 | the 64 shifts | ulp offsets (of 25) | scan: invalid | scan: crashed | with the floor: invalid / crashed |")
print("|---|---|---|---|---|---|---|---|---|")
for r in rows:
    if r["set"] == "final candidate":
        continue
    print("| %s | %s | %s | %s | %s | %s | %s | %s | %s / %s |" % (
        r["job"], short(r["cc"]), "`%s`" % r["flags"] if r["flags"] else "", r["orig_shift28"], r["orig_inv64"], r["orig_offs"],
        r["orig_scan_inv"], r["orig_scan_crash"], r["fix_scan_inv"], r["fix_scan_crash"]))
print()
print("| job | compiler | shift 28 | the 64 shifts | ulp offsets (of 25) | scan of 4001: invalid | scan of 4001: crashed |")
print("|---|---|---|---|---|---|---|")
for r in rows:
    if r["set"] != "final candidate":
        continue
    print("| %s | %s | %s | %s | %s | %s | %s |" % (r["job"], short(r["cc"]), r["final_shift28"], r["final_inv64"], r["final_offs"], r["final_scan_inv"], r["final_scan_crash"]))
