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

## Frame targets (specified)

| Device class | Target | Measured |
|---|---|---|
| ProMotion iPhone | 120 Hz: effect work ≤ 4 ms p95 per frame | Not yet on screen. Offscreen raster at 3×: p95 ≤ 5.5 ms for 85 % of effect × theme pairs (350), worst p95 11.6 ms |
| 60 Hz iPhone | ≤ 8 ms p95 | Not yet |
| Web, mid-range laptop | 60 Hz: ≤ 8 ms p95 | Not yet |

Physical-device on-screen validation is pending (audit D7) and is a gate of M2.

## Enforcement

```mermaid
flowchart LR
  A["Author / AI"] -->|estimate| B["Validator V5<br/>(compiled cost vs tier budget)"]
  B -->|over| C["optimize: scale counts, clamp lives"]
  B -->|ok| D["Runtime"]
  D --> E["Runtime probes<br/>frame time, thermal"]
  E -->|sustained overrun| F["Next show: lower tier"]
```

- Compile time: `EffectCost.measure` samples the plan; a recipe over budget fails V5 (presets are tested to pass).
- Run time: probes record frame stats; the tier policy uses them for the next show, never mid-show.

## Status

Budgets and tiers **implemented** in Halo (to be extracted in M1). Frame targets **specified**; device measurement M2.
