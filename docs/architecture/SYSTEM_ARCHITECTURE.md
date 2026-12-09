# System Architecture

## Purpose

This document is the top-level map of Halo FX: its parts, their boundaries and how data flows between them. The
detailed documents are linked from each section.

## Context

```mermaid
flowchart TB
  subgraph Clients["Client devices (offline-capable)"]
    subgraph HaloApp["Halo app (iOS / Web)"]
      Timeline["Chat timeline<br/>EffectPlaybackCoordinator"]
      Studio["Studio page"]
      Store[("Recipe library<br/>(app storage)")]
    end
    subgraph Runtime["Halo FX Runtime (SwiftPM / npm)"]
      API["Public API<br/>play · playRecipe · register · preview · stop"]
      RecipeEngine["Recipe Engine<br/>parse · migrate · validate · compile"]
      Orchestrator["Experience Orchestrator<br/>clock · lifecycle · preferences"]
      Visual["Visual engine<br/>Canvas / Metal · WebGPU / WebGL2"]
      Audio["Audio engine<br/>AVAudioEngine · Web Audio"]
      Haptic["Haptic engine<br/>Core Haptics · Vibration"]
      Library["Preset library"]
    end
  end
  subgraph Cloud["Cloud"]
    AIS["Halo FX AI Authoring Service<br/>(TypeScript)"]
    LLM["Model provider(s)"]
    Matrix["Matrix homeserver"]
  end
  Spec[("spec/: Recipe schema,<br/>Capability Registry,<br/>conformance vectors")]
  Timeline --> API
  Studio --> API
  Studio --> AIS
  Studio <--> Store
  API --> RecipeEngine --> Orchestrator
  Orchestrator --> Visual & Audio & Haptic
  Library --> RecipeEngine
  AIS --> LLM
  Timeline <--> Matrix
  Spec -. generated into / checked by .-> RecipeEngine
  Spec -. loaded by .-> AIS
```

## Components and responsibilities

| Component | Responsibility | Never does | Doc |
|---|---|---|---|
| **Specification** (`spec/`) | Defines recipe structure, capabilities, limits and conformance vectors | Contains code | [RECIPE_SPECIFICATION](../recipes/RECIPE_SPECIFICATION.md), [CAPABILITY_REGISTRY](../ai/CAPABILITY_REGISTRY.md) |
| **Recipe Engine** | Parse, migrate (1–3 → 4), validate (structure, semantics, platform), compile to an Execution Plan | Draw, play sound, touch the network | [RECIPE_COMPILATION](../recipes/RECIPE_COMPILATION.md) |
| **Experience Orchestrator** | Lifecycle, the shared clock, modality resolution, interaction responses, pausing | Compose content | [EXPERIENCE_ORCHESTRATION](../multimodal/EXPERIENCE_ORCHESTRATION.md) |
| **Visual / Audio / Haptic engines** | Render one modality of the plan against the clock, on native APIs | Talk to each other | [RENDERING_ARCHITECTURE](../rendering/RENDERING_ARCHITECTURE.md), [AUDIO_ENGINE](../multimodal/AUDIO_ENGINE.md), [HAPTIC_ENGINE](../multimodal/HAPTIC_ENGINE.md) |
| **Preset library** | Built-in effects (hand-written choreographies and recipes) | Depend on app catalogs | [RECIPE_LIBRARY](../studio/RECIPE_LIBRARY.md) |
| **Public API** | A stable surface for apps | Expose engine internals | [IOS_INTEGRATION](../integration/IOS_INTEGRATION.md), [WEB_INTEGRATION](../integration/WEB_INTEGRATION.md) |
| **AI Authoring Service** | Language → recipe, evolve, vary, compose, optimise, validate | Generate code; render | [AI_ARCHITECTURE](../ai/AI_ARCHITECTURE.md) |
| **Halo app** | When to play, wire format, catalog UI, Studio UI, persistence, sharing | Render effects itself | [HALO_APP_INTEGRATION](../integration/HALO_APP_INTEGRATION.md) |

## Main flows

**Play a preset or a received recipe (offline).** The app calls `play(id or recipe, seed, intensity)`. The Recipe
Engine resolves the preset or validates the recipe, then compiles it off the main thread. The orchestrator resolves
modalities, prepares the engines and starts them at `t0`. Engines read the plan each frame or at schedule time.
`onFinished` fires once.

**Author a recipe (online, then offline).** The Studio sends a prompt and an optional current recipe to the AI service.
The service builds context from the registry, generates under the schema, validates, repairs and returns
`{recipe, diagnostics, capabilities, playable}`. The Studio validates again locally and previews through the runtime.
It saves to the app's library. Playback from then on is offline.

## Cross-cutting decisions

- Determinism and the execution plan: [ADR-0003](../decisions/ADR-0003-precomposed-deterministic-execution-plan.md), [ADR-0006](../decisions/ADR-0006-seeded-stream-variation.md).
- One spec, native backends: [ADR-0002](../decisions/ADR-0002-ios-first-native-backends.md).
- Security: recipes are data; validation runs at every boundary ([SECURITY_MODEL](../security/SECURITY_MODEL.md)).
- Performance: budgets are checked at compile time, and tiers are resolved per show ([PERFORMANCE_BUDGETS](../performance/PERFORMANCE_BUDGETS.md)).

## Status

| Part | Status |
|---|---|
| Specification artifacts and reference validator | **Implemented here** (`spec/`, `tools/spec-check`) |
| Recipe Engine, orchestrator, engines, presets (iOS) | **Implemented in Halo**; extraction at M1, schema 4 at M2 |
| Same (Web) | **Partly implemented in Halo** (no recipes, no modules); M3 |
| Public API as specified | **Specified**; M2 (iOS), M3 (Web) |
| AI service | **Specified**; M4 |
| Studio | **Specified**; M5 |

## Extension points

New capability modules (the `EffectCapabilityModule` contract); new render backends behind the visual engine
interface; new modalities (such as light on connected devices) as new engines under the orchestrator; new authoring
clients of the AI API.
