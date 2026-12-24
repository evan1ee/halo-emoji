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
- 60 frames of a whole screen of smoke took about 3 % longer to render on a Mac. **Not measured on a phone**, where smoke is the
  most drawn material. No person outside this work has reviewed the look.
- Canvas, the fallback, has the softer pictures and the shading, but neither the rolling, the wear nor the lapping.
