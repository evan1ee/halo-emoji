# ADR-0006: Seeded, named-stream variation with conformance vectors

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Effects should look natural and different on every send, yet identical for every recipient of the same message, and
reproducible in tests. Halo already derives independent streams from one seed with SplitMix64 and proves the Swift and
TypeScript cores against shared vectors ([audit §3.4](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#34-experience-layer-v)).

## Decision

- One `UInt64` seed per playback instance. The sender chooses it, or the API draws a fresh one when none is given.
- Streams are derived with `derive(seed, salt)` and the fixed salts (`visual`, `playback`, `event`, `temporal`,
  `audio`, `haptic`, `interaction + n`). A salt is never reused, and adding a stream never changes the others.
- The five variation levels (playback, temporal, event, spatial, cross-modal) map onto these streams
  ([VARIATION_SYSTEM](../multimodal/VARIATION_SYSTEM.md)).
- Variation profiles are bounded by hard ceilings that no recipe can exceed. A recipe can narrow variation, never widen it.
- `spec/conformance/` holds the vectors (moved from Halo at M1). Every runtime must pass them.

## Consequences

- "Different every time" is a property of the seed, not of the runtime. Previews in the Studio offer "reroll seed" and "lock seed".
- Integer arithmetic must be exact on every platform (BigInt in TypeScript). Float results are compared with tolerance.

## Alternatives considered

- **Platform RNGs (`SystemRandomNumberGenerator`, `Math.random`).** Not reproducible, and recipients would see different shows.
- **One stream for everything.** Editing the audio would move the particles. Halo already found and fixed this problem.
