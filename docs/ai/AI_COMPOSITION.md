# AI Composition

> **Superseded (2026-12-10) by [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md).** This document describes the withdrawn AI Authoring Service and is kept as a record. Composition is authoring practice in the [Skill](AUTHORING_SKILL.md), done by Claude Code. What carries over: attribution and lineage of every source recipe ([ADR-0018](../decisions/ADR-0018-recipe-ownership-attribution-and-sharing.md), AGENTS.md rule 12).

## Purpose

`recipes:compose` builds one recipe from several sources (library presets or the user's recipes), for example "start
with the confetti, then a firework finale". Composition is mostly deterministic; the model chooses the arrangement.

## How it works

```mermaid
flowchart LR
  P["Prompt (optional)"] --> Plan["Arrangement<br/>(model or explicit roles)"]
  Src["Sources: presets / recipes"] --> Mig["Migrate to schema 4"]
  Mig --> Plan
  Plan --> Merge["Deterministic merge<br/>namespaced labels · time offsets · gains"]
  Merge --> Fit["Optimise to targets and budget"]
  Fit --> Val["Validate"]
  Val --> Out["Composite recipe"]
```

1. Every source is migrated to schema 4 and validated alone.
2. The arrangement assigns each source a **role** (`base`, `accent`, `finale`) and a start (`at`, a time reference).
   The model proposes it when the user did not.
3. The merge is code:
   - Labels are prefixed with the source index (`s1_flare`) so labels stay unique and every time reference still resolves (rules S3, S4).
   - Timings are shifted by the source's start; the result is clamped to the 5 s maximum duration.
   - Audio and haptic gains are reduced on overlap (base 0.7, accent 0.85, finale 1.0, before the reader's settings).
   - `variation` comes from the base source; `quality.minimumTier` is the maximum of the sources.
4. The composite is optimised (budget usually needs scaling) and validated.

## Decisions

- Composition happens on **recipes**, never on rendered output, so the composite is a normal recipe that plays offline.
- Sources are composed by copy. Each source is appended to `meta.lineage` with relation `composition` (presets with a
  `builtin` author), its permission and hash; the requesting user's Creator ID is `meta.author` and `meta.origin` is `ai`. Sources by
  other people must be `public` (S17). Nothing links to sources at play time.

## Status

**Specified** (M4). The merge is planned as `compose()` in `@halo-fx/core` so the Studio can compose offline without a
model call when the user arranges the sources by hand.
