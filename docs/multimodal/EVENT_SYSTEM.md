# Event System

## Purpose

This document defines what an "event" is in Halo FX. Events are timed things that happen during a show (visual,
audio, haptic) and inputs that arrive during it (interaction). It also defines how events are addressed, scheduled
and varied.

## Event types

| Event | Recipe source | Plan form | Engine |
|---|---|---|---|
| Visual spawn | each particle (`timing.start + delay`) | `Particle.delay` | Visual |
| Wash | `visual.washes.*` (`t`) | `Flash`, `Vignette`, `Shake` | Visual |
| Pass window | `visual.passes[].start/end` | `EffectPass.start/end` | Visual |
| Audio cue (legacy) | `audio.cues[]`, `audio.motifs[]` | `Cue` (visual-stream variation) | Audio |
| Audio event | `audio.tracks[].events[]` | `Cue` with `Shape` (envelope, loop) | Audio |
| Haptic beat (legacy) | `haptics.beats[]` | `Haptic` | Haptic |
| Haptic event | `haptics.tracks[].events[]` (impact, rumble, ramp, pattern, base kinds) | `Haptic` | Haptic |
| Interaction | `interaction[]` (`tap`, `longPress`, `drag`) | `EffectInteraction` rules → response plans at run time | All |

## Addressing time

Every recipe time is a **TimeRef** ([TIMELINE_SYSTEM](TIMELINE_SYSTEM.md)): seconds, `{at: beat, offset}` or
`{act, u}`. This is how events in different modalities land on the same moment: "the boom" and "the flash" both
reference the beat `pop`.

## Scheduling

All events are resolved to seconds at compile time and sorted (`cues.sort`, `haptics.sort`). Engines schedule them
against the shared clock: audio renders them into one buffer, haptics build one pattern, and the visual engine evaluates
them per frame. Nothing is scheduled with timers.

## Event-driven intensity and variation

- Each moment has an **event energy**: `energy × (1 + eventJitter × u)`, where `u` comes from the event stream keyed by
  the moment's **30 ms time slot**. Everything that happens in the same slot (a burst, its boom, its impact) reads the
  same value. The value never depends on how many events came before it. [implemented: `EffectVariation.eventEnergy`]
- Each modality reads that energy through its own response curve: visual speed `√e`, flash strength `e`, audio level
  `e^0.8`, audio pitch `e^−0.15` (bigger sounds slightly deeper), haptic level `e^1.2`.
- Audio and haptic events may add bounded jitter (pitch ≤ ±12%, timing ≤ 30 ms, gain ≤ ±25%) from their own streams.

## Interaction events

A gesture becomes a **response**. The orchestrator compiles a small plan from the matching `interaction` rule. It uses
the `interaction` stream with index `n` (the nth response), places the rule's layer at the touch point (`emitter: touch`),
and applies a strength `s` clamped to 0.2…1 (tap 0.6; long press = hold/1.2 s; drag = speed/1500 pt/s, sampled every
60 ms). The particle count is multiplied by `s` and fixed. Sound and haptic levels are multiplied by `0.6 + 0.4·s`. It plays the live sound and a transient. At most `limit` responses are allowed per rule (default 12, maximum 48).
The base plan never changes.

## Design decisions

- Precompiled schedules (no runtime event bus) for everything known in advance. Only gestures are dynamic.
- Each event's stream draws are fixed in number (for example, five per audio event), so editing one event never shifts
  another ([VARIATION_SYSTEM](VARIATION_SYSTEM.md)).

## Status

**Implemented (iOS)** for all rows. Web: cue and haptic scheduling is implemented; tracks and interaction are planned (M3).

## Extension points

External events (music beat detection, message arrival) as host-supplied beats injected before compilation, which
keeps the plan pure. Not designed beyond this note.
