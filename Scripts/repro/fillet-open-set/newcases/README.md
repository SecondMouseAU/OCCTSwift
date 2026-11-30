# New reproducers (2026-11-30)

`cases_A.py`, `cases_B.py`, `cases_C.py` hold dprobe cases for 21 newer upstream issues in `run_cases.py`'s tuple format; `prog/` holds the standalone programs
(compile recipe in each header, one `RESULT` line each). `REPORT_A.md`, `REPORT_B.md`, `REPORT_C.md` say per issue what was encoded, how, and what IR did.
The reports were written by three agents and saved by the caller in condensed form; the measured lines are theirs.

The reporters' data is NOT committed. Each issue's attachment was downloaded from its public URL into `att/<issue>/` (one directory per issue; plain GET, then
`unzip` inside that directory) and the reporters' scripts were read as text and never run. Where an issue has no attachment the shape is built in code, or:
- `att/1775/pyramid_{16,17,24}.brep` and `att/1769/shell_*.brep` are DUMPED by `prog/occt1775` and `prog/occt1769` (regeneration commands in `cases_A.py`).
- `att/1695/input_solid.brep` is derived from the solid embedded in the issue's script (decoded BinTools literal, rewritten as text BREP with `occt1695 convert`).
- `att/1665/s5.brep` is `s5.step` converted once with another OCCT (7.9.3, default healing), because the harness build has no STEP reader.
- #1716's reporter file is missing; `prog/occt1716.cxx` rebuilds the shape from the issue's prose.
Run `cases_X.cases(att)` with `att` set to that directory. Programs are rebuilt per variant by `../tools/run_new.py`.
