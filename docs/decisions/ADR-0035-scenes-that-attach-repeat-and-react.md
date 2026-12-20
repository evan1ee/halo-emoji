# ADR-0035: Scenes that attach, repeat and react

- **Status:** Accepted (whether people tell the six hand-overs apart is still open). [Reviewed](../quality/HALO_EMOJI_RELEASE_ACCEPTANCE.md#architecture-decisions) 2026-12-20
- **Date:** 2026-12-19
- **Extends:** [ADR-0003](ADR-0003-precomposed-deterministic-execution-plan.md) (precomposed plan),
  [ADR-0005](ADR-0005-capability-registry.md) (Capability Registry),
  [ADR-0034](ADR-0034-layers-attached-to-characters-and-events.md) (attached layers)

## Context

Parts of a scene could not follow, consume, multiply, repeat or set each other off, and no character could take, become, guard
or move another. These are the remaining P1 milestones (P1.2–P1.7) of
[the roadmap](../audit/EXPRESSIVE_CAPABILITY_AUDIT.md#roadmap).

## Decision

*Implemented* on iOS in registry 22, under `packages/ios/Sources/HaloFXCore/`.

1. **Passes and grown shapes use the same `anchorPoint`** (`visual.sceneAnchors`, `EffectRecipeV5+Anchors.swift`). A pass
   follows its character; a shape grows from where the character is when it starts.
2. **An attractor may swallow** (`visual.capture`). `capture` is a radius. A particle's track is cut where it enters, which can
   set off children (`onCapture`) and announce an event.
3. **Children may have children**, up to three generations (`visual.generations`). S22 counts the whole family from the recipe
   alone and refuses more than 500 live or 2,000 in all. It never thins.
4. **Repetition is expansion** (`recipe.scenes`, `recipe.repeat`, `timeline.tempo`; `EffectRecipeV5+Templates.swift`). Templates
   carry whole scenes; an instance may `repeat`; any time may be a `beat`. Both validators expand to the same recipe before
   anything else reads it, so the solver and the renderers know nothing about it.
5. **Events from what happens** (`timeline.events`, `EffectRecipeV5+Events.swift`). Keyframes and FX have a known time. The time
   of a landing, a capture or a wave's arrival comes from building the plan once without it and looking.
6. **A loop is refused by shape, not by running** (S20): an event may not wait for itself, as both validators read it from the
   recipe. Starting an action *when* something happens is not a loop, because nothing before it changes.
7. **Six hand-overs** (`interaction.action.absorb`, `merge`, `split`, `shield`, `carry`, `throw`;
   `InteractionLibrary+Handover.swift`). Each turns on one moment, its `emitsAt`, marked by `.peak`.

## Consequences

- A recipe without these fields takes none of this code. Their random numbers come from streams of their own.
- A runtime at registry 21 or older refuses such a recipe and plays its fallback (S13). The web runtime has none of it yet.
- **Landing, capture and arrival times can depend on the seed**, because particles do. Keyframe, FX and action events never
  do, unless they wait for one that does.
- Each step in a chain of observed events costs one more build of the plan, before the show starts.
- An observed event that never happens is placed at the end of what it waited for, so the rest still plays.
- `merge` and `split` need both sides declared as characters. Artwork does not blend.

## Alternatives considered

- **Live events during playback.** Rejected: a moment could no longer be drawn on its own, and sound needs its times early.
- **Thinning a family that is too large.** Rejected: an effect that silently loses half its stars is half a recipe.
- **Nested templates.** Not done: no concept needed them.
- **Attached passes evaluated by each renderer.** Rejected: the plan carries the path, so renderers stay free of characters.
