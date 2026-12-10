# Recipe Compatibility

## Purpose

This document covers compatibility across schema versions (legacy → 4), across platforms (iOS ↔ Web), and across
runtime versions. It includes the normative mapping that the migrator implements.

## Runtime acceptance matrix

| Input | iOS runtime ≥ M2 | Web runtime ≥ M3 | Halo iOS today |
|---|---|---|---|
| Schema 1–3 | migrate → play | migrate → play | play natively |
| Schema 4 (supported minor) | play | play if every capability has web status `recipe` or `degraded`, else fallback | not supported (from M2) |
| Schema 4 (newer minor) | fallback | fallback | — |
| Schema ≥ 5 | fallback | fallback | refused |

## Legacy (1–3) → schema 4 mapping

| Legacy key | Schema 4 |
|---|---|
| — | `format: "halo-fx.recipe"`, `schema: 4`, `meta.origin: "migrated"` |
| `id` | `id` |
| `name`, `category`, `summary` | `meta.name` (defaults to `id`), `meta.category`, `meta.summary` |
| `version` | `meta.revision` |
| `space`, `loop`, `backdrop` | `stage.space`, `stage.loop`, `stage.backdrop` |
| `text`, `glyphs` | `visual.text.profile`, `visual.glyphs` |
| `vignettes`, `flashes`, `shakes` | `visual.washes.vignettes`, `.flashes`, `.shakes` |
| `timeline` | `timeline` |
| `layers[]` | `visual.layers[]` (layer mapping below) |
| `fields[]`, `environment[]` | `visual.fields[]`, `visual.environment[]`; nested `layer` mapped |
| `shapes[]` | `visual.shapes[]` (same keys) |
| `passes[].pass` | `visual.passes[].kind` (other keys the same) |
| `cues[] {t, kind, intensity, x, pitch}` | `audio.cues[] {t, sound, intensity, x, pitch}` |
| `motifs[] {kind, x, notes}` | `audio.motifs[] {sound, x, notes}` |
| `haptics[]` | `haptics.beats[]` |
| `audio {gain, tracks}` | `audio.gain`, `audio.tracks` |
| `haptic {gain, tracks}` | `haptics.gain`, `haptics.tracks` |
| `interaction[]` | `interaction[]`; `layer` mapped with `emitter: touch` |
| `variation`, `quality`, `requires.audio/haptics` | same places |

**Layer mapping**

| Legacy layer key | Schema 4 |
|---|---|
| `kind` | `shape` (named variants are not inferred by the migrator; `trail` is kept in `modifiers`) |
| `layer`, `count`, `colors`, `material` | same |
| `fixed` | `fixedCount` |
| `at` present | `emitter: {type: point, at, offsetX: x, offsetY: y}`; `velocity: {speed, angle}` |
| `at` absent | `emitter: {type: area, x: x ?? 0, y: y ?? 0}`; `velocity: {x: vx, y: vy}` |
| `delay`, `life` | `timing.delay`, `timing.life` |
| `size` | `size` |
| `gravity`, `drag` | `forces.gravity`, `forces.drag` |
| `spring` | `motion: {type: spring, …}` (takes precedence, as it overrides last in the legacy interpreter) |
| `orbit: true`, `radius`, `spinRate` | `motion: {type: orbit, radius, spinRate}` (next precedence) |
| `wave`, `glide` | `motion: {type: wave, amplitude: wave[0..1], frequency: wave[2..3], glide}` |
| `trail`, `spin`, `flip`, `sway`, `swayRate`, `phase`, `bob`, `twinkle`, `beats`, `orient`, `facing` | `modifiers.*` |
| `reach`, `lit` | `beam.reach`, `beam.lit` |
| `points`, `segment`, `solid` | `stroke.points`, `stroke.segment`, `stroke.solid` |
| `spawn` | dropped (it documented intent only; the emitter type now carries it) |

Spans whose values are not consumed (for example `radius` without `orbit`) are dropped. This is safe because the draw
count per particle is fixed (20), so the random stream is unchanged.

**Proof obligation (M2 gate):** for each of the 55 shipped recipes and seeds {0, 1, 42, 2^63}, at intensities
subtle/normal/epic and on 3 stage sizes, `plan(legacy) == plan(migrate(legacy))` exactly.

Example: [`fire-and-smoke.v4.json`](../../recipes/examples/fire-and-smoke.v4.json) is the mapping applied by hand to
the shipped `fire_and_smoke`.

## Cross-platform compatibility

- A recipe is **portable** when every capability it uses has status `recipe` (or `degraded`) on every target platform.
  The validator reports `playable: {ios, web}`, and the Studio shows a badge.
- AI authoring (the [Skill](../ai/AUTHORING_SKILL.md)) uses only capabilities playable on the intended targets, and
  `validate_recipe` reports `playable` per platform ([MCP_SERVER](../ai/MCP_SERVER.md#validate_recipe)).
- Recipes that use iOS-only capabilities should declare a `requires.fallback` preset that is playable everywhere.

## Status

Mapping: **specified**; the Swift migrator is **implemented** (M2: `packages/ios/Sources/HaloFXCore/EffectRecipeMigration.swift`,
proved by `packages/ios/Tests/HaloFXCoreTests/RecipeMigrationTests.swift` over all 83 bundled recipes); the TypeScript one
is planned (M3). The matrix rows for Halo today are
verified ([audit §4](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#4-recipe-system-v)).
