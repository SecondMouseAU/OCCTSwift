---
name: release
description: The OCCTSwift release process: CHANGELOG transcription, SEMVER assembly, kernel repin, verification and counts. Use when cutting a release or a beta.
---

## Release Process

**The rules live in `okf/policies/`.** This section says what a release involves and points at the
policy that owns each piece.

A release is a correctness release now, not "~100 new operations": that described the wrapping
phase. See [`docs/v4.0.0-plan.md`](docs/v4.0.0-plan.md) for the current scope; the operation count
is derived, never chosen: `python3 Scripts/count-operations.py`.

1. **Every PR is already merged and its docs already current**, per
   [`docs-current`](okf/policies/docs-current.md). If you are writing docs at release time, a PR
   skipped its own.
2. **Transcribe the CHANGELOG.** Entries were written in each PR body and transcribed at merge, per
   [`changelog-on-merge`](okf/policies/changelog-on-merge.md). At release you check the
   `## Unreleased` section is complete; `python3 Scripts/check-changelog-transcription.py` audits
   the merge history for entries that never landed.
3. **Assemble `docs/SEMVER.md`** from the `## SemVer impact` statement in every merged PR body, per
   [`semver-at-release`](okf/policies/semver-at-release.md). No PR touches that file.
4. **Pin the final kernel, BOTH of them.** Re-point `Package.swift`'s `url:`/`checksum:` at the
   release asset, check the patch count per
   [`pinned-kernel-patch-check`](okf/policies/pinned-kernel-patch-check.md), and retire the
   bridge-side mitigations listed under Known OCCT Bugs above.
   **Then the wasm kernel**, which is a separate asset pinned in `Scripts/wasm-kernel-pin.txt`:
   rebuild with `Scripts/build-occt-wasm.sh` (69 minutes), attach the `tar.gz` to the same release as
   the xcframework, and move every field in that file, URL and digest together.
   `python3 Scripts/check-wasm-kernel-parity.py` is the gate and it runs on every PR, so skipping
   this turns `main` red rather than going unnoticed; if the rebuild cannot land in the same PR, the
   dated acknowledgement in that file is the route. This step was added after a repin and a wasm
   publish landed 29 seconds apart and left the browser a patch behind (#2785).
5. **Verify.** Full `swift test`, every gate with its `--self-test`, and `Scripts/tsan-stress.sh all`
   if anything touched concurrency.
6. **Counts.** `python3 Scripts/count-operations.py` must agree with README.md,
   `docs/API_REFERENCE.md` and `docs/index.md`. Never hand-edit a total to match. Two headlines
   are outside the gate (`docs/occtswift-wrapping-gaps.md`, `docs/integration-tests.md`); re-derive
   with `grep -rn 'operations' docs/ README.md`.
7. `git tag vX.Y.Z`, `gh release create`. `main` takes the release commit by PR like everything else.


Moved out of `CLAUDE.md` so it loads on demand rather than in every session.
