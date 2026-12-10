# Performance Budgets

## Purpose

The limits every effect must respect so it plays smoothly in a chat on a phone, and how they are enforced. The numbers
are the ones Halo uses today (`Modules/EffectBudget.swift`, `Modules/EffectQuality.swift`) and are carried in the
registry `limits` so validators and the AI use the same values.

## Budgets

| Budget | Standard (tier `high`) | Source |
|---|---|---|
| Peak live particles | 500 | `EffectBudget.standard` |
| Peak soft fill (area of smoke, glow, beam, ribbon, bokeh, ray, in screens) | 12 | `EffectBudget.standard` |
| Track samples (sum over `track` motions) | 60,000 | `EffectBudget.standard` |
| Duration | ≤ 5 s; particle lives clamped to 4.95 s | `EffectPlayer.maximumDuration`, finishing |
| Haptics | ≤ 28 events, spacing ≥ 0.045 s, comfort budget 1.2 | `EffectHapticsEngine`, registry `limits.haptics` |
| Light & Surface passes | 1 / 2 / 3 per tier | `EffectTier.passLimit` |

### Tiers

| Tier | Particles and track samples | Soft fill | Passes | Host hook |
|---|---|---|---|---|
| `mobile` | ×0.6 | ×0.6 | 1 | no |
| `high` | ×1.0 | ×1.0 | 2 | yes |
| `experimental` | ×1.4 | ×1.2 | 3 | yes |

The tier is resolved once per show from device facts (thermal state, Low Power Mode, GPU family) and stored in the
plan, so a show never changes tier mid-play. Low Power Mode also thins thinnable particles to ×0.55 by index hash
(deterministic).

## Why soft fill, not particle count

The one device benchmark (iPhone 16, offscreen raster at 3×, 175 effects; Halo
`docs/effects/audit/evidence/device_perf_iphone16.json`) found frame cost follows soft-fill area and is nearly
uncorrelated with the peak live count (correlation 0.05). The budget therefore caps both.

## Frame targets (decided, [ADR-0016](../decisions/ADR-0016-platform-minimums-and-performance-targets.md))

| Role | Rate | Effect work budget (p95 per frame) | When |
|---|---|---|---|
| Primary | 60 FPS | ≤ 8 ms | Default on every supported device |
| Optional | 120 FPS | ≤ 4 ms | ProMotion devices, when the effect's measured cost allows it |
| Fallback | 30 FPS | ≤ 16 ms | Sustained overrun, thermal pressure or Low Power Mode |

**Reference device for the lowest tier: iPhone 13** (A15, Apple GPU family 8). Every effect must hold 60 FPS on it at
the `mobile` tier. Minimum platforms are iOS 26 and macOS 26.

The governor ([ADR-0020](../decisions/ADR-0020-adaptive-frame-rate-and-quality.md)) moves between 60 and 30 FPS and
quality levels with a 2 s overload threshold and a 10 s recovery threshold. Because a frame is `f(plan, t)`, dropping
frames never shifts sound, haptics or the end time.

| Measurement | Status |
|---|---|
| Offscreen raster, iPhone 16 at 3× | p95 ≤ 5.5 ms for 85 % of effect × theme pairs (350), worst p95 11.6 ms (Halo snapshot) |
| On-screen, iPhone 13 at `mobile` and `high` | Not yet: M2 device gate (audit D7). Today's tier policy gives GPU family 8 the `high` tier; if `high` misses 60 FPS there, family 8 moves to `mobile` |
| Web, mid-range laptop and Safari on iPhone | Not yet (M3/M6); same 60 / 30 targets |
| Metal soft-fill vs Canvas (M6 timing), Mac with Apple M2 (macOS, GPU family 8), 2026-12-10 | **Fails** the gate: 9 of 20 effects pass; Canvas's offscreen raster is already 0.1–4 ms on that CPU, so the Metal path's encode cost does not pay back (`docs/performance/evidence/metal_timing.json`). Since ADR-0028 these runs are a record; selection uses the runtime GPU-budget fallback |
| Metal soft-fill vs Canvas, iPhone 16 (A18, iOS 27.2.1, GPU family 9), 2026-12-10, `tools/device-harness` | **Fails** the gate: 12 of 20 effects pass. `tornado_chaos` needs 14.6 ms of GPU time (budget 8 ms); seven others (`crying_rain`, `firework_burst`, `rose_gift`, `red_envelope_rain`, `celebration_burst`, `money_rain`, `full_moon`) cost 0.01–0.16 ms more per frame on the Metal path than on Canvas. Canvas raster p95 is 0.13–1.6 ms for all 20. With Metal on by default (ADR-0028), `tornado_chaos` falls back to Canvas at run time |
| Metal on by default, on-screen fallback probe, iPhone 16, 2026-12-10 | `tornado_chaos` and `waterfall` fall back to Canvas at 1.4 s and 1.9 s (on-screen GPU p95 15.1 / 15.3 ms); `rocket_launch`, `firework_burst`, `inferno_burst` keep Metal at about 60 FPS (GPU p95 5.2–6.3 ms) (`docs/performance/evidence/metal_fallback.json`) |
| Metal soft-fill vs Canvas, iPhone 13 (family 8, the reference device) | Not yet: no run recorded. Procedure below |

### Device runs

Two harnesses produce the evidence, and neither counts a simulator run:

- **M6 Metal timing:** `tools/device-harness` (an app, because SwiftPM test bundles cannot run on a physical iPhone).
  Steps are in its [README](../../tools/device-harness/README.md). Record the run in
  `docs/performance/evidence/metal_timing.json`; `node tools/spec-check/bin/metal-gate.mjs` summarises it, and
  `npm run check` checks the file is well formed. It informs tuning; it does not select the renderer (ADR-0028).
- **On-screen frame pacing on the iPhone 13 and a ProMotion device (M2 / R1 acceptance):** Instruments' Animation
  Hitches and Metal System Trace templates while Halo plays each release effect from its picker, Dark and Light, at
  `high` and `mobile`. Record p95 frame time, hitches and dropped frames per effect in this table. This needs the
  devices and a person; nothing in this repository can stand in for it.

## Enforcement

```mermaid
flowchart LR
  A["Author / AI"] -->|estimate| B["Validator V5<br/>(compiled cost vs tier budget)"]
  B -->|over| C["optimize: scale counts, clamp lives"]
  B -->|ok| D["Runtime"]
  D --> E["Quality governor<br/>rolling frame time, thermal"]
  E -->|"p95 over budget 2 s / thermal serious"| F["Step down: 60 → 30 FPS,<br/>then non-essential reductions"]
  E -->|"10 s stable (hysteresis)"| G["Step up one level<br/>at next show start"]
```

- Compile time: `EffectCost.measure` samples the plan; a recipe over budget fails V5 (presets are tested to pass).
- Run time: the quality governor ([ADR-0020](../decisions/ADR-0020-adaptive-frame-rate-and-quality.md)) watches rolling
  frame times. A p95 over budget for 2 s steps down (first to 30 FPS, then resolution, thinning and simulation
  reductions); `serious` thermal steps down at once; recovery needs 10 s of stable conditions and happens one level at
  a time, at show start. The shapes, colours, timing, sound and haptics of an effect are never reduced. **Implemented
  (iOS/macOS, 2026-12-10):** `HaloFXRuntime/EffectQualityGovernor.swift` (the state machine, `EffectQualityGovernorTests`)
  and `HaloFXQualityGovernor.swift` (the engine's instance; `EffectPlayer` feeds it each frame's Canvas recording time plus
  the Metal GPU time). Acted on: frame rate, optional passes, Metal resolution, render-time thinning (the Low Power hash,
  so it drops exactly the particles Low Power would). Not built, by decision (ADR-0020 amendment): Canvas resolution and L2's
  simpler simulation. Device runs (iPhone 16, 2026-12-10, `-governor` in the device harness, four shows each):
  `tornado_chaos` (Canvas: it has distortion passes) peaked at a 4.2 ms p95 and stayed at L0; `waterfall` on Metal
  (GPU p95 16.4 ms against the 8 ms budget) stepped down to L1 (30 FPS, Metal ×0.75) during its first show and stayed
  there, since recovery needs p95 under 5.6 ms. The thresholds are unchanged: one effect stepping down on one device is
  not enough to tune them.
- Release sweep (iPhone 16, 2026-12-10, `-release-sweep`; [evidence](evidence/release_sweep.json)): all 30 release
  effects through `EffectPlayer` under the default configuration (10 on Metal, 20 on Canvas) stayed at L0 at about
  60 FPS; the highest rolling p95 of frame work was 5.95 ms (`warm_hug`, Metal) against the 8 ms budget. Frame work is
  Canvas recording CPU plus Metal GPU time; SwiftUI layout and the render server's compositing are not in it. This is a
  current-generation device, not the iPhone 13 reference the M2 gate names.

## Status

Budgets and tiers **implemented** in Halo (to be extracted in M1). Frame targets **decided** (ADR-0016); the 30 FPS
fallback and the 120 FPS opt-in are **specified**; device measurement is the M2 gate.
