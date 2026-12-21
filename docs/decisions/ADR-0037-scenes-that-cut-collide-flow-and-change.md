# ADR-0037: Scenes that cut, collide, flow and change

- **Status:** Accepted. [Reviewed](../quality/HALO_EMOJI_RELEASE_ACCEPTANCE.md#architecture-decisions) 2026-12-20
- **Date:** 2026-12-20
- **Extends:** [ADR-0003](ADR-0003-precomposed-deterministic-execution-plan.md) (precomposed plan),
  [ADR-0005](ADR-0005-capability-registry.md) (Capability Registry),
  [ADR-0035](ADR-0035-scenes-that-attach-repeat-and-react.md) (anchors and observed events)

## Context

Seven P2 gaps were left in [the roadmap](../audit/EXPRESSIVE_CAPABILITY_AUDIT.md#p2-new-primitives): nothing could be hidden, stopped,
put back together or joined into water, the camera moved one flat plane, and sound and touch were fixed when they began. Most effects
that need one of them need two, so they are decided together.

## Decision

*Implemented* on iOS in registry 24 (`EffectRecipeV5+Scene.swift`, `EffectScript+Scene.swift`).

1. **Scene objects are named once and referred to.** `visual.colliders[]` and `visual.masks[]` stand on the stage, a character or an
   event. Layers, shapes, FX, characters and liquids name the `mask` they are cut to; layers, sub-emitters and liquids name what they
   `collides` with. Nothing is hit or hidden by accident.
2. **Colliders act while the plan is built** (`CollisionModule.swift`). A path is integrated once in fixed steps and kept as a track, as
   force fields do, so every frame is still a pure function of time. A landing can throw children (`onBounce`) and set off an event (`emits`).
3. **Masks are distances**: circle, ring, half-plane or a path of at most 16 corners, with soft edges and curves. The formula is the same
   in Swift and in the shader. Pieces, shadows and effects of a masked character are cut with it.
4. **Depth moves things around one plane.** `stage.camera.depth` says how much; a thing at depth 0.5 stays exactly where it was. A light
   that `casts` throws each character's silhouette on the ground.
5. **Liquid is one distance field** (`visual.liquids[]`): a sum of damped waves and at most 24 drops in flight. No solver. Drops meet
   colliders, strike the surface and disappear into it.
6. **`interaction.fx.assemble` is `shatter` played backwards**, on the same pieces. With `from`, they leave another character.
7. **Sound and touch take curves in show time**: `gain`, `pan`, `pitch` and `cutoff`, or `at` to follow a character; `intensity` and
   `sharpness`. `audio.duck` lowers every other track under `impact`.
8. **Shows that use none of it pay nothing.** The cut and placed shaders are a second set, derived from the first by rewriting the source,
   and compiled only for a recipe that needs them. Cues without curves take the old path through the synthesizer.

## Consequences

- A runtime at registry 23 or older refuses such a recipe and plays its fallback (S13). The web runtime has none of it yet.
- Particles do not touch each other, a liquid does not fill a container, and a mask cannot be a glyph's own outline.
- A liquid that refracts copies the picture under it: 20 to 40 MB more while it shows on iPhone 16.
- Canvas, the fallback renderer, draws round drops that do not join and does not refract. Masks, depth and shadows match.
- Liquid in front of the characters is also in front of every front layer.
- Core Haptics curves apply to a whole pattern, so each curved touch has a player of its own, at most eight in a show; `validate_recipe` warns about more. A
  pattern with five full curves is refused when it starts (measured), so a curve is sent in pieces of 12 points.
- Rewriting shader source relies on its layout. Debug builds stop if a function is missing, and the pixel tests compare the two
  sets. A Release build checks neither.

## Alternatives considered

- **Colliding in the renderer.** Rejected: frames would depend on the ones before, and could not be drawn in any order.
- **Masks as textures or stencils.** Rejected: a texture a mask, and no soft edge from a stencil.
- **A fluid solver.** Rejected: no random access, and unbounded cost on older iPhones.
- **Masks and depth inside the existing shaders.** Rejected: every shipped recipe would pay for them.
- **Seven separate schemas of anchors, curves and times.** Rejected: all reuse `anchor`, `param` and `timeRef`.
