# ADR-0012: Three simulation tiers: closed-form, baked, live

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

The brief asks for fire, smoke, fluids, weather, physics, organic motion and 3D. Closed-form motion cannot express
interaction between particles. Halo already solves part of this with build-time modules that bake `ParticleTrack`s
([audit §3.3](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#33-capability-modules-v)).

## Decision

Every simulation capability belongs to exactly one tier and says which in the registry:

| Tier | Frame model | Deterministic across platforms | Examples | Status |
|---|---|---|---|---|
| **T0 Closed-form** | `position = f(params, age)` | Yes (plan equality) | ballistic, orbit, wave, spring, glide, gust | Implemented |
| **T1 Baked** | simulated at compile time with a fixed step on the CPU, replayed from tracks | Yes, when the integrator is specified exactly | flow fields, accumulation, fragments, frost; planned: grid fluids, 2D rigid bodies | Implemented (fields, shapes, environment) |
| **T2 Live** | simulated per frame on the GPU (Metal compute, WebGPU compute) | Per platform only; behavioral across platforms | high-resolution fluids, large particle counts | Planned |

Rules:

- Prefer the lowest tier that achieves the look.
- T1 work is bounded by `trackSamples` and must fit in the compile budget (target ≤ 50 ms on the reference device).
- T2 capabilities must declare a T0/T1 substitute for tiers or platforms that lack them, and must render a poster for
  Reduce Motion.

## Consequences

- New simulation modules implement the existing `EffectCapabilityModule` contract (block, cost, compose), and T2 modules
  add a GPU stage.
- Physics and fluid docs describe T1 first ([PHYSICS_SIMULATION](../simulation/PHYSICS_SIMULATION.md),
  [FLUID_SIMULATION](../simulation/FLUID_SIMULATION.md)).

## Alternatives considered

Live simulation for everything gives the most expressive power, but no scrubbing, no cross-platform determinism, and
higher power use.
