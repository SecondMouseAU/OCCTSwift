"""Cases for the eight upstream issues 1822 1821 1808 1775 1774 1769 1761 1746 (batch A).

cases(att) returns the dprobe-expressible cases in run_cases.py's tuple format (issue, label, src, op, specs).
att is the attachments root, one directory per issue: <scratchpad>/fillets/newcases/att.

Data: 1822, 1821, 1808, 1774 and 1761 use the reporters' own files (fetched, never committed). 1775 and 1769 build their shape in code, so
their cases replay a .brep that prog/occt1775.cxx and prog/occt1769.cxx wrote (see the commands below); 1746 is a timing curve and
has no dprobe form, only prog/occt1746.cxx.

prog_cases(prog, att) returns the cases that need the standalone programs in prog/: (issue, label, [argv...]). Run each argv as one
process with a timeout; the program prints one RESULT line (a signal ends it before RESULT, which is a crash).

Regenerating the two derived data sets (the programs are built as their header comments say):
    mkdir -p att/1775 && for n in 16 17 24; do OCCT1775_WRITE=att/1775/pyramid_$n.brep prog/occt1775 $n fillet 0.5; done
    mkdir -p att/1769 && for s in -0.0015 -0.0012 -0.0005 -0.0002 0; do OCCT1769_WRITEDIR=att/1769 prog/occt1769 $s; done
"""


def cases(att):
    def a(issue, name):
        return f"{att}/{issue}/{name}"

    pyr = lambda n: a(1775, f"pyramid_{n}.brep")  # noqa: E731
    shell = lambda s: a(1769, f"shell_{s}.brep")  # noqa: E731
    p1774 = a(1774, "crash_part_half.brep")
    # 1761: the reporter's edges (all edges of faces 43 and 46) in DRAW `explode s e` numbering, in the order the reporter's code adds them
    e1761 = (44, 148, 149, 150, 151, 155, 47, 156)

    c = [
        # 1822: crash with an oversized fillet. test.tcl: blend result model 35.0 model_4 35.0 model_7 35.0 model_21 35.0 model_10
        ("1822", "reporter script, r=35 edges 4,7,21,10", a(1822, "model.brep"), "blend", ["35:4", "35:7", "35:21", "35:10"]),
        ("1822", "r=15 same edges (control)", a(1822, "model.brep"), "blend", ["15:4", "15:7", "15:21", "15:10"]),
        ("1822", "r=34 same edges", a(1822, "model.brep"), "blend", ["34:4", "34:7", "34:21", "34:10"]),
        # 1821: resubmission of 1430, same model.brep. The two no_crash scripts end in checkshape, the three self_intersection scripts in bopcheck
        ("1821", "no_crash_1 r=2 edges 2,5", a(1821, "model.brep"), "blend", ["2:2", "2:5"]),
        ("1821", "no_crash_2 r=2 edges 51,54", a(1821, "model.brep"), "blend", ["2:51", "2:54"]),
        ("1821", "self_intersection_1 r=1 edges 92,95,98,99", a(1821, "model.brep"), "blend", ["1:92", "1:95", "1:98", "1:99"]),
        ("1821", "self_intersection_2 r=1.7 edge 2", a(1821, "model.brep"), "blend", ["1.7:2"]),
        ("1821", "self_intersection_3 r=1.7 edge 51", a(1821, "model.brep"), "blend", ["1.7:51"]),
        # 1808: crash with a fillet on all edges. test.tcl: blend result mod 1 mod_1 ... 1 mod_24 (24 edges, r=1)
        ("1808", "reporter script, 24 edges r=1", a(1808, "model.brep"), "blend", [f"1:{i}" for i in range(1, 25)]),
        ("1808", "all 24 edges r=0.25 (control)", a(1808, "model.brep"), "blend", [f"0.25:{i}" for i in range(1, 25)]),
        ("1808", "all 24 edges r=2", a(1808, "model.brep"), "blend", [f"2:{i}" for i in range(1, 25)]),
        # 1775: pyramid of N lateral faces (cylinder cut by N half-spaces through the apex), one lateral edge. dprobe replays the .brep
        # prog/occt1775 wrote; the lateral edge's DRAW index is 1 for N=16 and 2 for N=17, 24 (printed by the program as WROTE ...)
        ("1775", "pyramid N=16 fillet r=0.5 (works per issue)", pyr(16), "blend", ["0.5:1"]),
        ("1775", "pyramid N=17 fillet r=0.5", pyr(17), "blend", ["0.5:2"]),
        ("1775", "pyramid N=24 fillet r=0.5", pyr(24), "blend", ["0.5:2"]),
        ("1775", "pyramid N=16 chamfer d=0.5", pyr(16), "chamf", ["0.5:1"]),
        ("1775", "pyramid N=17 chamfer d=0.5", pyr(17), "chamf", ["0.5:2"]),
        ("1775", "pyramid N=24 chamfer d=0.5", pyr(24), "chamf", ["0.5:2"]),
        # 1774: the reporter's six edges, r=0.5, ids in TopExp_Explorer unique-edge order (the same numbering as DRAW explode).
        # Caveat: dprobe fillets the compound and uses DRAW's SetParams/SetContinuity; prog/occt1774 follows the reporter's repro.cxx
        # (first child solid, default setup) and measured the identical result.
        ("1774", "6 edges r=0.5 (16,17,20,21,78,85)", p1774, "blend", [f"0.5:{i}" for i in (16, 17, 20, 21, 78, 85)]),
        ("1774", "edge 16 alone r=0.5 (control)", p1774, "blend", ["0.5:16"]),
        # 1769: sewn half-cylinder, radius-75 fillet on the shared edge (DRAW index 3 of 7), tilt aShift. dprobe replays the sewn shell
        # that prog/occt1769 wrote. Measured on IR: invalid at -0.0015 and -0.0012, valid at -0.0005, fillet face gone at -0.0002.
        # aShift=+0.0005 is left out on purpose: its .brep round trip throws in Build where the in-memory shell builds (prog/occt1769 +0.0005).
        ("1769", "aShift=-0.0015 r=75 shared edge", shell("-0.001500"), "blend", ["75:3"]),
        ("1769", "aShift=-0.0012 r=75 shared edge", shell("-0.001200"), "blend", ["75:3"]),
        ("1769", "aShift=-0.0005 r=75 shared edge", shell("-0.000500"), "blend", ["75:3"]),
        ("1769", "aShift=-0.0002 r=75 shared edge", shell("-0.000200"), "blend", ["75:3"]),
        ("1769", "aShift=0 r=75 shared edge (control)", shell("+0.000000"), "blend", ["75:3"]),
        # 1761: r=3 on all edges of faces 43 and 46 of the Y rib, in the reporter's order and reversed
        ("1761", "Y rib r=3, 8 edges, reporter order", a(1761, "conge-y-nervure-base.brep"), "blend", [f"3:{i}" for i in e1761]),
        ("1761", "Y rib r=3, 8 edges, reversed", a(1761, "conge-y-nervure-base.brep"), "blend", [f"3:{i}" for i in reversed(e1761)]),
    ]
    return c


def prog_cases(prog, att):
    """Cases that need a standalone program. Each is (issue, label, argv); prog is the directory holding the built programs."""

    def p(name):
        return f"{prog}/{name}"

    out = []
    # 1775: the reporter's own construction (cylinder cut by N half-spaces), N lateral faces, fillet and chamfer of one lateral edge
    for n in (16, 17, 18, 20, 24, 32):
        out.append(("1775", f"pyramid N={n} fillet r=0.5", [p("occt1775"), str(n), "fillet", "0.5"]))
    for n in (16, 17, 24):
        out.append(("1775", f"pyramid N={n} chamfer d=0.5", [p("occt1775"), str(n), "chamfer", "0.5"]))
    # 1774: the reporter's repro.cxx, default setup, first child solid
    out.append(("1774", "repro.cxx: 6 edges r=0.5 (solid, default setup)", [p("occt1774"), f"{att}/1774/crash_part_half.brep"]))
    # 1769: the reporter's fillet(aShift), one process per value, and the reporter's full scan in one process
    for s in ("-0.0015", "-0.0012", "-0.0005", "-0.0002", "0", "+0.0005"):
        out.append(("1769", f"fillet(aShift={s})", [p("occt1769"), s]))
    out.append(("1769", "scan -0.0015..+0.0005 step 5e-5 (reporter's main)", [p("occt1769"), "scan"]))
    # 1761: the reporter's repro_fillet_y_rib.cpp (default setup), plus order variants
    for o in ("asis", "rev", "rot3", "shuf1", "shuf2"):
        out.append(("1761", f"repro_fillet_y_rib.cpp, edge order {o}", [p("occt1761"), f"{att}/1761/conge-y-nervure-base.brep", o]))
    # 1821: the same five scripts with the reporter's own checks (checkshape = BRepCheck, bopcheck = BOPAlgo_CheckerSI)
    m = f"{att}/1821/model.brep"
    out += [
        ("1821", "no_crash_1 (checkshape+bopcheck)", [p("occt1821"), m, "2:2", "2:5"]),
        ("1821", "no_crash_2 (checkshape+bopcheck)", [p("occt1821"), m, "2:51", "2:54"]),
        ("1821", "self_intersection_1 (bopcheck)", [p("occt1821"), m, "1:92", "1:95", "1:98", "1:99"]),
        ("1821", "self_intersection_2 (bopcheck)", [p("occt1821"), m, "1.7:2"]),
        ("1821", "self_intersection_3 (bopcheck)", [p("occt1821"), m, "1.7:51"]),
    ]
    # 1746: timing curve, one size per process; compare add_s / total_s / cpu_total_s against edges
    for n in (2, 4, 6, 8, 10, 12, 14):
        out.append(("1746", f"plate n={n} fillet r=2 upright edges", [p("occt1746"), str(n)]))
    out.append(("1746", "plate n=14 chamfer d=2 upright edges", [p("occt1746"), "14", "chamfer"]))
    return out
