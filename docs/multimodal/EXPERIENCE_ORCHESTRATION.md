# Experience Orchestration

## Purpose

The Experience Orchestrator turns one execution plan into one coherent experience across picture, sound and touch. It
owns lifecycle, time and the reader's choices. It composes nothing itself.

## Responsibilities [implemented in `ExperienceSession`, iOS]

1. Lifecycle: `idle → preparing → playing ⇄ paused → finished | cancelled` ([RUNTIME_LIFECYCLE](../architecture/RUNTIME_LIFECYCLE.md)).
2. Modality resolution (below).
3. Preparing only the engines that will play.
4. Starting every engine at one host time on one clock ([CROSS_MODAL_SYNCHRONIZATION](CROSS_MODAL_SYNCHRONIZATION.md)).
5. Applying preference changes mid-show.
6. Turning gestures into response plans ([EVENT_SYSTEM](EVENT_SYSTEM.md#interaction-events)).
7. Releasing everything once.

## Modality resolution [implemented: `ExperiencePreferenceResolver.resolve`]

There are four levels of authority. A lower level can lower or turn off what a higher level allows; it can never turn
back on what a higher level turned off.

```mermaid
flowchart LR
  S["1 · System<br/>thermal, Reduce Motion,<br/>other audio, haptic hardware, Low Power"] --> R["2 · Reader<br/>sound, haptics, volume,<br/>haptic intensity, visual level,<br/>efficient quality"]
  R --> E["3 · Experience host<br/>restrictions (e.g. inline card: silent)"]
  E --> D["4 · Recipe defaults<br/>audio.gain, haptics.gain"]
  D --> Out["Resolved: visual full(tier, density) / reduced / none,<br/>audio gain?, haptic scale?"]
```

| Rule | Value |
|---|---|
| Critical thermal state (3) | nothing plays |
| Serious thermal state (≥ 2) | no haptics; the tier drops to mobile |
| Low Power | haptic ceiling ×0.7, small-particle density ×0.55, mobile tier |
| Other audio playing | no sound |
| Reader visual level | subtle ×0.45, balanced ×0.75, full ×1 density |
| Reduce Motion (system or reader) | the poster still (`quality.poster`), dissolved in and out; no flashes or shakes |
| `efficientQuality` | the efficient tier without Low Power's thinning |

A nil modality is never prepared: no audio render, no haptic engine.

## Design decisions

- The orchestrator holds **no domain logic**. Composition belongs to the compiler, and synthesis to each engine.
- **Reader first.** Recipes can say only `optional` or `preferred` for audio and haptics (`requires.audio`/`requires.haptics`).
- **Failure isolation.** An engine's `onStopped` removes that modality only.

## Interfaces and dependencies

Input: plan, `EffectSensoryPreferences`, `ExperienceSystemState`, restrictions. Output: engine commands and observable
`phase`. iOS: `@MainActor @Observable`. Web: an equivalent class with an event emitter (M3).

## Status

**Implemented (iOS)**, simulator-tested (`ExperienceEngineTests`, 15 tests). Web: `EffectPlayer.tsx` plays the three
modalities without the resolver; the port is planned for M3.

## Extension points

A process-wide **arbiter** for several sessions at once (shared audio ducking, a haptic queue) is not designed yet.
Today, inline effects can play several at once, and full-screen effects play one at a time, queued by the app.
