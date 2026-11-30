#!/usr/bin/env python3
import re,sys
path,mode=sys.argv[1],sys.argv[2]          # mode: strict | keephead
t=open(path).read(); notes=[]
def repl(m):
    h,th=m.group(1),m.group(2)
    if h.strip()=="" : notes.append("took-theirs"); return th
    if th.strip()=="": notes.append("took-head"); return h
    il=lambda s:all(l.startswith("#include") for l in s.splitlines() if l.strip())
    if il(h) and il(th):
        notes.append("union-includes"); return "".join(sorted(set(h.splitlines(True))|set(th.splitlines(True))))
    if mode=="keephead": notes.append("KEPT-HEAD-OVERLAP"); return h
    notes.append("SEMANTIC"); return m.group(0)
t2=re.sub(r'<<<<<<< HEAD\n(.*?)=======\n(.*?)>>>>>>> [^\n]*\n',repl,t,flags=re.S)
open(path,"w").write(t2); print(",".join(notes))
sys.exit(1 if "SEMANTIC" in notes else 0)
