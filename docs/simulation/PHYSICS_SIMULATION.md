# Physics Simulation

## Purpose

This document defines how physical behaviour (collisions, resting contact, springs, forces) is offered without giving
up determinism.

## What exists [implemented]

| Behaviour | Mechanism | Tier |
|---|---|---|
| Gravity, linear drag | closed-form ballistic | T0 |
| Bouncing on a floor with restitution (≤ 6 bounces, r ≤ 0.92) | `Motion.bounce`, analytic | T0 |
| Damped springs to a target | `Motion.spring`, analytic | T0 |
| Wind gusts, falling-plate glide | `Motion.gust`, `Motion.glide`, analytic | T0 |
| Forces from velocity fields: curl noise, vortices, attractors, wind, with velocity relaxation (`coupling`) | `FlowFieldModule`, fixed-step bake (default 1/30 s, minimum 1/120 s) | T1 |
| Settling and piling on a ground line | `EnvironmentModule.accumulate` | T1 |
| Breakage into cells released along a sweep, then carried by forces | `ShapeGrowthModule.fragments` | T1 |

There is no particle–particle interaction and no rigid-body solver.

## Design for expansion (specified)

**2D rigid bodies (T1, planned M7).** A `physics` module block that simulates a small set of bodies (circles, boxes,
convex hulls from shape variants, ≤ 64 bodies) at a fixed 1/120 s step during compilation. Integration is semi-implicit
Euler with a sequential-impulse contact solver at a fixed iteration count and a fixed body order. Paths are stored as
tracks with an angle channel. Recipe sketch:

```json
{ "kind": "physics", "gravity": [0, 900], "ground": 0.92, "walls": true,
  "bodies": [{ "layer": { "shape": "glyph", "...": "..." }, "body": "circle", "restitution": 0.4, "friction": 0.3 }] }
```

**Determinism rule for every T1 integrator:** the algorithm, step, iteration counts and floating-point order of
operations are specified in this repository. Both platforms run the identical sequence in float64. Cross-platform
equality is checked within tolerance on the tracks.

**Particle–particle forces (T2, planned).** Separation, flocking and SPH need O(n log n) neighbour queries every frame,
so they belong on the GPU at tier 2, with a T1 substitute (a flow field approximation) for tiers and platforms without
compute.

## Design decisions

- Bake over live simulation wherever the count allows ([ADR-0012](../decisions/ADR-0012-simulation-tiers.md)).
- Physics is a capability module, not a change to the particle model. Its output is ordinary `track` motion.

## Interfaces and dependencies

The `EffectCapabilityModule` contract; `ParticleTrack` (to be extended with an optional angle channel).

## Status

T0 and T1 behaviours above: **implemented (iOS)**; the Web port of T1 is **planned (M3)**. Rigid bodies: **planned (M7)**.

## Extension points

Joints and ropes (for example a red thread or balloon strings) as constraint blocks in the same solver.
