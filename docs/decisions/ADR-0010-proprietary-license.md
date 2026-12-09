# ADR-0010: Proprietary license

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Halo is proprietary (all rights reserved), and the extracted code is Halo's. The owner chose proprietary for Halo FX
during foundation planning.

## Decision

Halo FX is proprietary, with the same terms as Halo ([LICENSE](../../LICENSE)). Third-party dependencies must allow
proprietary use. The clean-room rule from Halo applies: no copyleft code, assets or strings.

## Consequences

Dependencies are reviewed for license compatibility before they are added. Today there is one runtime dependency,
`ajv` (MIT), in tooling. Opening the specification (schema and registry) later remains possible as a separate decision.

## Alternatives considered

Apache-2.0 or MIT for everything; or an open specification with a closed engine. Deferred, not rejected.
