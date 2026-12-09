# ADR-0003: Precomposed, deterministic execution plan

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Halo's engine composes a show once into an immutable `EffectScript`, and every frame is `f(script, t)` with closed-form
motion ([audit §3.1](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#31-pipeline-v)). This gives scrubbable frames, golden
tests, identical shows on every device for the same seed, and audio and haptics scheduled from the same data as the picture.

## Decision

Halo FX keeps this model and names it the **Execution Plan**:

`Recipe → (migrate) → validate → compile(seed, intensity, stage size, tier) → ExecutionPlan → engines read it against one clock`

- The plan is a pure value (`Sendable` in Swift, frozen in TypeScript). It holds every particle, wash, pass, curve,
  audio cue, haptic event, interaction rule and variation.
- Compiling is deterministic and draws randomness only from seeded streams. Anything that needs simulation runs at
  compile time and is stored as tracks ([ADR-0012](ADR-0012-simulation-tiers.md) tier 1).
- Live input (gestures) creates small **response plans** compiled from the interaction stream. The base plan never mutates.

## Consequences

- Effects are bounded in time (5 s today) and size (budgets), because the plan is held in memory.
- Long or endless effects (ambient loops) need a windowed plan. That is a deliberate future extension
  ([RUNTIME_LIFECYCLE](../architecture/RUNTIME_LIFECYCLE.md#extension-points)).
- Live GPU simulation (tier 2) is the one controlled exception. It is stateful per frame and only deterministic per
  platform.

## Alternatives considered

- **A per-frame stateful particle system** (classic emitters with integration). It does not scrub, needs fixed-step
  determinism on every platform, and its picture can drift from the pre-scheduled audio.
- **A node graph evaluated per frame.** Flexible, but it moves composition cost into every frame and makes the AI's job
  (and validation) harder. The plan can still be produced from a graph later.
