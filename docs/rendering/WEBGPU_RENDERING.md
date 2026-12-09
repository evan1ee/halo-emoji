# WebGPU Rendering (Web)

## Purpose

This document is the design for the web GPU backends, which replace the current Canvas 2D path as the default.

## Current state [implemented in Halo]

`web/src/features/effects/effectRenderer.ts` (2,093 lines) draws the plan with the Canvas 2D API
(`EffectPlayer.tsx` calls `getContext('2d')`). It mirrors `EffectRenderer.swift`, including materials
(`effectAdvanced.ts`) and text formation. There are no passes, no tiers and no GPU path.

## Target architecture [planned, M6]

```mermaid
flowchart TB
  Plan --> Sel{"Backend selection"}
  Sel -->|navigator.gpu and an adapter| WGPU["WebGPU backend"]
  Sel -->|webgl2 context| GL["WebGL 2 backend"]
  Sel -->|otherwise| C2D["Canvas 2D backend (today's renderer)"]
  WGPU --> Same["Same frame plan builder<br/>(port of EffectFramePlan)"]
  GL --> Same
  Same --> Out["Instanced SDF quads<br/>over pass + additive pass"]
  WGPU --> Passes["WGSL passes<br/>(ports of EffectPasses.metal)"]
  GL --> PassesGL["GLSL ES 3.0 passes<br/>(subset)"]
```

- **Frame plan builder** (shared by WebGPU and WebGL 2): a TypeScript port of `EffectFramePlan` that writes a
  `Float32Array` of 16-float instances (the 64-byte layout of the Metal `Instance`).
- **WebGPU:** one render pipeline per blend mode. Instance buffers are reused across frames (`queue.writeBuffer`).
  Swapchain format `bgra8unorm` or `rgba8unorm` (not `-srgb`), with sRGB-encoded values, to match iOS blending.
  Premultiplied alpha canvas configuration.
- **WebGL 2:** instanced arrays (`drawArraysInstanced`), the same shader logic in GLSL ES 3.0, and blend functions
  `ONE, ONE_MINUS_SRC_ALPHA` (over) and `ONE, ONE` (additive).
- **Passes:** WGSL ports of `EffectPasses.metal`, including a bit-exact port of `haloValueNoise` checked against the
  conformance vectors. On WebGL 2, distortion passes that need the layer texture render the effect to a framebuffer
  first. Passes that a backend lacks are reported as such per backend, and the plan uses each pass's `substitute`.
- **Canvas 2D** stays as the floor and as the reference for visual tests.

## Design decisions

- **The same instance layout as Metal** keeps one mental model and lets fixtures be shared.
- **Device loss:** recreate the device and pipelines, and continue from the current show time (frames are stateless,
  so recovery is trivial).
- **No WebGL 1.** Browsers that lack WebGL 2 use Canvas 2D.

## Interfaces and dependencies

`@halo-fx/runtime-web` only; no third-party GPU library (keeps the bundle small and the behaviour explicit).

## Status

**Planned (M6).** Prerequisites: the M3 extraction of `@halo-fx/core` and the backend interface.

## Extension points

WebGPU compute for tier 2 modules, sharing the WGSL noise with the passes.
