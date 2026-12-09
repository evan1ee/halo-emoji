# Haptic Engine

## Purpose

The haptic engine turns the plan's haptic events and haptic-bearing cues into touch that lands on the same frame as
picture and sound, and never becomes noise.

## Architecture [implemented: `EffectHapticsEngine.swift`]

```mermaid
flowchart LR
  H["plan.haptics<br/>tap · thud · swell · flutter · pulse"] --> Merge
  C["plan.cues → derived beats<br/>(booms, pops, heartbeats…)"] --> Merge
  Merge["Merge, sort, space<br/>≥ 0.08 s (0.045 s fast), ≤ 28 events"] --> Pat["CHHapticPattern<br/>transients + continuous + parameter curves"]
  Pat --> Player["CHHapticAdvancedPatternPlayer<br/>start(atTime: currentTime + delay to t0)"]
  Scale["resolved haptic scale"] --> Pat
```

- **Explicit plus derived.** Recipes author explicit events. Cue kinds that imply touch (boom, bang, pop, heartbeat…)
  add beats automatically, merged with spacing rules so that they never blur together.
- **Schema 3 vocabulary** compiles onto the base kinds: `impact` (styles light, medium, heavy, rigid, soft → tap or
  thud presets), `rumble` → pulse, `ramp` → swell, `pattern` → tapering taps (×0.85 each, at most 8).
- **Comfort budget.** The continuous energy ∑(intensity × seconds) must be ≤ 1.2 per show. Events marked `optional`
  are dropped first. The validator rejects recipes over the budget (S9).
- **Lifecycle.** `isAutoShutdownEnabled`, `playsHapticsOnly`. A server stop or reset removes haptics for the rest of the
  show; nothing else is affected.

## Web [implemented: `effectHaptics.ts`]

Cues become `HapticPulse { time, durationMs, intensity }`, then a `navigator.vibrate` on/off pattern. There is no
intensity or sharpness, and no API exists on iOS Safari. See [PLATFORM_CAPABILITY_MATRIX](../platforms/PLATFORM_CAPABILITY_MATRIX.md#haptics-in-detail).

## Design decisions

- Haptics are never required (`requires.haptics` ∈ {optional, preferred}).
- Serious thermal state disables haptics (the Taptic Engine adds heat). Low Power caps them at ×0.7.
- One pattern per show (not per event), started with a delay computed from the shared host time t0 on Core Haptics'
  own clock (`engine.currentTime + delay`). One pattern avoids per-event scheduling jitter. Residual error is the
  difference between the two clocks at conversion time; device measurement is pending.

## Interfaces and dependencies

Input: `plan.haptics`, `plan.cues`, the resolved scale. Commands: `prepare`, `play(atHost:)`, `pause`, `resume`,
`playLive(intensity, sharpness)`, `stop`. Signal: `onStopped`. Depends on CoreHaptics (iOS only; nil on the simulator
and on devices without haptic hardware).

## Status

**Implemented (iOS, Web best-effort).** On-device feel and sync: **not validated** ([audit §7](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#7-tests-and-validation-v)).

## Extension points

Audio-haptic coupling with `CHHapticEvent` audio events; game controller haptics (GCController) on iPad and desktop;
Android `VibrationEffect` composition if an Android runtime arrives.
