# Halo FX v1.0: the first 30 communication-driven effects

The official initial library ([ADR-0027](../decisions/ADR-0027-official-v1-catalogue.md)). Each effect communicates
one recognisable message. This document is the implementation plan, the engine coverage matrix and, as effects land,
their catalogue entry. Status words follow AGENTS rule 6: **implemented** (with a source path), **specified**,
**planned**.

## 1. Where the 30 live

| Concern | Where | Notes |
|---|---|---|
| Identity: id, emoji, display name, category, meaning | `spec/catalogue/v1.json` | Validated by `tools/spec-check` (ids unique, recipe exists, categories closed) |
| Recipe: what happens | `packages/ios/Sources/HaloFXLibrary/Resources/EffectRecipes.json` | Schema 3, `version` 1, played by the one recipe interpreter (ADR-0014: new effects are recipes) |
| Engines | Recipe interpreter, capability modules, passes, audio and haptic engines | No per-effect Swift code |
| Runtime | `ExperienceSession`, `EffectRenderer`, Metal passes, `EffectAudioEngine`, `EffectHapticsEngine` | Unchanged contracts |

**Recipe format.** The spec's storage format is schema 4 ([ADR-0004](../decisions/ADR-0004-recipe-v4-with-legacy-migrator.md)).
The 30 are authored and bundled in schema 3. Since M2 the iOS runtime reads schema 4 and migrates schemas 1–3
(`packages/ios/Sources/HaloFXCore/EffectRecipeMigration.swift`), and each of the 30 plays the identical plan through
migration (`RecipeMigrationTests`); their schema 4 form is pinned in `spec/conformance/migration_v4.json`. Limitation L1, §6.

**Release build (R1 split).** `HaloFXLibrary` holds exactly these 30, in this order (`EffectLibrary.standard`; checked by
`npm run check`). Every other effect is archived in the opt-in `HaloFXArchive` module (ADR-0026).

**Status.** All 30 are **implemented** as recipes: authored in `tools/catalogue/author_v1.py` (the reviewable source,
which writes `EffectRecipes.json`), validated by `npm run check` (catalogue identity, audio and haptic claims) and by
`packages/ios/Tests/HaloFXTests/V1CatalogueTests.swift` (recipe problems, engine claims, every tier's budget, sound
and touch, determinism by seed, bounded variation, intensity). `mind_blown` and `rocket_launch` keep their registry
slots and are played from their recipes (`EffectDefinition.recipe`). Visual evidence: CI renders a contact sheet per
category (`V1CatalogueEvidenceTests`) on the iOS Simulator; see §6 for what those sheets do not show.

## 2. The 30

| # | Emoji | Id | Name | Category | Meaning |
|---|---|---|---|---|---|
| 1 | 🎆 | `firework_burst` | Fireworks | celebration | Celebration, congratulations |
| 2 | 🎉 | `celebration_burst` | Celebration | celebration | Party, success |
| 3 | 🧨 | `firecracker_burst` | Firecrackers | celebration | Festivity, excitement |
| 4 | 🧧 | `red_envelope_rain` | Red Envelope Rain | celebration | Good fortune, blessings |
| 5 | 🏆 | `victory_burst` | Victory | celebration | Winning, achievement |
| 6 | ❤️ | `heart_explosion` | Heart Explosion | love | Love, affection |
| 7 | 😘 | `kiss_burst` | Kiss | love | Kisses, affection |
| 8 | 🤗 | `warm_hug` | Warm Hug | love | Comfort, support |
| 9 | 💔 | `heartbreak` | Heartbreak | love | Sadness, disappointment |
| 10 | 🫶 | `love_support` | Love & Support | love | Appreciation, solidarity |
| 11 | 😂 | `laugh_explosion` | Laugh Explosion | reaction | Hilarious |
| 12 | 😭 | `crying_rain` | Crying Rain | reaction | Crying, deeply moved |
| 13 | 😡 | `rage_burst` | Rage Burst | reaction | Anger, frustration |
| 14 | 🤯 | `mind_blown` | Mind Blown | reaction | Shock, amazement |
| 15 | 🙏 | `gratitude_burst` | Gratitude | reaction | Thanks, appreciation |
| 16 | 💣 | `bomb_explosion` | Bomb Explosion | power | Explosive reaction |
| 17 | 💥 | `impact_explosion` | Impact Explosion | power | Dramatic emphasis |
| 18 | ⚡ | `lightning_strike` | Lightning Strike | power | Power, intensity |
| 19 | 🔥 | `inferno_burst` | Inferno Burst | power | On fire, impressive |
| 20 | 🌊 | `tidal_wave` | Tidal Wave | power | Overwhelming force |
| 21 | 🌪️ | `tornado_chaos` | Tornado | elemental | Chaos, madness |
| 22 | 🧊 | `freeze_blast` | Freeze Blast | elemental | Coolness, stay calm |
| 23 | ☄️ | `meteor_impact` | Meteor Impact | elemental | Spectacular arrival |
| 24 | 🛡️ | `energy_shield` | Energy Shield | elemental | Protection, reassurance |
| 25 | 🚀 | `rocket_launch` | Rocket Launch | wealth | Takeoff, ambition |
| 26 | 👑 | `royal_crown` | Royal Crown | wealth | Excellence, recognition |
| 27 | 💸 | `money_rain` | Money Rain | wealth | Wealth, generosity |
| 28 | 💎 | `diamond_glory` | Diamond Glory | wealth | Precious, exceptional |
| 29 | 🌹 | `rose_gift` | Rose Gift | wealth | Romance, admiration |
| 30 | ❄️ | `frost_explosion` | Frost Explosion | wealth | Cool, icy, dramatic |

**Ids that already exist.** `mind_blown` (native), `rocket_launch` (native), `tidal_wave` and `energy_shield`
(recipes) are taken by the archived catalogue. Ids are never reused ([ADR-0026](../decisions/ADR-0026-archive-without-compatibility.md)),
and the v1.0 designs change the visual behaviour, so under ADR-0026 they would need new ids. ADR-0027 records the
product decision instead: these four ids are **redefined** by the official list, the old designs are replaced in place,
and this is the one exception to "never reused". Limitation L2.

## 3. Engine coverage (as the engine really is)

| Brief's engine | Halo FX reality | Status |
|---|---|---|
| Particle | 29 drawn kinds; field, burst and orbit emitters; trails; secondary bursts; layering on back, light and front | implemented |
| Physics | Closed-form ballistic motion with gravity and drag, bounce, spring, orbit, wave, glide, gust; spin (angular momentum); fragments released under forces; ground accumulation (`Modules/`) | implemented; rigid bodies planned (M7) |
| Shader | Metal passes swirl, lens, shockwave, ripple, shimmer, fog, ring, sky, tint, dissolve (`Shaders/EffectPasses.metal`) | implemented |
| Distortion | shockwave, lens, ripple, swirl, shimmer (heat haze) passes | implemented |
| Lighting | additive light layer, flashes, glows, beams with light cones lighting `dust` particles | implemented; bloom pass: none |
| Volumetric | billow smoke, combustion flames, fog pass, sky pass | implemented as 2D approximations |
| Fluid | Flow fields (curl, vortex) advect particles; drops, splashes as particles | grid fluid **planned**: no water surface simulation |
| Mesh | 2D drawn shapes; Shape & Growth (branch, fragments, morph, helix, ring) | **missing**: no meshes. v1.0 adds emblem geometry (§4) |
| 3D | Pseudo-3D orbs and helix depth; no camera | **planned (M7)** |
| Audio | Synthesized cue engine, ~60 voices, roles, loops, envelopes, acoustic spaces | implemented |
| Haptic | Core Haptics tracks: impact, rumble, ramp, pattern; legacy beats | implemented |

The 30 use the engines that make sense for them (§5). None claims fluid, mesh or 3D simulation it does not have.

## 4. Shared infrastructure for v1.0

1. **Emblem geometry** (implemented: `Engine/EffectEmblem.swift`, generated `EffectEmblem+Geometry.swift` from
   `tools/emblems`, drawn by `EffectRenderer.drawEmblem`; capability `shape.emblem`, variants `shape.emblem.<name>`). The brief needs
   recognisable objects: a trophy, crown, rose, lips, bomb, diamond, envelope, banknote, hands, faces, a broken heart.
   Today only hearts, notes and a few drawn shapes exist, and an enlarged emoji is ruled out. Emblems are portable
   vector outlines in the core (unit space, layered parts with material roles: base, shade, light, accent), drawn by
   each renderer with its own shading. They are particles, so every existing motion, modifier, timing and
   variation applies. Spec first: registry, schema, semantic validation, reference validator, then iOS. Emblems pop
   in (or continue one already on screen with `entrance: none`, stored as `trail` + 0.5), pulse on `beats`, sway by
   `spin`, tumble at `flip` turns per second, and take a `foil` glint; none of this adds a plan field.
2. **Catalogue file** `spec/catalogue/v1.json` and its check in `tools/spec-check`.
3. **Visual evidence in CI.** Contact sheets of the 30 at fixed times, light and dark, printed into the job log as
   compact images (artifact storage is not reachable from development sessions).

## 5. Designs

Each effect: intro → main action → climax → secondary motion → natural ending, all within the 5 s limit. "Var." is
the variation profile (ADR-0006); every effect also varies by seed in emitter positions, angles, timing and counts,
which the interpreter draws from the seeded visual stream.

| Id | Identity and arc | Engines | Audio / haptic events | Var. |
|---|---|---|---|---|
| firework_burst | 3–4 shells launch on comet trails at staggered times; peony, ring and willow breaks; crackling secondary sparks; smoke hangs and drifts | particle, physics (gravity, drag), lighting, volumetric smoke | launch, whistle, boom per break, crackle tail / thud per break | celebration |
| celebration_burst | Two cannons from the bottom corners; paper confetti in 5 shapes flips (foil/paper), streamers; balloons drift up; star twinkles | particle, physics (spin, flip, glide), lighting | cannon ×2, pop, applause / thud ×2, flutter | celebration |
| firecracker_burst | A string of 10–14 irregular rapid bangs climbing the screen; bright sparks; billow smoke accumulates then thins; red paper shreds | particle, volumetric smoke, physics, shake | bang chain, crackle / tap chain with irregular intensity | fire |
| red_envelope_rain | Envelopes (emblem) tumble down on glide paths with spin; gold coins and sparkles; warm festive vignette; a gold flash when the rain peaks | particle, mesh-like emblem, physics (glide), lighting | chime, coin clinks, bell / soft taps | celebration |
| victory_burst | Trophy (emblem) springs up from below; gold rays fan behind; rising sparks; confetti burst at the peak | emblem, lighting (rays), particle, physics (spring) | drumroll, fanfare, cannon / swell, thud | celebration |
| heart_explosion | A heart pulses twice, bursts into expanding rings of hearts in three layers; pink glow; small hearts drift | particle (heart), lighting, ring pass | heartbeat ×2, pop, shimmer / pulse ×2, thud | symbolic |
| kiss_burst | Lips (emblem) pucker in, then a burst of flying lip-marks on bezier paths trailing small hearts; climax kiss-pop with heart ring | emblem, particle, physics (bezier), lighting | kissPop ×n, shimmer / tap per kiss | symbolic |
| warm_hug | Two warm arcs close in from the sides like arms; concentric soft rings breathe; glowing motes orbit and settle | particle (arc, ring, glow, orbit), lighting | squeeze, padSwell / swell (embrace) | symbolic |
| heartbreak | A heart forms, a crack strokes across, the halves (emblem) split and fall with spin; shards tumble; colour drains; fade | emblem, physics (fragments, gravity, spin), stroke, dissolve pass | heartbeat, snip/crack, ice tinkle / thud, tap | neutral |
| love_support | Heart-hands (emblem) rise; warm light rays; hearts emitted upward in a widening fountain; soft fade | emblem, lighting, particle | padSwell, chime / swell | symbolic |
| laugh_explosion | Laughing face (emblem) bounces in; tear-of-joy drops fly sideways; comic bursts; giggle chime | emblem, physics (bounce), particle | laughChime, boing / tap pattern | celebration |
| crying_rain | Crying face (emblem) shivers; big tear drops stream down both sides; rain field; blue vignette; drops splash at the bottom | emblem, particle (drop), fluid-like splashes, vignette | rain, harp low / light taps | weather |
| rage_burst | Angry face (emblem) shakes; red heat shimmer; flame ring bursts outward; sparks; screen shake | emblem, volumetric fire, shimmer pass, shake | roar, fire, bang / rumble, thud | fire |
| mind_blown | Head-pop burst at centre: swirl pass, shockwave, radial sparks and smoke ring, flash | particle, distortion (swirl, shockwave), volumetric smoke, lighting | bassDrop, boom / thud heavy | cosmic |
| gratitude_burst | Praying hands (emblem) glow; golden rays; motes rise slowly; calm fade | emblem, lighting, particle | bell, windChime / soft swell | symbolic |
| bomb_explosion | Bomb (emblem) with sparking fuse; fuse burns down; fireball, shockwave, fragments, billowing smoke; shake | emblem, particle, distortion, volumetric smoke and fire, physics (fragments) | steamHiss fuse, boom, bassDrop / rumble then heavy thud | fire |
| impact_explosion | Instant hit: white flash, comic burst, radial shards, double shockwave, secondary spark bursts | particle, distortion, physics (fragments), lighting | bang, cannon / heavy thud, aftershock taps | standard |
| lightning_strike | Branching bolt (Shape & Growth branch) strikes twice; flicker flashes; secondary arcs; ozone sparks | shapes (branch), lighting, flash washes | thunder, zap / sharp tap, rumble | weather |
| inferno_burst | Flames rise in layers (combustion), embers, smoke above, heat shimmer pass | volumetric fire, particle (ember), shimmer pass | fire loop, roar / rumble ramp | fire |
| tidal_wave | A wave crest sweeps across (ribbon + flow field spray), foam and droplets thrown up, a ripple pass in its wake | flow field, particle (drop, bubble), ripple pass | splash, swoosh / ramp, thud | weather |
| tornado_chaos | Rotating funnel from helix and vortex-field particles; dust and debris orbit and fly off | flow field (vortex), shapes (helix), particle | vortex, breeze / rumble | weather |
| freeze_blast | Frost wave expands; frost environment grows from edges; crystals (shard) form; a shimmer freeze, then shatter | environment (frost), particle (shard, flake), shimmer | ice, crystalChoir / sharp taps | weather |
| meteor_impact | Meteor (comet) streaks in on a fire trail; impact flash, shockwave, debris and smoke plume | particle, physics, distortion, volumetric smoke | swoosh, boom, bassDrop / ramp then heavy thud | cosmic |
| energy_shield | Shield (emblem) materialises; hex tiles ripple outward; energy ring pass; impact sparks deflect off | emblem, particle (hex), ring and ripple passes | zap, shimmer / rigid tap per hit | cosmic |
| rocket_launch | Rocket (emblem) rises with a flame plume and smoke trail; sparks; it accelerates off the top | emblem, volumetric fire and smoke, physics (acceleration) | launch, swoosh / ramp rumble | standard |
| royal_crown | Crown (emblem) descends, gem glints; royal rays; gold dust falls | emblem, lighting, particle | fanfare, bell / swell | celebration |
| money_rain | Banknotes flip and glide down; coins bounce at the bottom; sparkles | particle (confetti banknote and coin), physics (glide, bounce) | clink, cash pop / taps | celebration |
| diamond_glory | Diamond (emblem) rotates in with facet glints; refraction-like rainbow rays; sparkle twinkles | emblem, lighting, lens pass | crystalChoir, sparklePing / sharp taps | cosmic |
| rose_gift | Rose (emblem) rises and settles; petals fall with glide; soft rose glow | emblem, physics (glide), particle | harp, padSwell / soft swell | symbolic |
| frost_explosion | A blast of ice shards from centre, frost ring pass, cold fog, flakes drift, slow thaw fade | particle (shard, flake), fog pass, ring pass | ice, gong low / thud, taps | weather |

## 6. Limitations

- **L1** Authored in schema 3 (§1). The schema 4 reader and migrator exist (M2); re-authoring the source in schema 4
  is open. 21 of the 30 carry reference-validator findings migration keeps (S4 shared beat/act labels, S12 content past
  5 s), pinned in `RecipeMigrationTests.knownFindings`; fixing them changes their plans, so it needs new ids.
- **L7** Twelve of the 30 are below the audit's sensory threshold (at least 5 sound cues and 2 haptic events in the plan):
  `crying_rain`, `rage_burst`, `gratitude_burst`, `impact_explosion`, `inferno_burst`, `tornado_chaos`, `freeze_blast`,
  `rocket_launch`, `royal_crown`, `diamond_glory`, `rose_gift`, `frost_explosion` (most have 4 cues). Evidence:
  `docs/audit/effects/evidence/r1_features.json`. Richer sound or touch changes the playback experience, so under
  AGENTS.md rule 11 it ships under new ids: a product decision, not made here.
- **L2** Four ids redefined (§2). Resolution: ADR-0027.
- **L3** No fluid, mesh or 3D simulation (§3). Water, objects and depth are drawn and choreographed, not simulated.
- **L5** The CI contact sheets draw with `EffectRenderer` only: shader passes (shockwave, ripple, swirl, lens,
  shimmer) run in the Metal pass layer and are not in the sheets. Effects therefore carry their identity in particles
  and emblems, and every pass that matters has a `substitute` or is decoration.
- **L6** Two interactive recipes (`rift`, `grand_finale`) were re-pinned in the golden plans because the recipe
  `Layer` their interaction specs hold gained two optional keys; their behaviour is unchanged
  (the reviewed merge that re-recorded the 30 catalogue ids and these two is committed in
  `spec/conformance/golden_plans_v2.json`).
- **L4** Visual verification runs on the iOS Simulator in CI with the Canvas renderer; Metal passes need a device.
  Device GPU timing has never been measured ([METAL_RENDERING](../rendering/METAL_RENDERING.md)).

## 7. Milestones

1. Catalogue file and check; emblem capability through the spec; emblem rendering on iOS; CI contact sheets.
2. Recipes in batches of about 8, each batch checked by tests and CI contact sheets.
3. Tests: catalogue, registry, recipe problems, determinism, variation, event sequencing, budgets.
4. Documentation: per-effect status in §2, performance from the budget estimator and CI frame timing.
