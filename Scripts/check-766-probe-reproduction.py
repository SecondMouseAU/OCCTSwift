#!/usr/bin/env python3
"""Recompile every #766 ground-truth probe and diff its output against its own transcript.

This is what "kernel parity" verification actually means. A `kernel_output` record cites a line of
`Scripts/repro/766-*/transcript.txt`; nothing until now re-ran the probe that produced it, so a
transcript could be an edited copy of the bridge's answer and every count in the tree would agree.
`check-test-validity.py`'s `run_sample_kernel_parity` was a `return True` stub, so that script was
retired from `main` when #2198 closed and this is what replaces its kernel-parity half.

Per probe: compile `probe.mm` against the xcframework with the line from the `ground-truth-probe`
skill, run it, and compare stdout+stderr with `transcript.txt`. Verdicts:

    MATCH             output is identical after normalisation
    MATCH-DECLARED    identical once the probe's own reproduce.json allowances were applied, and
                      the report names every line each allowance covered
    DIFF-VALUES       a line's value differs: a real divergence between kernel and transcript
    TRANSCRIPT-EXTRA  the transcript holds lines the rerun did not produce (an annotation, or a
                      claim nothing produced); the rerun is otherwise a subsequence of it
    RERUN-EXTRA       the rerun printed lines the transcript does not hold
    NOT-REPRODUCIBLE  reproduce.json declares the transcript is not one capture of one run, with a
                      reason; the report prints the reason every time and never a value
    ACKNOWLEDGED      the output differs, and this script's ACKNOWLEDGED table says the transcript
                      records the UNPATCHED kernel on purpose, names the carried patches (or
                      `environment`) that explain the difference and says why; printed with that
                      reason every run, and not a failure
    STALE-ACK         an ACKNOWLEDGED row whose probe now reproduces its transcript (or is declared
                      not-reproducible). A failure: the row describes a difference that is gone
    DECL-UNUSED       a reproduce.json pattern matched nothing, so it is either stale or was always
                      wrong. A defect, for the reason a blind gate is one
    DECL-INVALID      a reproduce.json is unreadable, or an allowance carries no reason
    TIMEOUT           it built and did not finish
    COMPILE-FAIL      the probe does not build against this asset
    MISSING           no probe.mm, or no transcript.txt

Normalisation is deliberately small, because every rule is a way for a real difference to pass:
OCCT's own `[read in <n> s]` timing line, hex addresses, the ANSI colour `Message_PrinterOStream`
emits, and a line with no content left after those. Nothing numeric in the measurements is touched.

reproduce.json: WHAT THE CAPTURE DID, DECLARED NEXT TO THE PROBE
----------------------------------------------------------------
In the sweep this file came out of (PR #2823), thirteen transcripts did not reproduce and **none
of them was a kernel divergence**. That thirteen is the count that sweep adjudicated and not the
current population, which the run derives and prints in its banner; a count restated in prose has
no update path, so no other one is given here. Each of the thirteen was a way in which
"transcript.txt is one run of probe.mm from its own directory with no arguments" was not true of
the capture, so each is declared in an optional `reproduce.json` beside the probe rather than
normalised away for every pair. Every key takes a required `reason`, and
a key whose pattern matches nothing is DECL-UNUSED rather than ignored.

**Each key takes one of three shapes, and which one is decided by its consumer**: `cwd`, `argv` and
`status` are read as literals and take `{"value": ..., "reason": ...}`; `tolerance` also carries a
`relative` and is described below; every other key is matched
against lines and takes `{"pattern": <regex>, "reason": ...}`, as a list for the three that hold
several. A declaration that offers the other shape is DECL-INVALID rather than accepted, because the
validator used to take either and each consumer read exactly one: a `pattern`-only `argv` raised
KeyError, and a `pattern`-only `cwd` ran the probe in the wrong directory and said nothing, which is
the mistake two of that sweep's thirteen transcripts were captured with (PR #2822's review).

    cwd             "repo-root", for a probe whose fixture path is relative to the repo root
                    (`Tests/OCCTStressTests/Fixtures/...`). Running it in its own directory turned
                    a missing fixture into `faces=0 edges=0`, which reads as a kernel divergence.
    argv            the arguments the capture passed, as a list of strings. Several probes are
                    argv-driven tools whose arguments were recorded only in the transcript's own
                    header prose. Strings, not JSON numbers: `1.50` would reach the probe as "1.5".
    rerun_keep      the capture's own line filter, as a regex: only matching rerun lines are
                    compared. `766-thread-safety` was captured through `grep -E '^[0-9]{3,4} '`.
    rerun_drop      lines the rerun prints that the capture's inputs made impossible, such as a
                    "BREP read failed" for a shape that was never committed.
    volatile        a transcript line matching one of these is compared BY SHAPE: the rerun must
                    still hold a line at the same position matching the same pattern, and only the
                    digits are free. Elapsed time, CPU time, working-set size and free disk space.
                    A volatile line that vanishes, or stops matching its shape, still fails.
                    Write the line's own verdict into the pattern wherever it has one: a pattern
                    that spells `(> 0: 1)` literally keeps that measurement compared while the
                    free-space figure beside it goes free (#2967).
    tolerance       the same positional comparison for a line whose VALUE is the measurement and
                    whose last place or two the kernel does not reproduce. Takes a `relative` as
                    well as a `pattern` and a `reason`. Everything on the line that is not a
                    number must be identical, the two sides must hold the same count of numbers,
                    and every number must agree to `relative` of the larger magnitude; the report
                    prints the worst difference it actually saw, every run. `relative` is capped
                    at `MAX_RELATIVE_TOLERANCE` below and a declaration above it is DECL-INVALID.
                    See "A MEASUREMENT THAT DRIFTS" below for why this is not `volatile`.
    transcript_only lines the transcript holds that the probe does not print: an author's note that
                    the process died, or a measurement whose input shape was never committed.
    transcript_tail_from
                    the same, for a whole marked section rather than a line: everything from the
                    first line matching the pattern to the end of the transcript. Three thread
                    transcripts carry a "Part B" whose input shapes a diagnostic test exported and
                    nobody committed.
    status          "not-reproducible", for a transcript that is not one capture of one run at all
                    (`766-thread-181-189` interleaves two programs' output over several
                    invocations). Verdict NOT-REPRODUCIBLE, reason printed, exit code unaffected.

A MEASUREMENT THAT DRIFTS, AND WHY IT IS NOT `volatile` (#2965)
----------------------------------------------------------------
Two shelling volumes do not come back the same twice. `766-modeling-evidence-fix`'s `offsetArc`
printed six distinct values over ten runs of one binary against the pinned asset, spanning
`1698.4365698478464` to `...77`, and `766-modeling-issue568-index-skip`'s
`shellRejectsPartiallyForeignFaceList [foreign]` spanned `-13587.492558290325` to `...32`. Both are
`BRepOffsetAPI_MakeThickSolid` work and the suspect is a reduction whose order is not fixed. The
relative spread is 7.7e-16 and 5.2e-16, a few units in the last place of a double.

`volatile` is the wrong instrument, and this is the distinction the key exists to hold. `volatile`
frees a line's digits, which is right for a clock, a free-space figure or a working-set size,
because those are not what the record claims. Here the number IS the claim, and an allowance over
`^.*volume=[0-9.-]+$` would make the record say nothing at all while continuing to read as
verified. Leaving it red is no better: these two pairs failed about one run in three, and a check
that fails intermittently teaches people to re-run it rather than read it, which costs more than
the two reds.

So the value stays compared and the comparison is widened by a stated, capped amount, with the
worst drift actually observed printed on every run. The policy is decided once, here: the cap, the
rule that non-numeric text must match exactly, and the rule that the count of numbers must match.
What is per pair is only which lines drift and why, which is what a `reason` is for.

The cause is a separate and better fix, and declaring these did not close it: a kernel that
returned the same bits twice would need no allowance. That is #3003, not this file's question, and
carried patch `0053` fixes it. The `v4.0.0-kernel.5` repin pinned `0053`, forty runs of each probe
against that asset printed one value per line, and the two declarations were removed with their
transcripts recaptured (`1698.436569847848` and `-13587.492558290332`). The key stays, for the
next measurement that drifts for a reason this file cannot fix.

IT SAYS WHICH KERNEL IT MEASURED, AND WHETHER THAT IS THE PINNED ONE
--------------------------------------------------------------------
A DIFF-VALUES cannot tell "the transcript is wrong" from "I compiled against a different kernel
than the transcript was made on", and the remedy this script prints for the first is to withdraw the
records that cite it. So it is the one script in the #2818 set where a wrong kernel costs evidence,
and `Scripts/occt_asset_identity.py` now answers the question rather than only fingerprinting the
answer: the banner states `PINNED`, `NOT-PINNED` or `UNVERIFIABLE`, and **the withdrawal remedy is
printed only when identity is proven.** Where it is not, the same failures are reported with the
kernel named as the first thing to rule out.

Two things that fix changed, both measured. The default was `Libraries/OCCT.xcframework`, which in a
working checkout is routinely not the pinned archive: on 2026-09-28 the main checkout's copy hashed
to `e2254f34...` and the pinned `v4.0.0-kernel.2` asset to `27329ac2...`. And in a worktree with no
`Libraries/` the run reported SKIPPED, which is not evidence about a transcript at all; the SwiftPM
artifact under `.build/artifacts/*/OCCT/OCCT.xcframework` is now the fallback, which is the asset CI
links. `--require-pinned-asset` refuses to report at all unless identity is proven.

A TRANSCRIPT THAT RECORDS THE UNPATCHED KERNEL ON PURPOSE (the ACKNOWLEDGED table)
-----------------------------------------------------------------------------------
"Every transcript reproduces" is not the invariant, and a script that demanded it would push the
repo into one of two wrong moves. Some transcripts are the evidence of a kernel defect: they record
what the UNPATCHED kernel did (a hang, a SIGSEGV, a cone area off by `cos(a)`), a carried patch
fixes it, and the hardened kernel therefore prints something else. Re-recording one would erase the
only place that says what the defect was (`GPropCylConeTests.swift`, `BisectorDomainTests.swift`
and `Scripts/repro/2992/README.md` cite them for that); leaving it red teaches people to read past
a failing check. Four were in that position on the `kernel-8.0.2-c1` pin (#3537), explained by
carried patches `0075`, `0050`/`0051` and `0073`/`0074`, and the same four are on
`kernel-8.0.2-c4`, where each was run again and its changed lines read (#3728). That pin adds a
fifth, `766-stress-builder-lifecycle`, whose transcript records a second `Build()` of a fillet
handing back the input, which carried patches `0099` and `0100` fix. A difference
that is the machine and not the kernel is better removed at the probe: `766-foundation-osd-io`
printed the host's OS release, and prints the comparison it was there to make instead (#3551).

So the module-level `ACKNOWLEDGED` table says so, in the shape of `check-pinned-asset-patches.py`'s
table of the same name: `{(asset key, pair label): {explained_by, covers, reason}}`. `explained_by`
is the carried patch numbers, or `("environment",)`. An acknowledged probe prints as ACKNOWLEDGED
with those and its reason on every run, and does not fail it. What stops a row from excusing
anything else is stated beside the table and proved by `--self-test`:

  * the key is the asset READ (`ident.key`: the pinned tag when identity is proven, `sha256:<16
    hex>` otherwise), so a row about the pinned kernel excuses nothing on a local build, and a
    repin retires every row for the next reader to re-adjudicate;
  * `covers` is a list of regexes that every changed line, from either side, must match, and they
    pin what each side SAYS (`hang ... signal 14`, `no_points`), so a probe that differs on a line
    the row does not cover is DIFF-VALUES again, with the uncovered lines named;
  * a row whose probe now MATCHES its transcript (or is declared not-reproducible) is STALE-ACK and
    fails: the unpatched output reappearing means a patch stopped taking effect or the row
    outlived what it described;
  * a row naming no pair in the tree, a patch that is not carried, no reason or an uncompilable
    regex is refused before any probe is compiled.

What a row does NOT do: it never rewrites, drops or normalises a line, it cannot cover a probe that
did not run (COMPILE-FAIL, TIMEOUT, MISSING and DECL-* keep their verdicts), and the numeric rows
pin only the label of a value a patch moves, so a probe that is wrong in a NEW way on a covered
line is not caught by the row; what catches the patch breaking is STALE-ACK, because that restores
the transcript. To acknowledge a probe on an asset, add a row keyed to the key the banner prints.

A REPIN RETIRES EVERY ROW, AND THE RUN SAYS SO (#3728)
-------------------------------------------------------
That retirement is by design, and for three pins nothing reported it: the rows stayed keyed to
`kernel-8.0.2-c1` while `Package.swift` moved to c2, c3 and c4, the banner read "acknowledgements
keyed to this asset: 0", and the four probes failed as DIFF-VALUES with no line saying that the
table was the thing out of date. So a row keyed to a release tag other than the one `Package.swift`
pins is now named in the banner of every run, asset or no asset, and `--self-test` fails on one,
which puts it in front of whoever runs the gates at a repin. A `sha256:` key is a row about a local
build and is left alone: nothing in the repo can say whether that build still exists.

Re-keying is a re-adjudication, not an edit. With the new pin resolved, run
`--require-pinned-asset --detail-lines 200 --dirs <each acknowledged directory>` with the rows still
on the old key, read every changed line against the row's `covers` and `reason`, and only then move
`PINNED_KEY`. A row whose difference is gone is deleted rather than moved; the run after the move
says so itself, as STALE-ACK.

NOT A GATE, AND NOT FOR `gate-scripts`
--------------------------------------
It reads a 1.3 GB xcframework that CI does not check out and compiles one translation unit per pair
(the count is derived by the run and printed in its banner, never restated here), which
is the release-check shape `okf/policies/static-gates.md` describes: a question about something the
repo points at rather than something it contains. `--require-asset` makes a run that examined
nothing exit 2 instead of reporting clean (#2098's mode). It exits 1 when any probe fails to
reproduce and is not acknowledged, and when an acknowledgement is stale, so it can be run as a gate
by hand or in a job that does have the asset. Against the pinned asset it exits 0 with every pair
accounted for as reproduced (MATCH, MATCH-DECLARED), ACKNOWLEDGED, or NOT-REPRODUCIBLE, each of
the last two printed with its reason.

    python3 Scripts/check-766-probe-reproduction.py --require-asset
    python3 Scripts/check-766-probe-reproduction.py --require-pinned-asset
    python3 Scripts/check-766-probe-reproduction.py --dirs 766-lprop-surface-analytic
    python3 Scripts/check-766-probe-reproduction.py --asset <dir> --jobs 8
    python3 Scripts/check-766-probe-reproduction.py --self-test
"""

from __future__ import annotations

import argparse
import concurrent.futures
import contextlib
import difflib
import glob
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import occt_asset_identity as identity_helper  # noqa: E402  (after the sys.path insert)

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
DEFAULT_ASSET = identity_helper.LIBRARIES_ASSET
DEFAULT_PROBES = os.path.join("Scripts", "repro")
SLICE = "macos-arm64"
LIB = "OCCT-macos"

# A transcript that records the UNPATCHED kernel on purpose is not wrong, and re-recording it would
# erase the only place that says what the defect was. `GPropCylConeTests.swift`,
# `BisectorDomainTests.swift` and `Scripts/repro/2992/README.md` cite these for exactly that. The
# carried patches that fix the defect are what make the hardened kernel print something else, so
# for a run against that kernel the difference is expected, and this table says so for the machine
# as well as the reader: {(asset key, pair label): row}. An acknowledged probe is printed with its
# reason on every run and does not fail it. That is the `ACKNOWLEDGED` shape of
# `Scripts/check-pinned-asset-patches.py`, and it keeps an acknowledgement from excusing anything
# else in four ways:
#
#   * THE KEY IS THE ASSET READ, NOT THE TAG `Package.swift` PINS (#2818). `ident.key` is the
#     pinned tag where identity is PROVEN and `sha256:<16 hex>` of the macos archive where it is
#     not, so a row written about the pinned kernel cannot excuse a finding about a local build
#     with the same probe. A repin changes the key and retires every row, which forces the next
#     reader to look at the difference again rather than inherit a verdict about another kernel.
#     The banner prints the key a new row needs on any asset that is not proven pinned.
#   * `covers` IS WHAT THE ROW SPEAKS FOR. Every changed line, from either side, must match one of
#     its regexes, and the regexes pin the statement each side makes (the `hang ... signal 14`
#     line and the `no_points` line, not merely the label in front of them). One changed line
#     outside them and the probe is DIFF-VALUES again, with the uncovered lines named. The numeric
#     rows pin the label only, because a value a patch moves is not a value to freeze; they are
#     guarded the other way (see the next point).
#   * A ROW WHOSE PROBE NOW MATCHES ITS TRANSCRIPT IS A FINDING (STALE-ACK). The unpatched output
#     reappearing means a carried patch stopped taking effect, or the row outlived the divergence
#     it described, and either way the next reader would trust it. A row whose probe is
#     NOT-REPRODUCIBLE is stale for the same reason: it excuses nothing that is examined.
#   * A MISTYPED ROW IS REFUSED, not silently inert. Every row must name a pair that exists in the
#     tree, an `explained_by` that is the single word `environment` or carried patch numbers that
#     are in `Scripts/patches/`, a `covers` list of valid regexes, and a reason.
#
# `explained_by` is ("environment",) for a difference that is the machine and not the kernel, and
# otherwise the carried patch numbers that account for it. A row is NOT a way to make a transcript
# pass: nothing here rewrites or ignores a line, and a probe that differs on a line no row covers,
# or on an asset no row is keyed to, fails exactly as before.
#
# `PINNED_KEY` is the release tag these rows were last adjudicated against, and it has to be the tag
# `Package.swift` pins: `retired_row_keys` below names any row that is not, and `--self-test` fails
# on one (#3728). Last adjudicated 2027-01-02 against `kernel-8.0.2-c4`, proven pinned by SwiftPM's
# record: every changed line of the four probes carried over from `kernel-8.0.2-c1` is covered by
# its row, and the rerun output is the patched output each reason describes. The fifth row is new
# on this pin.
PINNED_KEY = "kernel-8.0.2-c4"
ACKNOWLEDGED = {
    (PINNED_KEY, "766-geom2d-bisector-domain-nonfinite/probe.mm"): {
        "explained_by": ("0075",),
        "covers": (
            r"^[-+]?(inf|1e200) [a-d]\.[xy]: (child killed by signal 14 \(hang, 20 s alarm\)"
            r"|throws Geom2d_TrimmedCurve::parameter is not a finite number)$",
        ),
        "reason": "The transcript records the unpatched kernel hanging on an infinite or 1e200 "
                  "coordinate (a 20 s alarm kills the child). Carried patch 0075 (#3496) makes "
                  "Geom_/Geom2d_TrimmedCurve refuse a non-finite parameter, so the hardened "
                  "kernel throws instead. `BisectorDomainTests.swift` cites the hang as the "
                  "reason the bridge guards these inputs.",
    },
    (PINNED_KEY, "766-geom2d-evidence-fix/probe.mm"): {
        "explained_by": ("0075",),
        # Matches both transcripts: the unpatched one (`R18.a.x: hang (killed by signal 14)`) and the
        # patched one (`EF R19.b.y = no_points (the sequence raised (the bridge catch returns 0))`).
        "covers": (
            r"^(EF )?R(1[89]|2[0-6])\.[a-z_]+( inputs .*: | = )"
            r"(hang \(killed by signal 14\)|\"hang\""
            r"|no_points \(the sequence raised \(the bridge catch returns 0\)\)|\"no_points\")$",
        ),
        "reason": "Same defect and same patch as 766-geom2d-bisector-domain-nonfinite: the "
                  "unpatched kernel hangs on infinite and 1e200 inputs (rows R18 to R26) and "
                  "carried patch 0075 (#3496) turns that into a throw that the bridge's catch "
                  "reports as no_points.",
    },
    (PINNED_KEY, "766-gpropcylcone/probe.mm"): {
        "explained_by": ("0050", "0051"),
        "covers": (
            r"^(coneSurfaceArea|coneVolume)\(semiAngle=pi/6, refRadius=5, height=10\): [0-9.]+$",
            r"^  kernel / closed form = [0-9.]+   cos\(a\) = [0-9.]+$",
            r"^cone semiAngle=(0\.001|9\.9999999999999995e-07): area=[0-9.]+ volume=[0-9.]+  "
            r"\(cylinder: area=[0-9.]+ volume=[0-9.]+\)$",
        ),
        "reason": "The transcript is the original finding of #2992: GProp_SelGProps::Perform"
                  "(gp_Cone) returns cos(semiAngle) times the lateral area and GProp_VelGProps::"
                  "Perform(gp_Cone) does not reduce to the cylinder as the semi-angle goes to "
                  "zero. Carried patches 0050 and 0051 fix both, so the hardened kernel prints the "
                  "closed forms. Scripts/repro/2992/ holds the before and after measurement.",
    },
    (PINNED_KEY, "766-integration-tests/probe.mm"): {
        "explained_by": ("0073", "0074"),
        "covers": (
            r"^\*\*\* Abort \*\*\* an exception was raised, but no catch was found\.$",
            r"^\t\.\.\. The exception is: SIGSEGV 'segmentation violation' detected\. Address 8\.$",
            r"^brep truncated read threw Standard_Failure: TopTools_ShapeSet::Read: "
            r"Not a shape of the table$",
        ),
        "reason": "The transcript records the unpatched kernel aborting with a SIGSEGV on a "
                  "truncated BREP. Carried patches 0073 and 0074 (#3490) bound the text readers "
                  "and make them stop at a failed stream, so the hardened kernel throws "
                  "Standard_Failure. Both were rebased onto OCCT 8.0.2; the output is identical "
                  "on kernel.9, kernel-8.0.2-c1 and kernel-8.0.2-c4.",
    },
    (PINNED_KEY, "766-stress-builder-lifecycle/probe.mm"): {
        "explained_by": ("0099", "0100"),
        "covers": (
            r"^doubleBuild: second Build IsDone=1 volume=(1000|997\.8539816|995)$",
        ),
        "reason": "The transcript records the unpatched kernel handing back the input box (volume "
                  "1000) from a second Build() of one BRepFilletAPI_MakeFillet or MakeChamfer, "
                  "which is why the bridge builds on a new maker each time (#3588; "
                  "`StressBuilderLifecycleTests.swift` cites it). Carried patches 0099 and 0100, "
                  "the two that change how ChFi3d_Builder::Compute runs again, make the second "
                  "Build return the fillet (997.8539816) and the chamfer (995). The probe matches "
                  "its transcript on kernel-8.0.2-c2, which carries neither, and differs on "
                  "kernel-8.0.2-c4; the two patches were not separated from each other.",
    },
}
ACK_VERDICTS = ("DIFF-VALUES", "TRANSCRIPT-EXTRA", "RERUN-EXTRA")

READ_IN = re.compile(r"\[read in [0-9.eE+-]+ ?s\]")
HEX = re.compile(r"0x[0-9a-fA-F]{6,}")
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]|\[3[0-9];1m|\[0m")


def normalise(text: str) -> str:
    """`text` with the volatile shapes replaced, and trailing whitespace dropped.

    Four rules, and each one is a way for a real difference to pass, so each is bounded:
    OCCT's own `[read in <n> s]` timing line, hex addresses, the ANSI colour codes
    `Message_PrinterOStream` emits, which the original captures were taken without, and a line
    with nothing left on it after those.

    The last rule is the newest and the only one that drops a line rather than rewriting it. A line
    with no content is never a measurement, and it cannot hide one: dropping empty lines from both
    sides can turn a difference into a match only where the difference WAS an empty line. OCCT
    writes `ESC[32;1m` on a line of its own before each STEP writer banner and the original
    captures kept neither the escape nor the newline after it, which reported
    `766-stress-format-round-trip` as divergent over 53 blank lines while all 127 of its
    measurements agreed to the last digit (PR #2823). Nothing numeric in a measurement is touched.
    """
    text = READ_IN.sub("[read in TIME]", text)
    text = HEX.sub("0xADDR", text)
    text = ANSI.sub("", text)
    lines = [line.rstrip() for line in text.strip().split("\n")]
    return "\n".join(line for line in lines if line)


def write_text(path: str, text: str) -> None:
    """`text` into `path`, with the handle closed before anything else opens it.

    The self-test writes a dozen fixture files that `clang` then reads, and `open(p, "w").write(x)`
    leaves closing them to the refcount. That holds on CPython and is not a property to depend on
    (PR #2822), so every write in this file goes through here.
    """
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)


def strip_header(lines: list[str]) -> list[str]:
    """Drop the leading `#` provenance block a transcript may carry.

    Several transcripts open with the build line, the date and the Swift-side values, as `#`
    comments. Those are documentation of the capture, not output the probe prints, and counting
    them as output reported seven sound probes as divergent.

    The marker is `#` followed by a space, or a bare `#`, and NOT `#` followed by a digit. Probes
    print issue numbers at the start of a line (`#490 restriction C0: ...`, `#398 8-point cubic`),
    and a first version that took any leading `#` as a header deleted real measurements from five
    transcripts and reported the reruns as having printed lines nobody asked for.
    """
    i = 0
    while i < len(lines):
        s = lines[i].strip()
        if s and not (s == "#" or s.startswith("# ")):
            break
        i += 1
    return lines[i:]


TOKEN_SPLIT = re.compile(r"([-_.])")


def retoken(stem: str, frm: str, to: str) -> str | None:
    """`stem` with the whole token `frm` replaced by `to`, or None if it holds no such token.

    Whole token, split on `-`, `_` and `.`, so `probe` is replaced in `probe-evidence-fix` and in
    `evidence-fix-probe` and never inside a longer word.
    """
    parts = TOKEN_SPLIT.split(stem)
    if frm not in parts:
        return None
    return "".join(to if p == frm else p for p in parts)


DECL_FILE = "reproduce.json"
# Every allowance is a way for a real difference to pass, so every one carries a reason that the
# report prints. There are three shapes of entry, and which shape a key takes is decided by what
# CONSUMES it, not by taste:
#   PATTERN_KEYS   a list of {"pattern": <regex>, "reason": <why>} objects, matched against lines.
#   REGEX_KEYS     one {"pattern": <regex>, "reason": <why>} object, matched against lines.
#   VALUE_KEYS     one {"value": <literal>, "reason": <why>} object, read as a literal.
# The validator accepted `value` OR `pattern` for every key in the last two groups while the
# consumers read exactly one of them, which is PR #2822's CRITICAL: a `pattern`-only `argv` reached
# `decl["argv"]["value"]` and raised KeyError, and a `pattern`-only `cwd` read as None and ran the
# probe in the WRONG DIRECTORY, silently, which is the failure two of PR #2823's thirteen
# transcripts were produced by. A validator that admits a shape no consumer reads is
# not a laxer validator, it is a validator for a different file.
#   TOLERANCE_KEYS a list of {"pattern": <regex>, "relative": <float>, "reason": <why>} objects,
#                  the one allowance that reads the numbers rather than freeing them (#2965).
PATTERN_KEYS = ("rerun_drop", "volatile", "transcript_only")
REGEX_KEYS = ("rerun_keep", "transcript_tail_from")
VALUE_KEYS = ("cwd", "argv", "status")
TOLERANCE_KEYS = ("tolerance",)
# Derived, not restated: a key added to one of the four groups and forgotten here would be reported
# as an unknown key in every declaration that used it.
DECL_KEYS = PATTERN_KEYS + REGEX_KEYS + VALUE_KEYS + TOLERANCE_KEYS

# The hard cap on a declared `relative`, decided once here for the whole population rather than
# per probe, which is what #2965 asks for. A double carries about 16 significant decimal digits,
# so last-place drift in a kernel measurement is of the order of 1e-16 relative; the two pairs
# #2965 measured drift by 7.7e-16 and 5.2e-16 over ten runs each. 1e-12 leaves four orders of
# magnitude of headroom over that and is still four orders BELOW the smallest difference that
# could mean anything about the geometry, so no declaration written under this cap can cover a
# divergence. A declaration asking for more is DECL-INVALID and the error names the cap: the
# answer to a value that moves by more than this is not a looser allowance.
MAX_RELATIVE_TOLERANCE = 1e-12

# Every run of digits that could be a number, used from both sides of a tolerance comparison. The
# sign is part of the token, so a value that changes sign fails rather than reading as a small
# relative difference in a positive one.
NUMBER = re.compile(r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")


def numeric_match(want: str, got: str, relative: float):
    """(equal, worst) for two lines that agree except in their numbers, to `relative`.

    Three things must hold, and the first is the one that keeps this from being `volatile` with
    extra arithmetic: **everything that is not a number must be identical**, so a line whose text,
    labels, flags or ordering moved is never covered however close its numbers are. Then the two
    sides must hold the same count of numbers, and then every pair must agree to `relative` of the
    larger magnitude.

    `worst` is the largest relative difference seen, which the report prints whether the line was
    covered or not: an allowance whose drift is growing is then visible in the run rather than
    only in the day it finally exceeds the cap.
    """
    wn = NUMBER.findall(want)
    gn = NUMBER.findall(got)
    if len(wn) != len(gn) or NUMBER.sub("#", want) != NUMBER.sub("#", got):
        return False, None
    worst = 0.0
    equal = True
    for a, b in zip(wn, gn):
        if a == b:
            continue
        try:
            x, y = float(a), float(b)
        except ValueError:  # pragma: no cover - the pattern only matches parsable runs
            return False, None
        scale = max(abs(x), abs(y))
        # Both exactly zero spelled two ways ("0" and "0.0") is agreement, not a division.
        diff = 0.0 if scale == 0.0 else abs(x - y) / scale
        worst = max(worst, diff)
        if diff > relative:
            equal = False
    return equal, worst


def load_declaration(d: str, decl_file: str = DECL_FILE):
    """(declaration, errors) for the pair in `d` whose declaration is `decl_file`.

    An absent declaration is `{}`, which is the normal case: the large majority of pairs reproduce
    with no declaration at all and must keep doing so. A declaration that names an unknown key, or
    an allowance with no reason, is an error rather than a silently ignored line, because a typo in
    a suppression file is indistinguishable from a suppression that works.

    The file is named per PAIR, not per directory, by the same token substitution that pairs a
    probe with its transcript: `probe.mm` declares in `reproduce.json`, `probe-evidence-fix.mm` in
    `reproduce-evidence-fix.json`. A directory-wide declaration would let one pair's allowances
    adjudicate another pair that nothing had measured, which is #2934's defect wearing the other
    hat: `766-thread-193-222`'s `status: not-reproducible` would have excused its evidence-fix
    probe from ever being compiled.
    """
    path = os.path.join(d, decl_file)
    if not os.path.isfile(path):
        return {}, []
    try:
        with open(path, encoding="utf-8") as fh:
            decl = json.load(fh)
    except (ValueError, OSError) as exc:
        return {}, [f"{decl_file} is not readable JSON: {exc}"]
    if not isinstance(decl, dict):
        return {}, [f"{decl_file} must hold a JSON object"]
    errors = [f"{decl_file}: unknown key {k!r}" for k in decl if k not in DECL_KEYS]
    for k in PATTERN_KEYS:
        entries = decl.get(k, [])
        if not isinstance(entries, list):
            errors.append(f"{decl_file}: {k} must be a list")
            continue
        for e in entries:
            if not isinstance(e, dict) or not e.get("pattern") or not e.get("reason"):
                errors.append(f"{decl_file}: every {k} entry needs a pattern and a reason")
                continue
            try:
                re.compile(e["pattern"])
            except re.error as exc:
                errors.append(f"{decl_file}: {k} pattern {e['pattern']!r} does not compile: {exc}")
    for k in TOLERANCE_KEYS:
        entries = decl.get(k, [])
        if not isinstance(entries, list):
            errors.append(f"{decl_file}: {k} must be a list")
            continue
        for e in entries:
            if not isinstance(e, dict) or not e.get("pattern") or not e.get("reason"):
                errors.append(f"{decl_file}: every {k} entry needs a pattern and a reason")
                continue
            try:
                re.compile(e["pattern"])
            except re.error as exc:
                errors.append(f"{decl_file}: {k} pattern {e['pattern']!r} does not compile: {exc}")
            rel = e.get("relative")
            # `bool` is an `int`, and `"relative": true` is a declaration that means nothing, so
            # it is refused here rather than read as 1.0, which would free every digit.
            if isinstance(rel, bool) or not isinstance(rel, (int, float)):
                errors.append(f"{decl_file}: every {k} entry needs a numeric `relative`")
            elif not 0 < rel <= MAX_RELATIVE_TOLERANCE:
                errors.append(
                    f"{decl_file}: {k} relative {rel!r} is outside (0, {MAX_RELATIVE_TOLERANCE:g}]. "
                    "That cap is the whole point of this key: it is four orders of magnitude above "
                    "last-place drift in a double and four below anything that could mean "
                    "something about the geometry. A value that moves by more than it is a "
                    "divergence to investigate, not an allowance to widen.")
    for k in REGEX_KEYS:
        if k not in decl:
            continue
        e = decl[k]
        if not isinstance(e, dict) or not e.get("pattern") or not e.get("reason"):
            errors.append(f"{decl_file}: {k} needs a pattern and a reason")
            continue
        try:
            re.compile(e["pattern"])
        except re.error as exc:
            errors.append(f"{decl_file}: {k} pattern {e['pattern']!r} does not compile: {exc}")
    for k in VALUE_KEYS:
        if k not in decl:
            continue
        e = decl[k]
        if not isinstance(e, dict) or "value" not in e or not e.get("reason"):
            errors.append(f"{decl_file}: {k} needs a value and a reason")
            continue
        # Each of the three is read as a literal by exactly one consumer, so each literal is checked
        # here rather than where reading it wrong is silent.
        if k == "cwd" and e["value"] not in ("repo-root", "probe"):
            errors.append(f"{decl_file}: cwd must be \"repo-root\" or \"probe\"")
        if k == "status" and e["value"] != "not-reproducible":
            errors.append(f"{decl_file}: the only status is \"not-reproducible\"")
        if k == "argv":
            if not isinstance(e["value"], list):
                errors.append(f"{decl_file}: argv value must be a list of arguments, and a bare "
                              "string would be passed one character at a time")
            elif not all(isinstance(a, str) for a in e["value"]):
                # A JSON number would reach the probe through `str()`, and `1.50` arrives as "1.5",
                # which is a different argument from the one the capture passed. The capture's
                # command line is text, so it is declared as text.
                errors.append(f"{decl_file}: every argv element must be a string, because a JSON "
                              "number does not round-trip to the argument the capture passed")
    return decl, errors


def apply_declaration(want: list[str], got: list[str], decl: dict):
    """(want, got, covered, unused) with the declaration's allowances applied.

    `covered` is one line per allowance that matched something, and it is printed for every
    MATCH-DECLARED probe: an allowance nobody can see is the blindness this file exists to avoid.
    `unused` is every allowance that matched nothing, which is a defect for the same reason.
    """
    covered, unused = [], []

    # `cwd` and `argv` changed how the probe RAN, so they cannot be checked against lines here, but
    # they are the whole reason two of these probes reproduce and they must not pass silently: a
    # MATCH-DECLARED with an empty detail block reads as a MATCH with extra ceremony.
    for k in ("cwd", "argv"):
        if k in decl:
            covered.append(f"{k} {decl[k]['value']!r}: {decl[k]['reason']}")

    keep = decl.get("rerun_keep")
    if keep:
        # `pattern`, never `value`: this is compiled as a regex, and a `value` fallback compiled a
        # literal the author never meant as one (PR #2822). The validator requires `pattern`.
        rx = re.compile(keep["pattern"])
        kept = [l for l in got if rx.search(l)]
        if len(kept) == len(got):
            unused.append(f"rerun_keep {rx.pattern!r} dropped no rerun line ({keep['reason']})")
        else:
            covered.append(f"rerun_keep {rx.pattern!r} dropped {len(got) - len(kept)} rerun "
                           f"line(s): {keep['reason']}")
        got = kept

    for e in decl.get("rerun_drop", []):
        rx = re.compile(e["pattern"])
        hit = [l for l in got if rx.search(l)]
        got = [l for l in got if not rx.search(l)]
        (covered if hit else unused).append(
            f"rerun_drop {e['pattern']!r} matched {len(hit)} rerun line(s): {e['reason']}")

    for e in decl.get("transcript_only", []):
        rx = re.compile(e["pattern"])
        hit = [l for l in want if rx.search(l)]
        want = [l for l in want if not rx.search(l)]
        (covered if hit else unused).append(
            f"transcript_only {e['pattern']!r} matched {len(hit)} transcript line(s): {e['reason']}")

    # `transcript_tail_from` is `transcript_only` for the case that would otherwise need one pattern
    # per line: three thread transcripts carry a "Part B" section, marked with its own header, whose
    # input shapes were exported by a diagnostic test that was never committed. The marker must
    # still be there, so a transcript that loses it is DECL-UNUSED rather than silently truncated.
    tail = decl.get("transcript_tail_from")
    if tail:
        rx = re.compile(tail["pattern"])
        at = next((i for i, l in enumerate(want) if rx.search(l)), None)
        if at is None:
            unused.append(f"transcript_tail_from {rx.pattern!r} matched no transcript line "
                          f"({tail['reason']})")
        else:
            covered.append(f"transcript_tail_from {rx.pattern!r} dropped {len(want) - at} "
                           f"transcript line(s) from that marker on: {tail['reason']}")
            want = want[:at]

    # `volatile` is the only allowance that compares rather than removes, and it is deliberately
    # positional: the rerun must still hold a line AT THE SAME INDEX matching the same shape. A
    # volatile line that disappears changes the lengths and is reported; one that stops matching its
    # own pattern is reported; only the digits inside the shape are free.
    vol = decl.get("volatile", [])
    if vol and len(want) == len(got):
        differing = {e["pattern"]: 0 for e in vol}
        for i, (w, g) in enumerate(zip(want, got)):
            if w == g:
                continue
            # Every pattern that covers this line pair is credited, not just the first. The
            # substitution happens once either way, and a first version stopped at the first match,
            # so a second pattern covering the same line reported "matched 1 line, 0 differing" and
            # read as an allowance doing nothing (PR #2822).
            matched = False
            for e in vol:
                rx = re.compile(e["pattern"])
                if rx.search(w) and rx.search(g):
                    matched = True
                    differing[e["pattern"]] += 1
            if matched:
                got[i] = w
        for e in vol:
            rx = re.compile(e["pattern"])
            # A volatile pattern is used when it matches a line, not when that line happens to
            # differ on this run. `ElapsedTime() over a 50 ms sleep` came back at the captured value
            # once and the allowance was reported DECL-UNUSED, which would have had someone delete a
            # declaration that is right about a line that is genuinely volatile.
            found = sum(1 for l in want if rx.search(l))
            (covered if found else unused).append(
                f"volatile {e['pattern']!r} matched {found} transcript line(s), "
                f"{differing[e['pattern']]} of them differing on this run: {e['reason']}")
    elif vol:
        for e in vol:
            unused.append(f"volatile {e['pattern']!r} was not applied: the two sides hold "
                          f"{len(want)} and {len(got)} lines, so no line is at the same index "
                          f"({e['reason']})")

    # `tolerance` is `volatile` for the one shape `volatile` must not be used on: a MEASUREMENT
    # whose last place or two the kernel does not reproduce (#2965). It is positional in the same
    # way, and it differs in the only way that matters: it reads the numbers instead of freeing
    # them. Everything that is not a number has to be identical, every number has to agree to the
    # declared `relative`, and the report prints the worst difference it actually saw, so the
    # allowance is a bounded statement about drift rather than a hole the shape of a value.
    tol = decl.get("tolerance", [])
    if tol and len(want) == len(got):
        seen = {e["pattern"]: [0, 0, 0.0, 0] for e in tol}  # matched, differing, worst, exceeded
        for i, (w, g) in enumerate(zip(want, got)):
            for e in tol:
                rx = re.compile(e["pattern"])
                if not rx.search(w):
                    continue
                seen[e["pattern"]][0] += 1
                if w == g:
                    continue
                seen[e["pattern"]][1] += 1
                if not rx.search(g):
                    continue
                ok, worst = numeric_match(w, g, float(e["relative"]))
                if worst is not None:
                    seen[e["pattern"]][2] = max(seen[e["pattern"]][2], worst)
                if ok:
                    got[i] = w
                else:
                    seen[e["pattern"]][3] += 1
        for e in tol:
            matched, differing, worst, exceeded = seen[e["pattern"]]
            note = (f"tolerance {e['pattern']!r} (relative {float(e['relative']):g}) matched "
                    f"{matched} transcript line(s), {differing} of them differing on this run, "
                    f"worst relative difference {worst:.3g}: {e['reason']}")
            if exceeded:
                note += (f" -- {exceeded} line(s) moved by MORE than the declared tolerance and "
                         "are reported below as a divergence, which is what this key exists to "
                         "leave possible.")
            (covered if matched else unused).append(note)
    elif tol:
        for e in tol:
            unused.append(f"tolerance {e['pattern']!r} was not applied: the two sides hold "
                          f"{len(want)} and {len(got)} lines, so no line is at the same index "
                          f"({e['reason']})")
    return want, got, covered, unused


def pair_names(stem: str):
    """(transcript, declaration, argv) basenames for the probe `stem`.mm.

    Where the name carries a `probe` token, every companion is that name with the token replaced,
    which covers three of the four spellings on disk with ONE rule: `probe.mm` / `transcript.txt`,
    `probe-evidence-fix.mm` / `transcript-evidence-fix.txt`, and the older word order
    `evidence-fix-probe.mm` / `evidence-fix-transcript.txt`.

    Where it does not, the probe is named for what it probes and the companion carries the role as
    a suffix: `race.mm` / `race-transcript.txt` in `766-foundation-units-msg-lib`. So the fallback
    appends the role rather than giving up, and no `.mm` in a `766-*` directory is left with no
    companion to look for.

    Hard-coding `probe.mm` and `transcript.txt` is #2934: a second, corrected probe added beside
    the first was not a MISSING pair and not a DIFF, it was nothing at all, and the parity records
    whose `source` named the corrected transcript were asserted by no run of this script. Thirty-
    nine pairs on `main` were in that position.
    """
    sub = retoken(stem, "probe", "transcript")
    if sub is not None:
        return sub + ".txt", retoken(stem, "probe", "reproduce") + ".json", \
            retoken(stem, "probe", "argv") + ".txt"
    return stem + "-transcript.txt", stem + "-reproduce.json", stem + "-argv.txt"


def probe_names_for(stem: str) -> list[str]:
    """Every probe stem whose `pair_names` derives the transcript `stem`.txt, best spelling first.

    The inverse of `pair_names`, and it is deliberately not single-valued, because `pair_names` is
    not injective: `race-transcript.txt` is what the token rule derives from `race-probe.mm` AND
    what the suffix fallback derives from `race.mm`. Reverse-mapping with the token rule alone
    named only the first, so an orphan `race-transcript.txt` reported "has no race-probe.mm beside
    it" about a directory whose convention, and whose deleted probe, is `race.mm`. The pair, the
    verdict and the declaration name were right either way; the sentence a reader acts on was not,
    and a report that names the wrong file is the same silence #2934 is about.
    """
    out: list[str] = []
    sub = retoken(stem, "transcript", "probe")
    if sub is not None:
        out.append(sub)
    if stem.endswith("-transcript"):
        base = stem[: -len("-transcript")]
        # Only where `pair_names` would actually take its fallback branch for `base`: a stem that
        # already holds a `probe` token takes the token rule, so `probe-transcript.txt` is not a
        # transcript of `probe.mm` (that one is `transcript.txt`).
        if base and retoken(base, "probe", "transcript") is None and base not in out:
            out.append(base)
    return out


def pairs_in(d: str) -> list[dict]:
    """Every (probe, transcript) pair in `d`, with the orphans on BOTH sides kept as pairs.

    The unit this script checks is a pair, not a directory. A directory contributes as many pairs
    as it holds probes, plus one for every transcript no probe claims, plus one standing for the
    directory itself when it holds neither. An orphan on either side is a pair with a `None` in it
    and becomes MISSING in `check_pair`, which is the verdict the directory-level code already
    gave for a directory with no `probe.mm`; nothing a directory holds can now be silently passed
    over.
    """
    names = sorted(os.listdir(d)) if os.path.isdir(d) else []
    pairs: list[dict] = []
    claimed: set[str] = set()
    for n in names:
        if not n.endswith(".mm"):
            continue
        stem = n[: -len(".mm")]
        tname, dname, aname = pair_names(stem)
        claimed.add(tname)
        have = os.path.isfile(os.path.join(d, tname))
        pairs.append({"dir": d, "probe": n, "transcript": tname if have else None,
                      "decl": dname, "argv": aname,
                      "why": "" if have else f"{n} has no {tname} beside it"})
    for n in names:
        if not n.endswith(".txt") or n in claimed:
            continue
        stem = n[: -len(".txt")]
        pnames = probe_names_for(stem)
        if not pnames:
            continue
        want = " or ".join(x + ".mm" for x in pnames)
        pairs.append({"dir": d, "probe": None, "transcript": n,
                      "decl": retoken(stem, "transcript", "reproduce") + ".json", "argv": None,
                      "why": f"{n} has no {want} beside it"})
    if not pairs:
        pairs.append({"dir": d, "probe": None, "transcript": None, "decl": DECL_FILE,
                      "argv": None, "why": "the directory holds no probe and no transcript"})
    return pairs


def pair_label(p: dict) -> str:
    """`766-dir/probe-evidence-fix.mm`: which PAIR a verdict is about, not just which directory.

    The directory name alone stopped identifying a verdict the moment a directory could hold two
    pairs, and a report that says `766-modeling-glue MATCH` about one of two probes is the same
    silence #2934 is about.
    """
    leaf = p["probe"] or p["transcript"]
    base = os.path.basename(p["dir"])
    return f"{base}/{leaf}" if leaf else base


def compile_and_run(probe: str, asset: str, workdir: str, timeout: int, decl: dict | None = None,
                    repo_root: str = ROOT, argv_file: str | None = None):
    """(status, output_or_error) for one probe.mm compiled against `asset`.

    The binary runs with the probe's own directory as its working directory, because several probes
    read a fixture by a path relative to it (`inputs/fillet298_in1.brep`). Running elsewhere
    silently produced `faces=0 edges=0` and read as a kernel divergence. Two probes need the
    opposite, because their fixture path is relative to the repo root, and say so in their
    `reproduce.json` `cwd`. An optional per-pair argv file beside the probe (`argv.txt` for
    `probe.mm`, `argv-evidence-fix.txt` for `probe-evidence-fix.mm`), or the declaration's `argv`,
    supplies the arguments a probe needs.
    """
    decl = decl or {}
    headers = os.path.join(asset, SLICE, "Headers")
    binary = os.path.join(workdir, "probe")
    cmd = [
        "clang++", "-std=c++17", "-ObjC++", "-w",
        "-I", headers, "-L", os.path.join(asset, SLICE), "-l" + LIB,
        "-framework", "Foundation", "-framework", "AppKit", "-lz", "-lc++",
        probe, "-o", binary,
    ]
    try:
        cp = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return "COMPILE-FAIL", "clang++ timed out"
    if cp.returncode != 0:
        return "COMPILE-FAIL", cp.stderr.strip()[-1500:]
    probe_dir = os.path.dirname(os.path.abspath(probe))
    argv = [binary]
    if "argv" in decl:
        argv += [str(a) for a in decl["argv"]["value"]]
    else:
        argv_path = os.path.join(probe_dir, argv_file or "argv.txt")
        if os.path.isfile(argv_path):
            with open(argv_path, encoding="utf-8") as fh:
                argv += [a for a in fh.read().split() if a]
    cwd = repo_root if decl.get("cwd", {}).get("value") == "repo-root" else probe_dir
    try:
        run = subprocess.run(argv, capture_output=True, text=True, timeout=timeout, cwd=cwd)
    except subprocess.TimeoutExpired:
        return "TIMEOUT", "the probe timed out"
    return "RAN", (run.stdout + run.stderr)


def check_pair(p: dict, asset: str, timeout: int, repo_root: str = ROOT) -> dict:
    """The verdict for ONE (probe, transcript) pair, which is this script's unit of evidence.

    The declaration is read BEFORE the existence check, so that an orphan on either side can be
    declared `not-reproducible` with a printed reason rather than failing forever with no way to
    say why. The orphan the tree actually holds is `766-foundation-osd-io`'s
    `perfmeter-churn-transcript.txt`, captured from a Swift Testing probe stored as
    `perfmeter-churn-probe.swift.txt` so that no gate or build picks it up; there is no `.mm` for
    this script to compile and saying so every run is the point.
    """
    d = p["dir"]
    name = pair_label(p)
    decl, decl_errors = load_declaration(d, p["decl"])
    if decl_errors:
        return {"name": name, "status": "DECL-INVALID", "detail": "\n".join(decl_errors)}
    if decl.get("status", {}).get("value") == "not-reproducible":
        # Not a pass and not a failure: a transcript that was never one capture of one run of a
        # `.mm` probe cannot be compared at all, and saying so out loud on every run is the whole
        # point. The reason is printed; no measurement of this pair is ever reported as verified.
        return {"name": name, "status": "NOT-REPRODUCIBLE", "detail": decl["status"]["reason"]}
    if not p["probe"] or not p["transcript"]:
        held = ", ".join(sorted(os.listdir(d))) if os.path.isdir(d) else "nothing"
        return {"name": name, "status": "MISSING",
                "detail": f"{p['why']}. The directory holds: {held}"}
    probe = os.path.join(d, p["probe"])
    transcript = os.path.join(d, p["transcript"])
    work = tempfile.mkdtemp(prefix="probe766-")
    try:
        status, out = compile_and_run(probe, asset, work, timeout, decl, repo_root, p["argv"])
        if status != "RAN":
            return {"name": name, "status": status, "detail": out}
        with open(transcript, encoding="utf-8", errors="ignore") as fh:
            want_lines = strip_header(normalise(fh.read()).split("\n"))
        got_lines = normalise(out).split("\n")
        if want_lines == got_lines and not decl:
            return {"name": name, "status": "MATCH", "detail": ""}
        want_lines, got_lines, covered, unused = apply_declaration(want_lines, got_lines, decl)
        if unused:
            return {"name": name, "status": "DECL-UNUSED", "detail": "\n".join(unused)}
        if want_lines == got_lines:
            return {"name": name, "status": "MATCH-DECLARED" if decl else "MATCH",
                    "detail": "\n".join(covered)}
        full_diff = list(difflib.unified_diff(
            want_lines, got_lines, fromfile="transcript.txt", tofile="rerun", lineterm=""))
        diff = "\n".join(full_diff[:40])
        # EVERY changed line, not the 40 printed: an acknowledgement is only allowed to excuse a
        # probe whose whole difference it covers, and a truncated list would let a row cover the
        # first forty lines and say nothing about the rest.
        changed = [d for d in full_diff if d[:1] in "+-" and not d.startswith(("---", "+++"))]
        # A rerun that is a subsequence of the transcript, or the other way round, is a different
        # finding from a line whose VALUE differs. The transcript saying more than the probe prints
        # is either an annotation or a claim nothing produced; a differing value is a divergence.
        removed = [d for d in diff.split("\n") if d.startswith("-") and not d.startswith("---")]
        addedl = [d for d in diff.split("\n") if d.startswith("+") and not d.startswith("+++")]
        if removed and not addedl:
            verdict = "TRANSCRIPT-EXTRA"
        elif addedl and not removed:
            verdict = "RERUN-EXTRA"
        else:
            verdict = "DIFF-VALUES"
        return {"name": name, "status": verdict, "detail": diff, "changed": changed}
    finally:
        shutil.rmtree(work, ignore_errors=True)


def validate_acknowledged(table: dict, labels: set[str],
                          patches_dir: str | None = None) -> list[str]:
    """Every defect in the ACKNOWLEDGED table, as sentences. Empty means the table is sound.

    A row that cannot match anything reads as if it excused something, which is the worst of both,
    so a mistyped label, an `explained_by` naming a patch that is not carried, a `covers` that is
    not a regex and a missing reason are each refused before any probe is compiled
    (`check-pinned-asset-patches.py` does the same for its own table).
    """
    patches_dir = patches_dir or os.path.join(ROOT, "Scripts", "patches")
    errors: list[str] = []
    for (key, label), row in sorted(table.items()):
        where = f"ACKNOWLEDGED ({key!r}, {label!r})"
        if label not in labels:
            errors.append(f"{where}: no such probe/transcript pair, so it can never match")
        by = row.get("explained_by") or ()
        if not by:
            errors.append(f"{where}: explained_by is empty; name the carried patches, or "
                          "('environment',)")
        elif tuple(by) != ("environment",):
            for number in by:
                if number == "environment":
                    errors.append(f"{where}: 'environment' cannot be mixed with patch numbers")
                elif not re.fullmatch(r"[0-9]{4}", str(number)) or not glob.glob(
                        os.path.join(patches_dir, f"{number}-*.patch")):
                    errors.append(f"{where}: explained_by {number!r} is not a carried patch "
                                  f"(no Scripts/patches/{number}-*.patch)")
        if not str(row.get("reason", "")).strip():
            errors.append(f"{where}: no reason")
        covers = row.get("covers") or ()
        if not covers:
            errors.append(f"{where}: covers is empty, so the row would speak for nothing")
        for rx in covers:
            try:
                re.compile(rx)
            except re.error as exc:
                errors.append(f"{where}: covers {rx!r} does not compile: {exc}")
    return errors


def retired_row_keys(table: dict, pinned_tag: str | None) -> dict[str, list[str]]:
    """{release tag: [pair labels]} for every row keyed to a tag `Package.swift` no longer pins.

    A repin changes the proven key, so every row written about the previous pin stops applying. That
    is the design, and it needs saying out loud: unreported, it reads as four probes that fail for
    no stated reason (#3728). A `sha256:` key names a local build rather than a release and is not
    reported, because nothing in the repo can say whether that build still exists. With no pin to
    read (`pinned_tag` is None) nothing is reported either: there is nothing to compare against.
    """
    out: dict[str, list[str]] = {}
    if not pinned_tag:
        return out
    for (key, label) in sorted(table):
        if key != pinned_tag and not key.startswith("sha256:"):
            out.setdefault(key, []).append(label)
    return out


def apply_acknowledgements(results: list[dict], asset_key: str,
                           table: dict | None = None) -> list[dict]:
    """`results` with the ACKNOWLEDGED rows for THIS asset applied.

    Three outcomes, and only the first is an excuse:

      * the probe differs from its transcript on lines the row covers, and on nothing else:
        ACKNOWLEDGED, printed with the patches and the reason every run, not a failure;
      * the probe differs on something the row does not cover: the verdict is left exactly as it
        was (still a failure) with the uncovered lines named, so an acknowledgement for one
        measurement cannot carry a regression in another;
      * the probe MATCHES its transcript, or is declared NOT-REPRODUCIBLE: STALE-ACK, a failure,
        because the row describes a divergence that is not there.

    A row for another asset is not consulted, and a probe that did not run (COMPILE-FAIL, TIMEOUT,
    MISSING, DECL-*) keeps its verdict: there is nothing to excuse and nothing to call stale.
    """
    table = ACKNOWLEDGED if table is None else table
    rows = {label: row for (key, label), row in table.items() if key == asset_key}
    out: list[dict] = []
    for r in results:
        row = rows.get(r["name"])
        status = r["status"]
        if row is None:
            out.append(r)
        elif status in ("MATCH", "MATCH-DECLARED"):
            out.append({"name": r["name"], "status": "STALE-ACK",
                        "detail": f"the probe reproduces its transcript on this asset, so the "
                                  f"acknowledgement for {', '.join(row['explained_by'])} excuses "
                                  "nothing. Either a carried patch stopped taking effect, or the "
                                  "row outlived the difference it described: delete it after "
                                  "finding out which. Its reason was: " + row["reason"]})
        elif status == "NOT-REPRODUCIBLE":
            out.append({"name": r["name"], "status": "STALE-ACK",
                        "detail": "the pair is declared not-reproducible, so it is never compared "
                                  "and the acknowledgement excuses nothing. Delete the row."})
        elif status in ACK_VERDICTS:
            uncovered = [d for d in r.get("changed", [])
                         if not any(re.search(rx, d[1:]) for rx in row["covers"])]
            if uncovered:
                shown = "\n".join("    " + d for d in uncovered[:10])
                more = f"\n    ... and {len(uncovered) - 10} more" if len(uncovered) > 10 else ""
                out.append({**r, "detail": f"an ACKNOWLEDGED row covers this probe on this "
                                           f"asset, but {len(uncovered)} changed line(s) are "
                                           f"outside what it covers, so it excuses none of "
                                           f"them:\n{shown}{more}\n{r['detail']}"})
            else:
                n = len(r.get("changed", []))
                out.append({"name": r["name"], "status": "ACKNOWLEDGED",
                            "detail": f"explained by {', '.join(row['explained_by'])}; "
                                      f"{n} changed line(s), every one covered by the row.\n"
                                      + row["reason"]})
        else:
            out.append(r)
    return out


def asset_fingerprint(asset: str) -> str:
    """The sha256 and size of the static archive the probes will actually link against.

    This records WHICH kernel a verdict was reached against. Whether that kernel is the pinned one
    is a different question, and `occt_asset_identity.identify()` is what answers it (#2818); a
    fingerprint makes a past verdict attributable and can never on its own say "this is the pin",
    because `Package.swift`'s `checksum:` is of the zip rather than of anything in the extracted
    tree.
    """
    sha, size = identity_helper.archive_fingerprint(asset, SLICE)
    if sha is None:
        return "no archive at that path, so nothing identifies what was measured"
    return f"lib{LIB}.a sha256={sha} bytes={size}"


def probe_dirs(args) -> list[str]:
    base = args.probes if os.path.isabs(args.probes) else os.path.join(ROOT, args.probes)
    if args.dirs:
        return [d if os.path.isabs(d) else os.path.join(base, d) for d in args.dirs]
    return sorted(glob.glob(os.path.join(base, "766-*")))


def population_labels(args) -> set[str]:
    """Every pair label in the WHOLE probe tree, whatever `--dirs` selected.

    The ACKNOWLEDGED table is validated against this, not against the pairs this run examines: a
    run limited to one directory must not call every other row a typo.
    """
    base = args.probes if os.path.isabs(args.probes) else os.path.join(ROOT, args.probes)
    return {pair_label(p) for d in sorted(glob.glob(os.path.join(base, "766-*")))
            if os.path.isdir(d) for p in pairs_in(d)}


def run(args) -> int:
    # #2818. The asset is resolved rather than assumed: an explicit --asset wins, then
    # Libraries/OCCT.xcframework, then the artifact SwiftPM resolved into .build. The last of those
    # is why a worktree with no Libraries/ no longer reports SKIPPED over an asset that is present,
    # and the verdict is why a DIFF-VALUES no longer reads as a fabricated record by default.
    ident = identity_helper.identify(ROOT, identity_helper.explicit_from(args, DEFAULT_ASSET), SLICE)
    asset = ident.path
    dirs = [d for d in probe_dirs(args) if os.path.isdir(d)]
    pairs = [p for d in dirs for p in pairs_in(d)]

    print("check-766-probe-reproduction: recompile each probe and diff it against its transcript")
    for line in ident.banner():
        print(line)
    print(f"  probe directories: {len(dirs)}")
    # The population is pairs, not directories, and the two numbers differ by every second probe a
    # directory holds. Printing only the directory count is what let thirty-nine pairs sit
    # unexamined under a line that said 120 (#2934).
    print(f"  probe/transcript pairs: {len(pairs)}")

    # A mistyped ACKNOWLEDGED row suppresses nothing and reads as if it does. Refuse before any
    # probe is compiled, and whether or not an asset is present: the table is part of the script.
    table_errors = validate_acknowledged(ACKNOWLEDGED, population_labels(args))
    if table_errors:
        for e in table_errors:
            print(f"  ERROR: {e}", file=sys.stderr)
        print("  The ACKNOWLEDGED table in this script is unsound, so no verdict is reported.",
              file=sys.stderr)
        return 1
    mine = sorted(label for (key, label) in ACKNOWLEDGED if key == ident.key)
    print(f"  acknowledgements keyed to this asset ({ident.key}): {len(mine)}")
    # #3728. Printed whether or not an asset is present: the table and the pin are both text in the
    # repo, so a run that is about to report SKIPPED can still say the rows are out of date.
    for old, labels in retired_row_keys(ACKNOWLEDGED, ident.pinned_tag).items():
        print(f"  RETIRED ROWS: {len(labels)} acknowledgement(s) are keyed to {old}, and "
              f"Package.swift pins {ident.pinned_tag}. A repin retires every row: run each probe "
              "against the pinned asset, read its changed lines against the row, then re-key the "
              "row or delete it.")
        for label in labels:
            print(f"    {label}")

    refusal = identity_helper.refusal(ident, args.require_pinned_asset)
    if refusal:
        print(f"  ERROR: {refusal}", file=sys.stderr)
        return 2

    if not ident.present or not pairs:
        why = (ident.reason if not ident.present
               else "no 766-* probe/transcript pair was found.")
        if args.require_asset:
            print(f"  ERROR: --require-asset and {why} A clean report over a population that "
                  "was never compiled is a false green, not a result.", file=sys.stderr)
            return 2
        print(f"  SKIPPED: {why} Pass --require-asset to make this an error.")
        return 0

    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = {pool.submit(check_pair, p, asset, args.timeout): p for p in pairs}
        for fut in concurrent.futures.as_completed(futures):
            results.append(fut.result())
    results.sort(key=lambda r: r["name"])
    # Only the rows keyed to THIS asset are applied, and only after every probe has run, so the
    # raw verdicts above are what an acknowledgement is measured against and never what it replaces.
    results = apply_acknowledgements(results, ident.key)

    tally: dict[str, int] = {}
    for r in results:
        tally[r["status"]] = tally.get(r["status"], 0) + 1
    for k in ("MATCH", "MATCH-DECLARED", "ACKNOWLEDGED", "NOT-REPRODUCIBLE", "STALE-ACK",
              "DIFF-VALUES", "TRANSCRIPT-EXTRA", "RERUN-EXTRA", "DECL-UNUSED", "DECL-INVALID",
              "TIMEOUT", "COMPILE-FAIL", "MISSING"):
        if tally.get(k):
            print(f"  {k:16s} {tally[k]}")

    # MATCH-DECLARED and NOT-REPRODUCIBLE are printed with their reasons on every run and are not
    # failures. Printing them is the difference between "declared volatile" and "silently stopped
    # matching": an allowance nobody reads is the same thing as no allowance at all.
    declared = [r for r in results
                if r["status"] in ("MATCH-DECLARED", "ACKNOWLEDGED", "NOT-REPRODUCIBLE")]
    for r in declared:
        print()
        print(f"  {r['status']}  {r['name']}")
        for line in r["detail"].split("\n")[:args.detail_lines]:
            print(f"      {line}")

    bad = [r for r in results
           if r["status"] not in ("MATCH", "MATCH-DECLARED", "ACKNOWLEDGED", "NOT-REPRODUCIBLE")]
    for r in bad:
        print()
        print(f"  {r['status']}  {r['name']}")
        for line in r["detail"].split("\n")[:args.detail_lines]:
            print(f"      {line}")
    if bad:
        print()
        stale = [r for r in bad if r["status"] == "STALE-ACK"]
        if stale:
            print("  A STALE-ACK is an ACKNOWLEDGED row whose probe no longer differs: a carried")
            print("  patch stopped taking effect, or the row outlived what it described. Find out")
            print("  which, then delete the row. It is a failure because the next reader would")
            print("  trust it.")
        if len(stale) < len(bad):
            print("  A probe that does not reproduce its own transcript means the transcript is")
            print("  not a record of this kernel, unless the transcript records the UNPATCHED")
            print("  kernel on purpose, in which case it is acknowledged rather than re-recorded:")
            print(f"  an ACKNOWLEDGED row for THIS asset is keyed ({ident.key!r}, <pair label>).")
            if ident.verdict == identity_helper.PINNED:
                # Only sayable because identity was proven above. #2818: the remedy is to
                # withdraw evidence, and reaching it against a kernel the repo does not pin would
                # delete a sound record. Adjudicating thirteen non-reproducing transcripts (PRs
                # #2822, #2823) had to establish that identity by hand to avoid exactly that
                # conclusion.
                print("  This asset IS the pinned kernel, so re-run the probe and correct the")
                print("  transcript, or withdraw the records that cite it.")
            else:
                print(f"  This asset is {ident.verdict.upper()}, so the kernel is the FIRST thing "
                      "to")
                print("  rule out and no record should be withdrawn on this run. Re-run with")
                print("  --require-pinned-asset against the pinned asset before reaching any")
                print("  verdict about a transcript.")
        print("  A DECL-UNUSED is the other shape of the same defect: an")
        print("  allowance in reproduce.json that covers nothing is either stale or was wrong.")
        return 1
    return 0


def self_test() -> int:
    """Prove the comparison and the normalisation, without needing the xcframework.

    The compile path cannot be exercised without the asset, so the cases here cover the two things
    that can silently pass: a normalisation rule that erases a real difference, and a comparison
    that reports MATCH on output it never read.
    """
    cases = []

    # 1. Identical text matches.
    cases.append(("identical output matches", normalise("a\nb") == normalise("a\nb")))

    # 2. A trailing-newline difference is not a difference.
    cases.append(("a trailing newline is normalised away", normalise("a\nb\n") == normalise("a\nb")))

    # 3. The timing line is normalised, in both spellings OCCT emits.
    cases.append(("the read-in timing line is normalised",
                  normalise("[read in 0.0001 s] x") == normalise("[read in 0.5 s] x")))
    cases.append(("the unspaced timing spelling is normalised too",
                  normalise("[read in 0.0001s] x") == normalise("[read in 0.5 s] x")))

    # 4. A hex address is normalised.
    cases.append(("a hex address is normalised",
                  normalise("at 0x16f3a2b40") == normalise("at 0x7ffee1234c")))

    # 4b. ANSI colour is normalised. `Message_PrinterOStream` emits it and the original captures
    #     were taken without it, which reported one sound probe as a 69-line divergence.
    cases.append(("ANSI colour is normalised",
                  normalise("\x1b[32;1m***\x1b[0m") == normalise("***")))
    cases.append(("the bracket-only colour spelling is normalised",
                  normalise("[32;1m***[0m") == normalise("***")))

    # 4c. A leading `#` provenance block is not output. Seven transcripts open with the build line
    #     and the date, and counting those as output reported every one of them as divergent.
    cases.append(("a leading # header is dropped",
                  strip_header(["# built on 2026-09-24", "#", "area=6.0"]) == ["area=6.0"]))
    cases.append(("a # line in the middle is NOT dropped, because it is output",
                  strip_header(["area=6.0", "# note"]) == ["area=6.0", "# note"]))
    cases.append(("a leading issue number is NOT a header",
                  strip_header(["#490 restriction C0: volume=785.39"]) ==
                  ["#490 restriction C0: volume=785.39"]))

    # 5. A measured VALUE difference is NOT normalised away. This is the case that matters: every
    #    normalisation rule is a way for a real difference to pass, so each one is bounded.
    cases.append(("a differing measurement is still a difference",
                  normalise("area=272.868") != normalise("area=272.869")))
    cases.append(("a differing exponent is still a difference",
                  normalise("d=1.12e-07") != normalise("d=1.12e-06")))

    # 6. A missing probe or transcript is MISSING rather than MATCH. A directory with neither would
    #    otherwise compare empty to empty and pass.
    with tempfile.TemporaryDirectory() as d:
        empty = os.path.join(d, "766-empty")
        os.makedirs(empty)
        r = check_pair(pairs_in(empty)[0], os.path.join(d, "no-asset"), 5)
        cases.append(("a directory with no probe is MISSING", r["status"] == "MISSING"))
        write_text(os.path.join(empty, "probe.mm"), "int main(){return 0;}\n")
        r = check_pair(pairs_in(empty)[0], os.path.join(d, "no-asset"), 5)
        cases.append(("a probe with no transcript is MISSING", r["status"] == "MISSING"))

    # 7 and 8. The real compile line, against a stand-in asset: an empty `libOCCT-macos.a` and an
    #   empty `Headers`. A probe that needs no OCCT symbol links against it, so the whole
    #   compile-run-diff path is exercised here with no 1.3 GB xcframework. A probe that reproduces
    #   its transcript is MATCH, one that prints something else is DIFF, and one that does not build
    #   is COMPILE-FAIL. Without the last of those the detector would report clean for a probe that
    #   nothing ever built.
    with tempfile.TemporaryDirectory() as d:
        asset = os.path.join(d, "OCCT.xcframework")
        os.makedirs(os.path.join(asset, SLICE, "Headers"))
        # `ar` refuses to write an archive with no members, so the stand-in holds one dummy object.
        dummy_c = os.path.join(d, "dummy.c")
        dummy_o = os.path.join(d, "dummy.o")
        write_text(dummy_c, "int occt_probe_self_test_dummy(void) { return 0; }\n")
        subprocess.run(["clang", "-c", dummy_c, "-o", dummy_o], capture_output=True)
        subprocess.run(["ar", "rcs", os.path.join(asset, SLICE, "lib" + LIB + ".a"), dummy_o],
                       capture_output=True)
        for name, body, want in (
            ("766-ok", 'printf("area=6.0\\n");', "area=6.0\n"),
            ("766-bad", 'printf("area=7.0\\n");', "area=6.0\n"),
            ("766-broken", "this is not c++", "nothing\n"),
            ("766-extra", 'printf("area=6.0\\n");', "area=6.0\nand a line nothing printed\n"),
            ("766-cwd", 'FILE*f=fopen("inputs/x.txt","r");printf("%s\\n",f?"found":"missing");',
             "found\n"),
        ):
            p = os.path.join(d, name)
            os.makedirs(p)
            src = ("#include <stdio.h>\nint main(){" + body + "return 0;}\n"
                   if name != "766-broken" else body + "\n")
            write_text(os.path.join(p, "probe.mm"), src)
            write_text(os.path.join(p, "transcript.txt"), want)
        os.makedirs(os.path.join(d, "766-cwd", "inputs"))
        write_text(os.path.join(d, "766-cwd", "inputs", "x.txt"), "fixture\n")
        ok = check_pair(pairs_in(os.path.join(d, "766-ok"))[0], asset, 60)
        bad = check_pair(pairs_in(os.path.join(d, "766-bad"))[0], asset, 60)
        broken = check_pair(pairs_in(os.path.join(d, "766-broken"))[0], asset, 60)
        extra = check_pair(pairs_in(os.path.join(d, "766-extra"))[0], asset, 60)
        cwd = check_pair(pairs_in(os.path.join(d, "766-cwd"))[0], asset, 60)
        cases.append(("a probe reproducing its transcript is MATCH", ok["status"] == "MATCH"))
        cases.append(("a probe printing a different value is DIFF-VALUES",
                      bad["status"] == "DIFF-VALUES"))
        cases.append(("an uncompilable probe is COMPILE-FAIL",
                      broken["status"] == "COMPILE-FAIL"))
        cases.append(("a transcript claiming more than the rerun printed is TRANSCRIPT-EXTRA",
                      extra["status"] == "TRANSCRIPT-EXTRA"))
        # The probe runs in its OWN directory, so a fixture read by a relative path resolves.
        # Running it in a scratch directory turned a missing fixture into `faces=0 edges=0`, which
        # reads as a kernel divergence rather than as a harness bug.
        cases.append(("a probe reads its fixture by a relative path", cwd["status"] == "MATCH"))

        # 8b. #2934, THE SHAPE THAT WAS BEING SKIPPED, end to end against the stand-in asset. A
        #     directory holding a second, corrected probe beside the first had its second pair
        #     compiled by nothing: `check_one` opened `probe.mm` and `transcript.txt` by name, so
        #     `probe-evidence-fix.mm` was not MISSING and not a DIFF, it was absent from the run,
        #     while the parity records whose `source` field named `transcript-evidence-fix.txt`
        #     read as verified. The case that proves it is a FAILING second pair behind a passing
        #     first: under the old code the directory reported one MATCH and exit 0.
        two = os.path.join(d, "766-two-pairs")
        os.makedirs(two)
        write_text(os.path.join(two, "probe.mm"),
                   '#include <stdio.h>\nint main(){printf("area=6.0\\n");return 0;}\n')
        write_text(os.path.join(two, "transcript.txt"), "area=6.0\n")
        write_text(os.path.join(two, "probe-evidence-fix.mm"),
                   '#include <stdio.h>\nint main(){printf("area=7.0\\n");return 0;}\n')
        write_text(os.path.join(two, "transcript-evidence-fix.txt"), "area=6.0\n")
        verdicts = {r["name"]: r["status"]
                    for r in (check_pair(q, asset, 60) for q in pairs_in(two))}
        cases.append(("a second probe beside the first is its own pair, not invisible",
                      len(verdicts) == 2))
        cases.append(("the corrected probe's own transcript is the one it is diffed against",
                      verdicts.get("766-two-pairs/probe-evidence-fix.mm") == "DIFF-VALUES"))
        cases.append(("and a passing first pair does not cover for it",
                      verdicts.get("766-two-pairs/probe.mm") == "MATCH"))

        # 8c. The older word order, which the issue's own suggested sweep (`probe-*.mm`) misses:
        #     `766-bridge-exception-diagnostics` spells its second pair `evidence-fix-probe.mm` /
        #     `evidence-fix-transcript.txt`. Pairing by token substitution rather than by prefix is
        #     what reaches both spellings with one rule.
        rev = os.path.join(d, "766-reversed")
        os.makedirs(rev)
        write_text(os.path.join(rev, "probe.mm"),
                   '#include <stdio.h>\nint main(){printf("a\\n");return 0;}\n')
        write_text(os.path.join(rev, "transcript.txt"), "a\n")
        write_text(os.path.join(rev, "evidence-fix-probe.mm"),
                   '#include <stdio.h>\nint main(){printf("b\\n");return 0;}\n')
        write_text(os.path.join(rev, "evidence-fix-transcript.txt"), "b\n")
        verdicts = {r["name"]: r["status"]
                    for r in (check_pair(q, asset, 60) for q in pairs_in(rev))}
        cases.append(("the older `evidence-fix-probe.mm` word order is paired too",
                      verdicts.get("766-reversed/evidence-fix-probe.mm") == "MATCH"))

        # 8d. The declaration is per PAIR. A directory-wide `reproduce.json` would let the first
        #     pair's `status: not-reproducible` excuse the second from ever being compiled, which
        #     is #2934 with the sign flipped: `766-thread-193-222` holds exactly that declaration
        #     and exactly that second pair.
        decl_dir = os.path.join(d, "766-declared")
        os.makedirs(decl_dir)
        write_text(os.path.join(decl_dir, "probe.mm"),
                   '#include <stdio.h>\nint main(){printf("a\\n");return 0;}\n')
        write_text(os.path.join(decl_dir, "transcript.txt"), "not this\n")
        write_text(os.path.join(decl_dir, DECL_FILE), json.dumps(
            {"status": {"value": "not-reproducible", "reason": "two programs, several runs"}}))
        write_text(os.path.join(decl_dir, "probe-evidence-fix.mm"),
                   '#include <stdio.h>\nint main(){printf("area=7.0\\n");return 0;}\n')
        write_text(os.path.join(decl_dir, "transcript-evidence-fix.txt"), "area=6.0\n")
        verdicts = {r["name"]: r["status"]
                    for r in (check_pair(q, asset, 60) for q in pairs_in(decl_dir))}
        cases.append(("reproduce.json declares the pair it is named for",
                      verdicts.get("766-declared/probe.mm") == "NOT-REPRODUCIBLE"))
        cases.append(("and does not excuse the second pair from being compiled",
                      verdicts.get("766-declared/probe-evidence-fix.mm") == "DIFF-VALUES"))
        write_text(os.path.join(decl_dir, "reproduce-evidence-fix.json"), json.dumps(
            {"volatile": [{"pattern": r"^area=[0-9.]+$", "reason": "a per-pair allowance"}]}))
        verdicts = {r["name"]: r["status"]
                    for r in (check_pair(q, asset, 60) for q in pairs_in(decl_dir))}
        cases.append(("a second pair declares in reproduce-evidence-fix.json",
                      verdicts.get("766-declared/probe-evidence-fix.mm") == "MATCH-DECLARED"))

    # 8e. Pairing by name, without compiling anything. `retoken` replaces a whole token, so it must
    #     not fire inside a longer word, and both orphan directions must survive discovery as
    #     pairs: a transcript nothing produced and a probe nothing captured are each a MISSING, and
    #     each was invisible while the unit was a directory.
    cases.append(("probe.mm pairs with transcript.txt",
                  pair_names("probe")[0] == "transcript.txt"))
    cases.append(("probe-evidence-fix.mm pairs with transcript-evidence-fix.txt",
                  pair_names("probe-evidence-fix")[0] == "transcript-evidence-fix.txt"))
    cases.append(("evidence-fix-probe.mm pairs with evidence-fix-transcript.txt",
                  pair_names("evidence-fix-probe")[0] == "evidence-fix-transcript.txt"))
    cases.append(("the declaration and argv files are derived the same way",
                  pair_names("probe-evidence-fix")[1:] ==
                  ("reproduce-evidence-fix.json", "argv-evidence-fix.txt")))
    cases.append(("`probe` is not matched inside a longer word",
                  retoken("subprobe", "probe", "transcript") is None))
    # A probe named for what it probes rather than with a `probe` token: `766-foundation-units-msg-lib`
    # holds `race.mm` beside `race-transcript.txt`, which arrived six directories after the pair
    # rule did. Falling back to a suffix rather than giving up is what keeps it one pair instead of
    # two MISSINGs that are each other's answer.
    cases.append(("a .mm with no `probe` token pairs by suffix instead",
                  pair_names("race") == ("race-transcript.txt", "race-reproduce.json",
                                         "race-argv.txt")))
    with tempfile.TemporaryDirectory() as d:
        orphan = os.path.join(d, "766-orphan")
        os.makedirs(orphan)
        write_text(os.path.join(orphan, "transcript-evidence-fix.txt"), "a\n")
        write_text(os.path.join(orphan, "race.mm"),
                   '#include <stdio.h>\nint main(){printf("a\\n");return 0;}\n')
        write_text(os.path.join(orphan, "race-transcript.txt"), "a\n")
        write_text(os.path.join(orphan, "bridge-observed.txt"), "swift-side output\n")
        found = {pair_label(q) for q in pairs_in(orphan)}
        cases.append(("a transcript with no probe beside it is a pair, and MISSING",
                      "766-orphan/transcript-evidence-fix.txt" in found and
                      check_pair([q for q in pairs_in(orphan)
                                  if q["transcript"] == "transcript-evidence-fix.txt"][0],
                                 os.path.join(d, "no-asset"), 5)["status"] == "MISSING"))
        cases.append(("`race.mm` and `race-transcript.txt` are ONE pair, not two orphans",
                      "766-orphan/race.mm" in found and
                      [q for q in pairs_in(orphan)
                       if q["probe"] == "race.mm"][0]["transcript"] == "race-transcript.txt" and
                      "766-orphan/race-transcript.txt" not in found))
        cases.append(("a sibling capture that is neither probe nor transcript is left alone",
                      not any(q["transcript"] == "bridge-observed.txt" for q in pairs_in(orphan))))
    # The reverse map has to be the inverse of `pair_names`, not just the token rule read
    # backwards. Reverse-mapping `race-transcript` with the token rule alone gives `race-probe`,
    # which is a spelling this tree does not use, so an orphan left behind by a deleted `race.mm`
    # was reported against a filename that never existed.
    cases.append(("an orphan transcript names the SUFFIX spelling, not just the token one",
                  probe_names_for("race-transcript") == ["race-probe", "race"]))
    cases.append(("an orphan transcript in the token spelling names the token probe",
                  probe_names_for("transcript-evidence-fix") == ["probe-evidence-fix"]))
    cases.append(("`probe-transcript` is not a suffix preimage of `probe`",
                  "probe" not in probe_names_for("probe-transcript")))
    cases.append(("a .txt that is no transcript at all maps to no probe",
                  probe_names_for("bridge-observed") == []))
    with tempfile.TemporaryDirectory() as d:
        gone = os.path.join(d, "766-gone")
        os.makedirs(gone)
        write_text(os.path.join(gone, "race-transcript.txt"), "a\n")
        q = pairs_in(gone)[0]
        cases.append(("the orphan report names race.mm, the spelling the pair rule derives",
                      "race.mm" in q["why"]))
        cases.append(("and it is still MISSING, with its declaration name unchanged",
                      q["decl"] == "race-reproduce.json" and
                      check_pair(q, os.path.join(d, "no-asset"), 5)["status"] == "MISSING"))

    # 9. The blank-line rule. It is the only normalisation that drops a line, so it needs both
    #    halves: a blank line is erased, and a line with content is not.
    cases.append(("a blank line is not a difference",
                  normalise("a\n\n\nb") == normalise("a\nb")))
    cases.append(("an ANSI-only line goes with it",
                  normalise("a\n\x1b[32;1m\nb") == normalise("a\nb")))
    cases.append(("a line with content survives the blank-line rule",
                  normalise("a\n0\nb") != normalise("a\nb")))

    # 10. reproduce.json validation. A typo in a suppression file is indistinguishable from a
    #     suppression that works, so each of these is an error rather than a silent no-op.
    with tempfile.TemporaryDirectory() as d:
        def decl_errors(obj):
            p = os.path.join(d, "probe-dir")
            shutil.rmtree(p, ignore_errors=True)
            os.makedirs(p)
            write_text(os.path.join(p, DECL_FILE),
                       obj if isinstance(obj, str) else json.dumps(obj))
            return load_declaration(p)[1]

        cases.append(("an unknown reproduce.json key is an error",
                      any("unknown key" in e for e in decl_errors({"cwdd": {"value": "probe",
                                                                            "reason": "x"}}))))
        cases.append(("a volatile entry with no reason is an error",
                      bool(decl_errors({"volatile": [{"pattern": "x"}]}))))
        cases.append(("a volatile pattern that does not compile is an error",
                      any("does not compile" in e
                          for e in decl_errors({"volatile": [{"pattern": "(", "reason": "x"}]}))))
        cases.append(("an unparseable reproduce.json is an error",
                      bool(decl_errors("{not json"))))
        cases.append(("a cwd other than repo-root or probe is an error",
                      bool(decl_errors({"cwd": {"value": "/etc", "reason": "x"}}))))
        cases.append(("a valid declaration has no errors",
                      decl_errors({"cwd": {"value": "repo-root", "reason": "fixture path"}}) == []))

        # 10b. The shape of each single-entry key, which the validator used to accept either way
        #      round while its consumer read exactly one (PR #2822's CRITICAL). The three `value`
        #      keys reject a `pattern`, and each rejection is a defect the old validator waved
        #      through: a `pattern`-only `argv` raised KeyError at `decl["argv"]["value"]`, a
        #      `pattern`-only `cwd` read as None and ran the probe in the WRONG DIRECTORY with no
        #      word about it, and a `pattern`-only `status` read as None and so as reproducible,
        #      which compares a transcript that is not one capture of one run.
        cases.append(("a pattern-only cwd is an error, not a silent run in the probe directory",
                      any("cwd needs a value" in e
                          for e in decl_errors({"cwd": {"pattern": "repo-root", "reason": "x"}}))))
        cases.append(("a pattern-only argv is an error, not a KeyError at run time",
                      any("argv needs a value" in e
                          for e in decl_errors({"argv": {"pattern": "inputs", "reason": "x"}}))))
        cases.append(("a pattern-only status is an error, not a silently reproducible transcript",
                      any("status needs a value" in e
                          for e in decl_errors({"status": {"pattern": "not-reproducible",
                                                           "reason": "x"}}))))
        #      ...and the two regex keys reject a `value`, which was being compiled as a regex.
        cases.append(("a value-only rerun_keep is an error, because it is compiled as a regex",
                      any("rerun_keep needs a pattern" in e
                          for e in decl_errors({"rerun_keep": {"value": "^[0-9]+ ",
                                                               "reason": "x"}}))))
        cases.append(("a value-only transcript_tail_from is an error for the same reason",
                      any("transcript_tail_from needs a pattern" in e
                          for e in decl_errors({"transcript_tail_from": {"value": "== Part B",
                                                                         "reason": "x"}}))))
        cases.append(("a rerun_keep pattern that does not compile is an error, not a crash",
                      any("does not compile" in e
                          for e in decl_errors({"rerun_keep": {"pattern": "(", "reason": "x"}}))))
        cases.append(("a transcript_tail_from pattern that does not compile is an error too",
                      any("does not compile" in e
                          for e in decl_errors({"transcript_tail_from": {"pattern": "(",
                                                                         "reason": "x"}}))))
        #      `argv`'s value is iterated, so a string would reach the probe one character at a time.
        cases.append(("an argv value that is a bare string is an error",
                      any("must be a list" in e
                          for e in decl_errors({"argv": {"value": "inputs", "reason": "x"}}))))
        cases.append(("an argv element that is not a string is an error",
                      any("must be a string" in e
                          for e in decl_errors({"argv": {"value": [1.5], "reason": "x"}}))))
        #      A key written as a bare literal rather than an object is an error and not an
        #      AttributeError: the old `decl.get("cwd", {}).get("value")` ran on whatever was there.
        cases.append(("a cwd that is not an object is an error rather than a crash",
                      bool(decl_errors({"cwd": "repo-root"}))))
        cases.append(("a valid argv and rerun_keep declaration has no errors",
                      decl_errors({"argv": {"value": ["inputs"], "reason": "the capture's argv"},
                                   "rerun_keep": {"pattern": "^[0-9]{3,4} ",
                                                  "reason": "the capture's grep"}}) == []))
        #      `tolerance` (#2965). The cap is the key's whole justification, so a declaration
        #      above it is refused here rather than accepted and then relied on.
        cases.append(("a valid tolerance declaration has no errors",
                      decl_errors({"tolerance": [{"pattern": "^v=", "relative": 1e-14,
                                                  "reason": "a last-place drift"}]}) == []))
        cases.append(("a tolerance with no relative is an error",
                      bool(decl_errors({"tolerance": [{"pattern": "^v=", "reason": "x"}]}))))
        cases.append(("a tolerance with no reason is an error",
                      bool(decl_errors({"tolerance": [{"pattern": "^v=", "relative": 1e-14}]}))))
        cases.append(("a tolerance above the cap is an error naming the cap",
                      any("outside (0, 1e-12]" in e
                          for e in decl_errors({"tolerance": [{"pattern": "^v=",
                                                               "relative": 1e-6,
                                                               "reason": "x"}]}))))
        cases.append(("a tolerance of zero or less is an error",
                      bool(decl_errors({"tolerance": [{"pattern": "^v=", "relative": 0,
                                                       "reason": "x"}]}))
                      and bool(decl_errors({"tolerance": [{"pattern": "^v=", "relative": -1e-14,
                                                           "reason": "x"}]}))))
        #      `true` is an `int` in Python and would read as a relative of 1.0, which frees every
        #      digit of every number on the line: the one value this key must never take.
        cases.append(("a boolean relative is an error rather than a tolerance of 1.0",
                      bool(decl_errors({"tolerance": [{"pattern": "^v=", "relative": True,
                                                       "reason": "x"}]}))))
        cases.append(("a tolerance that is not a list is an error",
                      bool(decl_errors({"tolerance": {"pattern": "^v=", "relative": 1e-14,
                                                      "reason": "x"}}))))
        cases.append(("a tolerance pattern that does not compile is an error",
                      any("does not compile" in e
                          for e in decl_errors({"tolerance": [{"pattern": "(", "relative": 1e-14,
                                                               "reason": "x"}]}))))

    # 11. Each allowance, applied to lines, with the case that must still fail beside it. Every
    #     entry here is a way for a real difference to pass, which is why each has a negative twin.
    vol = {"volatile": [{"pattern": r"^t=[0-9.]+ s$", "reason": "elapsed time"}]}
    w, g, cov, un = apply_declaration(["a", "t=0.06 s", "b"], ["a", "t=0.05 s", "b"], vol)
    cases.append(("a declared-volatile line's digits may differ", w == g and cov and not un))
    w, g, cov, un = apply_declaration(["a", "t=0.06 s", "b"], ["a", "t=none", "b"], vol)
    cases.append(("a volatile line that stops matching its shape is still a difference", w != g))
    w, g, cov, un = apply_declaration(["a", "t=0.06 s", "b"], ["a", "b"], vol)
    cases.append(("a volatile line that vanishes is still a difference",
                  w != g and any("not applied" in u for u in un)))
    w, g, cov, un = apply_declaration(["a", "x=1", "b"], ["a", "x=2", "b"], vol)
    cases.append(("a volatile pattern does not cover a line it does not match", w != g))
    w, g, cov, un = apply_declaration(["a", "b"], ["a", "b"], vol)
    cases.append(("a volatile pattern that matches nothing is unused", bool(un)))
    w, g, cov, un = apply_declaration(["a", "t=0.06 s"], ["a", "t=0.06 s"], vol)
    cases.append(("a volatile line that agrees on this run is still a used allowance",
                  w == g and cov and not un))
    # Two patterns over one line: both are credited. Stopping at the first match reported the second
    # as "matched 1 transcript line(s), 0 of them differing", which reads as an allowance covering a
    # line that never differs and is the shape a reader deletes (PR #2822).
    vol2 = {"volatile": [{"pattern": r"^t=[0-9.]+ s$", "reason": "elapsed time"},
                         {"pattern": r"^t=", "reason": "the same line, a looser shape"}]}
    w, g, cov, un = apply_declaration(["t=0.06 s"], ["t=0.05 s"], vol2)
    cases.append(("two volatile patterns covering one differing line are both credited",
                  w == g and not un and sum("1 of them differing" in c for c in cov) == 2))

    # `tolerance` (#2965). Every case here has its negative twin, and the negatives are the point:
    # this is the one allowance that reads a measurement rather than removing it, so what it must
    # not do matters more than what it does.
    tol = {"tolerance": [{"pattern": r"^volume=[-0-9.]+$", "relative": 1e-14,
                          "reason": "a shelling volume's last place"}]}
    w, g, cov, un = apply_declaration(["volume=1698.4365698478475"],
                                      ["volume=1698.4365698478471"], tol)
    cases.append(("a declared-tolerance line may differ in its last place",
                  w == g and cov and not un))
    w, g, cov, un = apply_declaration(["volume=1698.4365698478475"],
                                      ["volume=1698.4365698478475"], tol)
    cases.append(("a tolerance line that agrees on this run is still a used allowance",
                  w == g and cov and not un))
    # The whole bound. 1698.4365 -> 1698.4366 is 6e-8 relative, which is still a tiny number and
    # is sixty thousand times the declared tolerance, so it must be reported.
    w, g, cov, un = apply_declaration(["volume=1698.4365698478475"],
                                      ["volume=1698.4366698478475"], tol)
    cases.append(("a difference larger than the declared tolerance is still a difference",
                  w != g and any("MORE than the declared tolerance" in c for c in cov)))
    # Non-numeric text is never free, which is what separates this key from `volatile`.
    w, g, cov, un = apply_declaration(["done=1 valid=1 volume=10.0"],
                                      ["done=1 valid=0 volume=10.0"],
                                      {"tolerance": [{"pattern": r"^done=", "relative": 1e-12,
                                                      "reason": "x"}]})
    cases.append(("a tolerance does not free a flag that changed, however close the numbers",
                  w != g))
    # The same rule where the NUMBERS are identical and only the words moved: a verdict that went
    # from `accepted` to `rejected` beside an unchanged volume is the whole finding, and dropping
    # the non-numeric comparison is the one edit that would let it through silently.
    w, g, cov, un = apply_declaration(["accepted volume=10.0"], ["rejected volume=10.0"],
                                      {"tolerance": [{"pattern": r"volume=[-0-9.]+",
                                                      "relative": 1e-12, "reason": "x"}]})
    cases.append(("a tolerance does not free a word that changed beside an unchanged number",
                  w != g))
    w, g, cov, un = apply_declaration(["volume=10.0 faces=6"], ["volume=10.0 faces=5"],
                                      {"tolerance": [{"pattern": r"^volume=", "relative": 1e-12,
                                                      "reason": "x"}]})
    cases.append(("a tolerance does not free an integer count beside the value it covers",
                  w != g))
    w, g, cov, un = apply_declaration(["volume=1.0"], ["volume=-1.0"],
                                      {"tolerance": [{"pattern": r"^volume=", "relative": 1e-12,
                                                      "reason": "x"}]})
    cases.append(("a tolerance does not free a sign change", w != g))
    w, g, cov, un = apply_declaration(["volume=0"], ["volume=0.0"],
                                      {"tolerance": [{"pattern": r"^volume=", "relative": 1e-12,
                                                      "reason": "x"}]})
    cases.append(("zero spelled two ways is agreement and never a division", w == g))
    w, g, cov, un = apply_declaration(["volume=0"], ["volume=1e-300"],
                                      {"tolerance": [{"pattern": r"^volume=", "relative": 1e-12,
                                                      "reason": "x"}]})
    cases.append(("a value that was zero and is not is a difference, not a small one", w != g))
    w, g, cov, un = apply_declaration(["a"], ["a"], tol)
    cases.append(("a tolerance pattern that matches nothing is unused", bool(un)))
    w, g, cov, un = apply_declaration(["volume=1.0", "x"], ["volume=1.0"], tol)
    cases.append(("a tolerance line that vanishes is still a difference",
                  w != g and any("not applied" in u for u in un)))
    # The report has to print the drift it saw, every run, or the allowance is the silence the
    # whole file exists to avoid: a value creeping toward the cap would otherwise be invisible
    # until the day it crossed it.
    w, g, cov, un = apply_declaration(["volume=1698.4365698478475"],
                                      ["volume=1698.4365698478471"], tol)
    cases.append(("a tolerance run prints the worst relative difference it measured",
                  any("worst relative difference" in c and "e-16" in c for c in cov)))
    cases.append(("numeric_match reads the numbers and not the shape",
                  numeric_match("v=1.0", "v=1.0000000000001", 1e-12)[0] is True
                  and numeric_match("v=1.0", "v=1.1", 1e-12)[0] is False
                  and numeric_match("v=1.0", "w=1.0", 1e-12) == (False, None)))

    tonly = {"transcript_only": [{"pattern": r"^\(process terminated", "reason": "author's note"}]}
    w, g, cov, un = apply_declaration(["a", "(process terminated: SIGSEGV)"], ["a"], tonly)
    cases.append(("a declared author note is dropped from the transcript side",
                  w == g == ["a"] and cov and not un))
    w, g, cov, un = apply_declaration(["a"], ["a"], tonly)
    cases.append(("a transcript_only pattern that matches nothing is unused", bool(un)))

    tail = {"transcript_tail_from": {"pattern": r"^== Part B: ", "reason": "inputs never committed"}}
    w, g, cov, un = apply_declaration(["a", "b", "== Part B: x", "c", "d"], ["a", "b"], tail)
    cases.append(("a declared transcript tail is dropped from the marker on",
                  w == g == ["a", "b"] and cov and not un))
    w, g, cov, un = apply_declaration(["a", "b"], ["a", "b"], tail)
    cases.append(("a transcript_tail_from marker that is absent is unused", bool(un)))
    w, g, cov, un = apply_declaration(["a", "b", "== Part B: x"], ["a", "z"], tail)
    cases.append(("dropping the tail does not hide a difference before the marker", w != g))

    keep = {"rerun_keep": {"pattern": r"^[0-9]{3,4} ", "reason": "the capture's grep"}}
    w, g, cov, un = apply_declaration(["298 x"], ["298 x", "Mesh /tmp/a.obj"], keep)
    cases.append(("a declared capture filter drops the lines it filtered",
                  w == g == ["298 x"] and cov and not un))
    w, g, cov, un = apply_declaration(["298 x"], ["298 x"], keep)
    cases.append(("a rerun_keep that drops nothing is unused", bool(un)))

    drop = {"rerun_drop": [{"pattern": r"^nut: BREP read failed$", "reason": "input never kept"}]}
    w, g, cov, un = apply_declaration(["a"], ["a", "nut: BREP read failed"], drop)
    cases.append(("a declared rerun-only line is dropped", w == g == ["a"] and cov and not un))
    w, g, cov, un = apply_declaration(["a"], ["a"], drop)
    cases.append(("a rerun_drop that matches nothing is unused", bool(un)))

    # 12. The whole path through check_one, against the stand-in asset again: an allowance that
    #     covers a real difference gives MATCH-DECLARED, one that covers nothing gives DECL-UNUSED,
    #     `argv` reaches the program, `cwd` moves the working directory, and a declared
    #     not-reproducible transcript is neither a pass nor a failure.
    with tempfile.TemporaryDirectory() as d:
        asset = os.path.join(d, "OCCT.xcframework")
        os.makedirs(os.path.join(asset, SLICE, "Headers"))
        dummy_c = os.path.join(d, "dummy.c")
        dummy_o = os.path.join(d, "dummy.o")
        write_text(dummy_c, "int occt_probe_self_test_dummy(void) { return 0; }\n")
        subprocess.run(["clang", "-c", dummy_c, "-o", dummy_o], capture_output=True)
        subprocess.run(["ar", "rcs", os.path.join(asset, SLICE, "lib" + LIB + ".a"), dummy_o],
                       capture_output=True)
        fake_root = os.path.join(d, "fake-repo")
        os.makedirs(os.path.join(fake_root, "Tests"))
        write_text(os.path.join(fake_root, "Tests", "fixture.txt"), "root fixture\n")

        def mk(name, body, want, decl=None):
            p = os.path.join(d, name)
            os.makedirs(p, exist_ok=True)
            write_text(os.path.join(p, "probe.mm"),
                       "#include <stdio.h>\n#include <stdlib.h>\nint main(int argc, char** argv){"
                       + body + "return 0;}\n")
            write_text(os.path.join(p, "transcript.txt"), want)
            if decl is not None:
                write_text(os.path.join(p, DECL_FILE), json.dumps(decl))
            return p

        # `cwd`: the fixture is at Tests/fixture.txt, relative to the repo root, not the probe dir.
        root_body = ('FILE*f=fopen("Tests/fixture.txt","r");'
                     'printf("fixture=%s\\n", f?"found":"missing");')
        p = mk("766-root", root_body, "fixture=found\n",
               {"cwd": {"value": "repo-root", "reason": "the fixture path is repo-root relative"}})
        r = check_pair(pairs_in(p)[0], asset, 60, repo_root=fake_root)
        cases.append(("cwd repo-root finds a repo-root-relative fixture",
                      r["status"] == "MATCH-DECLARED"))
        cases.append(("and the cwd reason is reported rather than left blank",
                      "repo-root relative" in r["detail"]))
        p = mk("766-root-undeclared", root_body, "fixture=found\n")
        r = check_pair(pairs_in(p)[0], asset, 60, repo_root=fake_root)
        cases.append(("without the cwd declaration the same probe fails",
                      r["status"] == "DIFF-VALUES"))

        # `argv`: the value reaches the program.
        p = mk("766-argv", 'printf("mode=%s\\n", argc>1?argv[1]:"none");', "mode=prim\n",
               {"argv": {"value": ["prim"], "reason": "the capture passed the mode"}})
        r = check_pair(pairs_in(p)[0], asset, 60)
        cases.append(("argv reaches the probe", r["status"] == "MATCH-DECLARED"))

        # `volatile` end to end, and the DECL-UNUSED twin.
        p = mk("766-vol", 'printf("free=%d\\n", 1234);', "free=9999\n",
               {"volatile": [{"pattern": r"^free=[0-9]+$", "reason": "free disk space"}]})
        r = check_pair(pairs_in(p)[0], asset, 60)
        cases.append(("a declared-volatile probe is MATCH-DECLARED",
                      r["status"] == "MATCH-DECLARED"))
        p = mk("766-vol-stale", 'printf("free=1234\\n");', "free=1234\n",
               {"volatile": [{"pattern": r"^used=[0-9]+$", "reason": "a pattern nothing matches"}]})
        r = check_pair(pairs_in(p)[0], asset, 60)
        cases.append(("an allowance that covers nothing is DECL-UNUSED",
                      r["status"] == "DECL-UNUSED"))

        # A declared allowance must not hide a difference on an undeclared line.
        p = mk("766-vol-plus-real", 'printf("free=1\\narea=7.0\\n");', "free=9\narea=6.0\n",
               {"volatile": [{"pattern": r"^free=[0-9]+$", "reason": "free disk space"}]})
        r = check_pair(pairs_in(p)[0], asset, 60)
        cases.append(("a volatile allowance does not hide a real divergence beside it",
                      r["status"] == "DIFF-VALUES"))

        # `tolerance` end to end (#2965), with the same two twins: it must cover a last-place
        # drift, and it must cover nothing else.
        p = mk("766-tol", 'printf("volume=%.17g\\n", 1698.4365698478471);',
               "volume=1698.4365698478475\n",
               {"tolerance": [{"pattern": r"^volume=[-0-9.]+$", "relative": 1e-14,
                               "reason": "a shelling volume's last place"}]})
        r = check_pair(pairs_in(p)[0], asset, 60)
        cases.append(("a declared-tolerance probe is MATCH-DECLARED",
                      r["status"] == "MATCH-DECLARED"))
        cases.append(("and the run reports the drift it measured rather than only the reason",
                      "worst relative difference" in r["detail"]))
        p = mk("766-tol-real", 'printf("volume=%.17g\\n", 1698.44);',
               "volume=1698.4365698478475\n",
               {"tolerance": [{"pattern": r"^volume=[-0-9.]+$", "relative": 1e-14,
                               "reason": "a shelling volume's last place"}]})
        r = check_pair(pairs_in(p)[0], asset, 60)
        cases.append(("a tolerance allowance does not hide a real divergence on its own line",
                      r["status"] == "DIFF-VALUES"))
        p = mk("766-tol-invalid", 'printf("volume=1.0\\n");', "volume=1.0\n",
               {"tolerance": [{"pattern": r"^volume=", "relative": 0.01, "reason": "too wide"}]})
        r = check_pair(pairs_in(p)[0], asset, 60)
        cases.append(("a tolerance above the cap is DECL-INVALID before anything is compiled",
                      r["status"] == "DECL-INVALID"))

        # `status: not-reproducible` short-circuits before any compile, and is not a pass.
        p = mk("766-nr", 'printf("anything\\n");', "something else\n",
               {"status": {"value": "not-reproducible",
                           "reason": "the transcript interleaves two programs over several runs"}})
        r = check_pair(pairs_in(p)[0], asset, 60)
        cases.append(("a declared not-reproducible transcript is NOT-REPRODUCIBLE",
                      r["status"] == "NOT-REPRODUCIBLE"))
        cases.append(("and its reason is what gets reported",
                      "interleaves two programs" in r["detail"]))

        # An invalid declaration fails rather than being ignored.
        p = mk("766-badjson", 'printf("a\\n");', "a\n")
        write_text(os.path.join(p, DECL_FILE), "{oops")
        r = check_pair(pairs_in(p)[0], asset, 60)
        cases.append(("an unreadable reproduce.json is DECL-INVALID",
                      r["status"] == "DECL-INVALID"))

    # 12b. The ACKNOWLEDGED table: a transcript that records the unpatched kernel on purpose is
    #      reported with its reason and is not a failure, a row whose probe now MATCHES is a
    #      failure, and a probe that differs without a row, or beyond what its row covers, or on an
    #      asset no row is keyed to, fails exactly as it did before the table existed. Each is run
    #      through `run()` itself against the stand-in asset, because the exit code is the thing a
    #      reader acts on and a unit test of the helper would pass over a `run()` that ignored it.
    global ACKNOWLEDGED
    saved_table = ACKNOWLEDGED
    with tempfile.TemporaryDirectory() as d:
        asset = os.path.join(d, "OCCT.xcframework")
        os.makedirs(os.path.join(asset, SLICE, "Headers"))
        dummy_c = os.path.join(d, "dummy.c")
        dummy_o = os.path.join(d, "dummy.o")
        write_text(dummy_c, "int occt_probe_self_test_dummy(void) { return 0; }\n")
        subprocess.run(["clang", "-c", dummy_c, "-o", dummy_o], capture_output=True)
        subprocess.run(["ar", "rcs", os.path.join(asset, SLICE, "lib" + LIB + ".a"), dummy_o],
                       capture_output=True)
        stand_in_key = identity_helper.identify(ROOT, asset, SLICE).key
        tree = os.path.join(d, "repro")
        for name, body, want in (
            ("766-ack", 'printf("x=2\\n");', "x=1\n"),
            ("766-same", 'printf("x=1\\n");', "x=1\n"),
            ("766-unack", 'printf("y=2\\n");', "y=1\n"),
            ("766-partial", 'printf("a=2\\nb=2\\n");', "a=1\nb=1\n"),
            ("766-nr", 'printf("z=2\\n");', "z=1\n"),
        ):
            os.makedirs(os.path.join(tree, name))
            write_text(os.path.join(tree, name, "probe.mm"),
                       "#include <stdio.h>\nint main(){" + body + "return 0;}\n")
            write_text(os.path.join(tree, name, "transcript.txt"), want)
        write_text(os.path.join(tree, "766-nr", DECL_FILE), json.dumps(
            {"status": {"value": "not-reproducible", "reason": "fixture"}}))

        def row(covers, by=("environment",)):
            return {"explained_by": by, "covers": covers, "reason": "the fixture says so"}

        def ack_run(rows, dirs, key=None):
            """(exit code, stdout, stderr) of `run()` over the fixture tree with `rows` as the table."""
            global ACKNOWLEDGED
            ACKNOWLEDGED = {((key or stand_in_key), label): r for label, r in rows.items()}
            ns = argparse.Namespace(asset=asset, require_pinned_asset=False, probes=tree,
                                    dirs=dirs, jobs=2, timeout=60, detail_lines=40,
                                    require_asset=False)
            out, err = io.StringIO(), io.StringIO()
            try:
                with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                    code = run(ns)
            finally:
                ACKNOWLEDGED = saved_table
            return code, out.getvalue(), err.getvalue()

        def tallied(out, status):
            """How many pairs the run's tally line gives `status`, as the number it printed."""
            m = re.search(rf"^  {status} +([0-9]+)$", out, re.MULTILINE)
            return int(m.group(1)) if m else 0

        x_row = {"766-ack/probe.mm": row((r"^x=[12]$",))}
        # The behaviour that matters most: an acknowledged difference is reported and does not fail.
        code, out, _ = ack_run(x_row, ["766-ack"])
        cases.append(("an acknowledged difference exits 0", code == 0))
        cases.append(("and is reported as ACKNOWLEDGED, not as DIFF-VALUES",
                      tallied(out, "ACKNOWLEDGED") == 1 and tallied(out, "DIFF-VALUES") == 0))
        cases.append(("and the row's reason and cause are printed on the run",
                      "the fixture says so" in out and "explained by environment" in out))

        # A row whose probe now MATCHES its transcript is stale, and stale is a failure.
        code, out, _ = ack_run({"766-same/probe.mm": row((r"^x=1$",))}, ["766-same"])
        cases.append(("an acknowledged probe that now matches is STALE-ACK and exits 1",
                      code == 1 and tallied(out, "STALE-ACK") == 1))
        code, out, _ = ack_run({"766-nr/probe.mm": row((r"^z=",))}, ["766-nr"])
        cases.append(("an acknowledged probe declared not-reproducible is STALE-ACK too",
                      code == 1 and tallied(out, "STALE-ACK") == 1))

        # A probe that differs and is not acknowledged still fails, alone and beside an
        # acknowledged one.
        code, out, _ = ack_run({}, ["766-unack"])
        cases.append(("a differing probe with no row exits 1 as DIFF-VALUES",
                      code == 1 and tallied(out, "DIFF-VALUES") == 1))
        code, out, _ = ack_run(x_row, ["766-ack", "766-unack"])
        cases.append(("an acknowledgement does not excuse the unacknowledged probe beside it",
                      code == 1 and tallied(out, "ACKNOWLEDGED") == 1
                      and tallied(out, "DIFF-VALUES") == 1))

        # An acknowledgement excuses what it covers and nothing else.
        code, out, _ = ack_run({"766-partial/probe.mm": row((r"^a=[12]$",))}, ["766-partial"])
        cases.append(("a row that covers only some of the changed lines still fails",
                      code == 1 and tallied(out, "DIFF-VALUES") == 1
                      and tallied(out, "ACKNOWLEDGED") == 0))
        cases.append(("and names the changed line it does not cover",
                      "outside what it covers" in out and "b=2" in out))
        code, out, _ = ack_run(x_row, ["766-ack"], key="sha256:0000000000000000")
        cases.append(("a row keyed to a different asset excuses nothing",
                      code == 1 and tallied(out, "DIFF-VALUES") == 1
                      and tallied(out, "ACKNOWLEDGED") == 0))

        # A mistyped row is refused rather than left to look as if it excuses something.
        code, out, err = ack_run({"766-nowhere/probe.mm": row((r"^x=",))}, ["766-ack"])
        cases.append(("a row naming no pair in the tree is refused before anything runs",
                      code == 1 and "no such probe/transcript pair" in err))

    # The same rules without compiling anything, so a break is attributable to one of them.
    differing = [{"name": "p/probe.mm", "status": "DIFF-VALUES", "detail": "d",
                  "changed": ["-a=1", "+a=2"]}]
    table = {("K", "p/probe.mm"): {"explained_by": ("environment",), "covers": (r"^a=",),
                                   "reason": "r"}}
    cases.append(("apply: a covered difference becomes ACKNOWLEDGED",
                  [r["status"] for r in apply_acknowledgements(differing, "K", table)]
                  == ["ACKNOWLEDGED"]))
    cases.append(("apply: the same difference on another asset key is untouched",
                  [r["status"] for r in apply_acknowledgements(differing, "other", table)]
                  == ["DIFF-VALUES"]))
    cases.append(("apply: MATCH-DECLARED with a row is STALE-ACK",
                  [r["status"] for r in apply_acknowledgements(
                      [{"name": "p/probe.mm", "status": "MATCH-DECLARED", "detail": ""}], "K",
                      table)] == ["STALE-ACK"]))
    cases.append(("apply: a probe that did not compile keeps its verdict",
                  [r["status"] for r in apply_acknowledgements(
                      [{"name": "p/probe.mm", "status": "COMPILE-FAIL", "detail": "x"}], "K",
                      table)] == ["COMPILE-FAIL"]))
    cases.append(("apply: an uncovered changed line keeps DIFF-VALUES",
                  [r["status"] for r in apply_acknowledgements(
                      [{**differing[0], "changed": ["-a=1", "+a=2", "+b=3"]}], "K", table)]
                  == ["DIFF-VALUES"]))
    cases.append(("a TRANSCRIPT-EXTRA is acknowledgeable only where the row covers its lines",
                  [r["status"] for r in apply_acknowledgements(
                      [{**differing[0], "status": "TRANSCRIPT-EXTRA", "changed": ["-a=1"]}], "K",
                      table)] == ["ACKNOWLEDGED"]))

    # The table is validated. A row has to be able to match something, name a real cause, and say
    # why.
    good = {("K", "p/probe.mm"): {"explained_by": ("0075",), "covers": (r"^a=",), "reason": "r"}}
    cases.append(("validate: a sound row passes",
                  validate_acknowledged(good, {"p/probe.mm"}) == []))
    cases.append(("validate: a label in no pair is an error",
                  bool(validate_acknowledged(good, {"q/probe.mm"}))))
    cases.append(("validate: a patch number that is not carried is an error",
                  bool(validate_acknowledged(
                      {("K", "p/probe.mm"): {**good[("K", "p/probe.mm")],
                                             "explained_by": ("9999",)}}, {"p/probe.mm"}))))
    cases.append(("validate: an empty cause is an error",
                  bool(validate_acknowledged(
                      {("K", "p/probe.mm"): {**good[("K", "p/probe.mm")], "explained_by": ()}},
                      {"p/probe.mm"}))))
    cases.append(("validate: a row that covers nothing is an error",
                  bool(validate_acknowledged(
                      {("K", "p/probe.mm"): {**good[("K", "p/probe.mm")], "covers": ()}},
                      {"p/probe.mm"}))))
    cases.append(("validate: a covers that is not a regex is an error",
                  bool(validate_acknowledged(
                      {("K", "p/probe.mm"): {**good[("K", "p/probe.mm")], "covers": ("(",)}},
                      {"p/probe.mm"}))))
    cases.append(("validate: a row with no reason is an error",
                  bool(validate_acknowledged(
                      {("K", "p/probe.mm"): {**good[("K", "p/probe.mm")], "reason": " "}},
                      {"p/probe.mm"}))))
    # The real table, against the real tree: every row names a pair that exists and patches the
    # repo carries, so a rename of a probe directory or a retirement of a patch turns this red.
    real_args = argparse.Namespace(probes=DEFAULT_PROBES)
    cases.append(("the real ACKNOWLEDGED table names real pairs and carried patches",
                  validate_acknowledged(ACKNOWLEDGED, population_labels(real_args)) == []))

    # 12c. #3728: a repin retires every row, and for three pins nothing said so. A row keyed to a
    #      release tag other than the pinned one is named; a row about a local build is not.
    old_and_new = {("v1", "a/probe.mm"): {}, ("v1", "b/probe.mm"): {}, ("v2", "c/probe.mm"): {},
                   ("sha256:0123456789abcdef", "d/probe.mm"): {}}
    cases.append(("retired: rows keyed to a tag that is no longer the pin are named, by tag",
                  retired_row_keys(old_and_new, "v2") == {"v1": ["a/probe.mm", "b/probe.mm"]}))
    cases.append(("retired: a row keyed to the pinned tag, or to a local build, is not",
                  retired_row_keys({k: v for k, v in old_and_new.items() if k[0] != "v1"}, "v2")
                  == {}))
    cases.append(("retired: with no pin to read, nothing is reported",
                  retired_row_keys(old_and_new, None) == {}))
    # Through `run()`, with no asset at all: the report has to reach a reader whose run is SKIPPED.
    with tempfile.TemporaryDirectory() as d:
        os.makedirs(os.path.join(d, "repro", "766-x"))
        write_text(os.path.join(d, "repro", "766-x", "probe.mm"), "int main(){return 0;}\n")
        write_text(os.path.join(d, "repro", "766-x", "transcript.txt"), "")
        ns = argparse.Namespace(asset=os.path.join(d, "no-such.xcframework"),
                                require_pinned_asset=False, probes=os.path.join(d, "repro"),
                                dirs=None, jobs=1, timeout=60, detail_lines=40, require_asset=False)
        pinned_now = identity_helper.pinned_reference(ROOT)[0]
        for label, key, want in (("a row keyed to another release tag", "v0.0.0-not-the-pin", True),
                                 ("a row keyed to the pinned tag", pinned_now, False)):
            ACKNOWLEDGED = {(key, "766-x/probe.mm"): {
                "explained_by": ("environment",), "covers": (r"^x$",), "reason": "fixture"}}
            out = io.StringIO()
            try:
                with contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
                    run(ns)
            finally:
                ACKNOWLEDGED = saved_table
            said = ("RETIRED ROWS: 1 acknowledgement(s) are keyed to v0.0.0-not-the-pin"
                    in out.getvalue())
            cases.append((f"retired: a run with no asset reports {label}: {'yes' if want else 'no'}",
                          pinned_now is not None and said == want))
    # The real table, against the real pin. This is the case a repin turns red, on purpose: the
    # rows describe the previous kernel until somebody has read the new one's output.
    cases.append(("the real ACKNOWLEDGED table is keyed to the tag Package.swift pins",
                  retired_row_keys(ACKNOWLEDGED, identity_helper.pinned_reference(ROOT)[0]) == {}))

    # 13. #2818's asset identity, whose failure mode here is the most expensive in the set: an
    #     unproven kernel reaching the "withdraw the records that cite it" remedy. The helper's own
    #     cases are folded in rather than trusted, per static-gates.md: a detector that depends on
    #     a sibling's logic proves it is not blind on its own run.
    for line in identity_helper.self_test():
        cases.append((f"asset identity: {line}", False))
    cases.append(("the withdrawal remedy is gated on a PINNED verdict",
                  'if ident.verdict == identity_helper.PINNED:' in
                  open(os.path.abspath(__file__), encoding="utf-8").read()))
    cases.append(("the real tree resolves to an asset or says why not",
                  identity_helper.identify(ROOT, None, SLICE, fingerprint=False).verdict
                  in (identity_helper.PINNED, identity_helper.NOT_PINNED,
                      identity_helper.UNVERIFIABLE, identity_helper.ABSENT)))

    failures = 0
    for label, ok in cases:
        print(f"  {'PASS' if ok else 'FAIL'}  {label}")
        failures += 0 if ok else 1
    print(f"\n{len(cases) - failures}/{len(cases)} self-test cases pass")
    return 1 if failures else 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    identity_helper.add_arguments(ap, DEFAULT_ASSET)
    ap.add_argument("--probes", default=DEFAULT_PROBES, help="the directory holding 766-* probes")
    ap.add_argument("--dirs", nargs="*", default=None, help="only these probe directories")
    ap.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 4) // 2))
    ap.add_argument("--timeout", type=int, default=300)
    ap.add_argument("--detail-lines", type=int, default=20)
    ap.add_argument("--require-asset", action="store_true",
                    help="exit 2 rather than report clean when nothing was compiled (#2098)")
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()
    return self_test() if args.self_test else run(args)


if __name__ == "__main__":
    sys.exit(main())
