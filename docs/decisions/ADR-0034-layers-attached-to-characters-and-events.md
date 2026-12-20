# ADR-0034: Layers attached to characters and events

- **Status:** Accepted. [Reviewed](../quality/HALO_EMOJI_RELEASE_ACCEPTANCE.md#architecture-decisions) 2026-12-20
- **Date:** 2026-12-19
- **Extends:** [ADR-0003](ADR-0003-precomposed-deterministic-execution-plan.md) (precomposed plan),
  [ADR-0005](ADR-0005-capability-registry.md) (Capability Registry)

## Context

FX, lights and force fields could name a character; particle layers could not. An aura, a trail or energy gathered by a moving
character had to be keyed by hand. It is the first P1 gap (`gap.anchors`), and filled growth, masks and colliders wait for it.

## Decision

*Implemented:* `packages/ios/Sources/HaloFXCore/EffectRecipeV5+Anchors.swift`, capability `visual.layerAnchors` (registry 21).

1. **The existing `anchorPoint` is reused** in `emitter.at` and in `motion.to` of `spring`, `homing` and `bezier`.
2. **Birth and life are separate choices.** A particle is born where the character is at that moment. `emitter.follow: true`
   then carries it along (an aura); without it the particle stays behind (a trail).
3. **A target is tracked while it moves**, so what homes in on a character ends on it.
4. **Everything is resolved when the plan is built.** Births and events keep the closed-form path. Only a moving reference bakes
   the existing `ParticleTrack`, at the solver's 60 Hz. No new motion type, shader or renderer branch, so any moment can still be
   drawn at once, and a plan needs nothing new from another platform.
5. **What could not play as written is refused** (S5): following anything but a character, following with a motion that names a
   place, or combining `follow` or an anchored target with a `forceField`. Both validators share the rules.

## Consequences

- Attaching draws no random numbers, and a layer that names no anchor takes none of this code: V1 plans and frames are unchanged.
- A runtime at registry 20 refuses such a recipe and plays its fallback, because the capability must be declared (S13).
- At an instant change of speed, a followed particle is up to 2.2 points off for one frame. Elsewhere it is within 0.3 points.
- Tracks count toward the 60,000-sample budget: 480 attached particles living 2 s use 41,000.
- `follow` copies position only, not the character's turn, size or squash.

## Alternatives considered

- **A live `carried` motion evaluated per frame.** Rejected: exact at corners, but every renderer and the web plan would need it.
- **Always follow.** Rejected: trails, footsteps and tears must stay behind.
- **Layers inside `fields` and `environment` too.** Not done: the block bakes the path. A layer with an anchored `forceField` does the same.
