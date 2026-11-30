#!/usr/bin/env python3
"""gtest_merge.py BASE OURS THEIRS OUT : 3-way merge of a C++ GTest file at the level of top-level blocks.
Additions by THEIRS are inserted after their anchor in OURS; a block changed by both sides is a conflict (exit 1),
except that a namespace block is merged recursively. Output is written to OUT."""
import sys, re

def split_blocks(text):
    """Split into top-level blocks. Comments/blank lines before a block belong to it."""
    lines = text.splitlines(True); blocks = []; cur = []; depth = 0; in_c = False
    for ln in lines:
        cur.append(ln); s = ln; i = 0; instr = None
        while i < len(s):
            c = s[i]
            if in_c:
                if s.startswith("*/", i): in_c = False; i += 1
            elif instr:
                if c == "\\": i += 1
                elif c == instr: instr = None
            else:
                if s.startswith("//", i): break
                if s.startswith("/*", i): in_c = True; i += 1
                elif c in "\"'": instr = c
                elif c == "{": depth += 1
                elif c == "}": depth -= 1
            i += 1
        st = ln.strip()
        if depth == 0 and not in_c and st and not st.startswith("//") and (st.endswith("}") or st.endswith("};") or st.endswith(";") or st.startswith("#") or st.endswith("// namespace") or re.search(r"\}\s*//", st)):
            blocks.append("".join(cur)); cur = []
    if cur: blocks.append("".join(cur))
    return blocks

def key(b):
    lines = [re.sub(r"\s+", " ", l.strip()) for l in b.splitlines() if l.strip() and not l.strip().startswith("//")]
    if not lines: return b.strip()[:60]
    if re.match(r"namespace\b", lines[0]):
        # an anonymous namespace is identified by what it declares first, not by being "a namespace"
        inner = [l for l in lines[1:] if not l.startswith(("{", "}"))]
        return "ns:" + (inner[0] if inner else lines[0])
    return lines[0]

def keyed(blocks):
    seen = {}; out = []
    for b in blocks:
        k = key(b); n = seen.get(k, 0); seen[k] = n + 1; out.append((k, n, b))
    return out

def is_ns(b): return bool(re.match(r"\s*(//.*\n\s*)*namespace\b[^;{]*\{", b)) and b.rstrip().endswith(("}", "// namespace"))

def split_ns(b):
    i = b.index("{") + 1; j = b.rindex("}")
    return b[:i], b[i:j], b[j:]

def merge(base, ours, theirs):
    B, O, T = keyed(split_blocks(base)), keyed(split_blocks(ours)), keyed(split_blocks(theirs))
    bmap = {(k, n): b for k, n, b in B}; omap = {(k, n): b for k, n, b in O}
    result = [[k, n, b] for k, n, b in O]
    idx = {(k, n): i for i, (k, n, b) in enumerate(result)}
    prev = None
    for k, n, b in T:
        kk = (k, n)
        if kk in omap:
            if kk in bmap and bmap[kk] != b:
                if omap[kk] == bmap[kk]: result[idx[kk]][2] = b
                elif omap[kk] != b:
                    if is_ns(b) and is_ns(omap[kk]) and is_ns(bmap[kk]):
                        h, inner_t, f = split_ns(b); h2, inner_o, f2 = split_ns(omap[kk]); _, inner_b, _ = split_ns(bmap[kk])
                        result[idx[kk]][2] = h2 + merge(inner_b, inner_o, inner_t) + f2
                    else: raise SystemExit(f"CONFLICT in block: {k[:80]}")
            prev = kk; continue
        if kk in bmap: prev = None; continue   # theirs deleted a base block: keep ours
        # an addition by theirs: insert after its anchor, else at the end
        pos = idx[prev] + 1 if prev in idx else len(result)
        result.insert(pos, [k, n, b])
        idx = {(kk2, nn2): i for i, (kk2, nn2, _) in enumerate(result)}
        prev = kk
    return "".join(b for _, _, b in result)

if __name__ == "__main__":
    base, ours, theirs = (open(p).read() for p in sys.argv[1:4])
    merged = merge(base, ours, theirs)
    open(sys.argv[4], "w").write(merged)
