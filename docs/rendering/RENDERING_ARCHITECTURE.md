# Rendering Architecture

## Purpose

This document describes how the visual engine turns an Execution Plan into frames on each platform, and the backend
interface that lets backends change without changing recipes.

## Responsibilities

- Draw `plan` at script time `t` each display frame, in a fixed layer order.
- Apply Light & Surface passes.
- Draw interaction responses over the base plan.
- Report frame timing for adaptive quality.
- Never mutate the plan or keep per-particle state between frames (except tier 2 modules).

## Frame composition (implemented in `EffectRenderer.draw` and `EffectPassLayer`)

```mermaid
flowchart TB
  A["Generated behind: fog, sky passes"] --> B["Backdrop veil<br/>(Light Mode: night window)"]
  B --> C["Screen flashes"]
  C --> D["Back layer (normal blend)<br/>smoke, glow, rays, ribbons, beams, arcs, bokeh, orbs"]
  D --> E["Light layer (additive, plusLighter)<br/>sparks, comets, flashes, bolts, shapes"]
  E --> F["Front layer (normal)<br/>confetti, glyphs, balloons, flakes, hearts…"]
  F --> G["Text particles"]
  G --> H["Generated in front: ring passes"]
  H --> I["Distortion passes over the effect layer<br/>(or over the timeline via the host hook, tier ≥ high)"]
  I --> J["Colour passes: tint, dissolve"]
  J --> K["Vignettes; shake offsets the scene"]
```

Per particle per frame: `age = t − delay`; skip if outside `[0, life]`; apply the per-instance variation (wind, hue,
warmth, flicker from the temporal stream); evaluate the closed-form position; draw the shape for its kind, sub-shape and
material.

## Backend interface (specified)

```swift
protocol VisualBackend {
    static func supports(_ plan: ExecutionPlan, tier: EffectTier) -> Coverage   // .full, .partial(parts), .none
    func prepare(_ plan: ExecutionPlan, size: CGSize) async throws
    func draw(at scriptTime: Double, showTime: Double, responses: [ResponsePlan])
    var frameStats: EffectFrameStats { get }
}
```

`Coverage` already exists in spirit as `EffectFramePlan.coversSoftLayers(of:)`. The Metal layer draws the parts it
covers, and Canvas draws the rest above it. The web interface is the same, written in TypeScript.

| Platform | Backends, in order of preference | Status |
|---|---|---|
| iOS | Metal soft-fill layer + Canvas for the rest; Canvas only; shader passes via SwiftUI `layerEffect`/`colorEffect` | Canvas and passes **on**; Metal **implemented, off** (`-HaloEffectsMetal`) |
| Web | WebGPU; WebGL 2; Canvas 2D | Canvas 2D **implemented**; others **planned (M6)** |

## Design decisions

- **Soft-fill area, not particle count, drives cost.** Halo measured a 0.05 correlation between particle count and frame
  cost across 175 effects ([audit §7](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#7-tests-and-validation-v)). GPU work
  therefore targets soft fills first (smoke, glows, bokeh, rays).
- **One shared GPU context** (`EffectGPU`) with pooled buffers and textures; no backend owns a device.
- **Colour:** shapes blend in sRGB-encoded space, like Core Graphics, so Metal and Canvas match up to edge antialiasing.
  WebGPU must use the same convention (a non-sRGB swapchain format with sRGB-encoded values).
- **Shared shape definitions.** `EffectSoftShape` is the one definition of a soft fill that both rasterisers draw.

## Interfaces and dependencies

Input: `ExecutionPlan`, script time, responses, light/dark mode. Output: pixels in a host view (`Canvas`,
`CAMetalLayer`, `<canvas>`). Depends on HaloFXCore / @halo-fx/core only.

## Status

See the table above. Adaptive quality (stepping the tier down after an over-budget streak) is **specified**; the
statistics exist (`EffectFrameStats`) but nothing consumes them yet.

## Extension points

New backends; new passes (add to `pass.*` in the registry, the shader, and a substitute); a 3D pass ([3D_ARCHITECTURE](3D_ARCHITECTURE.md)).
