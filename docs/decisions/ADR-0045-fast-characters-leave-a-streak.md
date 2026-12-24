# ADR-0045: Fast characters leave a streak

- **Status:** Proposed
- **Date:** 2026-12-24
- **Amends:** [ADR-0040](ADR-0040-web-shares-the-swift-core-and-drawing-rules.md) (the frame list both players draw)

## Context

Sparks are drawn as the path they flew, but an emoji was one sharp copy per frame. At 12 points a frame or more its copies are seen
apart: 11 of 34 catalogue recipes had such a stretch of 0.1 s or longer.

## Decision

1. **A shutter of one frame** (1/60 s, half before and half after the frame's time), so the streaks of two frames meet. The way is worked
   out from the poses at both ends (`CharacterShutter.swift`, shared by both players), so a frame is still a function of plan and time.
2. **On screen, not on stage.** Position, turn, scale, lean, parallax and camera count. An emoji the camera follows stays crisp; a spin
   streaks at its rim and not at its hub. Shake is left out.
3. **Only what is fast.** Nothing below 3 points a frame, all of it from 9: the eye follows what is slower.
4. **A jump is a cut.** When a quarter of the shutter holds more than 85 % of the way there is no streak. The `strobing` advice counts what
   streaks leave open, so it now names recipes that jump, and its cause is the recipe.
5. **The shader averages 4 to 24 reads** along the way, about three pixels apart, each from a copy about as soft as they are far apart. Aura,
   blur and rim light follow the same way.
6. No recipe field. It is how the engine draws, like the edges of ADR-0043. It is left out with the other optional passes, under reduced
   motion and when a phone is short of time.

## Alternatives

- **Blend several whole frames.** Costs the whole picture each time, for one emoji.
- **Blur by the difference to the last frame drawn.** A frame would depend on what was drawn before it.
- **Half a frame, as film does at 24.** Leaves half the gap open at 60.

## Consequences

- Strobing: 11 of 34 recipes before, none now. `emoji_fight` also just passes the recorded screen presence bar (0.111 of the show nearly
  empty, 0.139 before, 0.12 allowed). No plan, sound or haptic changes.
- Rendering 30 frames of three busy recipes on a Mac took about 2 % longer. **Not measured on a phone.** No person outside this work has
  reviewed the look.
- The way is straight within one frame, so a very fast spin streaks along chords.
- Not streaked: emoji particles, shattered pieces, shadows, and Canvas, the fallback.
