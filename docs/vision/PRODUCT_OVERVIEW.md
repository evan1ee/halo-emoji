# Product Overview

Halo FX has three products that share one contract: the **Effect Recipe**, together with the **Capability Registry**
that says what recipes may use.

```mermaid
flowchart LR
  User((User)) -->|describes, tweaks| Studio["Halo FX Studio<br/>(page in Halo)"]
  Studio -->|prompt, recipe| AI["Halo FX AI<br/>Authoring Service"]
  AI -->|validated recipe| Studio
  AI -.reads.-> Reg[(Capability Registry)]
  Studio -->|preview / play| Engine["Halo FX Engine<br/>(iOS, Web runtimes)"]
  Halo["Halo chat timeline"] -->|play preset or received recipe| Engine
  Engine -.exports.-> Reg
```

## Halo FX Engine

**For:** app developers (Halo first). **Does:** imports, validates and compiles recipes, and plays them with native
picture, sound and haptics. It is offline and deterministic for a seed, and it respects reader preferences and device
budgets.

| Platform | Status |
|---|---|
| iOS (Swift, Metal, AVFoundation, Core Haptics) | Implemented in Halo; moves here at M1. Recipe schema 4 and the public API come at M2 |
| Web (TypeScript, Canvas 2D today; WebGPU and WebGL 2 planned; Web Audio) | Closed-form engine and 119 hand-ported presets in Halo; recipe support at M3 |

Key features: 183 presets; 29 particle shapes; 10 motions; 7 materials; flow fields, procedural shapes and environment
modules; 10 shader passes on iOS; 52 synthesised sounds; Core Haptics choreography; text formation; interaction;
five-level variation; quality tiers and budgets.

## Halo FX AI

**For:** the Studio (and later developers). **Does:** natural language → recipe; composition of existing presets;
evolution of a recipe by instruction; variations; optimisation for a platform or tier; validation. **Status:**
specified ([AI_ARCHITECTURE](../ai/AI_ARCHITECTURE.md)); alpha at M4.

## Halo FX Studio

**For:** Halo users. **Does:** describe → generate → preview → refine (in words or with controls) → save → share. It
can combine effects, and import or export recipes. **Status:** specified ([STUDIO_ARCHITECTURE](../studio/STUDIO_ARCHITECTURE.md)); M5.

## Typical journeys

1. **Send a preset** (exists today). The user picks "Fireworks". Halo sends `{effect: "fireworks", seed}`. Every
   recipient's engine plays the same show.
2. **Create** (M5). The user types "fireflies that gather into a heart, then scatter". The service returns a recipe;
   the Studio previews it; the user says "slower and warmer". The service returns a patch, and the preview updates.
   The user saves it and sends it with the v2 wire root ([ADR-0013](../decisions/ADR-0013-custom-recipes-on-the-wire.md)).
3. **Receive on another platform.** The web client gets a v2 effect whose recipe needs `pass.shimmer`, which is
   `planned` on the web. The client plays the declared fallback and shows "best on iPhone".
