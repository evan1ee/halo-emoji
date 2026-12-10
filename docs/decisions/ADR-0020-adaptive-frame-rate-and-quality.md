# ADR-0020: Adaptive frame rate and quality

- **Status:** Accepted; implemented on iOS/macOS (2026-12-10, `packages/ios/Sources/HaloFXRuntime/EffectQualityGovernor.swift`),
  except Canvas resolution and L2's simpler simulation. Refines point 4 of
  [ADR-0016](ADR-0016-platform-minimums-and-performance-targets.md). Thresholds are initial values, tuned by
  physical-device testing (M2).
- **Date:** 2026-12-09

## Context

ADR-0016 set 60 FPS primary, 30 FPS fallback and 120 FPS optional, with iPhone 13 as the low-tier reference. It did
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

## Consequences

- `EffectFrameStats` becomes the measurement source for both renderers (Canvas timing via the frame callback).
- Tests: the governor is a pure state machine over (samples, thermal, time) and is unit-tested without a device;
  thresholds are validated and tuned on the iPhone 13 reference and a ProMotion device in M2.
- Telemetry (aggregate, non-identifying): level histograms and step counts, to tune thresholds.

## Alternatives considered

- **Lower the tier for the next show only (today's design).** Rejected: a 5 s show can stutter throughout.
- **Change the plan mid-show (recompile with fewer particles).** Rejected: breaks determinism and costs a compile.
