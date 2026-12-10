# Module Architecture

## Purpose

This document defines the packages, their responsibilities and the dependency rules between them. Directories for
modules that do not exist yet hold only a `README.md` ([CONTRIBUTING](../../CONTRIBUTING.md#repository-layout)).

## Package graph

```mermaid
flowchart BT
  spec[("spec/<br/>schema · registry · vectors")]
  subgraph iOS["packages/ios — Swift package HaloFX"]
    Core["HaloFXCore<br/>platform-independent (ADR-0015)"]
    Lib["HaloFXLibrary<br/>release catalogue"]
    Arc["HaloFXArchive<br/>opt-in"]
    Vis["HaloFXVisual<br/>SwiftUI · Metal · CoreText"]
    Aud["HaloFXAudio<br/>AVFoundation"]
    Hap["HaloFXHaptics<br/>CoreHaptics"]
    Run["HaloFXRuntime"]
    UI["HaloFXUI<br/>SwiftUI views"]
    Lib --> Core
    Arc --> Lib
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
  subgraph Tools["tools (planned, ADR-0029)"]
    MCP["mcp-server<br/>(Node, stdio)"]
    Render["HaloFXRender<br/>(macOS host)"]
  end
  Core -.bundles.-> spec
  WSpec -.packages.-> spec
  MCP --> Render
  Render --> Vis & Arc
```

## Responsibilities

| Module | Contents (and their origin in Halo) | Forbidden dependencies |
|---|---|---|
| **HaloFXCore** | Recipe model and codecs (schemas 1–4), migrator, validator, compiler (`EffectStage`, the module contract, Field/Shape/Environment modules, timeline and curves), Execution Plan (`EffectScript` with RGBA colours), closed-form motion, `ParticleTrack`, SplitMix, noise, variation, budget and tier policy, capability export | Everything but portable Foundation: SwiftUI, UIKit, AppKit, Metal, QuartzCore, CoreText, AVFoundation, CoreHaptics. Must build and test on Linux ([ADR-0015](../decisions/ADR-0015-platform-independent-core.md)) |
| **HaloFXLibrary** | The release catalogue (R1 split): the 30 v1.0 recipes (`Resources/EffectRecipes.json`) as `EffectLibrary.standard` ([ADR-0027](../decisions/ADR-0027-official-v1-catalogue.md)) | Any engine |
| **HaloFXArchive** | Archived effects, opt-in and in no default product: the 128 hand-written choreographies (`Library/**`) and 53 archived recipes (`Resources/ArchivedRecipes.json`); `EffectLibrary.complete` (everything, pre-split registry order) and `.archive`. No compatibility guarantee ([ADR-0026](../decisions/ADR-0026-archive-without-compatibility.md)) | Any engine |
| **HaloFXVisual** | `EffectRenderer` (Canvas), `EffectAdvanced`, `CoreTextGlyphRasterizer`, `EffectPassLayer` + `EffectPasses.metal`, `EffectGPU`, `EffectMetalRenderer`, `EffectSoftShape`, `EffectFrameStats` | Audio, Haptics |
| **HaloFXAudio** | `EffectSynth`: offline synthesis and spaces (no audio framework; builds and is tested on Linux too); `EffectAudioEngine` (iOS): playback, live voice node, session policy | Visual, Haptics |
| **HaloFXHaptics** | `EffectHapticsEngine`, pattern building and timing | Visual, Audio |
| **HaloFXRuntime** | Orchestrator (`ExperienceSession`, `ExperienceClock`, probes), `EffectInteraction` responses, preferences, configuration, the public `HaloFXEngine` API | UI views |
| **HaloFXUI** | `HaloFXPlayer` (today's `EffectPlayer`), `HaloFXStage` overlay view | — |
| **@halo-fx/spec** | The `spec/` JSON plus TypeScript types generated from the schema | — |
| **@halo-fx/core** | The same responsibilities as HaloFXCore (from `effectScript.ts`, `buildScript.ts`, `splitMix.ts`, `experienceCore.ts`) plus the new recipe compiler | DOM, Web Audio, Node-only APIs |
| **@halo-fx/library** | Presets: native web presets (from `library/*.ts`) and recipes ([ADR-0014](../decisions/ADR-0014-hybrid-native-and-recipe-effects.md)) | runtime-web |
| **@halo-fx/runtime-web** | Renderers (`effectRenderer.ts` → backend interface), audio (`effectAudio.ts`), haptics (`effectHaptics.ts`), orchestrator, public API | React |
| **@halo-fx/react** | `<HaloFXPlayer>` component (from `EffectPlayer.tsx`, minus Halo specifics) | — |
| **HaloFXRender** (planned, macOS executable, no product) | Render host for authoring tools: reads a recipe or preset id, renders frames with `EffectRenderer` and `EffectPassLayer`, writes PNGs and a manifest ([MCP_SERVER](../ai/MCP_SERVER.md)) | Being linked by apps; drawing anything itself |
| **tools/mcp-server** (planned) | The Halo FX MCP server: validation through `tools/spec-check`, rendering through `HaloFXRender`, publishing to `recipes/library/` | Network, model APIs, creative logic, a renderer of its own |

## Design decisions

- **A platform-independent core is the most important refactor** ([ADR-0015](../decisions/ADR-0015-platform-independent-core.md),
  [MIGRATION_PLAN](../integration/MIGRATION_PLAN.md#3-classification), D1). It lets the compiler run in Linux CI, in
  tools (the MCP server among them), and keeps the plan portable. CI enforces it from M1 (Linux build plus an import check).
- **The Library is separate from the engines** so that apps that only play received recipes can drop it, and
  tools can read preset metadata without loading renderers.
- **Engines never import each other.** Only the runtime composes them.
- **Products, not targets, are the public surface.** iOS products: `HaloFX` (Runtime + UI, re-exporting what apps
  need) and `HaloFXCore` (for tools and tests). Web: `@halo-fx/runtime-web`, `@halo-fx/react`, `@halo-fx/core`.

## Status

- **Implemented (M1, iOS):** the seven Swift targets and the `HaloFX` umbrella target in [`Package.swift`](../../Package.swift),
  sources under `packages/ios/Sources/<Module>/`. Modules share internals with `package` access; the public surface is
  the `HaloFX` and `HaloFXCore` products. Placement differs from the table in three places, because these are portable
  and the plan needs them: `EffectTextFormation` (behind the `GlyphRasterizer` protocol) and `ExperiencePreferences`
  (preference resolution) are in Core; the CoreText rasterizer is in Visual.
- **Implemented (ADR-0015 enforcement):** HaloFXCore and HaloFXLibrary build and their tests (`HaloFXCoreTests`) pass on
  Linux (`swift:6.2-noble`, [`core-linux.yml`](../../.github/workflows/core-linux.yml)); on Linux the manifest declares only
  them. `npm run check` fails on any platform import in them (`tools/spec-check/src/portability.mjs`).
- **Specified:** the Web packages (M3).

## Extension points

New simulation modules live in `HaloFXCore` (T1) or in a `HaloFXCompute` target (T2, Metal compute). New render
backends are added inside Visual / runtime-web behind the backend interface ([RENDERING_ARCHITECTURE](../rendering/RENDERING_ARCHITECTURE.md)).
