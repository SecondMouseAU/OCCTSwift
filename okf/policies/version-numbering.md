---
type: policy
title: Version numbers are UPSTREAM.BREAKING.COMPATIBLE
description: The first number moves only when OCCTSwift moves to a new upstream OCCT release line. A release with a breaking change moves the second number. Everything else moves the third. Consumers pin up to the next second number.
tags: [policy, process, semver, releases, versioning, consumers]
timestamp: 2026-12-23
---

# Version numbers are UPSTREAM.BREAKING.COMPATIBLE

**From v4.1.0 an OCCTSwift version reads `UPSTREAM.BREAKING.COMPATIBLE`.**

| Number | Moves when | Example |
|---|---|---|
| First, `X.0.0` | OCCTSwift moves to a new upstream OCCT release line (OCCT 8.0.x is 4; the line after it is 5) | 4.3.1 to 5.0.0 |
| Second, `x.Y.0` | the release holds at least one breaking change | 4.0.2 to 4.1.0 |
| Third, `x.y.Z` | anything else: a fix, an additive API, a kernel rebuild on the same OCCT line | 4.1.0 to 4.1.1 |

A release moves the highest number any of its changes calls for, and resets the numbers after it.

## What a consumer does

**Pin up to the next second number:**

```swift no-typecheck: a Package.swift dependency line, not a statement
.package(url: "https://github.com/SecondMouseAU/OCCTSwift.git", .upToNextMinor(from: "4.1.0"))
```

Within one second number every update is safe to take without reading anything. A new second
number has a break set, listed under its heading in [`docs/SEMVER.md`](../../docs/SEMVER.md): read
it, then move the pin.

`from: "4.1.0"` is SwiftPM's `upToNextMajor`. It resolves across second numbers and so across
breaks. That is the one thing this scheme asks of a consumer that plain SemVer does not, and it is
why the README, `docs/index.md` and every package in the ecosystem that depends on OCCTSwift state
the `.upToNextMinor` form.

## Why not plain SemVer

Plain SemVer moves the first number on any break. OCCTSwift is a wrapper, and the question a
consumer asks of its first number is which OCCT it carries. v2.0.0, v3.0.0 and v4.0.0 were all cut
for breaks in the Swift surface while the kernel stayed on OCCT 8.0, so three first numbers were
spent on one OCCT line and the number stopped saying anything about the kernel. The alternative
that was in use, holding the first number and recording each break as an exception, needed a
variance written and argued for every breaking fix.

Decided by the owner on 2026-12-23, with the first number reserved for upstream OCCT releases.

## Why three numbers and not four

Written out in full the scheme has four parts: the upstream line, then SemVer's own MAJOR, MINOR
and PATCH. It is published as three, `UPSTREAM.BREAKING.COMPATIBLE`, with MINOR and PATCH sharing
the last slot, because SwiftPM resolves only
tags that are full three-part semantic versions, and the Swift Package Index lists only those
("Package releases must use git tags that are fully qualified semantic versions", its FAQ). A tag
such as `4.1.0.0` is not a version to either, so a consumer could not depend on it. The difference
between a release that adds API and one that only fixes is carried by the CHANGELOG, not the
number.

The Swift Package Index states a rule about how a tag is formatted and none about what a number
means, so this scheme complies with it.

## What counts as a new upstream release line

A new OCCT minor or major: 8.1, 9.0. An OCCT patch release on the same line (8.0.2 to 8.0.3), a
rebuild with a different set of carried patches, and a new kernel asset do not move the first
number. They move the third, or the second if the rebuild changes what a call returns in a way that
breaks a consumer.

A breaking Swift change that has been waiting may ride along with a first-number release. It does
not need one.

## What counts as breaking

The test is unchanged: will this break a consumer who takes it blindly? A removed or renamed
symbol, a changed signature, a new case on a public enum that consumers switch over, and a call
that returns a different answer for the same input where the old answer was usable all count. A fix
to an answer that was plainly wrong (a crash, a nil where a solid was documented, a volume off by
5%) does not, though it is named in the release notes.

Each pull request still states `MAJOR`, `MINOR`, `PATCH` or `NONE` in its body, per
[SemVer is assessed at release, not per PR](semver-at-release.md). Those words keep their SemVer
meaning there: breaking, additive, fix, nothing. The release maps them onto the numbers: any
`MAJOR` moves the second number, and `MINOR` and `PATCH` both move the third.

## Pre-releases and the LTS flavour

Unchanged. `-beta.N` and `-rc.N` precede the version they lead to, and an LTS preview is
`x.y.z-lts.N`, pinned with `exact:`.

## The other packages in the ecosystem

This page governs OCCTSwift. A package that depends on it changes its dependency line to the
`.upToNextMinor` form when it next moves its floor, and its own version follows whatever policy
that repository holds.

## Related

- [SemVer is assessed at release, not per PR](semver-at-release.md): when the assessment is made.
- [v5 is speculative until OCCT 8.1 exists and has been read](v5-is-speculative.md): the first
  number after 4 belongs to that release and to nothing else.
- [`docs/SEMVER.md`](../../docs/SEMVER.md): the break set of every release.
