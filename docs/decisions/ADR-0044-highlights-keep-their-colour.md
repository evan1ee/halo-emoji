# ADR-0044: Highlights keep their colour

- **Status:** Accepted
- **Date:** 2026-12-24
- **Amends:** [ADR-0041](ADR-0041-cinematic-look-of-the-shared-renderer.md) (the last pass of the shared renderer)

## Context

The renderer adds light in half floats and brings it under white in its last pass. Each channel did that on its own and was at
full by about 1.4 times white, so any bright light, whatever its colour, ended as flat white: a fifth of the stage in
`lightning_strike`, with the ⚡ lost inside it. 9 of 34 catalogue recipes were over the advisory clipping limit. The 8-bit output
also showed bands in slow, dark gradients.

## Decision

1. **A longer shoulder.** Colours up to 0.85 are shown as they are, as before. Above it each channel nears white without reaching it.
2. **The weakest channel is held back** (`rolledHighlights` in `EffectCompositor.metal`, `highlightRoll` in `passes.wgsl`) in
   proportion to the strongest, less the hotter the light is. Fire goes to gold and ice to pale cyan. Grey stays grey, and more light
   never makes a channel darker.
3. **Colour fringes come after the curve,** so a white bolt is white with coloured edges.
4. **Dither:** under half an 8-bit step, in a fixed pattern over the screen, so a frame is still a function of plan and time. A colour that
   is an exact step does not change.

## Alternatives

- **Keep the hue exactly.** Salmon fire, dull faces and garish fringes: light looks hot because its hue moves towards yellow and white.
- **Hold back the middle channel too.** Peach fire.
- **Blend in linear light, an exposure curve, wide colour or HDR output.** Not done. Each changes far more; `gap.highlights` keeps them.

## Consequences

- All 34 recipes are within the clipping limit. That check counts near-pure white, which the curve now rarely reaches, so it is weak
  evidence alone. In the areas that used to be flat white, over four recipes, the spread between channels went from about 1 to 13 to 50
  of 255 and the change from pixel to pixel from 0.2 to 1.1 to 1.5, some of it dither.
- Pixels in bands went from 2 to 26 % to none in the same frames.
- Every frame with bright light changes, and most others by one level at most. No recipe, plan, sound or haptic does. Bright scenes are
  a little less bright.
- GPU time on a Mac shows no steady change over three recipes. **Measured on iPhone 16 (2026-12-29, final optimized build, [evidence](../quality/evidence/device/iphone16_2026-12-29.json), [report](../quality/HALO_EMOJI_DEVICE_ACCEPTANCE.md)):** the final tone-map/dither pass (FP16 texture sampling) ran on all 34 catalogue recipes (34/34 deterministic, median p95 `6.76 / 6.61 ms`); note 14/34 recipes remain over 8 ms (down from 17 pre-fix) and 7 drop to `l1` (down from 8) alongside other P4–P6 and recipe changes.
- The owner accepted the look on 2026-12-24 from before and after frames of all 34 recipes, rendered on a Mac.
- Canvas, the fallback, has no such pass and still clips.
