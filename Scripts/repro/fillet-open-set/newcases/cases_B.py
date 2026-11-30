"""Replayable dprobe cases for upstream issues 1665 and 1706 (batch B).

Same tuple format as tools/run_cases.py: (issue, label, src, op, specs). `att` is the attachments root that holds one directory per
issue, here <scratchpad>/fillets/newcases/att.

Only the two issues with a dprobe-expressible part appear here. The others need an API sequence or an offset after the fillet, so
they are standalone programs in prog/ (each prints one RESULT line; a signal is CRASH):
  occt1727  Simulate -> SetLaw -> Build                     (prog/occt1727.cxx)
  occt1716  NbSurfaces after a failed Build                 (prog/occt1716.cxx hub 17 nbsurf; control: box 100 nbsurf)
  occt1706  fillet, then BRepOffset_MakeOffset thick solid  (prog/occt1706.cxx)
  occt1719  MakeThickSolidByJoin Intersection + true        (prog/occt1719.cxx)
  occt1720  MakeThickSolidByJoin, other join modes          (prog/occt1720.cxx)
  occt1704  face precondition only; the STEP writer part is not expressible in this build (prog/occt1704.cxx)

Data: att/1665/s5.brep is NOT the reporter's file. The reporter supplied s5.step (att/1665/s5.step); this build has no STEP reader, so
it was translated once with prog/step2brep_1665.cxx (Homebrew OCCT 7.9.3, default STEP healing): 1 solid, 10 faces, 24 edges, valid.
Edge numbers below are therefore the numbering of that .brep (DRAW `explode s e` order), not any numbering the reporter used: the
issue does not say which edges were selected (see REPORT_B.md).
"""


def cases(att):
    def a(issue, name):
        return f"{att}/{issue}/{name}"

    s5 = a(1665, "s5.brep")
    c = [
        # 1706: the fillet half of tests/bugs/modalg_8/bug31601 (the offset half is prog/occt1706.cxx)
        ("1706", "bug31601 fillet half: 50x50x10 box, all 12 edges r=4", "box:50,50,10", "blendall", ["4"]),
        # 1665: single-edge fillets on creased edges (normal angle >= ~78 deg) of the translated s5 solid
        ("1665", "s5 r=1 edge 5 (90 deg crease, control: builds)", s5, "blend", ["1:5"]),
        ("1665", "s5 r=1.4 edge 5 (90 deg crease, control: builds)", s5, "blend", ["1.4:5"]),
        ("1665", "s5 r=1 edge 17 (90 deg crease)", s5, "blend", ["1:17"]),
        ("1665", "s5 r=1.4 edge 17 (90 deg crease)", s5, "blend", ["1.4:17"]),
        ("1665", "s5 r=1 edge 12 (83 deg crease)", s5, "blend", ["1:12"]),
        ("1665", "s5 r=1.4 edge 12 (83 deg crease)", s5, "blend", ["1.4:12"]),
        ("1665", "s5 r=1 edge 14 (83 deg crease)", s5, "blend", ["1:14"]),
        ("1665", "s5 r=1 edge 16 (3 deg crease)", s5, "blend", ["1:16"]),
        ("1665", "s5 r=1 edge 13 (10 deg crease)", s5, "blend", ["1:13"]),
        ("1665", "s5 r=1 five ~90 deg edges together (5,8,17,19,22)", s5, "blend",
         ["1:5", "1:8", "1:17", "1:19", "1:22"]),
        ("1665", "s5 r=1.4 five ~90 deg edges together (5,8,17,19,22)", s5, "blend",
         ["1.4:5", "1.4:8", "1.4:17", "1.4:19", "1.4:22"]),
    ]
    return c
