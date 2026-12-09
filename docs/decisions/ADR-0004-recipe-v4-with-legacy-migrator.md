# ADR-0004: Recipe schema 4, plus a migrator for legacy schemas 1–3

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

55 shipped recipes use Halo's schemas 1–3. That format is proven, but it is flat, stringly typed, overloads `trail` as
a sub-shape selector, and has no JSON Schema or content identity
([audit §4](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#4-recipe-system-v)). The AI service and the Studio need a format that
can be discovered, validated by a standard schema, and diffed.

## Decision

1. Define **schema 4** ([RECIPE_SPECIFICATION](../recipes/RECIPE_SPECIFICATION.md), `spec/recipe/v4/recipe.schema.json`).
   It is namespaced (`meta`, `stage`, `timeline`, `visual`, `audio`, `haptics`, `interaction`, `variation`, `quality`,
   `requires`), uses explicit emitter, velocity, motion and modifier objects, and names shape variants.
2. Keep the vocabulary, the units and the **draw-order contract** unchanged, so a schema 4 recipe compiles with the
   same random draws as its legacy form.
3. Ship a **lossless migrator** from 1–3 to 4 in each runtime and in `@halo-fx/core`. The golden test: all 55 legacy
   recipes compile to identical plans before and after migration.
4. Runtimes accept schemas 1–4. Schema 1–3 input is migrated in memory before validation; storage, AI and Studio use
   schema 4 only.
5. **Never play half a recipe.** A recipe that a runtime cannot fully play falls back to `requires.fallback` or does
   not play, with a reason.

## Consequences

- The legacy `cues`, `motifs` and `haptics` keep their own form (`audio.cues`, `audio.motifs`, `haptics.beats`),
  because they draw from the visual stream. New recipes use tracks.
- Structural validation (JSON Schema) and semantic validation (registry names, references, bounds) are separate, so
  adding a capability never changes the schema.

## Alternatives considered

- **Evolve the flat format in place.** Least churn, but the AI-facing format would keep the iOS-specific quirks.
- **Clean break with one-time conversion.** Simpler runtimes, but older Halo clients and stored recipes would break, and
  equality could not be proven against the legacy interpreter.
