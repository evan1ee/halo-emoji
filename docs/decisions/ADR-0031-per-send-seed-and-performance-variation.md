# ADR-0031: Per-send seed and performance variation

- **Status:** Accepted
- **Date:** 2026-12-18

## Context

[ADR-0006](ADR-0006-seeded-stream-variation.md) made every show a pure function of one seed. Three gaps remained for
Halo Emoji messages:

1. **The wire.** The Halo app already sends a 32-bit seed in its `express.effect` data and falls back to a hash of the
   event id, but this repository had no codec for that data, so nothing here proved that every runtime reads it the same
   way, and the data did not say which variation derivation the sender built with.
2. **Replays across versions.** The variation derivation had one version. Changing it would change how every old
   message replays.
3. **Too little visible variation in the hero.** Seeds varied particles, FX and sound, but each character's motion was
   fixed by the recipe, so repeated sends of one emoji looked almost the same.

## Decision

**One send = one seed = one performance. The seed changes the performance, never the identity.**

- **Fresh seed per send.** The sender draws 32 random bits once, when the message is created: `HaloFXEngine.newSend`
  on iOS (system generator), or `newSend(effect, entropy)` on the Web, with 4 bytes the app draws from Web Crypto. 32 bits
  is what every Halo client's decoder accepts (iOS `EffectModule.Root.seed: UInt32`), and is exact in every JSON parser.
  The portable cores never draw randomness themselves (ADR-0015 guards).
  *Implemented:* `packages/ios/Sources/HaloFXCore/EffectSeed.swift`, `packages/ios/Sources/HaloFXUI/HaloFXEngine.swift`,
  `packages/web/core/src/messageEffect.ts`.
- **Effect data on the wire** (the `express.effect` object; the Halo app puts it in the event and reads it back with
  this codec of the Matrix event content, owned by the Halo app per
  [ADR-0013](ADR-0013-custom-recipes-on-the-wire.md)):
  the `data` of Halo's `express.effect` envelope, version 1:
  `{ "effect": "<id>", "seed": <0 … 4294967295>, "variation": <version>, "intensity"?: 1|3, "text"?: "…" }`.
  `variation` is the only new key, so the envelope stays at version 1 and older Halo clients still read every message
  (they ignore `variation` and play as before). Intensity 2 (normal) is left out, as Halo writes it. The codec writes only
  these keys and keeps every other key (ADR-0013's `recipe`, …).
  *Implemented:* `HaloEmojiMessageEffect` (Swift), `readMessageEffect` / `writeMessageEffect` (TypeScript).
- **Reading rules, identical on every client:**
  - `seed`: an integral number from 0 to 2^32 − 1, the range every Halo client reads. Anything else (missing, boolean,
    larger numbers, strings) falls back
    to a seed derived from the Matrix event id: FNV-1a 64 over its UTF-8 bytes, exactly the Halo app's existing fallback.
    Every device sees the same event id, so no server randomness or synchronisation is needed.
  - `variation`: missing means 1 (the message predates version 2 and plays as it always did). A version newer than the
    runtime plays with the runtime's newest: the identity holds, the performance may differ.
  - `intensity`: an integer clamped to 1…3, as Halo clamps it; anything else means 2 (normal).
- **Versioned derivation.** `EffectVariation.make(seed:profile:version:)` reproduces version 1 exactly and adds version 2.
  A message replays with the version it names, so a later version never changes how an old message plays. Version 1
  plans hash exactly as before: the performance is an optional value that is `nil` in version 1, and plan hashing omits
  it when `nil`.
- **Version 2: the performance.** It is drawn from a new, independent stream (`performance`, salt `0x9E2F`; six draws in
  a fixed order), so no version 1 value moves. Within the bounds of `EffectVariationProfile.Performance`:

  | Varies | Default | Ceiling | Not touched |
  |---|---|---|---|
  | Heading of free-drifting particles | ± 4° | 8° | Bounced, homing, simulated and orbiting paths |
  | Particle spin direction (whole show) and rate | ± 12 % | 25 % | Path-aligned shapes |
  | Secondary-motion tempo (sway, flutter, flap) | ± 8 % | 15 % | Event timing |
  | Fine particles left out (sparks, confetti, snow, stars, bokeh, pixels) | ≤ 6 % | 12 % | Groups of fewer than 16, bounced parents, glows, glyphs, text |
  | Each character's rocking amplitude | ± 15 % | 30 % | Rest pose (upright stays upright), path, timing, emoji |
  | Each character's size | ± 3 % | 5 % | — |
  | Which way a lone character's rocking starts | 50 % | — | Characters that flip or share the stage |

  Energy, colour, wind and flicker vary as in version 1, and so do the energy and pitch of sound and the strength of
  haptics. Families narrow these bounds (`fire` turns less; `symbolic` varies less). A recipe narrows or widens them within
  the ceilings with `variation.performance`, or switches them off with `invariant: ["performance"]`. This is registry
  revision 20, capability `variation.performance`.
  *Implemented:* `packages/ios/Sources/HaloFXCore/EffectVariation.swift` (`EffectPerformance`,
  `EffectScript.applyPerformance`), and the same draws and plan transform in `@halo-fx/core`
  (`makePerformance`, `characterPerformance`, `keepsParticle`, and `applyPerformance` in
  `packages/web/core/src/performancePlan.ts`). Both are proven against the same plan vectors. *Planned:* the Web planner
  that composes a whole plan (M3) calls `applyPerformance` after composition, as iOS does.
- **One build path.** The player, the render CLI (`--variation <n>`) and the tests all call
  `EffectVariation.resolve(effect:seed:version:stored:library:)`, so a replay, a rebuild and the first play always agree.
- **Conformance.** `spec/conformance/send_seed_v1.json` fixes the event-id fallback, the codec (including
  canonical JSON bytes), the version 2 draws, and the performance step on sample plans (`plans`: particles of every rule
  in, transformed plan out). iOS (`PerSendSeedTests`) and `@halo-fx/core` (`messageEffect.test.ts`) both
  check it. iOS also checks every catalogue recipe: replays (including over the wire) are bit-identical; five seeds give
  five different shows; characters, emoji, paths, events, cue and haptic timing are unchanged; particle counts never rise;
  cost never rises.

## Consequences

- Repeated sends of the same emoji are visibly different takes. The same message is the same show on every device and
  every replay.
- Adding a version 3 means a new stream and a new `variation` value. Versions 1 and 2 must stay reproducible.
- The CLI's default (`--variation 0`) still builds the bare plan, so recorded evidence is unchanged. Previews of a send
  should pass `--variation 2`.

## Alternatives considered

- **A 64-bit seed as a hex string, in a new envelope version.** Exact in JavaScript too, but every Halo client released
  so far reads only a 32-bit number and would drop such a message's seed. 32 bits are plenty to tell sends apart.
- **Re-roll the choreography per send** (paths, timing, event order). Rejected: it changes what the effect *is*, and it
  would break the event table that anchors FX, sound and haptics.
- **Per-client randomness for "freshness".** Rejected: recipients would see different shows (ADR-0006).
