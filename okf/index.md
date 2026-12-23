---
type: repo
title: OCCTSwift
resource: https://github.com/SecondMouseAU/OCCTSwift
tags: [cad, occt, opencascade, brep, swift, kernel]
description: Swift wrapper for OpenCASCADE Technology (OCCT), the B-Rep solid modelling kernel of the ecosystem.
timestamp: 2026-09-07
---

# OCCTSwift

The foundation of the ecosystem: a Swift package wrapping **OpenCASCADE Technology (OCCT)** for
B-Rep solid modelling on Apple platforms. A Swift 6 API layer (`OCCTSwift`) sits over an
Objective-C++ bridge (`OCCTBridge`) to a prebuilt OCCT binary (`OCCT.xcframework`), targeting
iOS 15+, macOS 12+, visionOS 1+, and tvOS 15+.

## Role in the ecosystem

- **Cluster:** kernel
- **Depends on:** nothing intra-org, this is the dependency root. Its only build input is the
  bundled `OCCT.xcframework` (OpenCASCADE), fetched from a GitHub release.
- **Feeds:** every other kernel library and, transitively, all CAD products. Dependents declare
  `depends_on: [OCCTSwift]` in their own manifests.

## Components

See [`components/`](components/index.md), the API is organised by OCCT domain (foundation, math,
geometry, topology, modelling, mesh, shape-healing, I/O, XCAF, analysis, drawing).

## References

See [`references/`](references/index.md): OpenCASCADE upstream and licensing (LGPL + exception), the
[carried OCCT patches](references/carried-occt-patches.md), the [known OCCT bugs](references/known-occt-bugs.md) index
and the [injection sweep mechanics](references/injection-sweep-mechanics.md).

## Notes

- Binary target auto-selects a local `Libraries/OCCT.xcframework` (path-dep / dev) or the remote
  release zip (URL / CI); see `Package.swift` for the `#filePath`-based detection.
- Published to the Swift Package Index via `.spi.yml`.
- **Release discipline (OKF standard):** documentation updates are **mandatory with every release**,
  no release ships with stale docs. Any change to a public API surface updates, in the same release,
  `README.md`, `docs/API_REFERENCE.md`, `docs/CHANGELOG.md`, the relevant `docs/reference/` page, and
  the `///` doc comments (with a runnable ```swift``` snippet for context7). See `CLAUDE.md` → Release Process.

## Policies

- [Stay faithful to OCCT, extensions belong downstream](policies/scope-boundary.md)
- [Query `context` first for OCCT / OCCTSwift docs](policies/context-first.md)
- [Documentation updates are mandatory](policies/docs-current.md)
- [No em-dashes, banned words in prose](policies/writing-style.md)
- [Measure, do not assume, and verify with a second construction](policies/measure-dont-assume.md)
- [Follow OCCT's own callers, not just its signature](policies/follow-occt-callers.md)
- [OCCT's validity checks are compiled out of the kernel we ship](policies/occt-validation-is-compiled-out.md)
- [Prove the test fails](policies/prove-the-test-fails.md)
- [Search before building](policies/search-before-building.md)
- [Helper placement is decided by reach, not by style](policies/helper-placement-by-reach.md)
- [Upstream OCCT PRs follow OCCT's house style](policies/upstream-occt-style.md)
- [Upstream OCCT patch process, start to finish](policies/upstream-occt-patch-process.md)
- [Upstream PR volume, and the three-step process](policies/upstream-pr-volume.md): cap, one defect per PR, occt-intake / occt-fix-pr / occt-review
- [OCCT's AI development instructions](references/occt-ai-instructions.md): the maintainers' rule file for AI-assisted contributions
- [Pinned kernel patch check](policies/pinned-kernel-patch-check.md)
- [The kernel-fix ledger](policies/kernel-fix-ledger.md): one row per kernel defect, guards name their row, a gate retires dead ones
- [WASI patches are authored against the carried-patch tree](policies/wasi-patch-base.md)
- [Null handle and null shape guards in the bridge](policies/null-handle-guards.md)
- [Static gates and censuses](policies/static-gates.md)
- [Required status checks on main](policies/required-status-checks.md)
- [Issue labels and project-board tracking](policies/issue-tracking.md)
- [Lifting work off v5.0.0-766-execution](policies/v5-lift-and-shift.md)
- [v5 is speculative until OCCT 8.1 exists and has been read](policies/v5-is-speculative.md): no v5 scope, plan or work
- [Code structure](policies/code-structure.md)
- [CHANGELOG entries are written in the PR, not the diff](policies/changelog-on-merge.md)
- [SemVer is assessed at release, not per PR](policies/semver-at-release.md)
- [Version numbers are UPSTREAM.BREAKING.COMPATIBLE](policies/version-numbering.md): first number is the OCCT line, second is a break, consumers pin `.upToNextMinor`
- [Code style](policies/code-style.md)
