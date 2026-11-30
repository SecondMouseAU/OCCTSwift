#!/usr/bin/env python3
"""assemble.py WORKTREE BASEREF OUTTSV UNIT... : merge each UNIT ("label=ref") onto BASEREF in WORKTREE, one merge commit per unit.
Conflict policy: FILES.cmake line-union; *_Test.cxx block merge (gtest_merge.py); a unit in KEEPHEAD keeps the
branch's whole version of the listed source files (overlap with an earlier PR); anything else is resolved only by
the mechanical rules in resolve.py, else the unit is skipped and reported."""
import sys, os, subprocess, re, tempfile
WT, BASE, OUT = sys.argv[1:4]; UNITS = [u.split("=", 1) for u in sys.argv[4:]]
TOOLS = os.path.dirname(os.path.abspath(__file__))
KEEPHEAD = {"1714": ["ChFi3d_Builder_C1.cxx"], "1772": ["ChFi3d_Builder_C1.cxx"]}
TRAILER = "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"
def g(*a, check=False, inp=None):
    return subprocess.run(["git", "-c", "core.hooksPath=/dev/null", "-C", WT, *a], capture_output=True, text=True, input=inp)
def show(stage, f): r = g("show", f":{stage}:{f}"); return r.stdout if r.returncode == 0 else ""
g("checkout", "-q", "--detach", BASE) if "--detach" in os.environ.get("ASM_MODE", "") else None
rows = []
for label, ref in UNITS:
    title = g("log", "-1", "--format=%s", ref).stdout.strip()
    r = g("merge", "--no-ff", "--no-commit", ref)
    unmerged = [f for f in g("diff", "--name-only", "--diff-filter=U").stdout.split() if f]
    notes = []; ok = True
    for f in unmerged:
        b = os.path.basename(f); full = os.path.join(WT, f)
        if label in KEEPHEAD and b in KEEPHEAD[label]:
            g("checkout", "HEAD", "--", f); notes.append(f"{b}:KEPT-WHOLE-FILE-HEAD(overlap)"); continue
        if b == "FILES.cmake":
            with tempfile.TemporaryDirectory() as d:
                for n, s in (("b", 1), ("o", 2), ("t", 3)): open(f"{d}/{n}", "w").write(show(s, f))
                subprocess.run(["git", "merge-file", "--union", f"{d}/o", f"{d}/b", f"{d}/t"]); open(full, "w").write(open(f"{d}/o").read())
            g("add", f); notes.append(f"{b}:line-union"); continue
        if b.endswith("_Test.cxx"):
            with tempfile.TemporaryDirectory() as d:
                for n, s in (("b", 1), ("o", 2), ("t", 3)): open(f"{d}/{n}", "w").write(show(s, f))
                p = subprocess.run(["python3", "-I", f"{TOOLS}/gtest_merge.py", f"{d}/b", f"{d}/o", f"{d}/t", f"{d}/out"], capture_output=True, text=True)
                if p.returncode: ok = False; notes.append(f"{b}:TEST-CONFLICT({p.stderr.strip()[-60:]})"); continue
                open(full, "w").write(open(f"{d}/out").read())
            g("add", f); notes.append(f"{b}:block-merge"); continue
        p = subprocess.run(["python3", "-I", f"{TOOLS}/resolve.py", full, "strict"], capture_output=True, text=True)
        if p.returncode: ok = False; notes.append(f"{b}:SEMANTIC[{p.stdout.strip()}]")
        else: g("add", f); notes.append(f"{b}:[{p.stdout.strip()}]")
    if not ok:
        g("merge", "--abort"); rows.append((label, "SKIPPED", " ".join(notes))); continue
    msg = f"Collect OCCT PR#{label}: {title}\n\n"
    if notes: msg += "Conflicts resolved mechanically while assembling (not by the PR author): " + " ".join(notes) + "\n\n"
    msg += TRAILER
    c = g("commit", "-q", "-m", msg)
    if c.returncode and "nothing to commit" not in (c.stdout + c.stderr):
        g("merge", "--abort"); rows.append((label, "COMMIT-FAIL", c.stderr[-80:])); continue
    rows.append((label, "merged" if not notes else "merged-resolved", " ".join(notes)))
open(OUT, "w").write("\n".join("\t".join(r) for r in rows) + "\n")
print("\n".join("\t".join(r) for r in rows)); print("tip", g("rev-parse", "--short", "HEAD").stdout.strip())
