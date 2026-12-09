# Metal Rendering (iOS)

## Purpose

This document describes how Halo FX uses Metal on iOS today and how that use expands.

## What exists [implemented, in `Effects/GPU` and `Effects/Shaders`]

| Piece | Role |
|---|---|
| `EffectGPU` | The process-wide `MTLDevice` + `MTLCommandQueue`, buffer pool (power-of-two buckets from 4 KB), texture pool keyed by size/format/usage, GPU-family detection (`gpuFamily` 6…9). `@unchecked Sendable` with immutable state and locked pools |
| `EffectMetalRenderer` | Instanced SDF quads: one draw per layer. Pipeline `over` (normal) for backdrop, flashes, glows, smoke and bokeh; pipeline `additive` for the light layer. `Instance` is 64 bytes. The shader is compiled at runtime from source (`makeLibrary(source:)`), so no offline Metal toolchain is needed. Target `bgra8Unorm` |
| `EffectMetalSurface` | Hosts the Metal layer under the Canvas for the parts it covers |
| `EffectSoftShape` | Shared shape definitions (disc or capsule; solid, radial, soft, fade, lens or night fill) |
| `EffectFramePlan` | Builds the per-frame instance list from a plan; `coversSoftLayers(of:)` decides eligibility |
| `EffectPasses.metal` | Stitchable shaders for the 10 Light & Surface passes, including `haloValueNoise` (the float32 twin of `EffectNoise`) |
| `EffectFrameStats` | Rolling p50/p95 and over-budget streaks (default 8 ms) |

**On for users:** the stitchable-shader passes. **Off:** `EffectMetalRenderer` (launch argument only). Offscreen
tests compare it with Canvas output (`EffectMetalRendererTests`, 12 tests).

## Architecture going forward

```mermaid
flowchart LR
  Plan --> FP["EffectFramePlan<br/>(CPU, per frame)"]
  FP --> Buf["Pooled MTLBuffer<br/>instances + polylines"]
  Buf --> Enc["Render encoder<br/>over pass → additive pass"]
  Enc --> Tex["Drawable / pooled texture"]
  Tex --> Comp["Composited under Canvas<br/>(above-part)"]
  Plan -. T2 .-> CS["Compute stage<br/>(planned: live sims)"]
  CS --> Buf
```

1. **M1:** replace the launch argument with `HaloFXConfiguration.renderer = .automatic | .canvas | .metal`.
2. **M2:** device timing on ≥ 2 GPU families (A15/A16 = family 8, A17 Pro/A18 = family 9). Gate: Metal p95 frame time
   ≤ Canvas p95 on the 20 heaviest soft-fill effects, with no visual regression beyond the existing offscreen tolerance.
3. **M6:** `.automatic` selects Metal where it covers the plan. Move instance building into a compute pre-pass if the
   CPU encode time is above 1 ms at p95.
4. **M7:** a compute stage for tier 2 modules (live fluids, large particle counts), with a ring of triple-buffered
   state textures from the texture pool.

## Design decisions

- Runtime-compiled shader source for the rasteriser keeps the package buildable without the Metal toolchain. The
  stitchable passes do need it (`EffectPasses.metal` → `default.metallib`), and Halo's CI downloads the toolchain.
- No per-show device or queue creation.
- The sRGB-encoded blending convention matches Canvas ([RENDERING_ARCHITECTURE](RENDERING_ARCHITECTURE.md#design-decisions)).

## Interfaces and dependencies

Metal and QuartzCore; plan types from HaloFXCore. Used by HaloFXVisual only.

## Status

As described above. Device GPU timing has **never been measured**. This is a release gate risk
([PERFORMANCE_BUDGETS](../performance/PERFORMANCE_BUDGETS.md)).

## Extension points

Compute stage; HDR / extended-range output (`rgba16Float` with EDR) for the light layer on capable displays (future;
would need a registry capability so recipes can rely on it).
