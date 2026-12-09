# ADR-0001: Independent repository with spec, packages and service in one monorepo

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

The effects engine lives inside the Halo app (`HaloDesignSystem/Components/Effects`, `web/src/features/effects`). It
has no dependency on Halo modules ([audit §2](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#2-where-effects-live)). It now
needs consumers other than Halo's chat timeline: the Studio, an AI service, and perhaps other apps. The three products
(Engine, AI, Studio) share one contract, the recipe format and the capabilities.

## Decision

Create `evan1ee/halo-fx` as one monorepo:

- `spec/` holds the normative, language-neutral contracts (schemas, registry, conformance vectors).
- `packages/ios` holds the Swift package `HaloFX`; `packages/web` holds the npm packages `@halo-fx/*`.
- `services/ai-authoring` holds the AI service. It is one deployable, not a set of microservices.
- `tools/` holds developer tooling.

The Studio UI stays in the Halo app ([ADR-0011](ADR-0011-studio-in-halo-app.md)).

## Consequences

- A change to the specification lands atomically with its validator, runtimes and service.
- Halo becomes a consumer that pins versions ([ADR-0009](ADR-0009-distribution-and-versioning.md)).
- CI must build Swift (macOS) and TypeScript (Linux) in one repository.
- The AI service ships from a repository that also holds client code. Its deploy pipeline builds only `services/` and
  its workspace dependencies.

## Alternatives considered

- **Keep the engine inside Halo.** No independent versioning, and the AI service would depend on the app repository.
- **Separate repositories per platform and for the service.** The contract would be copied in three places, and changes
  to it would need coordinated releases. Rejected while one team owns everything.
