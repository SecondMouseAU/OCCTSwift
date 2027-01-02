---
name: carrying-occt-patches
description: How to carry an OCCT source patch in Scripts/patches/, and when upstream has already fixed it. Use when adding, auditing or retiring a kernel patch.
---

## Carrying OCCT source patches

`Scripts/patches/*.patch` are upstream-bound fixes applied to `occt-src` (idempotently) by
`build-occt.sh` before each cmake build. Drop a `git diff` (`-p1`, prefixes `a/`,`b/`) in that dir
to carry a new one; numbers are never reused. Existing build trees (`occt-build-*`) pin a stale
macOS SDK sysroot and can no longer incrementally compile, so a fresh `cmake` configure is required
to pick up patches. The lifecycle from GTest to upstream PR is
[`okf/policies/upstream-occt-patch-process.md`](okf/policies/upstream-occt-patch-process.md) and
[`okf/policies/upstream-occt-style.md`](okf/policies/upstream-occt-style.md).

**Check upstream's own recent activity before starting a kernel-defect investigation**, especially
anything touching caching, mutable or `static` state, or thread-safety. Maintainer dpasukhi is
running a systematic "Eliminate mutable static state" PR series, roughly one a day, and his blog
(`occt3d.com/blog/`) describes intended kernel architecture. Patch `0032` (#1371) shipped four days
after upstream fixed the same globals better and was retired unshipped. A five-minute
`gh pr list --repo Open-Cascade-SAS/OCCT --search "author:dpasukhi <keyword>"` first can save the
whole investigation.


Moved out of `CLAUDE.md` so it loads on demand rather than in every session.
