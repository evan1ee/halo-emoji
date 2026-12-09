# ADR-0009: Distribution through SwiftPM and npm, with independent version lines

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Halo consumes the engine on iOS (SwiftPM) and the web (npm). The recipe format, the registry and the runtimes change at
different speeds.

## Decision

Four version lines:

| Line | Form | Bumps when |
|---|---|---|
| Recipe schema | integer major (`schema: 4`), with additive minors tracked in the changelog | the structure changes |
| Capability Registry | integer revision (`registry: 1`) | a capability or limit is added, deprecated or changed |
| Runtime packages | SemVer, released together as one train (`HaloFX 0.3.0` = `@halo-fx/* 0.3.0`) | API or behaviour changes |
| AI service API | URL major (`/v1`) | breaking API changes |

- iOS: SwiftPM from plain SemVer git tags `X.Y.Z` on this repository (SwiftPM resolves only `X.Y.Z` or `vX.Y.Z`
  tags, so the iOS line owns the unprefixed tags) (private; Halo already fetches private packages with its
  developers' git access).
- Web and service: npm packages `@halo-fx/*` published to a private registry (GitHub Packages), tags `web-vX.Y.Z`.
- Before 1.0, minors may break. Halo pins exact versions.

## Consequences

- A release notes which schema and registry revision it supports. Each runtime exposes this at run time.
- Halo can upgrade iOS and web separately. A recipe's `requires.runtime` handles a mixed population.

## Alternatives considered

- **One version for everything.** Simple, but a registry revision would force a release of every package.
- **Binary XCFramework distribution.** Hides the source from Halo developers and adds release complexity. Not needed
  inside one team.
