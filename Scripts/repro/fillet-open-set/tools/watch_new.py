#!/usr/bin/env python3
"""watch_new.py MATRIX NEWCASES OUT VARIANT... : run run_new.py for each variant once its matrix snapshot is complete (summary.tsv has a line for it)."""
import sys, os, time, subprocess
M, N, OUT = sys.argv[1:4]; todo = list(sys.argv[4:]); here = os.path.dirname(os.path.abspath(__file__))
while todo:
    done_lines = open(M + "/summary.tsv").read().splitlines() if os.path.exists(M + "/summary.tsv") else []
    done = {l.split("\t")[0] for l in done_lines if l.split("\t")[1:2] == ["ok"]}
    ready = [v for v in todo if v in done and os.path.exists(f"{M}/snap/{v}/dprobe") and not os.path.exists(f"{OUT}/{v}/prog.txt")]
    skip = [v for v in todo if os.path.exists(f"{OUT}/{v}/prog.txt")]
    for v in skip: todo.remove(v)
    if ready:
        v = ready[0]; subprocess.run(["python3", "-I", here + "/run_new.py", M, N, OUT, v]); todo.remove(v); continue
    time.sleep(45)
print("all done", flush=True)
