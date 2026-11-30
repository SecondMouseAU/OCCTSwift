"""Cases for OCCT issues 1702, 1701, 1695 and 1639, in run_cases.py's format: (issue, label, src, op, specs).

att is the root directory holding one directory per issue (newcases/att). Issue 1695 has a second data set from the
issue's comment, kept in att/1695/second/. 1695/input_solid.brep is the issue's embedded binary BREP rewritten as text
BREP (see REPORT_C.md, "Data provenance"); the other files are the reporters' own, unmodified.

Issues 1631, 1632 and 1673 are not dprobe-expressible (an external Law_Function; an API request; a ThruSections loft built in
code) and have standalone programs in newcases/prog/. Replay each as one process; a signal is a CRASH:
    occt1631 [setradius|addlaw|setradiusfirst|simple]          (issue 1631: Build() throws or crashes)
    occt1673 1.0   occt1673 1.3   occt1673 1.05                (issue 1673: SIGSEGV at 1.0 and 1.3, not at 1.05)
    occt1632 2.5                                               (issue 1632: the use case at ChFi3d_ChBuilder level; context only)
and, for the symptoms dprobe's RESULT line cannot show (tolerance, curve-on-surface, bounding-box rise), the same files with:
    occt1702 brep <att>/1702/bar_plate_r1.6.brep plain 1.3
    occt1701 brep <att>/1701/prefillet.brep plain 1.3
    occt1695 <att>/1695/input_solid.brep pick1 plain 1.3      occt1695 <att>/1695/second/prefillet.brep pick2 plain 1.05
    occt1639 brep <att>/1639/fillet_face_order/brep/prism_as_built.brep plain
What dprobe's RESULT discriminates for these cases: 1702 nothing (no symptom on IR; bopfaults is the same kind of count either side),
1701 and 1695 bopfaults (large at the failing radius, 0 at the neighbours), 1639 vol (10559 against 29799.9).
"""

TIMEOUT = 60


def cases(att):
    def a(issue, name):
        return f"{att}/{issue}/{name}"

    c = [
        # 1702: plate crossed by a round bar; s_11 = plate bottom face / bar (line), s_21 = plate side / bar (arc). Claimed: r1.6 invalid.
        ("1702", "bar r1.5, s_11+s_21 r=1.3 (the valid one)", a(1702, "bar_plate_r1.5.brep"), "blend", ["1.3:11", "1.3:21"]),
        ("1702", "bar r1.6, s_11+s_21 r=1.3 (claimed invalid)", a(1702, "bar_plate_r1.6.brep"), "blend", ["1.3:11", "1.3:21"]),
        ("1702", "bar r1.6, s_11 alone r=1.3", a(1702, "bar_plate_r1.6.brep"), "blend", ["1.3:11"]),
        ("1702", "bar r1.6, s_21 alone r=1.3", a(1702, "bar_plate_r1.6.brep"), "blend", ["1.3:21"]),
        # 1701: lip root fillet r=1.3, fillet the concave end edge 6 at the equal radius. Claimed: vertex tolerance 4.83, bad cut.
        ("1701", "edge 6 r=1.3 (equal to the root fillet)", a(1701, "prefillet.brep"), "blend", ["1.3:6"]),
        ("1701", "edge 6 r=1.35 (control)", a(1701, "prefillet.brep"), "blend", ["1.35:6"]),
        ("1701", "edge 6 r=1.299 (control)", a(1701, "prefillet.brep"), "blend", ["1.299:6"]),
        ("1701", "edge 6 r=1.301 (control)", a(1701, "prefillet.brep"), "blend", ["1.301:6"]),
        # 1695: first solid (plate drafted 1 deg + cylinder), edges 5 = top/cylinder line, 4 = side/cylinder ellipse.
        ("1695", "solid 1, edges 5+4 r=1.3", a(1695, "input_solid.brep"), "blend", ["1.3:5", "1.3:4"]),
        ("1695", "solid 1, edges 5+4 r=1.25 (control)", a(1695, "input_solid.brep"), "blend", ["1.25:5", "1.25:4"]),
        ("1695", "solid 1, edge 5 alone r=1.3", a(1695, "input_solid.brep"), "blend", ["1.3:5"]),
        ("1695", "solid 1, edge 4 alone r=1.3", a(1695, "input_solid.brep"), "blend", ["1.3:4"]),
        # 1695, the comment's second solid: line = edge 33, arc = edge 32 (the comment's DRAW script: blend r s 1.05 s_33 1.05 s_32).
        ("1695", "solid 2, edges 33+32 r=1.05", a(1695, "second/prefillet.brep"), "blend", ["1.05:33", "1.05:32"]),
        ("1695", "solid 2, edges 33+32 r=1.03 (control)", a(1695, "second/prefillet.brep"), "blend", ["1.03:33", "1.03:32"]),
        ("1695", "solid 2, edges 33+32 r=1.07 (control)", a(1695, "second/prefillet.brep"), "blend", ["1.07:33", "1.07:32"]),
        ("1695", "solid 2, edge 33 alone r=1.05", a(1695, "second/prefillet.brep"), "blend", ["1.05:33"]),
        ("1695", "solid 2, edge 32 alone r=1.05", a(1695, "second/prefillet.brep"), "blend", ["1.05:32"]),
        # 1639: the same solid in two face orders; r=2 on the top arc and the top straight edge meeting its high end.
        # DRAW edge numbers differ per file because the face order differs: as built arc=7 line=4, reversed arc=2 line=1.
        ("1639", "as built (side wall first) arc+line r=2", a(1639, "fillet_face_order/brep/prism_as_built.brep"), "blend", ["2:7", "2:4"]),
        ("1639", "reversed (top face first) arc+line r=2", a(1639, "fillet_face_order/brep/prism_reversed.brep"), "blend", ["2:2", "2:1"]),
    ]
    return c
