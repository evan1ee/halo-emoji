# ADR-0051: A part of the show that repeats

- **Status:** Proposed
- **Date:** 2026-12-24
- **Amends:** [ADR-0003](ADR-0003-precomposed-deterministic-execution-plan.md) (how long a show may be)

## Context

A plan holds at most 5 s, and `stage.loop` accepted only `once`. A dance, falling snow or a celebration that goes on needed every beat written out, and
still ended at 5 s.

## Decision

1. `stage.loop` takes `{ "from", "to", "times" }` (`stage.loop`, registry 32): that part of the plan plays `times` times. It lasts at least 0.5 s, and repeats
   add at most 10 s, so no show passes 15 s. It ends by itself: one send is still one performance.
2. **The plan does not grow.** `EffectPlayback` says which plan, and which moment in it, to draw at each playing time. iOS, the web player and the render tool
   ask only it. Budgets and the 5 s limit still apply to the plan.
3. **What is in the air stays there.** Particles, pieces, flashes and shakes of one pass live on into the next. Characters, curves, lights and passes follow the
   clock, so the author ends the part as it began.
4. Sounds and touches repeat with the picture. A held sound that began before the part lasts through all repeats; one that began in it gives way to its own repeat.
   Continuous touch counts once per repeat against the comfort budget, and the limits on taps grow with the length.
5. A loop and a time remap cannot be combined (S10).

## Alternatives

- **Raising the 5 s limit.** Every sampled path, collision and budget grows with it, for all shows.
- **Endless loops.** A chat with several would never be still, and sound and touch cannot be scheduled ahead without an end.
- **A crossfade at the seam.** Two pictures at once cost twice, and every character shows double.

## Consequences

- The render tool and the web player now also obey `timeline.remap`, which only the iOS player did.
- Nothing checks that a character ends the part as it began it; a jump there is the author's mistake.
- No shipped recipe loops. **Measured on iPhone 16 (2026-12-29, final optimized build, [evidence](../quality/evidence/device/iphone16_2026-12-29.json), [report](../quality/HALO_EMOJI_DEVICE_ACCEPTANCE.md#v070-p4p6-measurements)):** a 120 s back-to-back endurance run of `showcase.lantern_focus_loop` (`15` consecutive `7.2 s` plays with audio + haptics) held median p95 **`2.90 ms`** (`2.88–2.90 ms`, worst `2.93 ms`), `0` hitches, `1` late display frame, thermal **`0` (nominal)**, and flat memory at **`149.4 MB`** (down from `322.3 MB` pre-fix).
