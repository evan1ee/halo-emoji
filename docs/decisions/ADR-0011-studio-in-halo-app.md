# ADR-0011: Studio lives in the Halo app and previews through the runtime

- **Status:** Accepted; the Studio's calls to the AI service superseded by [ADR-0029](ADR-0029-claude-code-authoring-skill-and-mcp.md) (no AI service;
  AI authoring happens in Claude Code)
- **Date:** 2026-12-09

## Context

Halo FX Studio is the user-facing creation page. It needs Halo's accounts, design system, storage and Matrix sharing.
Previews must look exactly like what recipients will see.

## Decision

- The Studio UI is a Halo feature module (`FeatureStudio` on iOS, `features/studio` on the web). It is not part of Halo FX.
- Halo FX provides what the Studio needs and nothing else: preview and playback through the runtime, the validator and
  diagnostics, a capability query, the recipe document model with revisions and provenance, JSON Patch application,
  and import and export codecs.
- The Studio has no renderer of its own.
- The Studio calls the AI service directly, with Halo's authentication. The engine never calls the network.

## Consequences

- Halo FX stays usable by other apps.
- Studio features that need engine support (scrubbing, a parameter overlay) become runtime APIs, such as
  `preview(recipe, at: time)`.

## Alternatives considered

- **A standalone Studio app.** Duplicates accounts and sharing, and splits the audience.
- **A Studio inside Halo FX as a UI package.** It would pull Halo's design system into the engine repository.
