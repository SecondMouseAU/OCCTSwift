#!/usr/bin/env python3
"""matrix.py OUTDIR VARIANTS_TSV NAME... : for each variant build, snapshot, compile dprobe, run the cases and the fillet GTests."""
import sys, os, subprocess, shutil, time, glob, re
OUT, VT, names = sys.argv[1], sys.argv[2], sys.argv[3:]
SP = os.path.dirname(os.path.dirname(OUT.rstrip("/")))  # not used
BUILDSRC = os.environ.get("BUILDSRC") or sys.exit("set BUILDSRC to a detached worktree of the OCCT clone that has a configured _build")
TOOLS = os.path.join(os.path.dirname(OUT.rstrip("/")), "tools")
ATT = os.path.join(os.path.dirname(OUT.rstrip("/")), "attachments")
FILTER = "BRepFilletAPI*:BRepBlend*:BlendFunc*:ChFi*:FilletSurf*:*WireExplorer*:GeomPlate*:IntAna*:*RemoveFeatures*:*Defeatur*:BRepFill*"
sha = dict(l.rstrip("\n").split("\t") for l in open(VT))
def sh(cmd, **kw): return subprocess.run(cmd, capture_output=True, text=True, **kw)
def log(msg): print(time.strftime("%H:%M:%S"), msg, flush=True)
for name in names:
    d = os.path.join(OUT, name); os.makedirs(d, exist_ok=True); t0 = time.time()
    if name not in sha: log(f"{name}: unknown variant"); continue
    r = sh(["git", "-c", "core.hooksPath=/dev/null", "-C", BUILDSRC, "checkout", "-q", "--detach", sha[name]])
    if r.returncode: open(d+"/error.txt","w").write(r.stderr); log(f"{name}: CHECKOUT FAILED"); continue
    with open(d+"/build.log","w") as bl:
        # FILES.cmake of the variant must be re-read, or its new test files are never compiled (IR's contributor notes say so)
        cm = subprocess.run(["cmake", "-S", BUILDSRC, "-B", BUILDSRC+"/_build"], stdout=bl, stderr=subprocess.STDOUT)
        if cm.returncode: bl.write("\nCMAKE CONFIGURE FAILED\n")
        b = subprocess.run(["ninja", "-C", BUILDSRC+"/_build", "-j10", "OpenCascadeGTest"], stdout=bl, stderr=subprocess.STDOUT)
    if b.returncode:
        err = [l for l in open(d+"/build.log").read().splitlines() if "error:" in l or "FAILED:" in l][:6]
        open(d+"/BUILD_FAILED.txt","w").write("\n".join(err)); log(f"{name}: BUILD FAILED rc={b.returncode}: {err[:2]}")
        open(OUT+"/summary.tsv","a").write(f"{name}\tBUILD_FAIL\t\t\t\n"); continue
    libdir = os.path.dirname(glob.glob(BUILDSRC+"/_build/**/libTKernel*.dylib", recursive=True)[0])
    snap = os.path.join(OUT, "snap", name)
    if os.path.exists(snap): shutil.rmtree(snap)
    os.makedirs(snap)
    sh(["cp", "-cR", libdir, snap+"/lib"])
    os.makedirs(snap+"/inc")
    for root, dirs, files in os.walk(BUILDSRC+"/src"):
        if "GTests" in root.split(os.sep): continue
        for fn in files:
            if fn.endswith((".hxx", ".lxx", ".pxx", ".gxx", ".h")): shutil.copy2(os.path.join(root, fn), snap+"/inc/"+fn)
    gen = BUILDSRC+"/_build/include/opencascade"
    for fn in os.listdir(gen):
        if not os.path.exists(snap+"/inc/"+fn): shutil.copy2(os.path.join(gen, fn), snap+"/inc/"+fn)
    probe = os.path.join(snap, "dprobe")
    c = sh(["clang++", "-std=c++17", "-Wno-deprecated-declarations", "-O1", "-I"+snap+"/inc", TOOLS+"/dprobe.cxx", "-L"+snap+"/lib", "-Wl,-rpath,"+snap+"/lib",
            *sorted({"-l"+os.path.basename(p)[3:].split(".")[0] for p in glob.glob(snap+"/lib/libTK*.dylib")}), "-o", probe])
    if c.returncode: open(d+"/PROBE_FAILED.txt","w").write(c.stderr[-2000:]); log(f"{name}: dprobe compile failed")
    else:
        r = sh(["python3", "-I", TOOLS+"/par_cases.py", TOOLS+"/run_cases.py", probe, ATT, "6"])
        open(d+"/cases.txt","w").write(r.stdout)
    gt = glob.glob(BUILDSRC+"/_build/**/OpenCascadeGTest", recursive=True)
    gres = ""
    if gt:
        try:
            g = subprocess.run([gt[0], "--gtest_filter="+FILTER], capture_output=True, text=True, timeout=1800, env={**os.environ, "CSF_OCCTDataPath": BUILDSRC+"/data"})
            open(d+"/gtest.txt","w").write(g.stdout[-200000:]); gres = g.stdout
        except subprocess.TimeoutExpired as e:
            open(d+"/gtest.txt","w").write("TIMEOUT\n"+(e.stdout.decode() if isinstance(e.stdout,bytes) else (e.stdout or ""))[-100000:]); gres = "TIMEOUT"
    m = re.search(r"\[  PASSED  \] (\d+) test", gres); f = [x for x in re.findall(r"\[  FAILED  \] ([^\n(]+?)(?: \(|\n)", gres) if not re.match(r"\d+ tests?, listed below", x)]
    ncase = len(open(d+"/cases.txt").read().splitlines()) if os.path.exists(d+"/cases.txt") else 0
    open(OUT+"/summary.tsv","a").write(f"{name}\tok\t{ncase}\t{m.group(1) if m else '?'}\t{len(set(f))}\n")
    log(f"{name}: done in {int(time.time()-t0)}s; cases={ncase} gtest passed={m.group(1) if m else '?'} failed={len(set(f))}")
