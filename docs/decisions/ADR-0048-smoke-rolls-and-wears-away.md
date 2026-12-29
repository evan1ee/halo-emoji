# ADR-0048: Smoke rolls, wears away and laps around feet

- **Status:** Proposed
- **Date:** 2026-12-24
- **Amends:** [ADR-0040](ADR-0040-web-shares-the-swift-core-and-drawing-rules.md) (the frame list both players draw)

## Context

Smoke was four fixed pictures of a puff that grew, leaned and faded. Many of them over each other added their fine grain up to wool, every
puff ended in a round edge, and a character looked cut out of the smoke behind it.

## Decision

1. **Softer pictures.** Bigger billows, less grain, and light worked out over a few pixels, so folds are lit and not their texture.
2. **One body.** The five lobes of a `billow` puff are brighter on top and darker below, by where they lie in the puff.
3. **Rolling.** Two reads of the noise texture push the picture about, rising through it as it ages.
4. **Wear instead of fading only.** Each puff tells the shader how much of its life is over. Its edge dissolves from the outside in, unevenly, and
   what is left lies in wisps.
5. **Lapping.** Smoke behind a character's feet ([ADR-0047](ADR-0047-places-on-an-emoji.md)) is drawn once more in front of it, only around the feet and at most 24
   puffs a frame.
6. No recipe field. It is how the engine draws `smoke`. All of it is a function of age and seed.

## Alternatives

- **Simulating the smoke.** Not random-access, so it could not be scrubbed or shown as a still.
- **Longer strips of ready-made frames.** Megabytes of texture for each size, and still the same few puffs.

## Consequences

- Every show with smoke, 21 of 34 catalogue recipes, looks different. No plan, sound or haptic changes. The unevenness of a puff's rim goes from
  5 % when young to 14 % when old.
- 60 frames of a whole screen of smoke took about 3 % longer to render on a Mac. **Measured on iPhone 16 (2026-12-29, final optimized build, [evidence](../quality/evidence/device/iphone16_2026-12-29.json), [report](../quality/HALO_EMOJI_DEVICE_ACCEPTANCE.md#v070-p4p6-measurements)):** switching `optionalPasses: false` (skipping the finer noise read and foot-lapping copies alongside other optional work) reduced peak Metal GPU time on smoke-heavy recipes by **9.0–28.9%** (`bomb_explosion` 10.10→9.19 ms −9.0%, `mind_blown` 8.72→7.85 ms −10.0%, `fire_and_ice_fight` 10.53→8.98 ms −14.7%, `meteor_impact` 3.98→3.40 ms −14.8%, `rage_burst` 3.62→2.58 ms −28.9%). Smoke-heavy recipes remain among the 14 exceeding 8 ms (D9). No person outside this work has reviewed the look.
- Canvas, the fallback, has the softer pictures and the shading, but neither the rolling, the wear nor the lapping.
