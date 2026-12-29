# ADR-0046: Emoji bend, puff and follow through

- **Status:** Proposed
- **Date:** 2026-12-24
- **Extends:** [ADR-0030](ADR-0030-halo-emoji-product-direction.md) (characters are native emoji, moved by data)

## Context

An emoji stretched, sheared, rippled and melted, but always as one flat picture. It could not lean into a run, puff up before a
sneeze or wobble to rest, which is most of what acting is made of.

## Decision

1. **`emoji.flex`** (registry 28), keyed like the look: `bend` arches the glyph from its foot, `bulge` puffs or pinches its middle,
   and `squash` flattens it along `squashAngle` and widens it across, keeping its area.
2. **Bend and bulge are worked out backwards, per pixel** (`unflexed` in `EffectCompositor.metal`, twin in `sprites.wgsl`): the middle
   line follows a circle through the foot, so where a pixel came from is a formula, not a mesh. Canvas draws 72 rows along the same arch.
3. **A squash is only a scale and a shear**, so it is folded into those and every renderer has it already.
4. **`emoji.jiggle`**: one number per character. A mass on a spring follows the feet, worked out once when the show is planned
   (240 steps a second, kept 60 times a second), so a frame still needs no history. Behind to the side it bends, behind up or down it
   stretches. The feet stay where the recipe put them. A jump is a cut and does not throw the body.
5. The new parts of a plan are left out of its canonical form while empty, so every plan made before is byte for byte the same.

## Alternatives

- **A grid of points over the glyph**, as first proposed. More to send and draw, and nothing asked for needs more than the formula.
- **Working the spring out while drawing.** A frame would depend on the frames before it.
- **Turning jiggle on for every character.** It would change every shipped show.

## Consequences

- No shipped recipe changed with this. [ADR-0052](ADR-0052-expressions-act-with-the-whole-body.md) brings bends into the expressions and three shows.
- What is fixed to a character (a hat, an aura's light, a mask) follows its place, scale and turn, not its bend. The contact shadow is of the
  unbent glyph.
- At full bend a wide emoji folds tightly on its inner side.
- Measured on iPhone 16 (2026-12-29, final optimized build, [evidence](../quality/evidence/device/iphone16_2026-12-29.json)): acting/flex/jiggle catalogue recipes ran deterministically (8/8 distinct frames); `laugh_explosion` 4.19–4.42 ms, `heart_explosion` 4.69–4.87 ms, `emoji_fight` 6.38–6.51 ms, `warm_hug` 3.51–3.54 ms (all `l0`, `60.1 fps`, 0 hitches). No person outside this work has reviewed the look.
