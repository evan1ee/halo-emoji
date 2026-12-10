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
  subgraph Author["Author's machine (ADR-0029)"]
    CC["Claude Code<br/>+ halo-fx-author Skill"]
    MCP["Halo FX MCP server<br/>validate · render · inspect · profile · publish"]
  end
  RepoLib[("Recipe Library<br/>recipes/library/")]
  subgraph Cloud["Cloud"]
    Matrix["Matrix homeserver"]
  end
  Spec[("spec/: Recipe schema,<br/>Capability Registry,<br/>conformance vectors")]
  Timeline --> API
  Studio --> API
  Studio <--> Store
  API --> RecipeEngine --> Orchestrator
  Orchestrator --> Visual & Audio & Haptic
  Library --> RecipeEngine
  CC <--> MCP
  MCP -->|real renderer| RecipeEngine
  MCP -->|approved| RepoLib
  RepoLib -. ships as presets / recipes .-> Library
  Timeline <--> Matrix
  Spec -. generated into / checked by .-> RecipeEngine
  Spec -. loaded by .-> MCP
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
| **AI authoring** (Claude Code, `halo-fx-author` Skill, Halo FX MCP server) | Brief → designed, validated, rendered, inspected and refined recipe; publishing with approval | Generate code; render with anything but the engine; run as a service | [AI_ARCHITECTURE](../ai/AI_ARCHITECTURE.md) |
| **Halo app** | When to play, wire format, catalog UI, Studio UI, persistence, sharing | Render effects itself | [HALO_APP_INTEGRATION](../integration/HALO_APP_INTEGRATION.md) |

## Main flows

**Play a preset or a received recipe (offline).** The app calls `play(id or recipe, seed, intensity)`. The Recipe
Engine resolves the preset or validates the recipe, then compiles it off the main thread. The orchestrator resolves
modalities, prepares the engines and starts them at `t0`. Engines read the plan each frame or at schedule time.
`onFinished` fires once.

**Author a recipe with AI (on the author's machine).** Claude Code, guided by the `halo-fx-author` Skill, turns a
brief into a design note and a recipe, then uses the Halo FX MCP server to validate it, render it with the real
engine, inspect the frames, refine and profile it. After a human approves, `publish_recipe` writes it and its report to
the Recipe Library; it ships through review like any other recipe and every runtime validates it again before
playing ([ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)).

**Author a recipe by hand (in the Studio).** The Studio edits a draft, validates every change on device and previews
it through the runtime. It saves to the app's library. Playback is offline.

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
| AI authoring (Skill, MCP server, render host) | **Specified** ([ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)); M4 |
| Studio | **Specified**; M5 |

## Extension points

New capability modules (the `EffectCapabilityModule` contract); new render backends behind the visual engine
interface; new modalities (such as light on connected devices) as new engines under the orchestrator; new MCP tools that expose
existing engine functions.
