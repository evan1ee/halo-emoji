# Halo App Effects Engine — Architecture Audit

**Inspected:** `evan1ee/halo`, branch `feat/effect-modules`, commit `7404580` (2026-12-09), by reading the source.
**Scope:** everything that plays effects on iOS and the web, and the places where the app uses it.
**Labels:** **[V]** verified in the source (a path is given). **[O]** an observation drawn from verified facts.
**[R]** a recommendation (nothing marked [R] exists).

Paths starting with `Effects/` are under `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/`. Halo's
own design notes (44 Markdown files under `docs/effects/`) were read for intent. This audit states only what the code
confirms.

## 1. Summary

| Question | Answer |
|---|---|
| Is there an engine to extract? | **Yes.** iOS has a complete engine of about 15,600 lines in one folder ([§3](#3-ios-engine)). Its files import only Apple frameworks. No Halo module, Matrix code or design token is imported **[V]**. |
| Is there a recipe system? | **Yes, iOS only.** A JSON interpreter that reads schemas 1–3, validates recipes, and plays 55 shipped recipes ([§4](#4-recipe-system-v)). |
| Is there a multi-engine architecture? | **Partly.** Visual, audio and haptic engines are separate and share one clock and one immutable script. "Capability modules" add flow fields, procedural shapes, environment effects and shader passes ([§3.3](#33-capability-modules-v)). |
| Is there Metal? | **Partly.** A shared Metal context and an instanced soft-fill rasteriser exist. The rasteriser is **off for users** and only runs behind a launch argument. SwiftUI shader passes (`.metal`) are on ([§3.5](#35-gpu-and-metal-v)). |
| Is there a Web implementation? | **Yes, partial.** It hand-ports 119 of the 128 hand-written choreographies. It draws with Canvas 2D and plays sound through Web Audio. It has no recipe interpreter and no capability modules ([§5](#5-web-implementation-v)). |
| Is it validated? | Unit and golden tests on iOS (Simulator) and Vitest on the web. **No physical-device validation**: Halo's own reports mark it "PENDING" ([§7](#7-tests-and-validation-v)). |
| Biggest extraction risks | `SwiftUI.Color` inside the script model, static global registries, overloaded `trail` sub-shapes, Web logic duplicated by hand ([§9](#9-technical-debt-and-risks)). |

## 2. Where effects live

```mermaid
flowchart TB
  subgraph HaloCore["HaloCore (domain, Linux-testable)"]
    Catalog["HaloDomain/Interactive/EffectCatalog.swift<br/>EffectID, descriptors, categories, intensity"]
    Module["HaloDomain/Interactive/EffectModule.swift<br/>express.effect wire root: effect, text, seed, intensity"]
    Coord["HaloApplication/Timeline/InteractiveMessageCoordinator"]
    Prefs["HaloDomain/Ports/PreferencesPort<br/>effectSound, effectHaptics, reduce motion"]
  end
  subgraph HaloApple["HaloApple"]
    subgraph DS["HaloDesignSystem/Components/Effects (the engine)"]
      Engine["Engine/ 12 files, 5,855 lines"]
      Exp["Experience/ 6 files, 785 lines"]
      GPU["GPU/ 5 files, 969 lines"]
      Lib["Library/ 25 files, 6,764 lines"]
      Mods["Modules/ 9 files, 1,153 lines"]
      Sh["Shaders/EffectPasses.metal, 113 lines"]
      Res["Resources/EffectRecipes.json, 55 recipes, 265 KB"]
    end
    FT["FeatureTimeline: EffectPlaybackCoordinator,<br/>EffectViews, EffectPicker, ExpressTab"]
  end
  subgraph Web["web/ (React + Vite)"]
    WE["src/features/effects 24 files, 20,072 lines"]
    WD["src/domain/interactive/effect.ts (catalog, wire)"]
    Lab["effects-lab (capture tool)"]
  end
  Module --> Catalog
  FT --> DS
  FT --> Catalog
  Coord --> Module
  WE --> WD
```

**[V]** `HaloDesignSystem` depends only on `HaloFoundation` (`ios/Packages/HaloApple/Package.swift`), and the effects
files import only `SwiftUI`, `Foundation`, `AVFoundation`, `CoreHaptics`, `Metal`, `QuartzCore`, `CoreGraphics`,
`CoreText`, `UIKit` and `Observation`. **[O]** The engine can be lifted out without breaking a module boundary. The app
side (`FeatureTimeline`) uses only the public `EffectPlayer` view, `EffectRegistry.ids/contains`, and
`EffectSensoryPreferences`.

## 3. iOS engine

### 3.1 Pipeline [V]

```mermaid
flowchart LR
  ID["effect id"] --> Reg["EffectRegistry<br/>(128 hand-written + 55 recipes)"]
  Reg -->|compose closure| Stage["EffectStage<br/>seeded SplitMix, scale, intensity, tier"]
  Recipe["EffectRecipe (JSON)"] -->|perform| Stage
  Stage --> Script["EffectScript<br/>immutable, Sendable"]
  Script --> R["EffectRenderer (Canvas)<br/>+ EffectPassLayer (shaders)<br/>+ EffectMetalRenderer (off)"]
  Script --> A["EffectAudioEngine<br/>offline synthesis → AVAudioPlayerNode"]
  Script --> H["EffectHapticsEngine<br/>CHHapticPattern"]
  Session["ExperienceSession + ExperienceClock"] --> R
  Session --> A
  Session --> H
```

- `EffectPlayer` (`Engine/EffectPlayer.swift`) is the public SwiftUI view. Its parameters are `effect` id, `seed`,
  `intensity` (`subtle | normal | epic`), an optional `message`, `EffectSensoryPreferences`, `interactive` and `onFinished`.
  It builds the show off the main thread and rebuilds it when the layout size settles. It pauses when the scene goes
  inactive and calls `onFinished` once.
- `EffectStage` (`Engine/EffectStage.swift`) is the composition API. Positions are relative to the stage. `scale = min(w,h)/390`.
  Counts scale with intensity (0.55 / 1 / 1.3). Every random draw comes from one `SplitMix` stream.
- `EffectScript` (`Engine/EffectScript.swift`) is the compiled show: `back/light/front` particles, text particles,
  flashes, shakes, vignettes, cues, haptics, light cones, backdrop, timeline, passes, tier, interactions, poster time and
  variation. Its finishing initializer sorts cues and haptics, applies variation, fits passes to the tier, clamps lives to
  `maximumDuration = 5 s`, thins small particle kinds deterministically for Low Power, and adds text formation.
- **Closed-form motion.** `Particle.position(at:)` is a pure function of age. There are 10 motions: ballistic with drag,
  orbital with analytic infall, homing, bounce, spring, figure-eight, bezier, wave, glide and gust, plus `track`
  (replays baked paths). Modifiers are sway (two harmonics), bob, spin, flip, orient-to-path, twinkle and beats.
  **[O]** As a result, any frame can be drawn at any time. Renders are scrubbable and deterministic, and a frame costs a
  few operations per particle.

### 3.2 Vocabulary [V]

| Axis | Values | Source |
|---|---|---|
| Particle kinds | 29: spark, comet, flash, confetti, glyph, balloon, flake, star, smoke, glow, heart, bubble, butterfly, drop, ring, burst, shard, flame, note, stroke, orb, bokeh, pixel, hex, bolt, ray, ribbon, beam, arc | `EffectScript.Particle.Kind`, `EffectRecipe.kinds` |
| Layers | `back` (normal), `light` (additive), `front` (normal), plus a per-kind drawable table | `EffectRecipe.drawable` |
| Materials | combustion, ember, billow, paper, foil, dust, defocus | `EffectRecipe.materials` |
| Washes | backdrop, vignette, flash, shake | `EffectRecipe` |
| Sounds | 52 synthesised cue kinds and 4 acoustic spaces. No audio files are bundled | `EffectScript.Cue.Kind`, `EffectAudioEngine` |
| Haptics | tap, thud, swell, flutter, pulse; schema 3 adds impact (5 styles), rumble, ramp and pattern | `EffectRecipe`, `EffectRecipe+Experience` |
| Gestures | tap, longPress, drag | `Experience/EffectInteraction.swift` |

### 3.3 Capability modules [V]

`Modules/EffectCapabilityModule.swift` defines `protocol EffectCapabilityModule` with a `Block` type, `name`,
`schemaVersion`, `cost(_:on:)` and `compose(_:on:)`. `EffectStage.compose(_:_:)` checks the declared cost against the
tier budget and skips a block that would exceed it. Modules run **at build time**. A simulated path is stored as a
`ParticleTrack` (sampled at 30 Hz as Float pairs and replayed with Catmull-Rom), so the frame stays a pure function of time.

| Module | Operators | File |
|---|---|---|
| Field & Flow | curl noise, Rankine vortices, attractors, wind, coupling | `FlowFieldModule.swift` |
| Shape & Growth | branch, fragments, morph, helix, ring | `ShapeGrowthModule.swift` |
| Environment | accumulate (settling on a ground line), frost, sky | `EnvironmentModule.swift` |
| Light & Surface | 10 passes: swirl, lens, shockwave, ripple, shimmer, fog, ring, sky, tint, dissolve. Stages: distort, generate behind/front, color | `LightSurfaceModule.swift`, `Shaders/EffectPasses.metal`, `Engine/EffectPassLayer.swift` |
| Choreography | acts, beats, keyframed curves (6 eases), named curve refs, time remap | `EffectChoreography.swift` |
| Budget and quality | `EffectCost` (peak particles, peak soft-fill area, track samples), `EffectBudget.standard` (500 / 12 screens / 60,000), tiers mobile/high/experimental scaling ×0.6/×1.0/×1.4. The tier is resolved from GPU family, thermal state and Low Power | `EffectBudget.swift`, `EffectQuality.swift` |
| Noise | 3-D value noise, fBm, `derive(seed, salt)`, with a float32 twin in Metal | `EffectNoise.swift` |

### 3.4 Experience layer [V]

- `ExperienceSession` (`@MainActor @Observable`) runs the phases `idle → preparing → playing ⇄ paused → finished | cancelled`.
  It resolves modalities from the reader's preferences and the system state (Reduce Motion, other audio playing, haptic
  hardware). It prepares only the engines it needs, starts them `lead = 0.05 s` ahead on one clock, applies preference
  changes mid-show, turns gestures into responses, and releases everything at the end.
- `ExperienceClock` runs on `CACurrentMediaTime` host time, never the wall clock. Pausing shifts the origin.
- `EffectVariation` is variation by named streams. One seed feeds `visual`, `playback`, `event`, `temporal`, `audio`,
  `haptic` and `interaction`, each derived with `EffectNoise.derive(seed, salt)`. Profiles (8 families) carry bounds
  limited by hard ceilings, and a variation value is versioned and Codable.
- `EffectSensoryPreferences` holds sound, haptics, reduceMotion, volume, hapticIntensity, visual level (subtle/balanced/full)
  and efficientQuality.
- Reduce Motion shows a still "poster" frame (`quality.poster`) that fades in and out.

### 3.5 GPU and Metal [V]

- `GPU/EffectGPU.swift` is the single shared device and queue, with locked buffer pools (power-of-two buckets from 4 KB)
  and texture pools. It also detects the GPU family.
- `GPU/EffectMetalRenderer.swift` draws soft fills (glows, smoke, bokeh, sparks and the light layer) with instanced SDF
  quads. The shader is compiled at runtime from source. **It is gated by `-HaloEffectsMetal`
  (`onScreenEnabled`), so users do not see it.** Halo's GPU plan says it stays off until device timing passes.
- `GPU/EffectFrameStats.swift` keeps rolling percentiles and an over-budget streak (default budget 8 ms). No adaptive
  controller consumes it yet **[O]**.
- The SwiftUI stitchable-shader passes in `EffectPasses.metal` are on wherever the tier keeps them.

### 3.6 Audio and haptics [V]

- **Audio:** `EffectAudioEngine` (iOS only) synthesises every cue offline into one stereo 44.1 kHz buffer, with panning
  and room echo, before the show starts. It plays the buffer with one `AVAudioPlayerNode`, plus a second node for live
  interaction sounds. It uses the `.ambient` category with `.mixWithOthers`, stays silent if other audio is playing, and
  stops quietly on interruption.
- **Haptics:** `EffectHapticsEngine` merges explicit haptics with beats derived from cues into one
  `CHHapticAdvancedPatternPlayer` pattern. Minimum spacing is 0.08 s (0.045 s fast) and the cap is 28 events. The
  recipe-level comfort budget is ∑ intensity × seconds ≤ 1.2 for continuous events.

### 3.7 Library [V]

There are 128 hand-written choreographies in `Library/**` (Swift closures on `EffectStage`) and 55 recipes in
`EffectRecipes.json`: 47 at schema 1 and 8 at schema 3. All 183 are registered in `EffectRegistry` and described in
`HaloDomain.EffectCatalog`, and a test keeps the two lists the same.

## 4. Recipe system [V]

`Engine/EffectRecipe.swift` and `EffectRecipe+Experience.swift`.

| Schema | Adds | Shipped |
|---|---|---|
| 1 (absent key) | layers, washes, cues, motifs, haptics, glyphs, text profile, space | 47 |
| 2 | `timeline`, `fields`, `shapes`, `environment`, `passes` | 0 (a schema 2 recipe must declare it) |
| 3 | name/version/category/summary, `audio` and `haptic` tracks, `interaction`, `variation`, `quality.poster`, `requires`, `loop` | 8 |

What is strong, and Halo FX keeps it:

- **Validation before play.** `problems` resolves every name and shape rule. `EffectRecipeBook.recipes` drops any recipe
  with problems, so the engine never plays half a recipe. A test fails if any shipped recipe has problems.
- **Draw-order contract.** Each layer particle draws exactly 20 random numbers in a fixed order (`EffectStage.sample`),
  so adding a field never moves another particle. Modules run after layers in a fixed order. Sound and touch draw from
  their own streams.
- **Units that do not depend on the platform:** stage fractions, design points, seconds.

Limits:

- Keys are flat and stringly typed, and `layer.kind` overloads `trail` as a sub-shape selector (confetti, orb,
  butterfly and pixel have hidden variants).
- Legacy `cues` draw from the **visual** stream, while schema 3 audio tracks draw from the audio stream. A migration
  must keep the two forms apart to stay bit-identical ([RECIPE_COMPILATION](../recipes/RECIPE_COMPILATION.md)).
- There is no JSON Schema, no capability discovery, and no content identity (hash).
- There is no Web interpreter, so the 55 recipes play on iOS only.

## 5. Web implementation [V]

`web/src/features/effects` has 24 files and 20,072 lines.

- `effectScript.ts`, `buildScript.ts`, `effectRenderer.ts` (Canvas 2D, `getContext('2d')`), `effectAdvanced.ts`,
  `effectTextFormation.ts`, `effectAudio.ts` (Web Audio, the same 52 voices), and `effectHaptics.ts`
  (`navigator.vibrate`, best effort).
- `splitMix.ts` and `experienceCore.ts` are BigInt ports of SplitMix64, noise, stream derivation and variation. They
  are proven against the same conformance vectors as iOS (`docs/effects/experience/conformance/experience_core_v1.json`,
  `experienceCore.test.ts`).
- `library/*.ts` holds 119 choreographies, ported by hand. Missing compared with iOS: `baby_arrival`, `blow_candles`,
  `genie_lamp`, `lighthouse`, `morning_fog`, `paper_cranes`, `puzzle_piece`, `sun_after_rain`, `umbrella`.
- The vocabulary matches iOS: 29 kinds, 10 motions (no `track`), 7 materials, 52 sounds, 5 haptic kinds, 4 spaces.
- **Missing:** the recipe interpreter (so 0 of 55 recipes play), capability modules, passes, quality tiers, WebGPU and
  WebGL. The web tests are not run in Halo's CI workflows **[V: `.github/workflows`]**.

**[O]** On the web, cross-platform consistency rests on porting each file by hand, line for line. That cost grows with
every effect. Recipes plus conformance vectors remove it.

## 6. App integration points [V]

| Concern | Where | Stays in Halo? |
|---|---|---|
| Wire format `express.effect` v1: `{effect, text ≤200, seed: UInt32?, intensity 1–3?}`. Seed falls back to FNV-1a of the event id | `HaloDomain/Interactive/EffectModule.swift` | Yes |
| Catalog: emoji, fallback sentence, category (7), presentation (inline/full-screen), collections, classics | `HaloDomain/Interactive/EffectCatalog.swift` | Yes |
| When to play: live window 120 s, seen window 24 h, queue of 3, inline vs full-screen, played-log of 400 ids | `FeatureTimeline/EffectPlaybackCoordinator.swift`, `web/src/features/effects/playbackCoordinator.ts` | Yes |
| Picker, Express tab, effect card views | `FeatureTimeline/EffectPicker.swift`, `ExpressTab.swift`, `EffectViews.swift` | Yes |
| Persisted sensory preferences | `HaloDomain/Ports/PreferencesPort.swift` | Yes (the engine only reads them) |

**[O]** The seam is clean. The app decides *what* and *when*, and the engine decides *how*. The one leak: the engine's
registry and the app's catalog are two lists that a test keeps equal. After extraction, the engine's Capability Registry
and preset list become the source, and the app catalog adds only wire and UI metadata.

## 7. Tests and validation [V]

| Suite | Tests (approx.) | Covers |
|---|---:|---|
| `HaloDesignSystemTests/EffectScriptTests` | 20 | motion, determinism, finishing |
| `EffectCinematicTests` | 19 | timeline, passes, modules |
| `ExperienceEngineTests` | 15 | session lifecycle, modality resolution |
| `EffectVariationTests` | 13 | streams, profiles, conformance vectors |
| `EffectMetalRendererTests` | 12 | offscreen Metal vs Canvas |
| `EffectAdvancedTests`, `EffectModuleTests`, `EffectGPUTests`, `EffectExpansionTests`, `EffectRecipeTests` | 31 | materials, modules, pools, recipes valid |
| `EffectSimilarityCensusTests`, `EffectRenderEvidenceTests` | 2 | visual census, evidence renders |
| `FeatureTimelineTests/EffectCardRenderTests`, `InteractiveTimelineTests` | — | app integration |
| Web Vitest (`effectsEngine`, `effectAdvanced`, `experienceCore`) | 34 | ports and conformance |

The iOS suites run on the iOS Simulator in `macos-build.yml`. **Physical-device validation is pending** for frame time,
audio/haptic sync and Metal timing (`HALO_EFFECTS_FINAL_RELEASE_ACCEPTANCE.md` §F,
`docs/effects/experience/README.md`). One device benchmark snapshot exists
(`docs/effects/audit/evidence/device_perf_iphone16.json`). It is what calibrated `EffectBudget` (frame cost follows
soft-fill area, not particle count).

## 8. Classification (summary)

The full file-by-file table is in [MIGRATION_PLAN §3](../integration/MIGRATION_PLAN.md#3-classification).

| Class | Items |
|---|---|
| **Extract** | Script model and motion, stage, SplitMix, noise, recipe interpreter, modules, budget and quality, variation, clock, session, interaction, renderer, advanced materials, text formation, passes and shader, GPU context and Metal renderer, audio and haptics engines, 128 choreographies, 55 recipes, effect tests, conformance vectors, Web effects core |
| **Refactor** | `SwiftUI.Color` in the plan; static `EffectRegistry` and `EffectRecipeBook`; `trail` sub-shapes; Metal launch-argument flag; variation family guessed from id keywords; `maximumDuration` on the view; `Bundle.module` recipe loading |
| **Retain** | Wire module, catalog, playback coordinator, played log, picker and card UI, preference persistence, Web domain catalog and React views |
| **Replace** | Canvas-only Web renderer (→ WebGPU/WebGL 2, Canvas 2D kept as fallback), `navigator.vibrate` shim (→ capability-reported haptics). Hand-ported Web choreographies are kept as native web presets ([ADR-0014](../decisions/ADR-0014-hybrid-native-and-recipe-effects.md)) |
| **Defer** | Metal renderer on by default, live GPU simulation, 3D, external assets, a Web port of passes |

## 9. Technical debt and risks

| # | Item | Evidence | Impact | Remedy |
|---|---|---|---|---|
| D1 | The plan holds `SwiftUI.Color` | `EffectScript.Particle.color: Color`, `import SwiftUI` in `EffectScript.swift`, `EffectRecipe.swift` | The core cannot compile without SwiftUI (no Linux CI, no server-side compiler) | RGBA value type in `HaloFXCore`; convert at render time (M1) |
| D2 | Static global registries | `EffectRegistry.definitions`, `EffectRecipeBook.recipes` are `static let` | Recipes cannot be registered at runtime (`register(id:recipe:)`) | An instance `EffectLibrary` with presets plus registered recipes (M1) |
| D3 | `trail` overloads the sub-shape | `EffectScript.Particle.trail` doc comment; renderer switches | AI and Studio cannot discover shapes | Named variants in the registry (`shape.confetti.petal`) mapped to the legacy index (M2) |
| D4 | Web duplicated by hand | 119 hand-ported files and "keep the two in step" comments | Drift, double cost per effect, 9 effects missing | Plan-hash conformance for presets on both platforms; new and missing effects as recipes; native presets kept ([ADR-0014](../decisions/ADR-0014-hybrid-native-and-recipe-effects.md)) |
| D5 | Metal behind a launch argument | `EffectMetalRenderer.onScreenEnabled` | No production path to turn it on | `HaloFXConfiguration.renderer` (M1), default on after device timing (M6) |
| D6 | Variation family guessed from the id | `EffectVariationProfile.family(of:)` matches substrings | Renaming an id changes its variation | Profile declared in recipe metadata, or the registry for presets (M2) |
| D7 | No device validation | Acceptance report §F | Budgets calibrated on one snapshot; sync unproven | Device lab gate in M2 |
| D8 | Web tests not in CI | Halo workflows | Regressions in the port go unseen | `halo-fx` CI runs Web tests from M3 |
| D9 | Custom recipes cannot travel | `EffectModule.Root` carries only a catalog id | Studio sharing needs a new wire form | [ADR-0013](../decisions/ADR-0013-custom-recipes-on-the-wire.md) |
| R1 | Determinism across languages | float `exp/sin` can differ by ulps between Swift and JS | Plans can be equal in structure but differ in the last bits | Compare plans with tolerance; hash only integer-quantised values ([CROSS_PLATFORM_VALIDATION](../quality/CROSS_PLATFORM_VALIDATION.md)) |
| R2 | Extraction churn while Halo ships | Active branch | Merge conflicts | Extract with history, freeze `Components/Effects` in Halo during M1, one-way sync |

## 10. Reused unchanged by Halo FX

These are not redesigned. They are written into the specification because they are proven:

1. The execution model: precompose → immutable plan → `frame = f(plan, t)` ([ADR-0003](../decisions/ADR-0003-precomposed-deterministic-execution-plan.md)).
2. SplitMix64, value noise, `derive(seed, salt)` and the named streams, with their conformance vectors ([ADR-0006](../decisions/ADR-0006-seeded-stream-variation.md)).
3. The recipe vocabulary, units, draw-order contract and validation-before-play ([ADR-0004](../decisions/ADR-0004-recipe-v4-with-legacy-migrator.md)).
4. Capability modules as build-time composers with declared cost ([ADR-0012](../decisions/ADR-0012-simulation-tiers.md)).
5. Separate modality engines on one host clock, and the reader-first preference rules ([ADR-0007](../decisions/ADR-0007-independent-modality-engines-one-clock.md)).
6. Budgets and tiers (500 particles, 12 screens of soft fill, ×0.6/×1.0/×1.4).
