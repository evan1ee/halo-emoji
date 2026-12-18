# Halo Emoji — Recipe Identity Audit (catalogue v1)

*Date: 2026-12-18 · Scope: the 30 Schema 5 recipes in `recipes/library/*.v5.json` (mirrored byte-for-byte in
`packages/ios/Sources/HaloFXLibrary/Resources/CatalogueV5/`).*

Status legend: **implemented** (with path) · **specified** · **planned**.

The test for this audit is the catalogue's own principle: *an effect must remain recognizable when its name and
description are hidden.* Passing the validator and the visual gates is required but not sufficient.

---

## 1. Baseline audit — why the catalogue felt repetitive

Each recipe was rendered (dark theme, seed 42, nine frames from 0.2 s to 3.4 s) and compared by visual identity,
motion, particles, audio and expressiveness. Five clusters read as the same effect with a different glyph in the middle:

| Cluster | Members | Why they felt alike |
|---|---|---|
| Golden-halo glory | diamond_glory, royal_crown, victory_burst, gratitude_burst | The same warm light-shaft blob behind a centred hero, gold sparkles, bell/choir audio. Nothing happened *to* the hero. |
| Shockwave-ring climax | bomb_explosion, meteor_impact, inferno_burst, mind_blown, frost_explosion, heartbreak, lightning_strike, energy_shield | Build → white/gold ring + flash → fade. One climax shape for every kind of energy, including sad ones. |
| Two faces in pink haze | heart_explosion, warm_hug, kiss_burst, rose_gift | Two faces side by side, pink sparkle haze, soft chime. The relationship (hug, kiss, gift) was never acted out. |
| Falling from the top | money_rain, red_envelope_rain | Objects fall in a screen-wide rain, same coin text profile, same flutter/clink audio. |
| Duels | emoji_fight, fire_and_ice_fight | The same attack / dodge / recoil choreography for a brawl and an elemental struggle. |

Collection-wide habits: 28 of 30 used `light.glow`, most used `magic.sparkles`, every recipe had one key light plus
bloom, a centred hero, and pop/fade transitions. Timing was near-identical (build ~1 s, peak ~1.2 s, long fade).

## 2. Creative direction per recipe

Each recipe now has one physical behaviour that comes from the emoji's meaning, a four-act arc (beginning,
development, climax, ending), and a sound palette that no other recipe shares. All statements in this table are
**implemented** in `recipes/library/<id>.v5.json` (each rewritten recipe’s `meta.revision` is bumped by one) unless marked.

| Recipe | Cast (glyph swaps) | Behaviour and arc | Audio identity | Space |
|---|---|---|---|---|
| heart_explosion | 😍 → 🥰 | Heart beats three times, quickening; swells and squashes; bursts into hearts at 1.72 s; settles smitten. | heartbeat (rising pitch), pop, shimmer | intimate |
| warm_hug | 🥺 → 🥹, 🤗 | A lonely trembler; the hugger shuffles over in two hops; squeeze at 1.12 s; both rock together in amber warmth. | squeeze, padSwell | intimate |
| love_support | 🫶 | Hands breathe and offer four hearts that spring to staggered heights, each on a rising note; a lantern drift follows. | notePluck ladder, windChime | studio |
| kiss_burst | 😘 → 😌, 😊 → 😚 → ☺️, 💋 | A wind-up, a 💋 flown along an arc with a heart trail, a smack landing; the receiver keeps the lipstick mark. | kissPop, flutter, bubblePop | intimate |
| heartbreak | ❤️ → 💔 | Three weakening beats; cracks at 1.9 s with a shudder, sinks, sheds red shards and wilted petals in a cold grade. | heartbeat (falling), snip, lullaby | studio |
| rose_gift | 😊 → ☺️, 🙂 → 😳 → 🥹, 🌹 | The rose is carried across; the receiver blushes; petals are released into a breeze crossing from the right. | notePluck, harp, breeze | studio |
| celebration_burst | 🎉, 🥳 | The popper twists, strains and pops with recoil; a directional confetti cone; a guest enters and bobs to a beat. | squeeze, corkPop, honk, discoBeat | studio |
| red_envelope_rain | 🏮, 🧧 | Lanterns swing; a gong; the big envelope pendulum-swings, bursts into a coin fountain that bounces on the floor. | gong, chime, clink | cathedral |
| victory_burst | 🏆 | A drumroll as the trophy is lifted from below and thrust overhead; crossing spotlights snap on from the floor corners; corner confetti cannons. | drumroll, cannon, applause | outdoor |
| money_rain | 🤑, 💸 | Cash flung three times in fans; banknote rain; winged 💸 flap away. | arcade ka-ching ×3, flutter | studio |
| royal_crown | 😎, 👑 | A crown lowered with a stately sway onto the head at 1.5 s; the wearer sits up; a coronet of gold stars wheels around the head; foil leaf falls. | shimmer, lockClick, fanfare | cathedral |
| diamond_glory | 💎 | The gem turns in 3D; a white beam enters and is split into a seven-colour spectrum; star glints on each facet turn. | crystalChoir, sparklePing ×3 | cathedral |
| rocket_launch | 🚀, 🌙 | Trembles on the pad with steam vents; ignition cloud; liftoff banking toward the moon, shrinking to a dot. | steamHiss, roar, launch | outdoor |
| laugh_explosion | 😀 → 😆 → 😂 → 🤣 → 😄 | Snicker, bounce, tear squirts, topples and rolls on the floor, recovers. | laughChime ×5 (rising), boing | studio |
| crying_rain | 😢 → 😭, 🌧️ | A personal rain cloud; rain bounces off the head; crumples into sobbing with tear arcs and puddle ripples. | rain (ambient), splash | intimate |
| rage_burst | 😠 → 😡 → 🤬 → 😤, 💢 | Jitters with ear steam; a kettle whistle rises; blows with a steam geyser and red vignette; simmers with nose huffs. | steamHiss, whistle, roar | studio |
| mind_blown | 😮 → 🤯 → 😵‍💫, 💫 | Thoughts home in with zoom and chromatic aberration; the head erupts in a nebula plume; dizzy with an orbiting 💫. | vortex, glitch, bassDrop | cathedral |
| gratitude_burst | 🙏, 🪷 | Two bows with a held pause; dawn rays; a lotus blooms; floating lantern lights. | singing-bowl bell ×2, windChime | cathedral |
| bomb_explosion | 💣 → 💥 | A fuse sparks in three escalating spurts; tremble; fireball and dark mushroom cloud; soot falls. | fizz, boom, crackle | outdoor |
| lightning_strike | 🌩️, ⚡ | Sheet lightning inside the cloud; a branching bolt; ⚡ slams down; thunder arrives late (1.32 s) with the shake. | zap ×4, delayed thunder | outdoor |
| inferno_burst | 🪵, 🔥 | A campfire flickers and grows in four stages to a flare column with ember waves and smoke. | fire ×3, crackle | outdoor |
| tidal_wave | 🌊, 🏄 | The wave surges across; a surfer rides the face, airs off the lip and lands. | swoosh, splash ×3 | outdoor |
| emoji_fight | 😡 → 😵, 😤 → 😏, 👊 💥 ⭐ 💫 | A glare-down, a charge into a cartoon dust-cloud brawl, a bell, the cloud clears to a winner and a loser. | swoosh, bang, clap, bell | studio |
| energy_shield | 🛡️ | A hex barrier locks into an orbit ring; three bolts ricochet off the dome while the shield braces. | lockClick, zap ×3, clink ×3 | studio |
| fire_and_ice_fight | 🔥, ❄️ | A beam struggle: flame and ice streams push a clash point back and forth; ends in a steam blowout. | fire, ice, steamHiss, boom | outdoor |
| frost_explosion | 🥶 → 🧊 → 🥶, ❄️ | Frost creeps in from the edges; one flake lands on the nose; flash-freeze into a block; it cracks and bursts free. | breeze, ice, snip, clink | outdoor |
| meteor_impact | ☄️, 🪨 | A diagonal fall with a fire trail; impact throws a rock fan and dust walls both ways; a 🪨 is left smouldering in a glowing crater. | whistle, cannon, boom | outdoor |
| tornado_chaos | 🌪️, 🐄 | The funnel wanders; a cow is swept up in two loops and dropped with a bounce; leaves fall afterwards. | vortex, breeze, boing | outdoor |
| firework_burst | 🤩, ✨ | *Unchanged (revision 1).* Already distinct: launch, whistle, aerial bloom. | launch, whistle, boom, crackle | outdoor |
| firecracker_burst | 🧨 | *Unchanged (revision 1).* A chain of pops; its structure is pinned by `packages/ios/Tests/HaloFXTests/FirecrackerFXTests.swift`. | fizz, bang | outdoor |

How the clusters were broken:

- **Golden halo.** Each glory recipe now has a different physical event. The diamond refracts a beam into a spectrum,
  the crown is placed on a head, the trophy is lifted to a drumroll under spotlights, and gratitude bows to a singing
  bowl at dawn. Each also has its own palette: spectral, royal purple and gold, stage white, or dawn amber.
- **Shockwave ring.** Drawn rings are gone from all the impact recipes. Bomb and meteor use a distortion shockwave pass
  with smoke structure (mushroom cloud; dust walls and crater). Inferno grows instead of exploding. Mind_blown erupts
  upward as a nebula. Frost freezes and then cracks. Heartbreak cracks and *sinks* in a cold grade. Lightning is about
  branching and the delay before the thunder. The shield deflects instead of exploding.
- **Two faces.** Each love recipe acts out its verb: a heartbeat (alone), a hug (approach, squeeze, rock), a kiss (a
  projectile and a landing), and a gift (carry, blush, petals on the wind).
- **Falling from the top.** Money is flung from the hands and flies away. Red envelopes are a gong, a swing, and a coin
  fountain that bounces.
- **Duels.** Emoji_fight is a cartoon dust-cloud brawl. Fire_and_ice is a beam struggle with a moving clash point.

## 3. After matrix — shared infrastructure, not shared composition

The recipes reuse low-level vocabulary (shapes, motions, lights, passes) but no two share a composition. Every recipe
keeps ≥ 1 point light and ≥ 1 pass (`packages/ios/Tests/HaloFXTests/Phase5CatalogueCinematicTests.swift`).

| Measure (28 rewritten recipes) | Before | After |
|---|---|---|
| Recipes whose climax is a drawn ring + flash | 8 | 0 (rings remain only as *meaning*: heartbeat pulse, puddle ripples, gong, shield) |
| Recipes using `light.glow` as the main look | 28 | glow is used as a light source under a specific event, never as the event |
| Recipes with a glyph swap (expression change) | few | 12 |
| Distinct sound sets | ~6 shared families (chime, bell, boom, pop, whoosh, choir) | 28 of 28 recipes have a different set of sounds (table above) |
| Acoustic spaces used | mostly one | intimate, studio, cathedral, outdoor, chosen by meaning |
| Hero placement | always centred | off-centre, travelling or paired where the story needs it (kiss, hug, rose, diamond, meteor, tornado, rocket, fight) |

## 4. Determinism, variation and preferences

- Playback is deterministic per message seed, and a different seed gives a different show. Cue counts stay stable
  across variation seeds, with cue drift ≤ 0.25 s. **Implemented**, enforced by
  `packages/ios/Tests/HaloFXTests/V1CatalogueTests.swift`.
- Every rewritten recipe declares `requires.audio: "preferred"` and `requires.haptics: "preferred"`, so sound and
  haptics defer to reader and system preferences. Every flash ≥ 0.2 and every shake ≥ 5 has an audio cue within
  0.06 s, and flash strength stays ≤ 0.2. **Implemented** (same tests).
- `requires.capabilities` lists exactly the capabilities each recipe uses (validator rule S13). `meta.lineage`,
  origin, author and sharing are carried forward unchanged.

## 5. Performance

- Every rewritten recipe passes the renderer budget (`HaloFXRender render`: peak particles ≤ 500, soft fill ≤ 12
  screens). Peak particles range from 31 (love_support) to 227 (frost_explosion). **Implemented**, recorded in
  `docs/quality/evidence/halo_emoji_v1_frame_metrics.json`.
- Every recipe is under the 32 KB wire limit. The largest is fire_and_ice_fight at about 29 KB.
- **Planned:** re-measure on a physical iPhone 16. The device evidence in `docs/performance/evidence/release_sweep.json`
  predates this rewrite.

## 6. Known limitations

- The bomb's mushroom cloud reads beige rather than dark under the fireball's orange point light.
- frost_explosion's edge frost is intentionally dense. It is the effect's identity, but it is the busiest frame in
  the catalogue.
- Light rays and spotlights in diamond, gratitude and victory are still `stroke` lines from the identity pass. Since
  registry revision 19 the compositor draws `beam`, `ray`, `arc`, `ribbon`, `orb`, `butterfly`, `balloon`, `note` and
  emoji `glyph` particles (`packages/ios/Sources/HaloFXVisual/EffectBackend.swift`), and royal_crown and victory_burst
  add real `beam` spotlights. **Implemented.**
- In fire_and_ice_fight the ice stream is carried by light-layer sparks. Front-layer homing particles render on the
  compositor again (checked with `HaloFXRender`); the recipe was not changed back.
- `pass.lens` is gravitational lensing: centred on an emoji it draws an Einstein ring (a "donut"). This is by design. A
  recipe should centre it off the character.

## 7. WOW pass (registry revision 19)

Each recipe adds look, motion or shape beats that follow its emotion rather than a shared template. Examples: bomb (heat
tint, swelling wobbles, sun-core fireball and a tilted shock ring); diamond (a prismatic aura that cycles colour on each
glint); heartbreak (the broken heart greys and sags); kiss (a smooth-path 💋 with a pink afterimage trail);
mind_blown (a thought ripple, then a black-hole orb and a dissolve to 😵‍💫); red_envelope (rising sky lanterns);
tidal_wave (the 🌊 curls with shear and ripple over a sea band); victory and royal_crown (real beam spotlights). The
changes are in the recipe JSON in `recipes/library/` and are checked by `tools/spec-check` and the Swift catalogue tests.
