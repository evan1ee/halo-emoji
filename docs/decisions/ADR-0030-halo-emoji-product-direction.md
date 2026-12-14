# ADR-0030: Halo Emoji product direction and reusable library architecture

- **Status:** Accepted
- **Date:** 2026-12-14

## Context

Halo FX established a deterministic, offline-first multimodal runtime (precomposed `EffectScript`, seeded named streams, multi-engine visual/audio/haptics, Capability Registry, and declarative JSON recipes). During the R1 v1.0 catalogue audit, custom vector emblems (`shape.emblem.*`) and bespoke per-effect particle recipes proved costly to author and visually inconsistent, with only 5 of 30 v1.0 recipes passing the initial automated visual gates.

The product direction is evolving from **Halo FX** to **Halo Emoji**: a programmable emoji experience and interaction system where native emoji glyphs provide character identity, reusable libraries provide expressions, procedural FX, and multi-character interactions, and declarative recipes compose them into reproducible experiences.

## Decision

1. **Emoji-first visual content.** Native emoji glyphs are the primary character artwork. Custom character illustrations (`shape.emblem.*`), custom sprite sheets, and text-to-image assets are not used for new Halo Emoji recipes. Procedural graphics provide surrounding FX (fire, smoke, explosions, shockwaves, lightning, confetti, glow, trails, distortion).
2. **Four reusable libraries over the existing multi-engine runtime.** Add four declarative capability libraries in `spec/capabilities/` and portable `HaloFXCore` without adding new modality engines:
   - **Emoji Library** (`emoji.*`): Unicode/ZWJ/VS16 identity, character transforms, layering, and native glyph rendering.
   - **Expression Library** (`expression.*`): Reusable emotional motion patterns, glyph transitions, emoji overlays, and visual cues.
   - **FX Library** (`fx.*`): Reusable procedural FX presets compiling to existing particle, sprite, pass, and wash primitives.
   - **Interaction Library** (`interaction.move.*`, `interaction.relation.*`, `interaction.action.*`, `interaction.event.*`): Multi-character kinematics and deterministic event triggers.
3. **Schema 5 (`halo-emoji.recipe`).** Introduce `spec/recipe/v5/recipe.schema.json` (`"format": "halo-emoji.recipe"`, `"schema": 5`) as an additive superset of Schema 4 adding `characters`, `expressions`, `actions`, and `fx`, plus event-referenced `timeRef` (`{ "on": "<eventId>", "offset"? }`) and character/event-anchored `point`s. `EffectRecipeReader` retains Schema 1–4 read support for existing and archived recipes.
4. **Precomposed deterministic interactions (ADR-0003 preserved).** Multi-character interactions are evaluated at composition time by a fixed 60 Hz deterministic kinematic/proximity solver using dedicated `SplitMix` named streams (`character`, `expression`, `fx`, `interactionSim`), baking `CharacterTrack`s and an `EventTable` into `EffectScript`. Random-access `frame = f(plan, t)` and canonical plan hashing remain intact.
5. **Deprecation without deletion (`AGENTS.md` Rule 8).** `shape.emblem.*` capabilities are deprecated in Registry revision 11 and forbidden in Schema 5 (`Q4a`), while remaining readable for archived Schema 1–4 recipes until Phase 8 cleanup.
6. **Incremental naming migration.** Outward-facing product naming, active documentation, Schema 5 format identifiers, and Studio UI adopt **Halo Emoji**. Internal SwiftPM module names (`HaloFXCore`, `HaloFXVisual`, etc.), npm scopes (`@halo-fx/core`), and historical ADRs (`0001`–`0029`) are preserved during the migration to maintain history and build stability.
7. **Cross-platform conformance.** Level 1–2 conformance (RNG streams and compiled execution plans) stays bit-exact across iOS and Web. Level 3 pixel SSIM is evaluated per platform due to native OS emoji font differences, with characters normalized to a centered square em-box.

## Consequences

- Existing deterministic core, audio (`EffectSynth` + `AVAudioEngine`), haptics (`EffectHapticsEngine`), quality governor, and Metal/Canvas procedural FX are reused directly.
- Automated visual gate `Q4` (which previously penalized glyph/emblem heroes) must be replaced by `Q4a` (forbid custom clip-art emblems in Halo Emoji) and `Q4b` (verify native emoji framing and legibility).
- The unimplemented ADR-0029 AI authoring stack (Claude Code + Skill + local stdio MCP server + `HaloFXRender`) can target Schema 5 and the four libraries from its first build.

## Alternatives considered

- **Extending Schema 4 in place:** Rejected because mixing legacy particle-only recipes with character/event-driven Halo Emoji recipes complicates validation rules (`Q4a`), lowering, and AI authoring prompts.
- **Live per-frame physics for character interactions:** Rejected for Phase 5 because it breaks random-access `frame = f(plan, t)` scrubbing, offline frame capture, and cross-platform plan hashing.
- **Full repository and module rename upfront:** Rejected as high-churn, zero-value risk before the new libraries are proven.
