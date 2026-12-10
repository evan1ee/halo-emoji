# Variation System

## Purpose

Every playback should look, sound and feel naturally different, yet be exactly reproducible from its seed and stay
recognisably the same effect. This document specifies the five levels of variation and how they are bounded.

## Principle

**Randomise at creation, be deterministic at playback.** One `UInt64` seed per instance. Halo carries it in the
message (`express.effect.seed`, or FNV-1a of the event id for old messages), so every recipient sees the same instance.

## Streams [implemented: `EffectStage.Stream`, `EffectStreams`, `EffectNoise.derive`]

```mermaid
flowchart LR
  Seed((seed)) --> visual["visual<br/>(stage RNG = SplitMix(seed))"]
  Seed --> playback["playback · 0x9A7B"]
  Seed --> event["event · 0xE7E7"]
  Seed --> temporal["temporal · 0x7E39"]
  Seed --> audio["audio · 0xA0D1"]
  Seed --> haptic["haptic · 0x4A71"]
  Seed --> interaction["interaction · 0x1A7E + n"]
  Seed --> depth["depth · 0xDE97 + n"]
```

Each derived stream is `SplitMix(derive(seed, salt))`. A salt is never reused, and no stream's values depend on
another stream's draws.

## The five levels

| Level | What varies | Stream | Mechanism (implemented) | Bounded by |
|---|---|---|---|---|
| **1 Playback** | The instance's character: energy (≈1, triangular distribution), hue rotation, warm/cool shift, wind drift, flicker amount | playback | `EffectVariation.make`: always 6 draws in a fixed order | the profile, clamped by the ceilings |
| **2 Temporal** | Organic change during the show: soft kinds breathe and flicker; airborne kinds drift | temporal | coherent value noise evaluated at show time per particle (`temporal(at:index:)`), independent of frame rate | `flicker`, `flickerRate` |
| **3 Event** | Each moment's energy, and per-event audio and haptic jitter (pitch, timing, gain, voice variants) | event, audio, haptic | 30 ms time-slot keyed energy; fixed draws per event | `eventJitter` ≤ 0.2; pitch ±12%, timing 30 ms, gain ±25% |
| **4 Spatial** | Where and how every particle spawns and moves | visual | spans drawn in the fixed 20-draw order; modules use the same stream | the recipe's own spans |
| **4a Depth** (C6) | Each particle's depth in a layer with `modifiers.depth` | depth (one per depth layer, in order) | one draw per particle after its spatial draws, so the spatial stream is unchanged; `EffectRecipe.swift` `atDepth` | the layer's `depth` span, inside 0…1 |
| **5 Cross-modal** | The same moment is equally big in picture, sound and touch | — | one energy latent read through per-modality curves (√e, e^0.8, e^1.2…) | — |

## Profiles and ceilings [implemented]

Families: `standard`, `fire`, `smoke`, `cosmic`, `weather`, `celebration`, `symbolic` (colour never varies; hearts and
flags keep their meaning), `neutral` (nothing varies). A recipe may pick a family and override fields, and may declare
`invariant: [color, energy, wind, flicker]`. Hard ceilings that nothing can exceed: energy [0.75, 1.25], event jitter
0.2, hue 15°, warmth 0.15, wind 60 pt/s, flicker 0.3, flicker rate 4. The validator rejects recipes above them (S11).

## Reproducible playback

- Same seed, recipe, intensity, stage size class and tier → same plan.
- The Studio offers **lock seed** (iterate on a stable preview) and **reroll** (see the range).
- `EffectVariation` is Codable and versioned (`currentVersion = 1`). A stored variation of another version is
  re-derived, never mixed.

## Design decisions

- **Identity is invariant:** timing, choreography, counts, shapes and the message never vary. Only energy, colour,
  wind and texture vary.
- The family is **declared, not guessed** (D6, implemented 2026-12-10). A recipe names it in `variation.profile`; every
  release recipe does (checked by `EffectVariationTests.familyTables`). A definition carries a fallback `family`
  (`HaloFXCore/EffectDefinition.swift`): archived effects take theirs from a frozen table
  (`HaloFXArchive/EffectArchive.swift`, `EffectArchive.families`) equal to what the old id-based guess gave, so every plan
  is unchanged; anything else, including a recipe registered at run time that names none, varies as `standard`. Renaming
  an id no longer changes how it varies.

## Status

**Implemented (iOS)**. The Web core (`experienceCore.ts`) passes the same conformance vectors
(`experience_core_v1.json`); applying variation in the Web renderer is planned (M3).

## Extension points

User-level "calmer / livelier" preferences as profile scalers; per-recipient variation (a different seed per viewer)
as an explicit opt-in for ambient effects.
