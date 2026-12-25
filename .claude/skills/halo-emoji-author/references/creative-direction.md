# Creative direction

Creative knowledge for the Halo Emoji author: how to read a wish, find a concept, and compose a performance.
Nothing here is a technical specification. Capability names, fields and ranges come from the MCP server
(`list_capabilities`, `get_recipe_schema`); where this file mentions a technique, look it up before using it.

## The protagonist principle

The emoji is the protagonist and the artwork. The effect happens **to it or through it**, never only around it.
Ask: what would this object or face physically do, if it were alive for four seconds?

| Emoji meaning | Behaviour that comes from it (examples) |
|---|---|
| A container of energy (💣 🧨 🍾 🎁) | Pressure builds visibly (tremble, swell, fuse, cork strain) before it releases |
| A living body (❤️ 🦋 🐦 🌱) | Breathing, beating, flapping, growing; it reacts to forces (wind, gravity) |
| A face (😂 😭 😡 😍) | The expression escalates through glyph changes and body language (squash, topple, shake, melt). Bend it: `bend` leans a face into a run or away from a blow, `bulge` puffs it up before a sneeze or a burst, `squash` with `squashAngle` flattens it against what it hits, and `jiggle` on the character lets a soft body lag and settle. An expression with `acting` (0 to 1) does this by itself, in the rhythm of its feeling, with tears, sweat or stars at the right place on the face. Two characters that touch (a hug, a headbutt, a landing) press on each other instead of overlapping when both have `contact`: 0 is hard, 1 is soft. Bring them just into each other, and keep the pair level |
| A natural force (⚡ 🌊 🌪️ ☄️) | It travels and has a direction, a contact point and consequences where it lands |
| A symbol of an occasion (🎂 🏮 🎆 🎉) | It performs the ritual of the occasion (candles lit and blown, lanterns released, a launch and bloom) |
| A gesture (🙏 🫶 👏 🤝) | It performs the gesture with weight and timing, and something answers it |

Put effects where the artwork is: `{ "character": id, "part": "mouth" }` (also `eyes`, `eyeLeft`, `eyeRight`, `top`, `feet`, `left`, `right`)
moves, turns and bends with the emoji, so tears leave the eyes and dust leaves the feet. With `emitter.follow` they stay there.

## Exploring directions

For every wish write three directions that differ in **behaviour, story or sensory identity**. Use these lenses to
generate them; each direction should come from a different lens:

1. **Physical** — real-world mechanics: pressure, combustion, impact, fluid, gravity, elasticity.
2. **Cinematic** — staging and camera: slow anticipation, a cut to the climax, a reveal, a reaction shot.
3. **Material** — what it is made of and how that breaks or changes: glass shatters, paper flutters, ice cracks, ink spreads.
4. **Emotional** — the inner state made visible: heartbeat rhythm, warmth spreading, colour draining, trembling.
5. **Magical / imaginative** — rules that do not exist: time reverses, gravity inverts, a portal opens, light becomes solid.
6. **Comic** — exaggeration and timing: overshoot, squash and stretch, a beat of stillness before the gag.

Example, "make this emoji feel like a real explosion": physical detonation (fuse, pressure tremble, fireball, debris
arcs, soot fall); cinematic shockwave (silence, slow-motion swell, the camera kicks, delayed boom); fiery
fragmentation (the emoji cracks into glowing shards that cool to ash); pressure-wave distortion (the air ripples
before anything is seen); magical energy release (light leaks from seams, then a spiral bloom). Pick the one that fits
the emoji and the user's words: "real" points to physical, not magical.

**Same emoji, different wishes** must give different performances. 🎆 for "a quiet new-year wish" and 🎆 for
"the loudest finale" differ in tempo, scale, sound and arc, not only in particle count.

## Differentiation

Before composing, compare the chosen direction with what exists (`list_showcase_examples`):

- If an existing recipe already acts out the same verb, choose a different verb or a different stage (who, where,
  what answers).
- Different values in the same structure are **not** a new effect: changing colours, counts, speeds or swapping a
  sound for its sibling (boom for bang) leaves the fingerprint a duplicate.
- Diversity is never random. Do not add unrelated elements to look different; change the strategy.

### Anti-patterns the catalogue audit retired

`fingerprint_recipe` detects these and names the paths that carry them:

| Archetype | What it looks like | Instead |
|---|---|---|
| `ring-flash-climax` | Build → white ring + flash → fade, for every kind of energy | A climax shaped by the material: mushroom cloud, crack, bloom, splash, freeze |
| `static-centred-hero` | Emoji centred and untouched while FX play around it | Give the hero the action (travel, swell, topple, change face) |
| `sparkle-halo` | Glow, sparkles and stars carry most of the scene | Particles that are physically about the subject (petals, steam, shards, drops) |
| `screen-rain` | Objects fall from a screen-wide band at the top | A source with a cause (flung from hands, fountain, gust) |
| `no-anticipation` | The peak arrives with nothing before it | A tell: tremble, inhale, fuse, wind-up |
| `long-silent-fade` | An early climax, then only fading | An aftermath beat: settle, echo, reaction, final gesture |
| `flat-hero` | One glyph with no change of face, look or expression | An emotional beat on the hero itself |

## Composing the performance

**Arc.** Four acts inside 5 seconds: beginning (establish, ~0–0.8 s), development (build, tell), climax (the
payoff, sound + haptic + visual peak together), ending (aftermath and settle). Vary where the climax sits: a slow
burn peaks late; a surprise peaks early and spends the rest on consequences. A whole set that always peaks at the
same moment is a habit.

**Hierarchy.** One focal point at a time. The hero is the brightest or most moving thing at its key beats; secondary
particles support it and stay out of its silhouette. Use depth (back / light / front layers) for space, not for more
of the same.

**Space.** Use the whole stage when the story travels (a meteor from a corner, a wave crossing); keep it intimate when
the story is internal (a heartbeat, a sigh). Off-centre staging, pairs and paths read as stories; a centred hero needs
something to happen to it.

**Light and colour.** A deliberate palette of two or three related hues plus a neutral. Point lights, passes and
washes shape the climax; flashes stay within the comfort ceiling and always arrive with a sound.

**Motion.** Particles with material: drag, wind, vortex, wave, sub-emission, stretch. Mix directions (a fountain
rises and falls; sparks fly out, smoke drifts up). Secondary motion (camera push, shake, supporting cast) frames the
hero's action.

## Sound design

- Build a **phrase**, not a single hit: tell → build → hit → tail. Three or more cues across two or more sound families.
- Choose sounds by **meaning** (a singing bowl for gratitude, a kettle whistle for rage), not by genre defaults.
  `list_capabilities` with `kind: "sound"` lists what exists.
- The acoustic space (`stage.space`) is part of the identity: intimate for feelings, studio for comedy, cathedral for
  awe, outdoor for weather and explosions.
- Every flash or strong shake gets a sound cue on the same moment. Delays are a tool (thunder after lightning) only
  when the gap is the point.

## Haptic design

Haptics are meaning, not decoration: a heartbeat felt in the hand, the rumble of distant impact, a single tap when a
kiss lands. Put the strongest haptic on the climax, keep the rest on sound beats, and never fill silence with buzz.
Use `list_capabilities` with `kind: "haptic"` and `"haptic-style"` for what exists.

## Message text (`visual.text`)

Every recipe carries a message treatment matched to the topic, in negative space that never collides with the hero
or the peak: bottom for effects that rise or happen in the sky, top for ground-level action, centre only when framed.
Time its reveal to the dramatic beat, and pick its shape, spawn, hold and disperse to match the material (embers for
fire, crystals for ice, petals for love). Field names and enums: `get_recipe_schema` with `def: "visual"`.

## Intensity and duration

- **Subtle**: fewer, slower elements, one soft climax, quiet sound, light haptics.
- **Normal**: the default four-act show of about 3.5–4.5 s.
- **Epic**: more layers of consequence (debris and smoke and light), stronger camera and haptics, still inside the
  particle budget and the 5-second cap. Epic means more *story*, not only more particles.

## Category starting points (not templates)

| Category | Ask yourself |
|---|---|
| Destructive / physical | What is the material, where is the contact point, what is left afterwards? |
| Celebration | What is the ritual of this occasion, who joins in, what is the reveal? |
| Emotional | How does the feeling change the body, and what changes in the light and sound? |
| Nature / organic | What force acts on it (wind, water, growth, gravity) and how does it respond? |
| Magical | What rule is broken, and what does the moment of breaking look like? |
| Character / personality | What is the escalation, and what is the comic or tender payoff? |
