# Runtime Lifecycle

## Purpose

This document describes the life of the runtime (engine instance) and of each effect playback (an experience session).

## Engine lifecycle

| Phase | What happens | Status |
|---|---|---|
| `init(configuration)` | Load the registry and presets; create no GPU, audio or haptic objects | specified (today: static globals) |
| First play | Create the shared GPU context lazily (`EffectGPU.shared`) | implemented |
| `register(id, recipe)` | Validate and store the recipe in the instance library (rejected if invalid) | specified (M2) |
| Memory warning or background | Drop pooled GPU buffers and textures; cancel sessions (the app calls `cancelAll`) | partial: pools exist; the trimming hook is specified |
| Deinit | Release pools | implemented by ARC/GC |

## Session lifecycle (implemented in `ExperienceSession`)

```mermaid
stateDiagram-v2
  [*] --> idle
  idle --> preparing: play()
  preparing --> playing: engines ready, t0 = now + lead
  preparing --> cancelled: stop() / view gone
  playing --> paused: scene inactive / pause()
  paused --> playing: resume() (clock origin shifts)
  playing --> finished: show time ≥ duration
  playing --> cancelled: stop()
  paused --> cancelled: stop()
  finished --> [*]
  cancelled --> [*]
```

### preparing

1. Resolve the effect: a preset id gives a definition; a recipe goes through migrate → validate. If it is invalid, the
   session ends as `failed(reason)` (specified; today an invalid recipe is never registered).
2. Resolve the tier from `EffectDeviceFacts` (GPU family, thermal state, Low Power) and the preferences
   (`efficientQuality`). Critical thermal state means no show.
3. Compile the plan off the main thread with `(seed, intensity, stageSize, tier, density, message, variation)`.
4. Resolve modalities from the preferences and the system state: visual full, reduced (poster) or none; audio on/off
   and gain; haptics on/off and scale.
5. Prepare only the resolved engines. Audio renders its buffer here, which is the slowest step.
6. Precompile the shader passes that the plan uses.

### playing

`t0 = hostNow + lead` (`lead = 0.05 s`). Each engine starts at `t0`. The visual engine draws `plan` at
`timeline.scriptTime(showTime)` every display frame. Gestures produce response plans (they draw from the
`interaction` stream, index n) that are drawn on the same clock.

### finishing

Natural completion happens when show time ≥ `plan.duration` (≤ 5 s). `onFinished` fires exactly once on completion
or dismissal. A layout-size change cancels and recompiles without firing `onFinished`.

## Design decisions

- Compile before start, never during the show. The first frame must not stall.
- One clock; pausing shifts the origin, so no engine needs pause logic beyond stopping its output.
- Preferences may change mid-show. Modalities are added or removed live, and the plan is unchanged.

## Interfaces and dependencies

The public API wraps sessions as `EffectHandle { id, phase, finished: async }` (specified;
[IOS_INTEGRATION](../integration/IOS_INTEGRATION.md)). Sessions depend on the engine protocols
([MULTI_ENGINE_ARCHITECTURE](MULTI_ENGINE_ARCHITECTURE.md)).

## Status

Session phases, the clock, modality resolution, pausing and interaction: **implemented (iOS)**. Engine instance,
`register` and handles: **specified (M2)**. Web: a simpler player exists (`EffectPlayer.tsx`); the orchestrator is ported at M3.

## Extension points

- **Windowed plans** for effects longer than 5 s or looping (`stage.loop` beyond `once`): compile the plan in
  overlapping windows from a stream position. Reserved, not designed.
- **Multi-session mixing** policy (several inline effects at once is supported today; a global audio and haptic arbiter is future work).
