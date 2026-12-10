# v1.0 redesign briefs

- **Status:** proposed (2026-12-10). Stage 1 of the [effect quality process](../quality/EFFECT_QUALITY_PROCESS.md) for
  the 30 v1.0 effects. Each brief is reviewed before its recipe is rewritten. Ids, names and meanings stay as in
  `spec/catalogue/v1.json` ([ADR-0027 amendment](../decisions/ADR-0027-official-v1-catalogue.md#amendment-2026-12-10-redesign-before-acceptance-keeps-the-id)).
- **Replaces** the design table in [HALO_FX_V1_EFFECTS](HALO_FX_V1_EFFECTS.md) §5 as the target, once accepted.

## Rules every brief follows

1. **Light leads.** Each effect is a scene lit from somewhere, not an icon with particles around it. The peak frame lights
   at least a quarter of the screen (gate Q1) and nothing goes dark before the resolve (Q2).
2. **Heroes are built, not pasted.** Emoji never appear. An emblem may be the hero only when drawn as a lit object
   (capability C1: shading, rim light, a glow on the scene) and acted on by the scene; otherwise it is an accent.
3. **One arc.** Anticipation (0–0.8 s), peak (0.8–2.0 s), resolve (done by 4.5 s). The peak is the brightest moment
   and the moment sound and touch hit hardest.
4. **Full screen.** The composition is designed for 390×844 with something in the foreground, middle and background;
   at chat size the hero still reads.
5. **Sound and touch on every beat:** at least one cue each on anticipation, peak and resolve, at least 5 cues and
   2 haptic events in all (closes L7).
6. **Distinct.** Effects that looked alike (§3) are separated by staging, light direction and motion, not by colour.

Each brief: **message**; **arc**; **hero**; **stage**; **beats** (sound / touch); **needs** (capabilities from §2
beyond today's engine).

## 1. The briefs

### Celebration

**firework_burst** — *Celebration, congratulations.*
Arc: three shells climb from different points on the horizon (0–0.9 s), break one after another into peony, ring and
willow (0.9–2.2 s), each break lighting the whole sky and the smoke from below; willow trails fall and fade (2.2–4.3 s).
Hero: the breaks, as bloomed light. Stage: dark sky with a faint city silhouette at the bottom lit by each break.
Beats: launch ×3, boom per break, crackle tail / thud per break, rumble on the last. Needs: C2 bloom, C5 sky light.

**celebration_burst** — *Party, success.*
Arc: two cannons fire from the bottom corners with a recoil flash (0–0.6 s), streamers unroll across the top and
confetti fills the air (0.6–2.0 s), paper flutters down with balloons rising through it (2.0–4.5 s).
Hero: the confetti volume, near pieces large and soft-focus, far pieces small (depth). Stage: warm party light from
above. Beats: cannon ×2, pop, applause swell, flutter / thud ×2, light taps. Needs: C6 depth of field.

**firecracker_burst** — *Festivity, excitement.*
Arc: a red string of crackers hangs from the top; the fuse catches (0–0.5 s); bangs climb in an irregular rapid chain,
each a hot flash with red paper shreds (0.5–2.6 s); smoke fills and thins, shreds settle (2.6–4.4 s).
Hero: the chain of flashes, each lighting the smoke. Stage: smoke builds a real volume behind. Beats: fuse hiss, bang
chain, crackle tail / tap chain at irregular intensity. Needs: C2, C4 volumetric smoke.

**red_envelope_rain** — *Good fortune, prosperity.*
Arc: a warm red-gold glow rises from the bottom (0–0.7 s); envelopes tumble down with spin, each opening to release
a burst of gold coins (0.7–2.6 s); coins land and chime, a gold shimmer settles (2.6–4.5 s).
Hero: the envelopes as lit paper with gold foil (C1). Stage: lantern light at the edges. Beats: bell, opening pops,
coin clinks / soft taps per opening. Needs: C1.

**victory_burst** — *Winning, achievement.*
Arc: stadium spotlights sweep across a dark stage (0–0.8 s); a trophy rises on a column of light, catching the beams
(0.8–1.6 s); confetti cannons and a gold flash at the top (1.6–2.4 s); beams settle on the trophy (2.4–4.4 s).
Hero: the trophy as polished metal (C1, specular). Stage: beams from both sides, no radial rays (that is
`royal_crown`'s and `diamond_glory`'s light, §3). Beats: drumroll, fanfare, cannon / swell, thud. Needs: C1, C3 beams
with haze.

### Love

**heart_explosion** — *Love, affection.*
Arc: a heart beats twice, glowing brighter each time (0–1.0 s); it bursts into three rings of hearts at different
depths with a pink bloom (1.0–1.8 s); hearts drift and fade, the bloom lingers (1.8–4.0 s).
Hero: a drawn, lit heart (not an emblem), with the beat as light. Stage: a rose-pink haze that fills the screen at
the burst. Beats: heartbeat ×2, pop, shimmer / pulse ×2, thud. Needs: C2, C6.

**kiss_burst** — *Kisses.*
Arc: lips pucker in large at the centre (0–0.6 s); a kiss-pop sends lip-marks flying out on curved paths with small
heart trails (0.6–2.0 s); a second smaller kiss and a heart ring (2.0–2.8 s); marks fade (2.8–3.8 s).
Hero: the lips as a lit, glossy form (C1). Stage: soft pink light bloom on each pop. Beats: kissPop ×2, shimmer,
giggle / tap per kiss. Needs: C1, C2.

**warm_hug** — *Comfort, support.*
Arc: two soft streams of warm light sweep in from the sides like arms (0–1.2 s) and meet around the centre in a slow
squeeze (1.2–2.2 s); the light breathes twice and warm motes settle (2.2–4.2 s).
Hero: the arms as wide tapered strokes of glowing light (C3), not lines. Stage: the whole screen warms. Beats:
padSwell, squeeze, breath ×2 / swell on the squeeze. Needs: C3, C2.

**heartbreak** — *Sadness, heartbreak.*
Arc: a lit heart beats once (0–0.7 s); a crack runs across it with a sharp light leak (0.7–1.2 s); the halves split
and fall with spin, shards follow, and the colour drains to grey-blue (1.2–3.2 s); rain begins softly (3.2–4.2 s).
Hero: the heart halves (emblems, C1). Stage: the drain of colour is the scene; it covers the whole screen. Beats:
heartbeat, crack, shards tinkle, soft rain / thud, tap. Needs: C1, C7 colour grade.

**love_support** — *Appreciation, solidarity.*
Arc: a warm glow rises from below (0–0.8 s); heart-hands lift into it and many small lights rise from the bottom
edge to join (0.8–2.4 s), as if from many people; they gather into one warm field (2.4–4.4 s).
Hero: the rising crowd of lights, not the hands. Stage: bottom-up light. Beats: padSwell, chime per wave, swell /
swell. Needs: C1, C2.

### Reaction

**laugh_explosion** — *Hilarious.*
Arc: the face bounces in with squash and stretch (0–0.6 s); it shakes with laughter, joy tears arc out to the sides,
bright comic pops burst around it (0.6–2.4 s); a final big bounce and a cascade of small bursts (2.4–3.6 s).
Hero: the face (C1) with squash and stretch (C8). Stage: saturated, playful colour pops filling the screen. Beats:
boing, laugh chime ×3, pop chain / tap pattern. Needs: C1, C8.

**crying_rain** — *Crying, deeply moved.*
Arc: the screen cools to blue (0–0.8 s); rain falls across the whole screen with depth (near streaks large and soft);
the face's tears stream (0.8–3.0 s); drops splash on an implied ground, the rain eases (3.0–4.6 s).
Hero: the rain over the whole screen; the face is an accent. Stage: wet blue light, a cold vignette. Beats: rain
loop, low harp, thunder far / light taps with the drops. Needs: C6, C7.

**rage_burst** — *Anger, frustration.*
Arc: red heat rises from the bottom and the screen shimmers (0–0.8 s); the face trembles, steam jets from it
(0.8–1.6 s); a ring of fire bursts outward and the screen shakes (1.6–2.4 s); embers and smoke (2.4–4.2 s).
Hero: the fire ring and heat; no flat starburst. Stage: red from below. Beats: growl, steam hiss, roar, fire /
rumble, thud. Needs: C4, C2.

**mind_blown** — *Shock, amazement.*
Arc: everything is pulled inward to a point (0–0.7 s); a flash and a shockwave ring blow outward with a cosmic swirl
of sparks and smoke (0.7–1.8 s); the debris drifts like a galaxy and fades (1.8–4.0 s).
Hero: the shockwave and the swirl, filling the screen. Beats: suck-in, bassDrop, boom / ramp, heavy thud. Needs: C2,
C4, review kit with passes (§2 R1).

**gratitude_burst** — *Thanks.*
Arc: a soft dawn rises from the bottom (0–1.2 s); praying hands glow in the light (1.2–2.4 s); warm motes rise slowly
like lanterns and the dawn fills the screen (2.4–4.4 s). No radial rays (§3).
Hero: the dawn light. Stage: horizon glow. Beats: bell, windChime, padSwell / soft swell ×2. Needs: C1, C5.

### Power

**bomb_explosion** — *Explosive reaction.*
Arc: the bomb's fuse sparks and burns down (0–1.0 s); a fireball blooms with a shockwave and the screen shakes
(1.0–1.8 s); fragments fly, smoke billows up and spreads (1.8–4.2 s).
Hero: the fireball (C4), not a flat fill. Stage: the explosion lights the smoke from inside. Beats: fuse hiss, boom,
bassDrop, debris / rumble, heavy thud. Needs: C4, C2.

**impact_explosion** — *Powerful impact.*
Arc: speed lines converge (0–0.4 s); a hit from the upper left: white flash, the screen cracks like glass from the
point of impact (0.4–1.0 s); shards and a double shockwave; secondary sparks (1.0–2.6 s); cracks fade (2.6–3.6 s).
Hero: the glass crack (C3) and its light. No comic starburst (§3). Beats: whoosh, bang, crack, aftershock / heavy
thud, taps. Needs: C3, C9 camera punch.

**lightning_strike** — *Power, speed.*
Arc: storm clouds darken the top, a flicker inside them (0–0.8 s); a branching bolt strikes, lights the whole scene,
and strikes again (0.8–1.8 s); after-flicker and rain sparks (1.8–4.0 s).
Hero: the bolt as a glowing tapered branch (C3) with bloom (C2); the clouds lit from inside (C4). Beats: rumble,
crack, thunder, zap / sharp tap, rumble. Needs: C2, C3, C4.

**inferno_burst** — *On fire.*
Arc: flames catch at the bottom (0–0.6 s); they rise in layers to fill the lower two thirds (0.6–2.2 s); embers and
smoke rise above; the fire settles to glowing embers (2.2–4.4 s).
Hero: the fire volume (C4). Beats: ignite, roar, fire loop, crackle / rumble ramp. Needs: C4, C2.

**tidal_wave** — *Overwhelming force.*
Arc: the sea draws back at the bottom (0–0.8 s); a wall of water rises and curls across the screen (0.8–2.2 s); it
breaks into spray and foam (2.2–3.2 s); the water settles with bubbles (3.2–4.4 s).
Hero: the wave as a filled, lit body of water with a foam crest (C10), not a line. Beats: draw-back, swell, crash,
fizz / ramp, thud. Needs: C10, C3.

### Elemental

**tornado_chaos** — *Chaos.*
Arc: wind picks up dust (0–0.8 s); a funnel forms from swirling dust and cloud (0.8–2.4 s), debris orbits and flies
off; it lifts away (2.4–4.2 s).
Hero: the funnel as a volume of dust (C4) around a vortex field, no wire helix. Beats: wind, vortex, debris / rumble.
Needs: C4.

**freeze_blast** — *Staying calm, coolness.*
Arc: the edges of the screen frost over like glass, slowly (0–2.0 s); a calm cold breath of mist crosses (2.0–3.2 s);
the frost holds, glittering, and fades (3.2–4.4 s). Quiet: no burst (that is `frost_explosion`, §3).
Hero: the frost growing over the glass (C11). Beats: ice creak, crystalChoir, breath / sharp taps, soft. Needs: C11.

**meteor_impact** — *Spectacular arrival.*
Arc: a meteor streaks in from the top corner on a fire trail, growing (0–1.0 s); impact on the horizon: flash,
shockwave, a debris plume (1.0–2.0 s); dust settles (2.0–4.0 s).
Hero: the meteor's fire (C4) and the impact light. Beats: whoosh, boom, bassDrop / ramp, heavy thud. Needs: C2, C4, C9.

**energy_shield** — *Protection.*
Arc: hex tiles assemble into a dome over the lower screen (0–1.0 s); three sparks strike the dome, each rippling
it with light (1.0–2.8 s); the dome glows and fades to calm (2.8–4.0 s).
Hero: the dome (C12 shaped field of hex tiles, lit), large. The shield emblem is an accent at most. Beats: power-up,
zap ×3, shimmer / rigid tap per hit. Needs: C12, C2.

### Wealth

**rocket_launch** — *Takeoff, progress.*
Arc: the rocket on the ground, smoke building (0–1.0 s); ignition, the plume lights the smoke (1.0–1.8 s); it
accelerates up and off the top, leaving a bright trail and drifting smoke (1.8–4.0 s).
Hero: the plume and smoke (C4), the rocket (C1). Beats: countdown tick, ignition, roar, swoosh / ramp rumble.
Needs: C1, C4.

**royal_crown** — *Excellence, recognition.*
Arc: a single overhead spotlight opens (0–0.8 s); the crown descends into it, gems catching the light (0.8–2.2 s);
gold dust falls through the cone (2.2–4.4 s). No radial rays (§3).
Hero: the crown (C1, specular gems). Stage: a velvet-dark stage, one cone of light from above. Beats: fanfare, bell,
gem glints / swell. Needs: C1, C3.

**money_rain** — *Wealth, generosity.*
Arc: notes burst from the top (0–0.6 s); they flip and glide down filling the screen in depth (0.6–3.0 s); coins hit
the bottom and bounce, a pile glitters (3.0–4.6 s).
Hero: the rain in depth (C6). Beats: cash pop, flutter, clinks / taps. Needs: C6.

**diamond_glory** — *Precious, exceptional.*
Arc: darkness, a glint (0–0.6 s); the diamond turns into view, its facets throwing spectral caustic lines across the
whole screen (0.6–2.6 s); a final flare and sparkle (2.6–4.0 s). No radial god rays (§3).
Hero: the diamond (C1, facets) and its caustics (C3 spectral beams). Beats: crystalChoir, sparklePing ×3 / sharp taps.
Needs: C1, C3.

**rose_gift** — *Romance, admiration.*
Arc: petals drift in from the top (0–1.0 s); the rose rises into a soft spotlight and opens (1.0–2.4 s); petals keep
falling in depth across the screen (2.4–4.6 s).
Hero: the rose (C1) and the petal fall. Beats: harp, padSwell, chime / soft swell ×2. Needs: C1, C6.

**frost_explosion** — *Dramatic freeze.*
Arc: a cold point at the centre (0–0.5 s); ice spikes erupt from it outward (0.5–1.4 s), growing as crystals; they
shatter into shards that fly to the edges (1.4–2.4 s); cold fog and flakes drift (2.4–4.4 s).
Hero: the crystal growth (C11) and the shatter. Beats: crack, burst, shatter, gong low / thud, taps. Needs: C11, C2.

## 2. Capabilities the briefs need

Ordered by how many briefs need each. Each goes through the specification first (AGENTS.md rule 1).

| Id | Capability | Briefs | Kind |
|---|---|---|---|
| C2 | **Bloom:** bright light spreads into a soft halo. **Implemented 2026-12-10** as `pass.bloom` (registry 8): the renderer draws the light layer again, blurred, brightened and added (`EffectRenderer.drawBloom`); no shader, so it plays at every tier and in the review kit; the governor drops it under load unless it is the identity; a show with bloom stays on Canvas until the GPU layer draws it. Device cost not measured | 14 | renderer pass |
| C1 | **Lit emblems:** volume shading across the form, a rim light from the scene's light direction, a specular highlight per material (metal, gem, gloss, paper), and the glow the hero casts on the scene. **Implemented 2026-12-10 (renderer):** a soft shadow and a cast glow set the emblem in the scene (`drawEmblemSetting`); a volume gradient lit from the upper left, inward edge occlusion, a rim of light and a specular highlight shape it (`drawEmblemLighting`, `EffectRenderer+Figures.swift`). No plan change: the render digest shows exactly the 15 emblem recipes changed. Planned: the light direction from the recipe, and per-material speculars | 11 | renderer, plus a recipe light direction |
| C4 | **Volumetric smoke and fire:** layered, noise-shaped puffs lit by the scene's lights, replacing the grey disc. **Tried 2026-12-10 and reverted:** shading the existing soft-disc lobes (lit caps, self-shadowed bases) made no visible difference at smoke's low density (about 0.13), because a disc with a linear falloff has no inner structure to light. **Spike 2026-12-10 confirms the technique** (`EffectSmokeSpikeTests`, opt-in): the same lobes drawn as four seeded fbm puff sprites (ragged edge, inner structure, lit from above) read as smoke where the soft discs read as blur. Planned: the sprites generated deterministically from `EffectNoise` in the core, a sprite fill in the shared soft shapes, the Canvas drawing them as images and the GPU renderer sampling the same atlas as a texture. **Smoke implemented 2026-12-10 (renderer):** every smoke puff (plain and billow) is drawn from four seeded fbm puff sprites (`EffectPuffSprites`), a `puff` soft fill the Canvas draws as an image and the GPU renderer samples as a texture array; the parity tests cover smoke in both themes. **Fire implemented 2026-12-10 (renderer, Canvas):** combustion flames are drawn from a seamless loop of eight seeded flame sprites (`EffectFlameSprites`: a rounded root, turbulence-broken edge and tip, an envelope tinted by the flame colour and a baked hot core), cross-fading between frames and leaned with the sway. Tried first and rejected: carving noise out of the vector tongues (speckled the body) and rippling their outline (barely visible). Device cost of the sprite flames not yet measured | 8 | renderer and materials |
| C3 | **Tapered glowing strokes and beams with haze:** width profile along a path, glow, light shafts with dust. **Partly implemented 2026-12-10 (renderer):** trim-path strokes taper (a writing stroke thickens toward its head; a drawn line swells in the middle) as one shared outline both renderers fill (`EffectSoftShape.taperedOutline`); bolts taper from origin to tip with a blurred glow. Not done: beams with haze, width along recipe-defined profiles | 7 | renderer and shapes |
| C6 | **Depth:** near particles larger, softer and faster; far ones smaller and dimmer. **Implemented 2026-12-10 (spec and iOS composition):** `modifiers.depth` (registry revision 9, `modifier.depth`; Web planned), drawn from its own `depth` stream; size 0.45–1.55×, motion 0.55–1.45×, opacity 0.45–1×, drawn far to near (`EffectRecipe.swift` `atDepth`; `EffectDepthTests`; example `recipes/examples/snow-in-depth.v4.json`). Not done: near softness (needs a particle field, which would change every plan hash) | 5 | composition (plan) |
| C5 | **Scene light:** a horizon or sky glow that changes with the peak | 2 | environment |
| C7 | **Colour grade:** drain or tint the whole scene over time. **Implemented 2026-12-10 (spec and iOS):** `pass.grade` (registry revision 10; Web planned), a colour-stage shader: each pixel keeps its Rec. 709 luminance and moves toward the tint's hue by `strength` (a curve, so the grade can drain over time); a white tint drains to grey. With `target: timeline` it grades the screen behind at Tier 2 and up, as the other colour passes (`LightSurfaceModule.swift`, `Shaders/EffectPasses.metal`; `EffectGradeTests`) | 2 | pass |
| C9 | **Camera punch:** a brief scale and shake of the whole stage on impact | 2 | stage |
| C11 | **Frost and crystal growth:** frost spreading over the screen, crystals growing from a point | 2 | Shape & Growth |
| C8 | **Squash and stretch** on emblem entrances and bounces | 1 | renderer |
| C10 | **Water body:** a filled, lit wave with a foam crest | 1 | shapes |
| C12 | **Shaped tile field:** hex tiles laid out on a dome or plane | 1 | composition |

**R1, the review kit draws the passes:** the videos and contact sheets draw with `EffectRenderer` only, without the
Metal passes (shockwave, ripple, swirl, shimmer; [HALO_FX_V1_EFFECTS](HALO_FX_V1_EFFECTS.md) L5). Before an effect that
depends on a pass is reviewed, the kit must render its passes.

## 3. Variants separated

| Pair or group | How they now differ |
|---|---|
| `freeze_blast` / `frost_explosion` | Slow frost creeping over glass from the edges, quiet / an eruption of ice spikes from the centre that shatters |
| `royal_crown` / `victory_burst` / `diamond_glory` / `gratitude_burst` | One spotlight from above / sweeping stadium beams from the sides / spectral caustics across the screen / a dawn from below. None uses radial god rays |
| `rage_burst` / `laugh_explosion` / `impact_explosion` | Heat and fire from below / bouncy colour pops / a directional hit and cracked glass. None uses the flat starburst |
| `love_support` / `gratitude_burst` | A crowd of lights rising to join / a single dawn |
| `heart_explosion` / `kiss_burst` | A beating heart that bursts in rings / lips that throw kisses on curved paths |
