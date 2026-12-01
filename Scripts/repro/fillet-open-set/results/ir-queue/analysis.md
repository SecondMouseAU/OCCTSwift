# Fillet and chamfer: every case on the shipped kernel, IR, the re-cut chain and the full collection

Statuses: OK (done, valid, no BOP faults), refused (done=0), SUSPECT (valid but BOP faults, or several solids), INVALID (done but BRepCheck-invalid or a symptom metric is bad), CRASH (signal), HANG (60 s limit; unverified under load), NOBUILD.

## Summary per variant

| variant | cases | OK | refused | SUSPECT | INVALID | CRASH | HANG |
|---|---|---|---|---|---|---|---|
| v802 | 153 | 43 | 32 | 20 | 33 | 20 | 3 |
| c1 | 153 | 51 | 27 | 18 | 31 | 21 | 3 |
| ir | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| chain1669 | 153 | 42 | 55 | 21 | 11 | 20 | 2 |
| chain1670 | 153 | 42 | 55 | 21 | 11 | 20 | 2 |
| t1623 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| collect | 153 | 52 | 48 | 22 | 10 | 16 | 3 |
| ch0 | 43 | 12 | 18 | 8 | 3 | 0 | 2 |
| ch1 | 153 | 52 | 51 | 23 | 7 | 16 | 2 |
| ch2 | 153 | 54 | 42 | 30 | 7 | 16 | 2 |
| ch3 | 153 | 54 | 49 | 23 | 7 | 16 | 2 |
| ch4 | 153 | 54 | 47 | 19 | 7 | 16 | 8 |
| ch4t | 43 | 7 | 7 | 7 | 11 | 4 | 7 |
| ch5 | 153 | 54 | 49 | 19 | 7 | 16 | 6 |
| ch5t | 43 | 14 | 19 | 5 | 0 | 0 | 5 |
| fix1824 | 153 | 43 | 18 | 24 | 34 | 22 | 9 |
| pr1432 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1507 | 153 | 41 | 18 | 22 | 41 | 24 | 4 |
| pr1522 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1533 | 153 | 45 | 18 | 21 | 40 | 22 | 4 |
| pr1537 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1642 | 153 | 42 | 18 | 19 | 43 | 24 | 4 |
| pr1666 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1667 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1668 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1714 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1728 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1730 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1732 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1737 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1753 | 153 | 44 | 18 | 20 | 40 | 24 | 4 |
| pr1754 | 153 | 44 | 21 | 20 | 37 | 24 | 4 |
| pr1756 | 153 | 42 | 20 | 21 | 41 | 22 | 4 |
| pr1763 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1772 | 153 | 44 | 22 | 19 | 37 | 24 | 4 |
| pr1794 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1797 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1809 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |
| pr1823 | 153 | 42 | 17 | 21 | 42 | 24 | 4 |
| pr1824 | 153 | 47 | 18 | 25 | 34 | 22 | 4 |
| pr1825 | 153 | 42 | 18 | 21 | 41 | 24 | 4 |

## Per case

| case | v802 (vanilla 8.0.2) | c1 (shipped 8.0.2 + 51 patches) | ir | chain1670 | collect | ch3 (collect + chamfer gate + repair) | single PRs that CHANGE it vs ir (better+ / worse-) |
|---|---|---|---|---|---|---|---|
| #691 r=1 edge 20 | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused pr1754+:refused pr1772+:refused |
| #692 r=1 edge 17 | INVALID | INVALID | INVALID | refused | SUSPECT | SUSPECT | chain1669+:refused chain1670+:refused pr1754+:SUSPECT pr1772+:refused |
| #694 r=1 edge 6 | SUSPECT | SUSPECT | SUSPECT | SUSPECT | OK | OK | pr1754+:OK pr1772+:OK |
| #736 vol.brep r=0.99 edge 6 | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #736 vol.brep r=1 edge 6 | INVALID | INVALID | INVALID | refused | SUSPECT | SUSPECT | chain1669+:refused chain1670+:refused pr1824+:SUSPECT |
| #736 vol.brep r=1.01 edge 6 | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #737 chamfer d=1 edge 13 | SUSPECT | SUSPECT | SUSPECT | SUSPECT | INVALID | OK | pr1642-:INVALID |
| #737 r=1 edge 13 | SUSPECT | INVALID | SUSPECT | SUSPECT | refused | OK | pr1642-:INVALID |
| #899 r=1 edge 13 | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused pr1754+:refused pr1772+:refused |
| #900 r=1 edge 5 | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused pr1754+:refused pr1772+:refused |
| #1177 10 cube, chamfer d=10 | refused | refused | INVALID | INVALID | INVALID | refused |  |
| #1177 10 cube, chamfers 5+5 on opposite edges | refused | refused | refused | refused | refused | refused |  |
| #1177 10 cube, fillets 5+5 on opposite edges | refused | OK | OK | OK | OK | OK |  |
| #1177 10 cube, one edge d=10 (fillet) | refused | refused | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1217 prism Y=-76.6894 chamfer d=1 edge 3 | refused | refused | refused | refused | refused | refused |  |
| #1217 prism Y=-76.75 chamfer d=1 edge 3 (control) | OK | OK | OK | OK | OK | OK |  |
| #1421 example.brep r=1 edge 22 | refused | refused | refused | refused | refused | refused |  |
| #1427 tapered 2.8 deg r=1 edge 12 (the good case) | OK | OK | OK | OK | OK | OK |  |
| #1427 tapered 2.9 deg r=1 edge 12 | refused | refused | refused | refused | refused | refused |  |
| #1430 crash_1 r=2 edges 2,5 | CRASH | CRASH | CRASH | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1430 crash_2 r=2 edges 51,54 | CRASH | CRASH | CRASH | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1430 r=1 edge 67 (found by the sweep) | INVALID | INVALID | HANG | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1430 self_intersection_1 r=1 edges 92,95,98,99 | OK | OK | OK | OK | OK | OK |  |
| #1430 self_intersection_2 r=1.7 edge 2 | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1430 self_intersection_3 r=1.7 edge 51 | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1507 PR 1507 data, all 34 edges, r=2 | HANG | HANG | HANG | refused | HANG | SUSPECT | chain1669+:refused chain1670+:refused |
| #1507 PR 1507 data, first 24 of its 34 edges, r=2 | OK | OK | OK | OK | SUSPECT | SUSPECT | pr1507-:SUSPECT |
| #1533 PR 1533 corner brep, edge 31 d=0.5 | INVALID | refused | INVALID | INVALID | OK | OK | pr1533+:OK |
| #1533 PR 1533 corner brep, edge 31 d=1 | INVALID | refused | INVALID | INVALID | OK | OK | pr1533+:OK |
| #1533 PR 1533 corner brep, edge 31 d=2 | refused | refused | refused | refused | OK | OK | pr1533+:OK pr1823-:INVALID |
| #1568 edge 13 alone r=1.49 | OK | OK | OK | OK | OK | OK |  |
| #1568 edge 13 alone r=1.5 | refused | refused | refused | refused | refused | refused |  |
| #1568 reporter script, 12 edges r=1.5 | refused | refused | refused | refused | refused | refused |  |
| #1569 r=1 edge 12 | SUSPECT | SUSPECT | SUSPECT | SUSPECT | OK | OK | pr1754+:OK pr1772+:OK |
| #1570 r=29 edges 1,8 | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1570 r=5 edges 1,8 | OK | OK | OK | OK | OK | OK |  |
| #1570 r=5.5 edges 1,8 | HANG | HANG | HANG | HANG | HANG | HANG |  |
| #1571 2 edges r=1 (13,43) | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1571 4 edges r=1 (13,43,58,35) | HANG | HANG | HANG | HANG | HANG | HANG |  |
| #1576 chamfer d=1 edge 11 (the issue's script) | refused | refused | CRASH | CRASH | INVALID | refused | pr1533+:INVALID |
| #1576 chamfer d=1 edge 14 | refused | refused | CRASH | CRASH | refused | refused | pr1533+:refused |
| #1619 s_26+s_35 r=1.0 (control) | OK | OK | OK | OK | OK | OK |  |
| #1619 s_26+s_35 r=1.25 (x20) | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1631 occt1631 addlaw | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1631 occt1631 setradius | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1631 occt1631 setradiusfirst | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1631 occt1631 simple | OK | OK | OK | OK | OK | OK |  |
| #1632 occt1632 2.5 | refused | refused | refused | refused | refused | refused |  |
| #1639 as built (side wall first) arc+line r=2 | INVALID | INVALID | INVALID | INVALID | INVALID | INVALID |  |
| #1639 occt1639 as built | INVALID | INVALID | INVALID | INVALID | INVALID | INVALID |  |
| #1639 reversed (top face first) arc+line r=2 | OK | OK | OK | OK | OK | OK |  |
| #1665 s5 r=1 edge 12 (83 deg crease) | refused | refused | refused | refused | refused | refused |  |
| #1665 s5 r=1 edge 13 (10 deg crease) | INVALID | INVALID | INVALID | INVALID | INVALID | INVALID |  |
| #1665 s5 r=1 edge 14 (83 deg crease) | refused | refused | refused | refused | refused | refused |  |
| #1665 s5 r=1 edge 16 (3 deg crease) | refused | refused | refused | refused | refused | refused |  |
| #1665 s5 r=1 edge 17 (90 deg crease) | refused | refused | refused | refused | refused | refused |  |
| #1665 s5 r=1 edge 5 (90 deg crease, control: builds) | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1665 s5 r=1 five ~90 deg edges together (5,8,17,19,22) | refused | refused | refused | refused | refused | refused |  |
| #1665 s5 r=1.4 edge 12 (83 deg crease) | refused | refused | refused | refused | refused | refused |  |
| #1665 s5 r=1.4 edge 17 (90 deg crease) | refused | refused | refused | refused | refused | refused |  |
| #1665 s5 r=1.4 edge 5 (90 deg crease, control: builds) | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1665 s5 r=1.4 five ~90 deg edges together (5,8,17,19,22) | refused | refused | refused | refused | refused | refused |  |
| #1673 occt1673 r=1.0 | INVALID | refused | CRASH | CRASH | OK | OK | pr1756+:refused pr1824+:OK |
| #1673 occt1673 r=1.05 | INVALID | refused | OK | OK | OK | OK |  |
| #1673 occt1673 r=1.3 | refused | refused | CRASH | CRASH | refused | refused | pr1756+:refused pr1824+:OK |
| #1695 occt1695 solid1 1.3 | INVALID | INVALID | INVALID | INVALID | INVALID | INVALID |  |
| #1695 occt1695 solid2 1.05 | INVALID | INVALID | INVALID | INVALID | INVALID | INVALID |  |
| #1695 solid 1, edge 4 alone r=1.3 | OK | OK | OK | OK | OK | OK |  |
| #1695 solid 1, edge 5 alone r=1.3 | OK | OK | OK | OK | OK | OK |  |
| #1695 solid 1, edges 5+4 r=1.25 (control) | OK | OK | OK | OK | OK | OK |  |
| #1695 solid 1, edges 5+4 r=1.3 | OK | OK | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1695 solid 2, edge 32 alone r=1.05 | OK | OK | OK | OK | OK | OK |  |
| #1695 solid 2, edge 33 alone r=1.05 | OK | OK | OK | OK | OK | OK |  |
| #1695 solid 2, edges 33+32 r=1.03 (control) | OK | OK | OK | OK | OK | OK |  |
| #1695 solid 2, edges 33+32 r=1.05 | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1695 solid 2, edges 33+32 r=1.07 (control) | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1701 edge 6 r=1.299 (control) | OK | OK | OK | OK | OK | OK |  |
| #1701 edge 6 r=1.3 (equal to the root fillet) | SUSPECT | SUSPECT | SUSPECT | SUSPECT | OK | OK | pr1753+:OK |
| #1701 edge 6 r=1.301 (control) | OK | OK | OK | OK | OK | OK |  |
| #1701 edge 6 r=1.35 (control) | OK | OK | OK | OK | OK | OK |  |
| #1701 occt1701 1.3 | INVALID | INVALID | INVALID | INVALID | OK | OK | pr1753+:OK |
| #1702 bar r1.5, s_11+s_21 r=1.3 (the valid one) | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1702 bar r1.6, s_11 alone r=1.3 | OK | OK | OK | OK | OK | OK |  |
| #1702 bar r1.6, s_11+s_21 r=1.3 (claimed invalid) | INVALID | INVALID | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1702 bar r1.6, s_21 alone r=1.3 | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1702 occt1702 r1.6 1.3 | INVALID | INVALID | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1706 bug31601 fillet half: 50x50x10 box, all 12 edges r=4 | OK | OK | OK | OK | OK | OK |  |
| #1706 occt1706 default | INVALID | INVALID | INVALID | INVALID | INVALID | INVALID |  |
| #1716 occt1716 box 10 | CRASH | CRASH | UNCHECKED | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1716 occt1716 box 100 | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1716 occt1716 hub 15 | UNCHECKED | UNCHECKED | UNCHECKED | UNCHECKED | UNCHECKED | UNCHECKED |  |
| #1716 occt1716 hub 17 | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1716 occt1716 hub 40 | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1719 occt1719 default | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1720 occt1720 default | SUSPECT | INVALID | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1727 occt1727 direct | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1727 occt1727 nosim | OTHER | OTHER | OTHER | OTHER | OTHER | OTHER |  |
| #1727 occt1727 r1r2 | OK | OK | OK | OK | OK | OK |  |
| #1727 occt1727 sim | INVALID | INVALID | INVALID | INVALID | INVALID | INVALID |  |
| #1746 plate n=10 fillet r=2 upright edges | OK | OK | OK | OK | OK | OK |  |
| #1746 plate n=12 fillet r=2 upright edges | OK | OK | OK | OK | OK | OK |  |
| #1746 plate n=14 chamfer d=2 upright edges | OK | OK | OK | OK | OK | OK |  |
| #1746 plate n=14 fillet r=2 upright edges | OK | OK | OK | OK | OK | OK |  |
| #1746 plate n=2 fillet r=2 upright edges | OK | OK | OK | OK | OK | OK |  |
| #1746 plate n=4 fillet r=2 upright edges | OK | OK | OK | OK | OK | OK |  |
| #1746 plate n=6 fillet r=2 upright edges | OK | OK | OK | OK | OK | OK |  |
| #1746 plate n=8 fillet r=2 upright edges | OK | OK | OK | OK | OK | OK |  |
| #1761 Y rib r=3, 8 edges, reporter order | refused | OK | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1761 Y rib r=3, 8 edges, reversed | refused | OK | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1761 repro_fillet_y_rib.cpp, edge order asis | refused | OK | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1761 repro_fillet_y_rib.cpp, edge order rev | refused | OK | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1761 repro_fillet_y_rib.cpp, edge order rot3 | refused | OK | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1761 repro_fillet_y_rib.cpp, edge order shuf1 | refused | OK | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1761 repro_fillet_y_rib.cpp, edge order shuf2 | refused | OK | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1769 aShift=-0.0002 r=75 shared edge | INVALID | INVALID | INVALID | refused | SUSPECT | SUSPECT | chain1669+:refused chain1670+:refused pr1824+:SUSPECT |
| #1769 aShift=-0.0005 r=75 shared edge | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1769 aShift=-0.0012 r=75 shared edge | SUSPECT | SUSPECT | INVALID | refused | SUSPECT | SUSPECT | chain1669+:refused chain1670+:refused pr1824+:SUSPECT |
| #1769 aShift=-0.0015 r=75 shared edge | SUSPECT | SUSPECT | INVALID | refused | SUSPECT | SUSPECT | chain1669+:refused chain1670+:refused pr1824+:SUSPECT |
| #1769 aShift=0 r=75 shared edge (control) | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT | SUSPECT |  |
| #1769 fillet(aShift=+0.0005) | OK | OK | OK | OK | OK | OK |  |
| #1769 fillet(aShift=-0.0002) | INVALID | INVALID | INVALID | refused | OK | OK | chain1669+:refused chain1670+:refused pr1824+:OK |
| #1769 fillet(aShift=-0.0005) | OK | OK | OK | OK | OK | OK |  |
| #1769 fillet(aShift=-0.0012) | OK | OK | INVALID | refused | OK | OK | chain1669+:refused chain1670+:refused pr1824+:OK |
| #1769 fillet(aShift=-0.0015) | OK | OK | INVALID | refused | OK | OK | chain1669+:refused chain1670+:refused pr1824+:OK |
| #1769 fillet(aShift=0) | OK | OK | OK | OK | OK | OK |  |
| #1774 6 edges r=0.5 (16,17,20,21,78,85) | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1774 edge 16 alone r=0.5 (control) | OK | OK | OK | OK | OK | OK |  |
| #1775 pyramid N=16 chamfer d=0.5 | OK | OK | OK | OK | OK | OK |  |
| #1775 pyramid N=16 fillet r=0.5 | OK | OK | OK | OK | OK | OK |  |
| #1775 pyramid N=16 fillet r=0.5 (works per issue) | OK | OK | OK | OK | OK | OK |  |
| #1775 pyramid N=17 chamfer d=0.5 | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1775 pyramid N=17 fillet r=0.5 | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1775 pyramid N=18 fillet r=0.5 | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1775 pyramid N=20 fillet r=0.5 | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1775 pyramid N=24 chamfer d=0.5 | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1775 pyramid N=24 fillet r=0.5 | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1775 pyramid N=32 fillet r=0.5 | refused | CRASH | CRASH | CRASH | CRASH | CRASH |  |
| #1808 all 24 edges r=0.25 (control) | OK | OK | OK | OK | OK | OK |  |
| #1808 all 24 edges r=2 | refused | refused | refused | refused | refused | refused |  |
| #1808 reporter script, 24 edges r=1 | refused | refused | refused | refused | refused | refused |  |
| #1821 no_crash_1 (checkshape+bopcheck) | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1821 no_crash_1 r=2 edges 2,5 | CRASH | CRASH | CRASH | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1821 no_crash_2 (checkshape+bopcheck) | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1821 no_crash_2 r=2 edges 51,54 | CRASH | CRASH | CRASH | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1821 self_intersection_1 (bopcheck) | OK | OK | OK | OK | OK | OK |  |
| #1821 self_intersection_1 r=1 edges 92,95,98,99 | OK | OK | OK | OK | OK | OK |  |
| #1821 self_intersection_2 (bopcheck) | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1821 self_intersection_2 r=1.7 edge 2 | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1821 self_intersection_3 (bopcheck) | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1821 self_intersection_3 r=1.7 edge 51 | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1822 r=15 same edges (control) | OK | OK | OK | OK | OK | OK |  |
| #1822 r=34 same edges | INVALID | INVALID | INVALID | refused | refused | refused | chain1669+:refused chain1670+:refused |
| #1822 reporter script, r=35 edges 4,7,21,10 | CRASH | CRASH | CRASH | CRASH | CRASH | CRASH |  |

## Regressions and improvements by variant (versus ir; HANG verdicts are unverified under load; #1746 is a timing case)

### v802: 20 better, 5 worse
- WORSE #1177 10 cube, fillets 5+5 on opposite edges: OK -> refused
- WORSE #1673 occt1673 r=1.05: OK -> INVALID
- WORSE #1702 bar r1.6, s_11+s_21 r=1.3 (claimed invalid): SUSPECT -> INVALID
- WORSE #1702 occt1702 r1.6 1.3: SUSPECT -> INVALID
- WORSE #1716 occt1716 box 10: UNCHECKED -> CRASH
- better #1177 10 cube, chamfer d=10: INVALID -> refused
- better #1177 10 cube, one edge d=10 (fillet): INVALID -> refused
- better #1430 r=1 edge 67 (found by the sweep): HANG -> INVALID
- better #1576 chamfer d=1 edge 11 (the issue's script): CRASH -> refused
- better #1576 chamfer d=1 edge 14: CRASH -> refused
- better #1673 occt1673 r=1.0: CRASH -> INVALID
- better #1673 occt1673 r=1.3: CRASH -> refused
- better #1695 solid 1, edges 5+4 r=1.3: SUSPECT -> OK
- better #1761 Y rib r=3, 8 edges, reporter order: INVALID -> refused
- better #1761 Y rib r=3, 8 edges, reversed: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order asis: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rev: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rot3: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf1: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf2: INVALID -> refused
- better #1769 aShift=-0.0012 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0015 r=75 shared edge: INVALID -> SUSPECT
- better #1769 fillet(aShift=-0.0012): INVALID -> OK
- better #1769 fillet(aShift=-0.0015): INVALID -> OK
- better #1775 pyramid N=32 fillet r=0.5: CRASH -> refused
### c1: 21 better, 6 worse
- WORSE #737 r=1 edge 13: SUSPECT -> INVALID
- WORSE #1673 occt1673 r=1.05: OK -> refused
- WORSE #1702 bar r1.6, s_11+s_21 r=1.3 (claimed invalid): SUSPECT -> INVALID
- WORSE #1702 occt1702 r1.6 1.3: SUSPECT -> INVALID
- WORSE #1716 occt1716 box 10: UNCHECKED -> CRASH
- WORSE #1720 occt1720 default: SUSPECT -> INVALID
- better #1177 10 cube, chamfer d=10: INVALID -> refused
- better #1177 10 cube, one edge d=10 (fillet): INVALID -> refused
- better #1430 r=1 edge 67 (found by the sweep): HANG -> INVALID
- better #1533 PR 1533 corner brep, edge 31 d=0.5: INVALID -> refused
- better #1533 PR 1533 corner brep, edge 31 d=1: INVALID -> refused
- better #1576 chamfer d=1 edge 11 (the issue's script): CRASH -> refused
- better #1576 chamfer d=1 edge 14: CRASH -> refused
- better #1673 occt1673 r=1.0: CRASH -> refused
- better #1673 occt1673 r=1.3: CRASH -> refused
- better #1695 solid 1, edges 5+4 r=1.3: SUSPECT -> OK
- better #1761 Y rib r=3, 8 edges, reporter order: INVALID -> OK
- better #1761 Y rib r=3, 8 edges, reversed: INVALID -> OK
- better #1761 repro_fillet_y_rib.cpp, edge order asis: INVALID -> OK
- better #1761 repro_fillet_y_rib.cpp, edge order rev: INVALID -> OK
- better #1761 repro_fillet_y_rib.cpp, edge order rot3: INVALID -> OK
- better #1761 repro_fillet_y_rib.cpp, edge order shuf1: INVALID -> OK
- better #1761 repro_fillet_y_rib.cpp, edge order shuf2: INVALID -> OK
- better #1769 aShift=-0.0012 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0015 r=75 shared edge: INVALID -> SUSPECT
- better #1769 fillet(aShift=-0.0012): INVALID -> OK
- better #1769 fillet(aShift=-0.0015): INVALID -> OK
### chain1669: 37 better, 0 worse
- better #691 r=1 edge 20: INVALID -> refused
- better #692 r=1 edge 17: INVALID -> refused
- better #736 vol.brep r=1 edge 6: INVALID -> refused
- better #899 r=1 edge 13: INVALID -> refused
- better #900 r=1 edge 5: INVALID -> refused
- better #1177 10 cube, one edge d=10 (fillet): INVALID -> refused
- better #1430 crash_1 r=2 edges 2,5: CRASH -> refused
- better #1430 crash_2 r=2 edges 51,54: CRASH -> refused
- better #1430 r=1 edge 67 (found by the sweep): HANG -> refused
- better #1430 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1430 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1507 PR 1507 data, all 34 edges, r=2: HANG -> refused
- better #1619 s_26+s_35 r=1.25 (x20): INVALID -> refused
- better #1716 occt1716 box 10: UNCHECKED -> refused
- better #1761 Y rib r=3, 8 edges, reporter order: INVALID -> refused
- better #1761 Y rib r=3, 8 edges, reversed: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order asis: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rev: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rot3: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf1: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf2: INVALID -> refused
- better #1769 aShift=-0.0002 r=75 shared edge: INVALID -> refused
- better #1769 aShift=-0.0012 r=75 shared edge: INVALID -> refused
- better #1769 aShift=-0.0015 r=75 shared edge: INVALID -> refused
- better #1769 fillet(aShift=-0.0002): INVALID -> refused
- better #1769 fillet(aShift=-0.0012): INVALID -> refused
- better #1769 fillet(aShift=-0.0015): INVALID -> refused
- better #1774 6 edges r=0.5 (16,17,20,21,78,85): INVALID -> refused
- better #1821 no_crash_1 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_1 r=2 edges 2,5: CRASH -> refused
- better #1821 no_crash_2 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_2 r=2 edges 51,54: CRASH -> refused
- better #1821 self_intersection_2 (bopcheck): INVALID -> refused
- better #1821 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1821 self_intersection_3 (bopcheck): INVALID -> refused
- better #1821 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1822 r=34 same edges: INVALID -> refused
### chain1670: 37 better, 0 worse
- better #691 r=1 edge 20: INVALID -> refused
- better #692 r=1 edge 17: INVALID -> refused
- better #736 vol.brep r=1 edge 6: INVALID -> refused
- better #899 r=1 edge 13: INVALID -> refused
- better #900 r=1 edge 5: INVALID -> refused
- better #1177 10 cube, one edge d=10 (fillet): INVALID -> refused
- better #1430 crash_1 r=2 edges 2,5: CRASH -> refused
- better #1430 crash_2 r=2 edges 51,54: CRASH -> refused
- better #1430 r=1 edge 67 (found by the sweep): HANG -> refused
- better #1430 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1430 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1507 PR 1507 data, all 34 edges, r=2: HANG -> refused
- better #1619 s_26+s_35 r=1.25 (x20): INVALID -> refused
- better #1716 occt1716 box 10: UNCHECKED -> refused
- better #1761 Y rib r=3, 8 edges, reporter order: INVALID -> refused
- better #1761 Y rib r=3, 8 edges, reversed: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order asis: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rev: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rot3: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf1: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf2: INVALID -> refused
- better #1769 aShift=-0.0002 r=75 shared edge: INVALID -> refused
- better #1769 aShift=-0.0012 r=75 shared edge: INVALID -> refused
- better #1769 aShift=-0.0015 r=75 shared edge: INVALID -> refused
- better #1769 fillet(aShift=-0.0002): INVALID -> refused
- better #1769 fillet(aShift=-0.0012): INVALID -> refused
- better #1769 fillet(aShift=-0.0015): INVALID -> refused
- better #1774 6 edges r=0.5 (16,17,20,21,78,85): INVALID -> refused
- better #1821 no_crash_1 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_1 r=2 edges 2,5: CRASH -> refused
- better #1821 no_crash_2 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_2 r=2 edges 51,54: CRASH -> refused
- better #1821 self_intersection_2 (bopcheck): INVALID -> refused
- better #1821 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1821 self_intersection_3 (bopcheck): INVALID -> refused
- better #1821 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1822 r=34 same edges: INVALID -> refused
### collect: 48 better, 2 worse
- WORSE #737 chamfer d=1 edge 13: SUSPECT -> INVALID
- WORSE #1507 PR 1507 data, first 24 of its 34 edges, r=2: OK -> SUSPECT
- better #691 r=1 edge 20: INVALID -> refused
- better #692 r=1 edge 17: INVALID -> SUSPECT
- better #694 r=1 edge 6: SUSPECT -> OK
- better #736 vol.brep r=1 edge 6: INVALID -> SUSPECT
- better #737 r=1 edge 13: SUSPECT -> refused
- better #899 r=1 edge 13: INVALID -> refused
- better #900 r=1 edge 5: INVALID -> refused
- better #1177 10 cube, one edge d=10 (fillet): INVALID -> refused
- better #1430 crash_1 r=2 edges 2,5: CRASH -> refused
- better #1430 crash_2 r=2 edges 51,54: CRASH -> refused
- better #1430 r=1 edge 67 (found by the sweep): HANG -> refused
- better #1430 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1430 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1533 PR 1533 corner brep, edge 31 d=0.5: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=1: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=2: refused -> OK
- better #1569 r=1 edge 12: SUSPECT -> OK
- better #1576 chamfer d=1 edge 11 (the issue's script): CRASH -> INVALID
- better #1576 chamfer d=1 edge 14: CRASH -> refused
- better #1619 s_26+s_35 r=1.25 (x20): INVALID -> refused
- better #1673 occt1673 r=1.0: CRASH -> OK
- better #1673 occt1673 r=1.3: CRASH -> refused
- better #1701 edge 6 r=1.3 (equal to the root fillet): SUSPECT -> OK
- better #1701 occt1701 1.3: INVALID -> OK
- better #1716 occt1716 box 10: UNCHECKED -> refused
- better #1761 Y rib r=3, 8 edges, reporter order: INVALID -> refused
- better #1761 Y rib r=3, 8 edges, reversed: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order asis: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rev: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rot3: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf1: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf2: INVALID -> refused
- better #1769 aShift=-0.0002 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0012 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0015 r=75 shared edge: INVALID -> SUSPECT
- better #1769 fillet(aShift=-0.0002): INVALID -> OK
- better #1769 fillet(aShift=-0.0012): INVALID -> OK
- better #1769 fillet(aShift=-0.0015): INVALID -> OK
- better #1774 6 edges r=0.5 (16,17,20,21,78,85): INVALID -> refused
- better #1821 no_crash_1 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_1 r=2 edges 2,5: CRASH -> refused
- better #1821 no_crash_2 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_2 r=2 edges 51,54: CRASH -> refused
- better #1821 self_intersection_2 (bopcheck): INVALID -> refused
- better #1821 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1821 self_intersection_3 (bopcheck): INVALID -> refused
- better #1821 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1822 r=34 same edges: INVALID -> refused
### ch1: 51 better, 1 worse
- WORSE #1507 PR 1507 data, first 24 of its 34 edges, r=2: OK -> SUSPECT
- better #691 r=1 edge 20: INVALID -> refused
- better #692 r=1 edge 17: INVALID -> SUSPECT
- better #694 r=1 edge 6: SUSPECT -> OK
- better #736 vol.brep r=1 edge 6: INVALID -> SUSPECT
- better #737 chamfer d=1 edge 13: SUSPECT -> refused
- better #737 r=1 edge 13: SUSPECT -> refused
- better #899 r=1 edge 13: INVALID -> refused
- better #900 r=1 edge 5: INVALID -> refused
- better #1177 10 cube, chamfer d=10: INVALID -> refused
- better #1177 10 cube, one edge d=10 (fillet): INVALID -> refused
- better #1430 crash_1 r=2 edges 2,5: CRASH -> refused
- better #1430 crash_2 r=2 edges 51,54: CRASH -> refused
- better #1430 r=1 edge 67 (found by the sweep): HANG -> refused
- better #1430 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1430 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1507 PR 1507 data, all 34 edges, r=2: HANG -> SUSPECT
- better #1533 PR 1533 corner brep, edge 31 d=0.5: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=1: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=2: refused -> OK
- better #1569 r=1 edge 12: SUSPECT -> OK
- better #1576 chamfer d=1 edge 11 (the issue's script): CRASH -> refused
- better #1576 chamfer d=1 edge 14: CRASH -> refused
- better #1619 s_26+s_35 r=1.25 (x20): INVALID -> refused
- better #1673 occt1673 r=1.0: CRASH -> OK
- better #1673 occt1673 r=1.3: CRASH -> refused
- better #1701 edge 6 r=1.3 (equal to the root fillet): SUSPECT -> OK
- better #1701 occt1701 1.3: INVALID -> OK
- better #1716 occt1716 box 10: UNCHECKED -> refused
- better #1761 Y rib r=3, 8 edges, reporter order: INVALID -> refused
- better #1761 Y rib r=3, 8 edges, reversed: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order asis: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rev: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rot3: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf1: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf2: INVALID -> refused
- better #1769 aShift=-0.0002 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0012 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0015 r=75 shared edge: INVALID -> SUSPECT
- better #1769 fillet(aShift=-0.0002): INVALID -> OK
- better #1769 fillet(aShift=-0.0012): INVALID -> OK
- better #1769 fillet(aShift=-0.0015): INVALID -> OK
- better #1774 6 edges r=0.5 (16,17,20,21,78,85): INVALID -> refused
- better #1821 no_crash_1 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_1 r=2 edges 2,5: CRASH -> refused
- better #1821 no_crash_2 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_2 r=2 edges 51,54: CRASH -> refused
- better #1821 self_intersection_2 (bopcheck): INVALID -> refused
- better #1821 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1821 self_intersection_3 (bopcheck): INVALID -> refused
- better #1821 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1822 r=34 same edges: INVALID -> refused
### ch2: 51 better, 1 worse
- WORSE #1507 PR 1507 data, first 24 of its 34 edges, r=2: OK -> SUSPECT
- better #691 r=1 edge 20: INVALID -> refused
- better #692 r=1 edge 17: INVALID -> SUSPECT
- better #694 r=1 edge 6: SUSPECT -> OK
- better #736 vol.brep r=1 edge 6: INVALID -> SUSPECT
- better #737 chamfer d=1 edge 13: SUSPECT -> OK
- better #737 r=1 edge 13: SUSPECT -> OK
- better #899 r=1 edge 13: INVALID -> refused
- better #900 r=1 edge 5: INVALID -> refused
- better #1177 10 cube, chamfer d=10: INVALID -> refused
- better #1177 10 cube, one edge d=10 (fillet): INVALID -> refused
- better #1430 crash_1 r=2 edges 2,5: CRASH -> refused
- better #1430 crash_2 r=2 edges 51,54: CRASH -> refused
- better #1430 r=1 edge 67 (found by the sweep): HANG -> refused
- better #1430 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1430 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1507 PR 1507 data, all 34 edges, r=2: HANG -> SUSPECT
- better #1533 PR 1533 corner brep, edge 31 d=0.5: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=1: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=2: refused -> OK
- better #1569 r=1 edge 12: SUSPECT -> OK
- better #1576 chamfer d=1 edge 11 (the issue's script): CRASH -> refused
- better #1576 chamfer d=1 edge 14: CRASH -> refused
- better #1619 s_26+s_35 r=1.25 (x20): INVALID -> refused
- better #1673 occt1673 r=1.0: CRASH -> OK
- better #1673 occt1673 r=1.3: CRASH -> refused
- better #1701 edge 6 r=1.3 (equal to the root fillet): SUSPECT -> OK
- better #1701 occt1701 1.3: INVALID -> OK
- better #1716 occt1716 box 10: UNCHECKED -> refused
- better #1761 Y rib r=3, 8 edges, reporter order: INVALID -> SUSPECT
- better #1761 Y rib r=3, 8 edges, reversed: INVALID -> SUSPECT
- better #1761 repro_fillet_y_rib.cpp, edge order asis: INVALID -> SUSPECT
- better #1761 repro_fillet_y_rib.cpp, edge order rev: INVALID -> SUSPECT
- better #1761 repro_fillet_y_rib.cpp, edge order rot3: INVALID -> SUSPECT
- better #1761 repro_fillet_y_rib.cpp, edge order shuf1: INVALID -> SUSPECT
- better #1761 repro_fillet_y_rib.cpp, edge order shuf2: INVALID -> SUSPECT
- better #1769 aShift=-0.0002 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0012 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0015 r=75 shared edge: INVALID -> SUSPECT
- better #1769 fillet(aShift=-0.0002): INVALID -> OK
- better #1769 fillet(aShift=-0.0012): INVALID -> OK
- better #1769 fillet(aShift=-0.0015): INVALID -> OK
- better #1774 6 edges r=0.5 (16,17,20,21,78,85): INVALID -> refused
- better #1821 no_crash_1 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_1 r=2 edges 2,5: CRASH -> refused
- better #1821 no_crash_2 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_2 r=2 edges 51,54: CRASH -> refused
- better #1821 self_intersection_2 (bopcheck): INVALID -> refused
- better #1821 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1821 self_intersection_3 (bopcheck): INVALID -> refused
- better #1821 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1822 r=34 same edges: INVALID -> refused
### ch3: 51 better, 1 worse
- WORSE #1507 PR 1507 data, first 24 of its 34 edges, r=2: OK -> SUSPECT
- better #691 r=1 edge 20: INVALID -> refused
- better #692 r=1 edge 17: INVALID -> SUSPECT
- better #694 r=1 edge 6: SUSPECT -> OK
- better #736 vol.brep r=1 edge 6: INVALID -> SUSPECT
- better #737 chamfer d=1 edge 13: SUSPECT -> OK
- better #737 r=1 edge 13: SUSPECT -> OK
- better #899 r=1 edge 13: INVALID -> refused
- better #900 r=1 edge 5: INVALID -> refused
- better #1177 10 cube, chamfer d=10: INVALID -> refused
- better #1177 10 cube, one edge d=10 (fillet): INVALID -> refused
- better #1430 crash_1 r=2 edges 2,5: CRASH -> refused
- better #1430 crash_2 r=2 edges 51,54: CRASH -> refused
- better #1430 r=1 edge 67 (found by the sweep): HANG -> refused
- better #1430 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1430 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1507 PR 1507 data, all 34 edges, r=2: HANG -> SUSPECT
- better #1533 PR 1533 corner brep, edge 31 d=0.5: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=1: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=2: refused -> OK
- better #1569 r=1 edge 12: SUSPECT -> OK
- better #1576 chamfer d=1 edge 11 (the issue's script): CRASH -> refused
- better #1576 chamfer d=1 edge 14: CRASH -> refused
- better #1619 s_26+s_35 r=1.25 (x20): INVALID -> refused
- better #1673 occt1673 r=1.0: CRASH -> OK
- better #1673 occt1673 r=1.3: CRASH -> refused
- better #1701 edge 6 r=1.3 (equal to the root fillet): SUSPECT -> OK
- better #1701 occt1701 1.3: INVALID -> OK
- better #1716 occt1716 box 10: UNCHECKED -> refused
- better #1761 Y rib r=3, 8 edges, reporter order: INVALID -> refused
- better #1761 Y rib r=3, 8 edges, reversed: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order asis: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rev: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rot3: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf1: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf2: INVALID -> refused
- better #1769 aShift=-0.0002 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0012 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0015 r=75 shared edge: INVALID -> SUSPECT
- better #1769 fillet(aShift=-0.0002): INVALID -> OK
- better #1769 fillet(aShift=-0.0012): INVALID -> OK
- better #1769 fillet(aShift=-0.0015): INVALID -> OK
- better #1774 6 edges r=0.5 (16,17,20,21,78,85): INVALID -> refused
- better #1821 no_crash_1 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_1 r=2 edges 2,5: CRASH -> refused
- better #1821 no_crash_2 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_2 r=2 edges 51,54: CRASH -> refused
- better #1821 self_intersection_2 (bopcheck): INVALID -> refused
- better #1821 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1821 self_intersection_3 (bopcheck): INVALID -> refused
- better #1821 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1822 r=34 same edges: INVALID -> refused
### ch4: 48 better, 5 worse
- WORSE #1507 PR 1507 data, first 24 of its 34 edges, r=2: OK -> HANG
- WORSE #1570 r=29 edges 1,8: SUSPECT -> HANG
- WORSE #1571 2 edges r=1 (13,43): SUSPECT -> HANG
- WORSE #1761 Y rib r=3, 8 edges, reporter order: INVALID -> HANG
- WORSE #1761 Y rib r=3, 8 edges, reversed: INVALID -> HANG
- better #691 r=1 edge 20: INVALID -> refused
- better #692 r=1 edge 17: INVALID -> SUSPECT
- better #694 r=1 edge 6: SUSPECT -> OK
- better #736 vol.brep r=1 edge 6: INVALID -> SUSPECT
- better #737 chamfer d=1 edge 13: SUSPECT -> OK
- better #737 r=1 edge 13: SUSPECT -> OK
- better #899 r=1 edge 13: INVALID -> refused
- better #900 r=1 edge 5: INVALID -> refused
- better #1177 10 cube, chamfer d=10: INVALID -> refused
- better #1177 10 cube, one edge d=10 (fillet): INVALID -> refused
- better #1430 crash_1 r=2 edges 2,5: CRASH -> refused
- better #1430 crash_2 r=2 edges 51,54: CRASH -> refused
- better #1430 r=1 edge 67 (found by the sweep): HANG -> refused
- better #1430 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1430 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1533 PR 1533 corner brep, edge 31 d=0.5: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=1: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=2: refused -> OK
- better #1569 r=1 edge 12: SUSPECT -> OK
- better #1576 chamfer d=1 edge 11 (the issue's script): CRASH -> refused
- better #1576 chamfer d=1 edge 14: CRASH -> refused
- better #1619 s_26+s_35 r=1.25 (x20): INVALID -> refused
- better #1673 occt1673 r=1.0: CRASH -> OK
- better #1673 occt1673 r=1.3: CRASH -> refused
- better #1701 edge 6 r=1.3 (equal to the root fillet): SUSPECT -> OK
- better #1701 occt1701 1.3: INVALID -> OK
- better #1716 occt1716 box 10: UNCHECKED -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order asis: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rev: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rot3: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf1: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf2: INVALID -> refused
- better #1769 aShift=-0.0002 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0012 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0015 r=75 shared edge: INVALID -> SUSPECT
- better #1769 fillet(aShift=-0.0002): INVALID -> OK
- better #1769 fillet(aShift=-0.0012): INVALID -> OK
- better #1769 fillet(aShift=-0.0015): INVALID -> OK
- better #1774 6 edges r=0.5 (16,17,20,21,78,85): INVALID -> refused
- better #1821 no_crash_1 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_1 r=2 edges 2,5: CRASH -> refused
- better #1821 no_crash_2 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_2 r=2 edges 51,54: CRASH -> refused
- better #1821 self_intersection_2 (bopcheck): INVALID -> refused
- better #1821 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1821 self_intersection_3 (bopcheck): INVALID -> refused
- better #1821 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1822 r=34 same edges: INVALID -> refused
### ch5: 50 better, 3 worse
- WORSE #1507 PR 1507 data, first 24 of its 34 edges, r=2: OK -> HANG
- WORSE #1570 r=29 edges 1,8: SUSPECT -> HANG
- WORSE #1571 2 edges r=1 (13,43): SUSPECT -> HANG
- better #691 r=1 edge 20: INVALID -> refused
- better #692 r=1 edge 17: INVALID -> SUSPECT
- better #694 r=1 edge 6: SUSPECT -> OK
- better #736 vol.brep r=1 edge 6: INVALID -> SUSPECT
- better #737 chamfer d=1 edge 13: SUSPECT -> OK
- better #737 r=1 edge 13: SUSPECT -> OK
- better #899 r=1 edge 13: INVALID -> refused
- better #900 r=1 edge 5: INVALID -> refused
- better #1177 10 cube, chamfer d=10: INVALID -> refused
- better #1177 10 cube, one edge d=10 (fillet): INVALID -> refused
- better #1430 crash_1 r=2 edges 2,5: CRASH -> refused
- better #1430 crash_2 r=2 edges 51,54: CRASH -> refused
- better #1430 r=1 edge 67 (found by the sweep): HANG -> refused
- better #1430 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1430 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1533 PR 1533 corner brep, edge 31 d=0.5: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=1: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=2: refused -> OK
- better #1569 r=1 edge 12: SUSPECT -> OK
- better #1576 chamfer d=1 edge 11 (the issue's script): CRASH -> refused
- better #1576 chamfer d=1 edge 14: CRASH -> refused
- better #1619 s_26+s_35 r=1.25 (x20): INVALID -> refused
- better #1673 occt1673 r=1.0: CRASH -> OK
- better #1673 occt1673 r=1.3: CRASH -> refused
- better #1701 edge 6 r=1.3 (equal to the root fillet): SUSPECT -> OK
- better #1701 occt1701 1.3: INVALID -> OK
- better #1716 occt1716 box 10: UNCHECKED -> refused
- better #1761 Y rib r=3, 8 edges, reporter order: INVALID -> refused
- better #1761 Y rib r=3, 8 edges, reversed: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order asis: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rev: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order rot3: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf1: INVALID -> refused
- better #1761 repro_fillet_y_rib.cpp, edge order shuf2: INVALID -> refused
- better #1769 aShift=-0.0002 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0012 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0015 r=75 shared edge: INVALID -> SUSPECT
- better #1769 fillet(aShift=-0.0002): INVALID -> OK
- better #1769 fillet(aShift=-0.0012): INVALID -> OK
- better #1769 fillet(aShift=-0.0015): INVALID -> OK
- better #1774 6 edges r=0.5 (16,17,20,21,78,85): INVALID -> refused
- better #1821 no_crash_1 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_1 r=2 edges 2,5: CRASH -> refused
- better #1821 no_crash_2 (checkshape+bopcheck): INVALID -> refused
- better #1821 no_crash_2 r=2 edges 51,54: CRASH -> refused
- better #1821 self_intersection_2 (bopcheck): INVALID -> refused
- better #1821 self_intersection_2 r=1.7 edge 2: INVALID -> refused
- better #1821 self_intersection_3 (bopcheck): INVALID -> refused
- better #1821 self_intersection_3 r=1.7 edge 51: INVALID -> refused
- better #1822 r=34 same edges: INVALID -> refused
### pr1432: 0 better, 0 worse
### pr1507: 0 better, 1 worse
- WORSE #1507 PR 1507 data, first 24 of its 34 edges, r=2: OK -> SUSPECT
### pr1522: 0 better, 0 worse
### pr1533: 5 better, 0 worse
- better #1533 PR 1533 corner brep, edge 31 d=0.5: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=1: INVALID -> OK
- better #1533 PR 1533 corner brep, edge 31 d=2: refused -> OK
- better #1576 chamfer d=1 edge 11 (the issue's script): CRASH -> INVALID
- better #1576 chamfer d=1 edge 14: CRASH -> refused
### pr1537: 0 better, 0 worse
### pr1642: 0 better, 2 worse
- WORSE #737 chamfer d=1 edge 13: SUSPECT -> INVALID
- WORSE #737 r=1 edge 13: SUSPECT -> INVALID
### pr1666: 0 better, 0 worse
### pr1667: 0 better, 0 worse
### pr1668: 0 better, 0 worse
### pr1714: 0 better, 0 worse
### pr1728: 0 better, 0 worse
### pr1730: 0 better, 0 worse
### pr1732: 0 better, 0 worse
### pr1737: 0 better, 0 worse
### pr1753: 2 better, 0 worse
- better #1701 edge 6 r=1.3 (equal to the root fillet): SUSPECT -> OK
- better #1701 occt1701 1.3: INVALID -> OK
### pr1754: 6 better, 0 worse
- better #691 r=1 edge 20: INVALID -> refused
- better #692 r=1 edge 17: INVALID -> SUSPECT
- better #694 r=1 edge 6: SUSPECT -> OK
- better #899 r=1 edge 13: INVALID -> refused
- better #900 r=1 edge 5: INVALID -> refused
- better #1569 r=1 edge 12: SUSPECT -> OK
### pr1756: 2 better, 0 worse
- better #1673 occt1673 r=1.0: CRASH -> refused
- better #1673 occt1673 r=1.3: CRASH -> refused
### pr1763: 0 better, 0 worse
### pr1772: 6 better, 0 worse
- better #691 r=1 edge 20: INVALID -> refused
- better #692 r=1 edge 17: INVALID -> refused
- better #694 r=1 edge 6: SUSPECT -> OK
- better #899 r=1 edge 13: INVALID -> refused
- better #900 r=1 edge 5: INVALID -> refused
- better #1569 r=1 edge 12: SUSPECT -> OK
### pr1794: 0 better, 0 worse
### pr1797: 0 better, 0 worse
### pr1809: 0 better, 0 worse
### pr1823: 0 better, 1 worse
- WORSE #1533 PR 1533 corner brep, edge 31 d=2: refused -> INVALID
### pr1824: 9 better, 0 worse
- better #736 vol.brep r=1 edge 6: INVALID -> SUSPECT
- better #1673 occt1673 r=1.0: CRASH -> OK
- better #1673 occt1673 r=1.3: CRASH -> OK
- better #1769 aShift=-0.0002 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0012 r=75 shared edge: INVALID -> SUSPECT
- better #1769 aShift=-0.0015 r=75 shared edge: INVALID -> SUSPECT
- better #1769 fillet(aShift=-0.0002): INVALID -> OK
- better #1769 fillet(aShift=-0.0012): INVALID -> OK
- better #1769 fillet(aShift=-0.0015): INVALID -> OK
### pr1825: 0 better, 0 worse
