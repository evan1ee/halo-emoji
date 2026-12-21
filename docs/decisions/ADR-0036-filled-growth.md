# ADR-0036: Filled growth

- **Status:** Accepted. [Reviewed](../quality/HALO_EMOJI_RELEASE_ACCEPTANCE.md#architecture-decisions) 2026-12-20
- **Date:** 2026-12-20
- **Extends:** [ADR-0003](ADR-0003-precomposed-deterministic-execution-plan.md) (precomposed plan),
  [ADR-0005](ADR-0005-capability-registry.md) (Capability Registry),
  [ADR-0035](ADR-0035-scenes-that-attach-repeat-and-react.md) (shapes on characters)

## Context

`morph` and `branch` draw outlines. A flower, a wing or a fan could only be glowing lines, so nothing could open. This is the first
P2 item of [the roadmap](../audit/EXPRESSIVE_CAPABILITY_AUDIT.md#roadmap).

## Decision

*Implemented* on iOS in registry 23.

1. **Two shapes, one material.** `visual.shapes[]` gains `bloom` (blades around a centre) and `unfold` (blades from a hinge). Both are
   made of a `blade`: `petal`, `leaf`, `feather`, `panel` or `crystal`.
2. **A blade is a particle** of kind `blade` (`EffectScript+Blade.swift`). Its pose is a formula of show time, so any moment can be
   drawn on its own. It is never thinned: a flower missing petals is half a flower.
3. **`open` is a curve**, so things also close. `stagger` makes the blades follow one after another.
4. **Petals follow the golden angle**, or even rings with `whorls`. `tilt` shows the same flower from the side.
5. **One GPU tile and one shader for all blades** (`EffectBlades.swift`). The existing shaders are unchanged. Canvas draws the same
   outlines with a gradient and a rib.
6. **On a character, blades stay on it**, on one shared path sampled 240 times a second, as passes are.
7. **A field a shape would ignore is refused** (S5), as are more than two colours.

## Consequences

- A runtime at registry 22 or older refuses such a recipe and plays its fallback (S13). The web runtime does not have it yet.
- Both open behind characters by default, so the emoji stays in front.
- The drawing order is that of the open flower. A tilted bud can show a petal in front that belongs behind.
- Where blades overlap they show through each other during the final fade.
- On Canvas an ice arm is a needle without side branches.

## Alternatives considered

- **Free filled paths in recipes.** Rejected: a petal would be twenty points to write, would not open, and could not be shaded.
- **Petals as confetti particles.** Rejected: each would need its own layer to reach its place, and they would not overlap in order.
- **A 3D mesh.** Rejected: a depth buffer and a second pipeline, for shapes a few curved tiles already show.
