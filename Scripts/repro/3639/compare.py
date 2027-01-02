"""#3639: compare the visible and hidden points of ./union_b and ./union_a (see run.sh).

Each row is measured against ./union_b on the same solid turned a further 30 degrees.
"""
import collections
import math
import subprocess
import sys
def get(exe,args):
    out=subprocess.run(['./'+exe]+args,capture_output=True,text=True).stdout
    d={'V':[],'H':[]}
    for l in out.split('\n'):
        if l:
            k,x,y=l.split(); d[k].append((float(x),float(y)))
    return d
def grid(p,c=0.3):
    g=collections.defaultdict(list)
    for x,y in p: g[(int(math.floor(x/c)),int(math.floor(y/c)))].append((x,y))
    return g
def missing(ref,got,tol=0.25):
    g=grid(got); out=[]
    for x,y in ref:
        i,j=int(math.floor(x/.3)),int(math.floor(y/.3))
        if not any((x-a)**2+(y-b)**2<=tol*tol for di in(-1,0,1) for dj in(-1,0,1) for a,b in g.get((i+di,j+dj),())): out.append((x,y))
    return out
def box(m):
    if not m: return ''
    xs=[p[0] for p in m]; ys=[p[1] for p in m]
    return 'x[%.1f %.1f] y[%.1f %.1f]'%(min(xs),max(xs),min(ys),max(ys))
shapes=sys.argv[1:] or ['torus','torusFat','torusNurbs','revEllipse','revSpline','cylinder','sphere','cone']
views=[('-Y',0,(0,-1,0)),('+Y',0,(0,1,0)),('+X',90,(1,0,0)),('-X',90,(-1,0,0))]
for s in shapes:
    for vn,off,d in views:
        a=lambda deg:[s,str(deg+off)]+[str(c) for c in d]
        ref=get('union_b',a(30))
        for tag,exe,deg in [('before 0',"union_b",0),('after  0','union_a',0),('before .001','union_b',.001),('after  .001','union_a',.001)]:
            g=get(exe,a(deg))
            res=[]
            for k in 'VH':
                mi=missing(ref[k],g[k]); ex=missing(g[k],ref[k])
                res.append(f'{k}: lost {len(mi):5d} {box(mi):32s} extra {len(ex):5d} {box(ex):32s}')
            print(f'{s:10} {vn} {tag:11} | '+' | '.join(res))
