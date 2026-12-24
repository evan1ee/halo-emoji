# ADR-0020: Adaptive frame rate and quality

- **Status:** Accepted; implemented on iOS/macOS (2026-12-10, `packages/ios/Sources/HaloFXRuntime/EffectQualityGovernor.swift`).
  Amended 2026-12-10: resolution applies to Metal only, and L2 has no simulation reduction (see the amendment). Refines point 4 of
  [ADR-0016](ADR-0016-platform-minimums-and-performance-targets.md). Thresholds are initial values, tuned by
  physical-device testing (M2).
- **Date:** 2026-12-09

## Context

ADR-0016 set 60 FPS primary, 30 FPS fallback and 120 FPS optional, with iPhone 16 as the reference device. It did
not say when to step down or back up. Halo already keeps rolling frame timings (`GPU/EffectFrameStats.swift`: a ring of
samples, percentiles, over-budget streaks), recorded today only by the Metal surface, and nothing adapts yet.

## Decision

A **quality governor** in the runtime (`HaloFXRuntime`, `@halo-fx/runtime-web`), not in the core.

1. **Measure rolling, not spikes.** Effect work time per frame (CPU encode + GPU where available) feeds a rolling
   window. *Overload* = the window's p95 exceeds the budget for the current rate (60 FPS: 8 ms; 120 FPS: 4 ms;
   30 FPS: 16 ms) continuously for **2 s**. Single slow frames never trigger a step.
2. **Ladder, preserving the effect's character.** Each sustained overload moves down one level.

   | Level | Frame rate | Reductions (cumulative) |
   |---|---|---|
   | L0 | 60 (120 when opted in and sustained) | none |
   | L1 | **30** | Non-essential work: optional Light & Surface passes off; pass and soft-fill render resolution ×0.75 |
   | L2 | 30 | Thinnable particles to ×0.7 (index hash); simpler non-essential simulation (fewer field samples, coarser trails) |
   | L3 | 30 | Render resolution ×0.5; thinnable particles to ×0.5 |

   A 120 FPS show that overloads drops to 60 (L0) before L1. Never reduced at any level: shapes, colours, timing,
   beats, text formation, non-thinnable particles, sound and haptics.
3. **Thermal.** `serious` thermal state applies L2 immediately, without the 2 s threshold; `critical` keeps today's rule
   (no effects).
4. **Recovery with hysteresis.** Step **up one level** only after **10 s** of stable conditions: while playing, p95
   below 70 % of the higher level's budget; while idle, no overload pending; throughout, thermal state `nominal` or
   `fair`. Each further step needs another 10 s. If overload
   returns within 30 s of a recovery, the next recovery window doubles (up to 60 s).
5. **Show boundaries.** Steps down may happen mid-show. Steps up happen only at show start, so a show never visibly
   improves halfway. The governor's state lives in the engine and spans shows.
6. **Determinism.** The plan is unchanged. Reductions are render-time functions of (plan, level): thinning uses the
   same index hash as Low Power Mode, so it is reproducible; because a frame is `f(plan, t)`, a lower rate drops frames
   without shifting time, sound or haptics.

## Amendment (2026-12-10, at implementation)

Two reductions in the ladder above are not built, by decision:

- **Canvas resolution.** SwiftUI's `Canvas` has no resolution control, and what the governor measures on Canvas is the
  CPU time to record the frame, which resolution does not change. Rasterising into a smaller offscreen layer and scaling
  it up would trade sharpness for a cost the governor cannot see. Resolution steps apply to the Metal soft-fill layer
  only.
- **L2's simpler simulation.** The renderer draws closed-form shapes (a frame is `f(plan, t)`); the only sampled curve is
  the aurora ribbon (24 points). Fields and trails are evaluated when the plan is composed, and point 6 keeps the plan
  independent of the level, so there is no non-essential simulation to coarsen at render time. L2 is thinning ×0.7.

Revisit either only if a device run shows a Canvas show overloading after L3's thinning.

## Consequences

- `EffectFrameStats` becomes the measurement source for both renderers (Canvas timing via the frame callback).
- Tests: the governor is a pure state machine over (samples, thermal, time) and is unit-tested without a device;
  thresholds are validated and tuned on the iPhone 16 reference device in M2.
- Telemetry (aggregate, non-identifying): level histograms and step counts, to tune thresholds.

## Alternatives considered

- **Lower the tier for the next show only (today's design).** Rejected: a 5 s show can stutter throughout.
- **Change the plan mid-show (recompile with fewer particles).** Rejected: breaks determinism and costs a compile.

## Amendment (2026-12-24, proposed)

[ADR-0043](ADR-0043-emoji-edges-rebuilt-once.md) adds a step above L0: the screen's full resolution, for a show that follows one with
room for 2.25 times its work.
