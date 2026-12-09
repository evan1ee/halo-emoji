# 3D Architecture

## Purpose

This document plans how 3D enters Halo FX without restructuring the 2D engine or breaking existing recipes. There is
no 3D today. The `orb` kind is shaded to look volumetric but is a 2D drawing.

## Principles

1. **3D is additive.** A recipe without 3D blocks compiles exactly as before.
2. **The same execution model.** 3D particles use closed-form or baked motion in `(x, y, z)`. Frames are still
   `f(plan, t)`.
3. **Explicit camera.** 3D content is projected through a camera block that the recipe owns. The 2D layers stay in
   screen space and composite over or under the 3D scene by layer order.

## Design (specified, M7)

```mermaid
flowchart LR
  R["Recipe visual.scene3d"] --> C["Compiler: scene plan<br/>camera · lights · 3D particles · meshes (procedural)"]
  C --> P["ExecutionPlan.scene3d"]
  P --> M["Metal 3D pass<br/>depth buffer, instanced billboards and meshes"]
  P --> W["WebGPU 3D pass"]
  M --> Comp["Composited between back and light layers"]
  W --> Comp
```

| Concept | Recipe shape (draft) | Notes |
|---|---|---|
| Camera | `{ "fov": 50, "position": [x,y,z], "target": [x,y,z], "path": param curves }` | Units: design points; the stage centre is the origin |
| 3D particle layer | same layer object plus `"z"` spans and 3D velocity | Billboards facing the camera; reuses 2D shapes as sprites |
| Procedural meshes | `shape3d` blocks: `sphere`, `torus`, `ribbon`, `extrusion` from stroke points | No external meshes in schema 4 (no assets) |
| Lighting | one directional light, one ambient light, emissive materials | Enough for glow-heavy effects |

All 3D capabilities are registered as `render.3d.*` with status `planned` until they exist. Canvas-only backends
report 3D as unsupported, and recipes then use their poster frame or their fallback.

## Design decisions

- Procedural geometry only, until the asset pipeline exists ([SECURITY_MODEL](../security/SECURITY_MODEL.md)).
- No physics in 3D at first. Baked trajectories only (tier 1).

## Status

**Planned (M7).** The schema keeps `visual` additive (`additionalProperties: false` today, so `scene3d` arrives as a
schema minor version with a `requires.runtime` bump).

## Extension points

Spatial audio from 3D positions (AVAudioEnvironmentNode, Web Audio PannerNode); visionOS as a 3D-first host.
