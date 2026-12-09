# Halo App Integration

## Purpose

How the Halo app uses Halo FX after extraction: what stays in Halo, what moves, and how the Studio and custom recipes
fit into Halo's messaging.

## Responsibilities split

| Concern | Owner | Today (source) |
|---|---|---|
| Wire format `express.effect` | Halo | `HaloDomain/Interactive/EffectModule.swift` |
| Catalog metadata (emoji, fallback sentence, category, presentation, collections) | Halo | `HaloDomain/Interactive/EffectCatalog.swift` |
| When to play (live 120 s, seen 24 h, queue 3, played log 400) | Halo | `FeatureTimeline/EffectPlaybackCoordinator.swift`, `web/src/features/effects/playbackCoordinator.ts` |
| Picker, Express tab, cards | Halo | `FeatureTimeline/EffectPicker.swift`, `ExpressTab.swift`, `EffectViews.swift` |
| Persisted preferences | Halo | `HaloDomain/Ports/PreferencesPort.swift` |
| Studio UI | Halo ([ADR-0011](../decisions/ADR-0011-studio-in-halo-app.md)) | — (new) |
| Recipes, validation, composition, rendering, audio, haptics, presets, registry | **Halo FX** | `HaloDesignSystem/Components/Effects` |

## Integration flow

```mermaid
sequenceDiagram
  participant Sender as Sender (Halo)
  participant Wire as express.effect
  participant Rcv as Receiver timeline (Halo)
  participant Coord as EffectPlaybackCoordinator (Halo)
  participant FX as HaloFXEngine (Halo FX)
  Sender->>Wire: {effect, text, seed, intensity} (v1) or + recipe (v2, ≤ 32 KB)
  Wire->>Rcv: message event
  Rcv->>Coord: should play? (live window, seen, queue)
  Coord->>FX: play(id) or playRecipe(recipe) with reader preferences
  FX-->>Coord: EffectHandle (finished / refused(reason))
  Coord->>Rcv: mark played
```

## Catalog after extraction

Today the engine's `EffectRegistry` and the app's `EffectCatalog` are two lists kept equal by a test. After M1 the
Halo FX preset list (with the Capability Registry) is the source of ids; Halo's catalog adds only wire and UI metadata,
and a Halo test checks that every catalog id exists in `HaloFXLibrary`.

## Custom recipes in messages

[ADR-0013](../decisions/ADR-0013-custom-recipes-on-the-wire.md) (**Accepted**) adds `express.effect` v2 with an inline
recipe (initial limit 32 KB of canonical JSON), its `recipeHash` (the content hash, [RECIPE_INTEGRITY](../security/RECIPE_INTEGRITY.md)) and a catalog `fallback` id.
Receivers apply strict schema validation, the semantic rules and their tier's resource budgets; Halo moderates the
message and display text. The recipe runs only as declarative data in the runtime's fixed vocabulary; anything it
cannot play falls back. Saving, remixing, resharing, reporting and attribution display follow
[RECIPE_SHARING](../studio/RECIPE_SHARING.md) ([ADR-0018](../decisions/ADR-0018-recipe-ownership-attribution-and-sharing.md)).

## Migration steps in Halo

1. M1: replace `import HaloDesignSystem` effect usages with `HaloFXUI`; keep `EffectPlayer` as a deprecated typealias
   or wrapper for one release.
2. M1: freeze `Components/Effects` in Halo (changes go to `halo-fx` only), then delete it after the switch.
3. M3: Halo web replaces `web/src/features/effects` engine files with `@halo-fx/runtime-web`; keeps
   `playbackCoordinator.ts` and the React views.
4. M5: Studio screens ship in Halo behind a feature flag.

## Status

**Specified.** Nothing in Halo has changed yet.
