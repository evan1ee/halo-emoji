# Module Architecture

## Purpose

This document defines the packages, their responsibilities and the dependency rules between them. Directories for
modules that do not exist yet hold only a `README.md` ([CONTRIBUTING](../../CONTRIBUTING.md#repository-layout)).

## Package graph

```mermaid
flowchart BT
  spec[("spec/<br/>schema · registry · vectors")]
  subgraph iOS["packages/ios — Swift package HaloFX"]
    Core["HaloFXCore<br/>Foundation only"]
    Lib["HaloFXLibrary"]
    Vis["HaloFXVisual<br/>SwiftUI · Metal · CoreText"]
    Aud["HaloFXAudio<br/>AVFoundation"]
    Hap["HaloFXHaptics<br/>CoreHaptics"]
    Run["HaloFXRuntime"]
    UI["HaloFXUI<br/>SwiftUI views"]
    Lib --> Core
    Vis --> Core
    Aud --> Core
    Hap --> Core
    Run --> Core & Lib & Vis & Aud & Hap
    UI --> Run
  end
  subgraph Web["packages/web — npm @halo-fx/*"]
    WSpec["@halo-fx/spec"]
    WCore["@halo-fx/core<br/>no DOM"]
    WLib["@halo-fx/library"]
    WRun["@halo-fx/runtime-web<br/>canvas2d · webgl2 · webgpu · audio · haptics"]
    WReact["@halo-fx/react"]
    WCore --> WSpec
    WLib --> WCore
    WRun --> WCore & WLib
    WReact --> WRun
  end
  subgraph Svc["services/ai-authoring"]
    AI["ai-authoring"]
  end
  Core -.bundles.-> spec
  WSpec -.packages.-> spec
  AI --> WCore
```

## Responsibilities

| Module | Contents (and their origin in Halo) | Forbidden dependencies |
|---|---|---|
| **HaloFXCore** | Recipe model and codecs (schemas 1–4), migrator, validator, compiler (`EffectStage`, the module contract, Field/Shape/Environment modules, timeline and curves), Execution Plan (`EffectScript` with RGBA colours), closed-form motion, `ParticleTrack`, SplitMix, noise, variation, budget and tier policy, capability export | SwiftUI, UIKit, Metal, AVFoundation, CoreHaptics. Must build and test on Linux |
| **HaloFXLibrary** | Preset definitions: 128 hand-written choreographies (`Library/**`) and preset recipes (`EffectRecipes.json`, later schema 4 files) | Any engine |
| **HaloFXVisual** | `EffectRenderer` (Canvas), `EffectAdvanced`, `EffectTextFormation`, `EffectPassLayer` + `EffectPasses.metal`, `EffectGPU`, `EffectMetalRenderer`, `EffectSoftShape`, `EffectFrameStats` | Audio, Haptics |
| **HaloFXAudio** | `EffectAudioEngine`: offline synthesis, spaces, live voice node, session policy | Visual, Haptics |
| **HaloFXHaptics** | `EffectHapticsEngine`, pattern building and timing | Visual, Audio |
| **HaloFXRuntime** | Orchestrator (`ExperienceSession`, `ExperienceClock`, probes), `EffectInteraction` responses, preferences, configuration, the public `HaloFXEngine` API | UI views |
| **HaloFXUI** | `HaloFXPlayer` (today's `EffectPlayer`), `HaloFXStage` overlay view | — |
| **@halo-fx/spec** | The `spec/` JSON plus TypeScript types generated from the schema | — |
| **@halo-fx/core** | The same responsibilities as HaloFXCore (from `effectScript.ts`, `buildScript.ts`, `splitMix.ts`, `experienceCore.ts`) plus the new recipe compiler | DOM, Web Audio, Node-only APIs |
| **@halo-fx/library** | Presets (from `library/*.ts`, then recipes) | runtime-web |
| **@halo-fx/runtime-web** | Renderers (`effectRenderer.ts` → backend interface), audio (`effectAudio.ts`), haptics (`effectHaptics.ts`), orchestrator, public API | React |
| **@halo-fx/react** | `<HaloFXPlayer>` component (from `EffectPlayer.tsx`, minus Halo specifics) | — |
| **ai-authoring** | HTTP API, pipeline, providers, prompts | runtime-web, any renderer |

## Design decisions

- **A UI-free core is the most important refactor** ([MIGRATION_PLAN](../integration/MIGRATION_PLAN.md#3-classification), D1). It lets the compiler
  run in Linux CI and keeps the plan portable.
- **The Library is separate from the engines** so that apps that only play received recipes can drop it, and the
  service can read preset metadata without loading renderers.
- **Engines never import each other.** Only the runtime composes them.
- **Products, not targets, are the public surface.** iOS products: `HaloFX` (Runtime + UI, re-exporting what apps
  need) and `HaloFXCore` (for tools and tests). Web: `@halo-fx/runtime-web`, `@halo-fx/react`, `@halo-fx/core`.

## Status

Only `spec/` and `tools/spec-check` contain code today. The package boundaries above are **specified**. iOS modules are
created at M1 and Web packages at M3 ([ROADMAP](../../ROADMAP.md)).

## Extension points

New simulation modules live in `HaloFXCore` (T1) or in a `HaloFXCompute` target (T2, Metal compute). New render
backends are added inside Visual / runtime-web behind the backend interface ([RENDERING_ARCHITECTURE](../rendering/RENDERING_ARCHITECTURE.md)).
