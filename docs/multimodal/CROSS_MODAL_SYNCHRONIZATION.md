# Cross-Modal Synchronization

## Purpose

Picture, sound and touch must feel like one event: the flash, the boom and the thud land together. This document
defines how that is achieved and measured.

## Mechanism [implemented]

1. **One schedule source.** All three modalities come from one compiled plan, so their event times are identical by
   construction.
2. **One clock on host time.** `ExperienceClock` uses `CACurrentMediaTime`: monotonic, the same timebase as
   `AVAudioTime` host time and display-link timestamps. It is never the wall clock, so an NTP step cannot jump a show.
3. **A common start.** `t0 = now + lead` with `lead = 0.05 s`, which leaves room for audio output latency and haptic
   engine start-up. Audio is scheduled at host time with `player.play(at: AVAudioTime(hostTime: …t0))`. Haptics start
   at `engine.currentTime + (t0 − hostNow)`, a relative delay on Core Haptics' own clock that is computed when
   `play(atHost:)` is called. The picture draws `showTime = hostNow − t0` (negative = draw nothing).
4. **Pausing shifts the origin.** Every modality pauses at the same host instant and resumes with the same offset.
5. **A shared energy latent** ([EVENT_SYSTEM](EVENT_SYSTEM.md#event-driven-intensity-and-variation)) makes a moment
   equally big in every modality.

```mermaid
sequenceDiagram
  participant O as Orchestrator
  participant A as Audio
  participant H as Haptics
  participant V as Visual
  O->>A: prepare (render buffer)
  O->>H: prepare (build pattern)
  O->>V: prepare (frame plan, shaders)
  Note over O: t0 = hostNow + 0.05 s
  O->>A: play(atHost: t0)
  O->>H: start(atTime: engine.currentTime + (t0 − now))
  O->>V: clock.origin = t0
  V-->>V: each frame draws plan at hostNow − t0
```

## Targets (specified; device measurement pending)

| Pair | Target offset | How measured |
|---|---|---|
| Audio vs picture | ≤ ±20 ms at p95 | High-speed camera, or the audio-loopback probe test on the reference devices (M2) |
| Haptic vs picture | ≤ ±30 ms at p95 | Accelerometer probe, or a high-speed camera (M2) |
| Web audio vs picture | ≤ ±40 ms at p95 | `AudioContext.outputLatency` compensation plus the same probe (M3) |

The thresholds come from common perceptual audio-visual synchrony tolerances. They are the engineering targets of
this project, to be confirmed by the device tests.

## Web specifics

The web clock is `performance.now()` mapped to `AudioContext.currentTime` at start. Audio starts with
`source.start(ctx.currentTime + lead + outputLatency correction)`. Vibration has no scheduling API, so it is started
with timers on the main thread and is accurate only to about one frame.

## Design decisions

The audio clock is not the master (audio is often off). Display-link time is not the master either (it varies with
ProMotion). Host time is the master.

## Status

Mechanism: **implemented (iOS)**, simulator-tested. Measured offsets: **none yet** (risk R-sync in the
[foundation report](../PROJECT_FOUNDATION_REPORT.md#technical-risks)).
