#!/usr/bin/env python3
"""combo.py LOGFILE TESTFILTER NAME=unit,unit,... ... : build IR + (the units, in the given order) and report which tests of TESTFILTER fail."""
import sys, os, subprocess, glob, re, time
LOG, FILT, combos = sys.argv[1], sys.argv[2], sys.argv[3:]
B = os.environ.get("BUILDSRC") or sys.exit("set BUILDSRC (the build worktree) and VARIANTS (the worktree the synthetic variants are made in)")
WV = os.environ.get("VARIANTS") or sys.exit("set VARIANTS")
TOOLS = os.path.dirname(os.path.abspath(__file__))
REF = {"1666": "efbcbba63", "1667": "271ea111a", "1668": "f93ab66fc", "1669": "dc99680fd", "1670": "528a53925", "1623t": "refs/heads/recut/1623-testonly"}
def sh(*a, **k): return subprocess.run(list(a), capture_output=True, text=True, **k)
def log(m): open(LOG, "a").write(time.strftime("%H:%M:%S ") + m + "\n")
G = lambda *a: sh("git", "-c", "core.hooksPath=/dev/null", "-C", WV, *a)
for spec in combos:
    name, units = spec.split("=", 1); units = units.split(",")
    expanded = []
    for u in units: expanded += (["1666", "1667", "1668", "1669", "1670"] if u == "chain" else [u])
    G("checkout", "-q", "--detach", "origin/IR")
    args = [(f"{u[1:]}=refs/prs/{u[1:]}" if (u.startswith("p") and u[1:].isdigit()) else f"{u.rstrip('t')}={REF.get(u, 'refs/prs/' + u)}") for u in expanded]
    r = sh("python3", "-I", TOOLS + "/assemble.py", WV, "origin/IR", "/dev/null", *args)
    if "SKIPPED" in r.stdout or r.returncode: log(f"{name}: ASSEMBLE PROBLEM {r.stdout[-200:]} {r.stderr[-200:]}"); continue
    sha = G("rev-parse", "HEAD").stdout.strip()
    sh("git", "-c", "core.hooksPath=/dev/null", "-C", B, "checkout", "-q", "--detach", sha)
    sh("cmake", "-S", B, "-B", B + "/_build"); b = sh("ninja", "-C", B + "/_build", "-j10", "OpenCascadeGTest")
    if b.returncode: log(f"{name} [{','.join(units)}]: BUILD FAILED"); continue
    g = glob.glob(B + "/_build/**/OpenCascadeGTest", recursive=True)[0]
    p = sh(g, "--gtest_filter=" + FILT, env={**os.environ, "CSF_OCCTDataPath": B + "/data"})
    bad = sorted({x for x in re.findall(r"\[  FAILED  \] (\S+?)(?: \(|$)", p.stdout, re.M) if "." in x})
    ok = len(re.findall(r"^\[       OK \]", p.stdout, re.M))
    log(f"{name} [{','.join(units)}]: ok={ok} failing={bad}")
G("checkout", "-q", "--detach", "origin/IR")
