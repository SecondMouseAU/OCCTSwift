---
type: policy
title: Upstream PR volume, and the three-step process
description: Our upstream OCCT PRs must earn a maintainer's time. Measured 2026-10-20: 9 merged (April to 10 August, small single-defect PRs, about nine days each), 40 open, 31 of them opened since 10 August with none merged then (four were merged on 2026-11-08, see below). Work goes through occt-intake, occt-fix-pr and occt-review; open PRs without a maintainer response are capped.
tags: [policy, occt, upstream, process, volume, agents]
timestamp: 2026-12-17
---

# Upstream PR volume, and the three-step process

## What the numbers say (2026-10-20)

- 9 of our PRs merged, between April and 10 August 2026. Each was one defect with a GTest, and the
  median time to merge was about nine days.
- 40 were open. 31 were opened after 10 August. None of our PRs had merged since, while 63 PRs from other
  authors had. The maintainers said on 2026-10-19 that community PRs resume after they finish porting
  their own patches ([discussion 1645](https://github.com/Open-Cascade-SAS/OCCT/discussions/1645)).
- Update 2026-11-09: `dpasukhi` merged four of ours on 2026-11-08, #1483, #1550, #1601 and #1602, all
  opened after 10 August. `dpasukhi` had approved #1483 and #1550 on 2026-10-20, and `AtheneNoctuaPt` had
  approved #1601 and #1602 on 2026-10-19, so each waited 19 to 20 days from the first approval to the
  merge. Counted from our PR list on 2026-11-09: 13 merged and 36 open. Six of the open ones were opened
  after 2026-10-20 (#1666 to #1670 and #1718).
- 13 of the 40 have had any human response. A maintainer (`dpasukhi`, a MEMBER) asked for changes on
  five of them on 2026-08-07 and 2026-08-10: a GTest on #1447, #1445, #1435, #1432 and #1410, and
  fewer or shorter comments on #1447, #1445 and #1410. A contributor (`gkv311`, author association
  CONTRIBUTOR) suggested changes on #1399 on 2026-07-29 and on #1445 on 2026-08-07, both as issue
  comments on the PR. The GTest asks, the #1447 comment ask and the #1399 suggestion were answered by
  2026-08-11. The other comment asks took longer: #1410's landed on 2026-10-17 and #1445's two inline
  ones on 2026-10-30, found by an audit and not by a reminder. None of the five has merged. The
  commenters on #1600, `trevin-lee` and `eliasaronson`, are outside users (author association NONE),
  not maintainers.
- An audit of the 43 PRs open at the time (before #1648-1650 were closed, hence 40 above) against [OCCT's AI instructions](../references/occt-ai-instructions.md) found
  none clean. Common: base `master`, no template or CLA, body text that breaks the language rules,
  comments that narrate the bug, STL containers in tests. Several bundle fixes or add public API.

More PRs do not help. Every open PR costs the maintainers reading and rebasing time we cannot see.

## The rules

1. **Cap on unanswered PRs.** At most **5** open upstream PRs from us with no maintainer response. At the
   cap, a new defect is carried in `Scripts/patches/` and waits. Lift the cap only if the maintainers ask
   for more.
2. **One defect, one PR.** Two root-cause sentences mean two PRs. A diff over about 300 non-test lines or
   across subsystems is split first.
3. **Issue first** for new work, as the maintainers asked, unless a suitable upstream issue exists.
4. **Upstream first, patch second.** The upstream commit is the source of truth; the carried patch is
   derived from it.
5. **Small enough to merge.** Merged PRs of ours were small. If a fix needs a design argument (locking
   models, new public API), raise it as an issue or discussion first and send no code.
6. **Backlog.** Open PRs are fixed in waves (base, template, language, comments), split where the audit
   says, and withdrawn where a maintainer's work has superseded them. A PR is not left open only because
   it exists.

## The staging fork

`SecondMouseAU/OCCT` stages every change before upstream sees it. This replaces the 2026-08 rule against
PRs on the fork: that rule rested on local override-link tests being enough, which they are not for
Linux, Windows or Debug, and a PR inside the fork notifies nobody upstream.

- `IR` on the fork is a pure mirror of upstream and is never committed to.
  `Scripts/occt-staging/sync-fork.sh` fast-forwards it and fails if it differs. Run it at the start of each
  case. `master` is left alone: a push to it runs `Build and Test`. No scheduled workflow syncs `IR`,
  because the scoped token has no `workflow` scope, and the same limit stops a sync that brings upstream
  changes to `.github/workflows` ([patch process, section 9](upstream-occt-patch-process.md)).
- A change lives on `fix/<topic>`, cut from the mirrored `IR`, with a draft PR on the fork whose title and
  body are exactly what upstream will get. The fork's CI matrix runs there. No automated review does
  (see "Review on the fork").
- The upstream PR reuses the same branch (`--head SecondMouseAU:fix/<topic>`), so its commits and CI results
  are the ones we reviewed. The staging PR is then closed with a link, and the branch deleted on merge.
- Opening anything on `Open-Cascade-SAS/OCCT` still needs the user's go.
- Never name a branch `ir/...`. The Windows runners have a case-insensitive file system, so a branch under `ir/` collides with `IR`, the checkout fetch fails, and the format and non-ASCII jobs go red (measured 2026-10-20). Use `fix/<topic>`.
- `Build and Test` runs on a pull request to any branch and on a push to `master` only, so the staging PR
  is what triggers CI, and each new push to it cancels the run before it (`cancel-in-progress` in the
  workflow's `concurrency` block). Never push to `master` on the fork. Open one staging PR per revision
  that is ready, not in bulk.

### CI on the fork

Measured on 2026-12-17 with a scratch PR inside the fork
([#25](https://github.com/SecondMouseAU/OCCT/pull/25)):

| Action | Result |
|---|---|
| Push a branch other than `master`, no PR | no run |
| Open a draft PR with base `IR` | `Build and Test` queued within seconds |
| Mark that draft ready | no new run |
| Push to the PR | the run in progress cancelled, a new one queued |

- **The full matrix runs on the fork and took 1 hour 57 minutes** (scratch PR on 2026-12-16 and 17: format,
  non-ASCII, all four build jobs, and the test and GTest jobs on Linux, macOS and Windows passed). The last
  complete run before the stop described next, on 2026-11-14, took 71 minutes, so expect between one and
  two hours. The three `Regression Test on ...` jobs run only when the matching test job reports failures
  (`failed-count != '0'` in `build-and-test-multiplatform.yml`), so they were skipped, which is a pass.
- **A missing run is a fault, not a pass.** No run was dispatched on the fork between 2026-11-14 and
  2026-12-17, although the API reported Actions enabled and the workflows active
  ([#3592](https://github.com/SecondMouseAU/OCCTSwift/issues/3592)). Dispatch works again since the
  workflows were re-enabled by hand; why it stopped is not known. If a staging PR shows no run
  within a few minutes, stop and ask the user to check the fork's workflows.
- **`Summarize Test Results` does not compare DRAW results with the base branch's on the fork.** It passes
  with the notice "Test comparison skipped: target branch results are missing or expired" (seen on runs
  43369732936, 43529259385 and 43540208365). Read the `Test on ...` and `Regression Test on ...` jobs.
- Every job in `Master Validation` and `Daily IR Branch Cache Warm` is guarded with
  `github.repository == 'Open-Cascade-SAS/OCCT'`, so neither does anything on the fork (read from the
  workflow files, not run). A staging PR therefore does not cover `Master Validation`'s MinGW, Windows
  Clang, Windows ARM64, vcpkg and analysis builds.

### Review on the fork

**A staging PR gets no automated review.** `occt-review` is the only review it has, and the absence of a
Kilo comment is not a pass.

- No fork PR, 1 to 25, has a Kilo comment or review.
- The scratch PR had none, and no Kilo check run, in about five minutes as a draft, nor in the five
  minutes after it was marked ready, which included a further push. For comparison, on this repository
  Kilo's check run started 3 seconds after #3586 and #3596 were opened.
- [Kilo's documentation](https://kilo.ai/docs/automate/code-reviews/github) says a draft PR is skipped,
  and that the repositories it reviews are chosen in Kilo's own settings, apart from the access of its
  GitHub App. The app's installation covers the fork.
- Inference, not checked: the fork is not enabled in Kilo's settings. The GitHub API does not show those
  settings, and changing them is the user's decision. If the fork is enabled, a staging PR also has to be
  marked ready before Kilo reviews it.

## The process

Each step is a skill; the user approves between steps. Skills push only to the staging fork. Nothing is filed or posted upstream by a skill.

| Step | Skill | Ends with |
|---|---|---|
| 1. Identify | `occt-intake` | `CASE.md`: value gate, reproducer on current IR, root-cause sentence, failing GTest that fails for the original reason, issue draft |
| 2. Fix | `occt-fix-pr` | Branch, commit, PR body, proof logs; draft PR on the staging fork with its CI results |
| 3. Review | `occt-review` (agent `occt-upstream-reviewer`) | `REVIEW.md`: SEND, REVISE or HOLD, by an agent that did not write the fix, using the fork's CI as evidence |

The case record lives in `Scripts/repro/<OCCTSwift issue>/`. The mechanical rules are meant to move into
`Scripts/occt-staging/occt-precheck.py`; until it exists the reviewer applies them by reading.

## Related

[OCCT's AI development instructions](../references/occt-ai-instructions.md),
[Upstream OCCT PRs, style and submission workflow](upstream-occt-style.md),
[Upstream OCCT patch process](upstream-occt-patch-process.md).
