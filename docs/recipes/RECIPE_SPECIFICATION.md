# Recipe Specification (schema 4)

## Purpose

An **Effect Recipe** is a declarative JSON document that describes a complete multimodal experience: what is drawn,
how it moves, what is heard and felt, when, how it may vary, and what it needs. It is the one contract between
authors (people, the AI, the Studio) and runtimes (iOS, Web).

- Structure: [`spec/recipe/v4/recipe.schema.json`](../../spec/recipe/v4/recipe.schema.json) ([RECIPE_SCHEMA](RECIPE_SCHEMA.md))
- Meaning of names: [`spec/capabilities/registry.json`](../../spec/capabilities/registry.json) ([CAPABILITY_REGISTRY](../ai/CAPABILITY_REGISTRY.md))
- Validity: [RECIPE_VALIDATION](RECIPE_VALIDATION.md)
- Execution: [RECIPE_COMPILATION](RECIPE_COMPILATION.md)

## Units (unchanged from Halo)

| Quantity | Unit |
|---|---|
| Positions (`x`, `y`, `at`, points) | fractions of the stage width / height (0…1; outside is off-stage) |
| Sizes, speeds, distances, gravity | design points on a 390-point-wide stage, scaled by `min(w, h) / 390` |
| Times | seconds of show time, or TimeRefs |
| Angles | radians, screen space (y down) |
| Colours | sRGB `[r, g, b(, a)]` in 0…1, or `#RRGGBB(AA)` |
| Spans | `n` or `[low, high]`, drawn uniformly |

## Document structure

```mermaid
flowchart TB
  R["recipe"] --> F["format: halo-fx.recipe · schema: 4 · id"]
  R --> M["meta: name, summary, category, tags, revision,<br/>author, lineage, sharing, origin"]
  R --> Q["requires: runtime, registry, capabilities, audio, haptics, fallback"]
  R --> S["stage: space, loop, backdrop"]
  R --> T["timeline: acts, beats, remap"]
  R --> V["visual: glyphs, text, layers, fields, shapes, environment, passes, washes"]
  R --> A["audio: gain, cues*, motifs*, tracks"]
  R --> H["haptics: gain, beats*, tracks"]
  R --> I["interaction: tap / longPress / drag rules"]
  R --> Va["variation: profile + bounded overrides"]
  R --> Qu["quality: poster, minimumTier"]
  R --> X["extensions (ignored) · assets (reserved, empty)"]
```

`*` marks the legacy-compatible forms, which draw from the visual stream; new recipes use `tracks`.

### Layers (particle emitters)

```json
{
  "id": "burst",
  "shape": "spark",
  "layer": "light",
  "count": 90,
  "colors": ["#4FD8FF", "#FFFFFF"],
  "emitter": { "type": "point", "at": [0.5, 0.5] },
  "velocity": { "speed": [160, 420], "angle": [0, 6.283] },
  "timing": { "start": { "at": "pop" }, "delay": [0, 0.08], "life": [0.8, 1.6] },
  "size": [1.5, 3.5],
  "forces": { "gravity": 40, "drag": 1.6 },
  "motion": { "type": "ballistic" },
  "modifiers": { "trail": [0.08, 0.16], "twinkle": true },
  "material": "ember"
}
```

| Key | Meaning |
|---|---|
| `shape` | `kind` or `kind.variant` from the registry (`shape.*`). It must be drawable on `layer` |
| `layer` | `back` (normal blend), `light` (additive), `front` (normal) |
| `count`, `fixedCount` | Particles; scaled by intensity unless `fixedCount` |
| `emitter` | `area {x, y}` (spawn anywhere in the span), `point {at, offsetX?, offsetY?}` (offsets in design points), `touch` (interaction only) |
| `velocity` | area: `x`, `y` (points/s). point and touch: `speed`, `angle` |
| `timing` | `start` (TimeRef, added to every delay), `delay`, `life` |
| `motion` | `ballistic` (default), `wave {amplitude, frequency, glide?}`, `orbit {radius, spinRate}`, `spring {to, stiffness, damping}` |
| `modifiers` | `trail`, `spin`, `flip`, `sway`, `swayRate`, `phase`, `bob`, `twinkle`, `beats`, `orient`, `facing` |
| `beam`, `stroke` | Kind-specific blocks (`beam.reach/lit`; `stroke.points/segment/solid`) |

### Modules, passes, washes

`fields` (Field & Flow), `shapes` (branch, fragments, morph, helix, ring), `environment` (accumulate, frost, sky),
and `passes` (10 kinds) keep their Halo block shapes. Particle-carrying blocks embed a schema 4 layer. See
[MULTI_ENGINE_ARCHITECTURE](../architecture/MULTI_ENGINE_ARCHITECTURE.md) and [Halo audit §3.3](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#33-capability-modules-v).

### Audio, haptics, interaction, variation, quality

Specified in [EVENT_SYSTEM](../multimodal/EVENT_SYSTEM.md), [AUDIO_ENGINE](../multimodal/AUDIO_ENGINE.md),
[HAPTIC_ENGINE](../multimodal/HAPTIC_ENGINE.md), [VARIATION_SYSTEM](../multimodal/VARIATION_SYSTEM.md) and
[TIMELINE_SYSTEM](../multimodal/TIMELINE_SYSTEM.md).

## Identity

- `id`: stable across revisions. Presets use bare ids matching Halo's wire ids; others are namespaced (`user.`, `ai.`, `example.`).
- `meta.revision`: bumps on every saved edit by the author.
- **Ownership** ([ADR-0018](../decisions/ADR-0018-recipe-ownership-attribution-and-sharing.md)): `meta.author` (a pseudonymous Creator ID,
  `builtin` or `anonymous`; never an account identifier, [ADR-0021](../decisions/ADR-0021-pseudonymous-creator-identity.md)),
  `meta.parentHash` and `meta.rootHash`, `meta.lineage` (every ancestor, oldest first, with id, revision, author,
  relation, permission, hash and copied signature), a top-level `signature` (Ed25519, M5) and
  `meta.sharing.permission` (`public`, `remix-restricted`, `recipient-only`). These are metadata: the compiler never
  reads them. Details: [RECIPE_SHARING](../studio/RECIPE_SHARING.md).
- **Content hash** (implemented in `tools/spec-check/src/integrity.mjs`): SHA-256 of the RFC 8785 canonical JSON,
  excluding `$schema` and the top-level `signature`. Used for caching, deduplication, lineage, blocking and the wire
  ([RECIPE_INTEGRITY](../security/RECIPE_INTEGRITY.md)). It identifies bytes; it does not establish who made a recipe.

## Examples

- [`fire-and-smoke.v4.json`](../../recipes/examples/fire-and-smoke.v4.json): a hand translation of a shipped schema 3 recipe.
- [`energy-pulse.v4.json`](../../recipes/examples/energy-pulse.v4.json): acts, beats, curves, a ring with a shockwave
  that follows it, audio variants, haptic patterns, interaction, variation and a poster.
- [`minimal.v4.json`](../../recipes/examples/minimal.v4.json): the smallest useful recipe.

## Design decisions

- **Structure in the schema, vocabulary in the registry.** A new shape never changes the schema ([ADR-0005](../decisions/ADR-0005-capability-registry.md)).
- **Closed objects.** Unknown keys are errors (except under `extensions`). A typo is a validation failure, not a
  silently ignored field. This is Halo's "a typo is a test failure" rule.
- **Bounded sizes.** Every array has a `maxItems`. Recipes are capped at 256 KB ([SECURITY_MODEL](../security/SECURITY_MODEL.md)).
- **No code, no URLs.** `assets` is reserved and empty.

## Status

Schema 4: **specified**, with a JSON Schema and a reference validator (`tools/spec-check`). Runtime support: **M2 (iOS),
M3 (Web)**. Schemas 1–3: **implemented in Halo**.

## Extension points

Additive minor versions (for example `visual.scene3d`, more motion variants, `physics` and `fluid` blocks) with a
`requires.runtime` floor ([RECIPE_VERSIONING](RECIPE_VERSIONING.md)).
