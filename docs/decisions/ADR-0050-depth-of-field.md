# ADR-0050: Depth of field

- **Status:** Proposed
- **Date:** 2026-12-24
- **Amends:** [ADR-0037](ADR-0037-scenes-that-cut-collide-flow-and-change.md) (the camera's depth)

## Context

The camera told near from far when it moved, but everything was in focus. Only a character could be blurred, by hand, so attention could not be
led from one character to another the way a film does it.

## Decision

1. `stage.camera.focus` is the depth that is sharp and `stage.camera.aperture` how strongly the rest blurs (`stage.focus`, registry 31). Both take curves. They
   use the depths recipes have: `modifiers.depth` of a layer, `characters[].depth`; anything else stands at 0.5.
2. **No blur pass.** Each thing is drawn softer, wider and thinner by its own distance from the focus (`FocusRules.swift`), so a small bright one becomes
   the soft disc a lens makes of it, and particles of one layer each have their own blur. The rule is in the shared frame list, so iOS and the web agree.
3. Canvas, the fallback, blurs each thing with a real filter by the same number.
4. Without the two fields no plan and no frame changes, except for two corrections: blurred emoji are read at 16 points and no longer show stripes, and the
   rays of `star` fade out where they used to stop in a square.

## Alternatives

- **Blurring the picture by a depth buffer.** Soft, see-through layers have no one depth at a pixel.
- **One offscreen picture and blur for each depth.** Particles of one layer have a range of depths, and every extra full picture costs a phone most.

## Consequences

- An exact blur for discs, lines and glyphs; for other outlines a close one. Smoke only gets wider.
- **Not blurred:** blades, chains, liquids, text, passes, and the elements drawn from noise (fire, ice, water, plasma, light shafts).
- A blurred thing covers more pixels, so an open aperture costs fill. Not measured on a phone.
