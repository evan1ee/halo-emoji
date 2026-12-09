# Fluid Simulation

## Purpose

This document defines how smoke, fire, water and other fluid looks are produced, today and later.

## What exists [implemented]

Fluid looks are made **without** a fluid solver:

| Look | Technique | Where |
|---|---|---|
| Rolling smoke | `smoke` particles with the `billow` material (two-stop soft disc sprites) | `EffectAdvanced`, renderer |
| Flame | `flame` with the `combustion` material (layered flame); `ember` sparks cooling on a black-body ramp | `EffectAdvanced` |
| Coherent plumes, eddies | `FlowFieldModule` curl noise (divergence-free) with vortices and baked tracks | Modules |
| Fog volumes | `pass.fog` (generated behind, noise-based) | `EffectPasses.metal` |
| Heat shimmer, ripples, shockwaves | distortion passes | `EffectPasses.metal` |
| Water surfaces | `ocean_wave`, `waterfall`, `tidal_wave`: particle and stroke compositions | Library and recipes |

## Design for expansion (specified)

**T1 grid fluid (planned M7).** A `fluid` module block runs a small stable-fluids solver (semi-Lagrangian advection,
fixed-iteration Jacobi pressure projection) on a coarse grid (64×64 at the high tier, 32×32 at the mobile tier) at a
fixed step during compilation. Outputs:

1. A **density field sequence**, stored as an 8-bit texture atlas at 15–30 Hz and sampled by a `pass.fluid` generator
   (smoke and ink looks).
2. A **velocity field** that carries ordinary particles (sparks in a plume), baked to tracks like `FlowFieldModule`.

Budget: compile time ≤ 50 ms on the reference device; memory 64×64 × 75 frames ≈ 300 KB at 8 bits. The budget model
gains `fluidCells × frames`.

**T2 live fluid (planned after M7).** The same solver on Metal or WebGPU compute at 128×128 or more, when the tier is
experimental. It is deterministic per platform only, and its T1 substitute is mandatory.

## Design decisions

- Fake first: most fluid looks in the catalog come from materials, flow fields and passes, at a fraction of the cost.
- The solver algorithm is specified precisely enough to give identical baked output on both platforms in float64
  (same advection, same boundary handling, same iteration count).

## Status

Techniques in the first table: **implemented (iOS)**; passes and fields on the web are **planned**. Grid fluid: **planned**.

## Extension points

Temperature and buoyancy for fire; obstacles from shape masks; coupling with the physics module (bodies pushing smoke).
