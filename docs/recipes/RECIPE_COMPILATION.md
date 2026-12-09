# Recipe Compilation

## Purpose

Compilation turns a valid recipe plus playback parameters into an **Execution Plan**: an immutable value that every
engine reads. This document is the normative description of that transformation and of the determinism contract.

## Signature

```
compile(recipe, seed: UInt64, intensity: subtle|normal|epic, stageSize: (w, h),
        tier: mobile|high|experimental, density: 0.1…1, message: String?) -> ExecutionPlan
```

In Halo: `EffectStage.perform(_:)` + `EffectScript.init(composed:…)`.

## Stages

```mermaid
flowchart TB
  A["1 Stage setup<br/>space, glyphs, backdrop"] --> B["2 Washes without draws<br/>vignettes, flashes"]
  B --> C["3 Timeline<br/>acts, beats, remap"]
  C --> D["4 Layers in file order<br/>20 visual draws per particle"]
  D --> E["5 Modules in fixed order<br/>fields → shapes → environment"]
  E --> F["6 Passes (no draws)"]
  F --> G["7 Shakes (1 draw each)"]
  G --> H["8 audio.cues (1 draw each), audio.motifs (1 per note)"]
  H --> I["9 haptics.beats (no draws)"]
  I --> J["10 Experience layer<br/>audio tracks (audio stream, 5 draws/event)<br/>haptic tracks (haptic stream, 2 draws/event)<br/>interaction rules, poster, gains"]
  J --> K["11 Finishing<br/>apply variation → fit passes to tier → sort cues/haptics →<br/>clamp lives to 4.95 s → Low Power thinning → text formation → duration"]
```

## Determinism contract

1. **Visual stream order.** Every layer particle draws exactly 20 values, in the order x, y, vx, vy, speed, angle,
   delay, life, size, trail, spin, flip, sway, swayRate, phase, waveAmplitude, waveFrequency, radius, spinRate, colour.
   Absent fields still consume their draws. (`phase` draws one value either way.)
2. **Module order is fixed** (stage 5). A new module family is appended after the existing ones.
3. **Legacy cues draw from the visual stream** (stage 8). Track events draw from the audio and haptic streams. The
   migrator keeps legacy cues in `audio.cues`, so migrated recipes compile identically.
4. **Fixed draws per event.** Every audio track event draws 5 values (variant pick, pitch, gain jitter, timing jitter,
   variation seed), whatever it uses. Every haptic event draws 2.
5. **No hidden inputs.** No clock, locale or device facts other than the four parameters (size, tier, density, message).
   Density thinning uses an index hash, not a stream.
6. **Units are resolved at compile time.** `scale = min(w, h) / 390`; positions × stage size; sizes × scale.

## The Execution Plan

| Part | Contents |
|---|---|
| `back`, `light`, `front` | Particles (kind, colour RGBA, origin, velocity, gravity, drag, delay, life, size, modifiers, motion, material, points) |
| `text` | Text particles and the additive flag |
| `washes` | Backdrop (opacity, colour, fade-in, hold end), flashes, vignettes, shakes |
| `lights` | Light cones for `dust` |
| `passes` | Passes with resolved curves, fitted to the tier |
| `timeline` | Acts, beats, remap |
| `cues`, `haptics` | Sorted schedules with shaping |
| `interactions`, `posterTime`, `defaults` | Experience data |
| `seed`, `variation`, `tier`, `acousticSpace`, `duration` | Instance data |

**Halo today:** this is `EffectScript`. Refactor at M1: colours become plain RGBA (not `SwiftUI.Color`), and the
public type is named `ExecutionPlan`.

## Cost and budgets

Module blocks declare a cost before composing. A block over the tier budget is skipped (S7). After compilation,
`EffectCost.measure(plan)` samples 61 instants for peak particles and soft-fill area. CI asserts it for every preset.

## Design decisions

- Composition happens once, off the main thread, before the start ([ADR-0003](../decisions/ADR-0003-precomposed-deterministic-execution-plan.md)).
- Text formation depends on platform glyph rasterisation, so it is excluded from cross-platform plan equality.

## Status

**Implemented in Halo** for schemas 1–3 (iOS). Schema 4 input and the migrator: **M2 (iOS), M3 (Web)**. Plan
conformance across platforms: **M3**.

## Extension points

Compile caching keyed by `(recipeHash, seed, intensity, size class, tier, density, message)` for replays; compiling
windows for long plans.
