# Particle System

## Purpose

Particles are the main material of every Halo FX effect. This document specifies the particle model that both
platforms implement and that recipes address.

## Model [implemented: `EffectScript.Particle`, `effectScript.ts`]

A particle is a value with a **closed-form trajectory**:

| Field | Meaning |
|---|---|
| `kind` (+ sub-shape) | What is drawn (29 kinds; variants in the registry) |
| `color`, `material` | sRGB RGBA; an optional material (combustion, ember, billow, paper, foil, dust, defocus) |
| `origin`, `velocity`, `gravity`, `drag` | Ballistic base in stage points |
| `delay`, `life` | Alive during `[delay, delay + life]`, clamped to the 5 s show |
| `size`, `trail`, `spin`, `flip`, `sway`, `swayRate`, `bob`, `phase`, `twinkle`, `beats`, `orientToPath` | Shape and modifiers |
| `motion` | One of: ballistic, orbital, homing, bounce, spring, figureEight, bezier, wave, glide, gust, track |
| `points`, `morphTarget` | Strokes and bolts |

`position(at: age)` is pure. Ballistic with drag: `x = x0 + vx·(1 − e^(−d·a))/d`, and
`y = y0 + (vy − g/d)·(1 − e^(−d·a))/d + (g/d)·a`. Sway uses two incommensurate harmonics (0.74/0.26 at ×1.87) so it
never looks like a pendulum.

## Layers and blending

`back` (normal), `light` (additive), `front` (normal). Each kind may be drawn only on some layers. The table is in the
registry (`shape.*.layers`) and is enforced by rule S2.

## Spawning from a recipe

A recipe layer is an emitter that produces `count` particles. The count is scaled by intensity (×0.55 / ×1 / ×1.3)
unless `fixedCount`. Each particle draws **exactly 20 numbers** from the visual stream, in this order: x, y, vx, vy,
speed, angle, delay, life, size, trail, spin, flip, sway, swayRate, phase, wave amplitude, wave frequency, radius,
spinRate, colour. This happens whether or not the fields are present. This contract is what lets a field be added
without moving other particles ([RECIPE_COMPILATION](../recipes/RECIPE_COMPILATION.md#determinism-contract)).

## Budgets

The budget is in [PERFORMANCE_BUDGETS](../performance/PERFORMANCE_BUDGETS.md): at most 500 live particles at the high
tier, and 12 screens of soft fill. Low Power Mode thins only the small kinds (spark, confetti, smoke, flake, star,
drop, bubble, bokeh, pixel) with a hash of the particle index, **after** composition, so timing and sound are unchanged.

## Design decisions

- Closed-form over integration ([ADR-0003](../decisions/ADR-0003-precomposed-deterministic-execution-plan.md)).
- Sub-shapes become named variants (`confetti.petal`) at M2. The numeric `trail` selector remains as the compiled form.

## Status

**Implemented** on iOS and Web (the Web has no `track` motion). Recipes can address 4 of the 10 motions today
(ballistic, wave/glide, orbit, spring). Homing, bounce, figureEight, bezier and gust have registry status `engine`, and
become recipe-addressable on demand by adding a `motion.type` variant and a migrator no-op.

## Extension points

New motions as new closed-form cases (each must be pure and must document its draw usage, normally none); new kinds
with their per-backend drawing; GPU instancing for counts beyond about 2,000 (tier 2).
