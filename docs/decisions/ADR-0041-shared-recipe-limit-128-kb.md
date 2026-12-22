# ADR-0041: Shared recipes are limited to 128 KB

- **Status:** Accepted (2026-12-22). Amends the size limit in [ADR-0013](ADR-0013-custom-recipes-on-the-wire.md).
- **Date:** 2026-12-22

## Context

ADR-0013 set an initial limit of 32 KB of canonical JSON for shared recipes, to be revisited. Richer effects need more
room for layers, scenes and reactions.

## Decision

A shared recipe is at most **128 KB** (131,072 bytes) of canonical JSON.
*Implemented:* `MAX_SHARED_RECIPE_BYTES` in `tools/spec-check/src/load.mjs` (rule W1), used by quality gate T11.

The 256 KB limit on parsing any recipe text is unchanged, and so are the duration, particle, soft-fill, flash and haptic
budgets.

## Consequences

- A Matrix event is limited to 65,536 bytes in total, including its envelope, signatures and any encryption overhead.
  A recipe near the new limit therefore **cannot be sent inline** in `express.effect` v2.
- *Planned:* the Halo app sends large recipes as a media reference and verifies `recipeHash` after download (the
  extension ADR-0013 anticipated). Until then, a recipe too large for one event cannot be sent on Matrix, although it
  passes W1.
