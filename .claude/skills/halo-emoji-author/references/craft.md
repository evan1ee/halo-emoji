# Craft: what makes an effect look finished

Lessons from redirecting the 34 catalogue recipes on 2026-12-23. A good idea with small emoji, thin layers and an empty
black frame looks like a sketch. This file is about the finish; [creative-direction.md](creative-direction.md) is about
the idea. The recipes named here are worked examples: read them with `get_reference_recipe` for the **technique**, never
for the composition. Fields and ranges come from `get_recipe_schema`.

## Fill the frame

| Decision | Polished catalogue | Older drafts that looked thin |
|---|---|---|
| Largest hero scale | 2.1–3.0 (middle half) | 1.6–2.1 |
| Typical emoji height on a 390 pt stage | about 240 px | about 156 px |
| Typical lit share of the frame | 0.16–0.29 | 0.05–0.09 |
| Layers in `visual.layers` | 6–14 | 4–6 |
| `stage.camera` | 33 of 34 | 7 of 22 |

- **Size.** One hero: scale 2.4–3 at rest, up to 3.5 at its peak. Two heroes: 1.8–2.2 each. A prop: 1.2 or more. The emoji
  is 96 pt × scale on a 390 pt stage, times the camera zoom, so at zoom 1 nothing over 4 fits and at zoom 1.25 nothing
  over 3.2 does. Keep the whole box inside the frame at every beat, including overshoot and stretched keys.
- **Where.** Put the hero where its story needs it and use the rest: sky above a low hero, ground under a high one.
- **No dead stretch.** Before the climax the hero acts large; after it, smoke, embers, water or a reaction keep the
  frame alive until the exit. If a strip frame is nearly black, a beat is missing there.
- Fill the frame with things that have a cause. Haze or a large glow raises the numbers and ruins the picture.

## Stage it

- **Backdrop.** Anything made of light (fire, fireworks, lightning, beams, neon, magic, space, ice) needs a night:
  `stage.backdrop` with opacity 0.6–0.85 and a very dark *tinted* colour (`#070a1c` night, `#120906` fire, `#04182c` sea,
  `#0c0a18` stage). It also dims a light page, which is the only way light shows there. Set `holdEnd` near the end of the
  show: the fade takes 0.6 s before it.
- **No backdrop** for tender, daylight subjects (a kiss, a hug, a rose): it turns muddy on a light page.
- **Camera.** Push in slowly during the build (zoom 1.0 → 1.2–1.3), snap back to 1.0 *on* the hit in about 0.06 s
  (`outExpo`), then drift. A little `chromaticAberration` (about 1.4, gone in 0.5 s) sells a real blast. See `bomb_explosion`.
- **Go on longer.** `stage.loop` `{ "from", "to", "times" }` repeats a part (a dance, snow, cheering) up to 10 s past the plan. Characters, camera, lights and
  passes must end the part as they began it; particles, sounds and touches carry over by themselves. Most reactions are better short.
- **Focus.** `stage.camera.focus` (0 far, 1 near) keeps one depth sharp and blurs the rest by `aperture` (0.4 is gentle, 0.8 strong). Give characters a
  `depth` and move the focus from one to the other over 0.4–0.8 s when the story turns to them; small bright layers far from it become soft discs.
  Keep whoever acts in focus.
- **Light the scene.** Give each source of light a `visual.lights` entry that follows it: near nothing before the hit,
  2.5–3.5 at the hit, then a long decay, in the colour of the event. Smoke, glyphs and faces pick it up. In
  `firework_burst` each shell lights the face in its own colour.
- **Ground.** Contact makes weight: a character `shadow` with `ground`, a flat `ring` (`flip` about 0.22), dust racing sideways.

## Act

The moves themselves, with keys and timings, are in [acting.md](acting.md). In short:

- **Anticipate against the move:** squash before a jump, lean back before a punch, shrink before a swell. Then overshoot
  and settle. A hold of 0.1–0.2 s just before the hit makes it feel harder.
- Squash and stretch with `scaleX` and `scaleY` moving opposite ways (for example 2.95 × 2.3, then 2.1 × 2.95).
- **Change the face on the turning point**, not between beats, with a pop in scale and a glow.
- **Two emoji: cause, then effect.** The struck one moves after the contact, away from it, and both react. Leave space
  between them so the contact reads. See `emoji_fight` for the exchange (its emoji are smaller than they should be) and
  `fire_and_ice_fight` for a duel that uses the diagonal.
- End on a pose or a reaction, not on a fade alone.

## Build materials in layers

One layer is never a fire. Give every event **a core, a body, fragments and a residue**, each with its own size, speed and life.

- **Explosion** (`bomb_explosion`): one `flash` (life about 0.3, size about 330) → 14 large slow `flame` with
  `volumetricFire` → 18 small fast flames with high drag (4) → 20 `smoke` with `billow`, 40–72 pt, starting 0.1 s later
  behind the fire → dust walls left and right along the ground → `shard` with gravity 1250, `bounce` and an `onInterval`
  smoke trail → 46 `spark` with `ember` and a trail → slow embers for the aftermath → a glow left on the ground.
- **Firework** (`firework_burst`): a rising `comet` → `flash` → a shell of 50–66 `spark` with a **wide speed range**
  (190–390) and `trail` 0.16–0.42. One speed gives a flat ring. Add a slower inner shell in a second colour, and `onDeath`
  crackle. Heavier gravity and a long trail make a willow; short and dense makes a peony. Vary the shells.
- **Smoke:** `billow`, size growing 0.45 → 1.7 over life, opacity 0.9 → 0, drag 1.5–2.5, slightly negative gravity. Dark, warm
  colours after fire; near-white for steam and spray. Several values, never one grey.
- **Fire:** `volumetricFire`, colours from near-white to deep red, negative gravity.
- **Sparks:** `ember` with `trail` 0.03–0.06 for debris; size 1.2–3.4; ranges for speed, life and size.
- `ember` cools every colour to orange and red. Leave the material out for coloured or golden sparks that must keep their colour.
- A `spring` to one point draws particles into a single bright line. For a swirl that gathers, use a `visual.forceFields` entry with
  `curl` and an attractor, and name it in the layer's `forceField`.
- **Water:** `drop` with `orient` and `stretch`, gravity about 1100, plus white spray smoke where it hits, ribbons for a
  surface. See `tidal_wave`.
- **Lightning:** strike on two or three beats of different strength, light the cloud and the ground, leave smoke. See `lightning_strike`.
- **Light beams:** `beam` in two or three widths from a visible source. With `sway` a beam ignores its angle and hangs straight
  down: use `spin` to turn one.
- **Bloom** 0.5–0.7 with radius 16–20 is enough. Lights, flames and flashes on the same smoke add up: if the climax is one
  white shape, or the emoji's features wash out, lower the lights first (often by half), then the glow.

- **Solid debris:** a `glyph` layer of a real emoji (🪨, 🧱, 🪵) with `spin` and an `onInterval` smoke trail reads better than
  `shard`, which looks like cut glass under strong light.

These are building blocks, not a look. Smoke, glow and a boom in every recipe of a set is a habit, and the `batch` report
says so: choose the residue from the subject (feathers, petals, bubbles, paper, snow, a changed face).

Overlap the events: fire at 0 s, dust at +0.02, smoke at +0.1, embers at +0.5. Layers that all start together look like a preset.

## Limits that shape the art

- Flashes stay at or under 0.2: impact comes from flame, light, movement and the camera, not a white screen.
- Every flash and strong shake has a sound within 0.06 s, and every tap, thud or impact haptic sits on a sound.
- Stay under 300 particles at once and 32 KB. Use `templates` and `repeat` when a layer returns.
- The poster time must show a character that is clearly visible.

- `meta.summary` holds 280 characters, `visual.text.delay` at most 2.5 s, and the last particle must end by 5 s (delay + life).

## Too close to an existing recipe

When the gate says `similar`, look at the shared facets and change the **story**, which then changes them honestly: give
the hero a witness who reacts, add a second cause that sets off a second peak, move the light and the palette to that cause.
An erupting 🌋 was refused as a second bomb. It passed, and got better, once a 🦖 had to run for it and lightning in the ash
set off the second blast.

## Judge the strip

`evaluate_recipe` returns strips of the whole show, and one of a polished recipe beside it. Look in this order, and write
down what you see before you read any score:

1. **Thumbnail test.** At this size, can you tell what happens and who it happens to?
2. **Side by side.** Is the emoji as large, the frame as full, the climax as strong as in the reference? If yours looks
   like a sketch of it, it is not finished, whatever the score.
3. **The climax frame.** Would you use it as the poster? Does it have a core, a body, fragments and a residue?
4. **Neighbouring frames.** Does each differ from the last? Two alike are a dead beat.
5. **The last third.** Is something still happening because of the climax?
6. **The light page.** Is everything still visible, and is nothing muddy?
