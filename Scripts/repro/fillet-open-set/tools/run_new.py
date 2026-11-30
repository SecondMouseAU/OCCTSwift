#!/usr/bin/env python3
"""run_new.py MATRIX_DIR NEWCASES_DIR OUT_DIR VARIANT... : replay the agents' cases (dprobe tuples and standalone programs) on a variant snapshot."""
import sys, os, glob, subprocess, importlib.util, re
from concurrent.futures import ThreadPoolExecutor
M, N, OUT = sys.argv[1:4]; variants = sys.argv[4:]
TOOLS = os.path.dirname(os.path.abspath(__file__)); ATT = N + "/att"; PROG = N + "/prog"
SKIP = {"step2brep_1665", "edges1665", "occt1704"}
def load(path):
    spec = importlib.util.spec_from_file_location(os.path.basename(path)[:-3], path); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m
def prog_manifest(bindir):
    p = lambda n: f"{bindir}/{n}"
    ca = load(N + "/cases_A.py"); out = list(ca.prog_cases(bindir, ATT))
    add = [("1727", "occt1727 " + m, [p("occt1727"), m]) for m in ("sim", "r1r2", "nosim", "direct")]
    add += [("1716", f"occt1716 {s} {r}", [p("occt1716"), s, str(r), "nbsurf"]) for s, r in (("hub", 15), ("hub", 17), ("hub", 40), ("box", 10), ("box", 100))]
    add += [("1706", "occt1706 default", [p("occt1706")]), ("1719", "occt1719 default", [p("occt1719")]), ("1720", "occt1720 default", [p("occt1720")])]
    add += [("1631", "occt1631 " + m, [p("occt1631"), m]) for m in ("setradius", "addlaw", "setradiusfirst", "simple")]
    add += [("1673", f"occt1673 r={r}", [p("occt1673"), r]) for r in ("1.0", "1.3", "1.05")]
    add += [("1632", "occt1632 2.5", [p("occt1632"), "2.5"])]
    add += [("1702", "occt1702 r1.6 1.3", [p("occt1702"), "brep", f"{ATT}/1702/bar_plate_r1.6.brep", "plain", "1.3"]),
            ("1701", "occt1701 1.3", [p("occt1701"), "brep", f"{ATT}/1701/prefillet.brep", "plain", "1.3"]),
            ("1695", "occt1695 solid1 1.3", [p("occt1695"), f"{ATT}/1695/input_solid.brep", "pick1", "plain", "1.3"]),
            ("1695", "occt1695 solid2 1.05", [p("occt1695"), f"{ATT}/1695/second/prefillet.brep", "pick2", "plain", "1.05"]),
            ("1639", "occt1639 as built", [p("occt1639"), "brep", f"{ATT}/1639/fillet_face_order/brep/prism_as_built.brep", "plain"])]
    return out + add
def run_prog(c):
    iss, label, argv = c
    if not os.path.exists(argv[0]): return f"#{iss:5} {label:46} NOT BUILT"
    try:
        p = subprocess.run(argv, capture_output=True, text=True, timeout=60)
        line = [x for x in p.stdout.splitlines() if x.startswith("RESULT")]
        res = line[-1][7:] if line else f"NO RESULT exit={p.returncode} {p.stdout.strip().splitlines()[-1][:80] if p.stdout.strip() else ''}"
        if p.returncode < 0: res = f"CRASH signal {-p.returncode}"
    except subprocess.TimeoutExpired: res = "NO RETURN in 60s"
    return f"#{iss:5} {label:46} {res}"
for v in variants:
    snap = f"{M}/snap/{v}"; od = f"{OUT}/{v}"; os.makedirs(od + "/bin", exist_ok=True)
    libs = sorted({"-l" + os.path.basename(p)[3:].split(".")[0] for p in glob.glob(snap + "/lib/libTK*.dylib")})
    static = open(snap + "/static.txt").read().strip() if os.path.exists(snap + "/static.txt") else None
    def comp(src):
        name = os.path.basename(src)[:-4]
        if static:   # the shipped xcframework slice: one static library, no -lTK*
            cmd = ["clang++", "-std=c++17", "-Wno-deprecated-declarations", "-O1", "-I" + static + "/Headers", "-I" + PROG, src, "-L" + static, "-lOCCT-macos", "-framework", "Foundation", "-framework", "AppKit", "-lz", "-lc++", "-o", f"{od}/bin/{name}"]
        else:
            cmd = ["clang++", "-std=c++17", "-Wno-deprecated-declarations", "-O1", "-I" + snap + "/inc", "-I" + PROG, src, "-L" + snap + "/lib", "-Wl,-rpath," + snap + "/lib", *libs, "-o", f"{od}/bin/{name}"]
        r = subprocess.run(cmd, capture_output=True, text=True)
        return name, r.returncode, r.stderr[-300:]
    srcs = [s for s in sorted(glob.glob(PROG + "/*.cxx")) if os.path.basename(s)[:-4] not in SKIP]
    with ThreadPoolExecutor(6) as ex: comps = list(ex.map(comp, srcs))
    open(od + "/compile.txt", "w").write("\n".join(f"{n}\t{rc}\t{err.strip()[:200]}" for n, rc, err in comps) + "\n")
    probe = snap + "/dprobe"
    for tag in "ABC":
        r = subprocess.run(["python3", "-I", TOOLS + "/par_cases.py", f"{N}/cases_{tag}.py", probe, ATT, "6"], capture_output=True, text=True)
        open(f"{od}/dprobe_{tag}.txt", "w").write(r.stdout)
    with ThreadPoolExecutor(6) as ex: lines = list(ex.map(run_prog, prog_manifest(od + "/bin")))
    open(od + "/prog.txt", "w").write("\n".join(lines) + "\n")
    print(v, "done", flush=True)
