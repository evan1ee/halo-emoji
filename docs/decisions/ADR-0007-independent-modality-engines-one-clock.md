# ADR-0007: Independent visual, audio and haptic engines on one clock

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Sound and haptics are optional, can be denied by the system (another app playing audio, no haptic hardware, Reduce
Motion), and differ greatly by platform (Core Haptics vs `navigator.vibrate`). Halo's `ExperienceSession` already
coordinates separate engines on one `ExperienceClock`.

## Decision

- Visual, audio and haptic engines are separate modules with one shared input (the execution plan) and one shared time
  (the experience clock, on monotonic host time).
- The **Experience Orchestrator** (Halo's `ExperienceSession`) resolves which modalities play from the reader's
  preferences and the system state, prepares them, starts them all at `t0 = now + lead`, and pauses, resumes and stops
  them together.
- A modality failing (audio interruption, haptic server reset) never stops the others.
- Engines never talk to each other. Cross-modal coupling exists only in the plan (shared energy, shared beats).

## Consequences

- Each engine can be replaced per platform, for example a WebGPU visual engine or a Web Audio worklet.
- Sync quality depends on each engine's ability to schedule at a host time. It is measured per platform
  ([CROSS_MODAL_SYNCHRONIZATION](../multimodal/CROSS_MODAL_SYNCHRONIZATION.md)).

## Alternatives considered

- **Audio-driven clock.** Breaks when audio is off, which is the common case.
- **One engine that does everything.** It couples platform APIs, and preference changes become all-or-nothing.
