# ADR-0005: Machine-readable Capability Registry

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

AI must never invent a shape, sound or pass that the engine does not have. Today the vocabulary exists only as Swift
dictionaries (`EffectRecipe.kinds`, `.materials`, `.cueKinds` …) and TypeScript unions, and the platforms differ.

## Decision

`spec/capabilities/registry.json` lists every recipe-addressable capability:

- a permanent dotted `id`, its `kind`, a summary and its parameters or constraints (for example the layers a shape can
  be drawn on);
- a status per platform: `recipe`, `engine`, `degraded`, `planned` or `unsupported`;
- the source files that implement it (`evidence`);
- global `limits` (duration, budgets, jitter bounds, variation ceilings).

Revision 1 was transcribed from Halo's source. **From M1 the registry is generated from the runtimes**: each runtime
exports its own capability list, and CI fails if the committed registry differs. Implemented for iOS at revision 3
(`packages/ios/Sources/HaloFXCore/EffectCapabilities.swift`, checked by `CapabilityRegistryTests`); the Web column is a
curated overlay (`spec/capabilities/platforms/web.json`) until the Web runtime exports its own (M3).

Every author (AI, Studio, people) and every validator reads the registry. A recipe may use only capabilities with
status `recipe` or `degraded` on the platforms where it must play.

## Consequences

- The AI prompt context is built from the registry, not hand-written ([PROMPT_ENGINEERING](../ai/PROMPT_ENGINEERING.md)).
- A new capability ships in this order: runtime, registry, then authoring.
- Capability ids are never renamed.

## Alternatives considered

- **Derive capabilities from the JSON Schema enums.** It couples structure to vocabulary and cannot express per-platform
  status or layer rules.
- **Each runtime answers capability queries at run time only.** That is needed too (for the device tier), but the AI
  service needs a static, versioned view.
