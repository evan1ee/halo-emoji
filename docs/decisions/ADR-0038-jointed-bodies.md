# ADR-0038: Jointed bodies

- **Status:** Accepted. [Reviewed](../quality/HALO_EMOJI_RELEASE_ACCEPTANCE.md#architecture-decisions) 2026-12-20
- **Date:** 2026-12-20
- **Extends:** [ADR-0003](ADR-0003-precomposed-deterministic-execution-plan.md) (precomposed plan),
  [ADR-0005](ADR-0005-capability-registry.md) (Capability Registry),
  [ADR-0037](ADR-0037-scenes-that-cut-collide-flow-and-change.md) (colliders, masks, depth)

## Context

The last gap on [the roadmap](../audit/EXPRESSIVE_CAPABILITY_AUDIT.md#p3-jointed-bodies): nothing could hang, trail or be tied to anything
else. A balloon had no string, a kite no tail, and a swing had to be keyed by hand.

## Decision

*Implemented* on iOS in registry 25 (`ChainModule.swift`, `EffectRecipeV5+Chains.swift`, `EffectChains.swift`).

1. **One block, `visual.chains[]`** (`visual.chains`, at most 8, 2 to 32 links each). Held `at` one end, or `to` a second. Five looks:
   string, rope, ribbon, links and tail. Anchors, curves, times, colliders, masks, force fields and depth are the ones that exist.
2. **It is solved once, while the plan is built**, at 240 steps a second, and kept as joint places 60 times a second. A frame
   reads between two of them, so it stays a pure function of time. Nothing in a chain is drawn by lot.
3. **All links of a chain are put right together** (one tridiagonal system a step), not one after the other, so a long chain with
   something heavy on it does not stretch. When it folds up within one step, each joint is put back beside its neighbour instead.
4. **A chain can carry a character.** The character hangs by a point (`carries.offset`) as one more stiff link, so it swings and turns as
   a body does. The chain writes its keyframes before the actions play, so others meet it where it really is.
5. **Entrances and expressions do not pull.** The chain is worked out on the cast without them; the drawn ends follow the characters.
6. **`stiffness` makes it a tail** that stands out and trails, and `wag` makes it beat. `pushes` and `release` happen at a time or event.
7. **A new pipeline draws it**: tiles that share their edges. Recipes without a chain never use it.

## Consequences

- A runtime at registry 24 or older refuses such a recipe and plays its fallback (S13). The web runtime does not have it yet.
- A chain pulls on what it carries, never on what holds it: a dog cannot drag its owner.
- Chains do not touch themselves or each other, and only their joints meet colliders: between two, a link can cut a sharp corner.
- Two ends pulled further apart than `length` stretch it, because no shape would fit.
- A carried character cannot also have a `rotation` or keys with `at` (S5). Nobody hangs from themselves (S5).
- A half-transparent chain shows hairlines where it bends more tightly than its own width.
- Canvas, the fallback renderer, draws plain strokes of the same outline: no strands, satin or fur, and links without a hole.
- Emoji stay whole. A butterfly's own wings still do not flap; that would take cutting up the glyph.

## Alternatives considered

- **Moving joints one after the other (plain Verlet).** Rejected: with few rounds it stretches, with many it costs more than solving at once.
- **Stepping while the show plays.** Rejected: frames would depend on the ones before, and could not be drawn in any order.
- **A closed-form pendulum and a sine for tails.** Rejected: neither meets a collider, follows a hand or can be let go.
- **Separate blocks for ropes, tails and pendulums.** Rejected: they differ in two or three numbers.
- **Two-way pull between characters.** Left out: every action would have to be solved together with every chain.
