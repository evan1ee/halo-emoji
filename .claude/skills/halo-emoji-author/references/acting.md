# Acting: how an emoji performs

An emoji that only slides, scales and swaps its face is a sticker. This file is how to make it a performer. Amounts and
timings are taken from catalogue recipes, named so you can read them with `get_reference_recipe`. Fields and ranges come
from `get_recipe_schema` (`characterKeyframe`, `character`, `expressionCue`).

## Three layers of acting

Write them in this order. Most shows need all three; an object without a face needs the first two.

1. **The body, in keyframes.** `bend` (-1 left … 1 right, from the foot), `bulge` (puffs up, below 0 pinches), `squash`
   (flattens along `squashAngle`, below 0 stretches), beside `at`, `scaleX`/`scaleY` and `rotation`.
2. **The feeling, in `expressions` with `acting`.** Each of the 26 has its own posture and rhythm, and puts tears, sweat or
   hearts at the right place on the face. `acting` is 0 when left out: write it, 0.7 to 1.
3. **The matter.** `jiggle` on the character (0.3–0.4) for a soft body that travels: it lags and settles by itself.
   `contact` on **both** characters (1 for a hug, 0–0.3 for a headbutt) when they touch.

Keys keep what they do not name: a key with only `bend` changes the bend and leaves the travel alone, and a `bend` of 0.6
stays 0.6 until a later key returns it to 0. Expression and keys **add up** and are cut off at ±1, so while an expression
acts, keep the keys' own bend and bulge under about 0.4, or end the expression before the big move.

## Write the performance as verbs

For each beat, name what the hero **wants**, then the verb, then the body. "The heart pulses" is not acting; "the heart holds
its breath, then can't" is. If a beat has no verb, the emoji is waiting: give it one or cut the beat.

| Phase | Body | How long |
|---|---|---|
| **Tell** | The opposite of what comes: crouch before a jump, lean away before a lunge, shrink before a swell | 0.12–0.35 s, `easeInOut` |
| **Hold** | Almost still, a tremble at most | 0.05–0.2 s |
| **Action** | The largest change of shape in the show | 0.04–0.16 s, `easeIn` into a hit, `outExpo` out of it |
| **Overshoot** | Past the end pose, the other way | 0.08–0.12 s, `easeOut` |
| **Settle** | One or two smaller swings, each about half the last | 0.2–0.5 s, `easeInOut` or `outBack` |
| **After** | A new posture that shows what it cost: a sag, a slow breath, a proud lean | the rest |

**Contrast is what reads.** One slow stretch and one sudden change beat ten equal wiggles. Do not key every 0.1 s at the same
size: that is noise, except in a tremble that *grows*.

## A library of moves

Take the shape of a move and set it to the subject. `s` is the resting scale; times are offsets from the start of the move.

| Move | Keys | See |
|---|---|---|
| **Heartbeat** | 0 `bulge` 0 · +0.08 `s`×1.09, `bulge` 0.45 `easeOut` · +0.18 `s`×1.01, 0 · +0.25 `s`×1.06, 0.3 · +0.4 rest. Then a pause as long as the beat. Shorten the pauses to raise the pulse | `heart_explosion` |
| **Swell until it bursts** | each beat ends larger than the last · `bulge` 0.8 and `squash` -0.12 at the limit · +0.04 the new face at `s`×0.9, `bulge` -0.3 | `heart_explosion` |
| **Hop** | crouch `squash` 0.25 (0.18 s) · up with `squash` -0.16 `easeOut` · hang · land `squash` 0.2 `easeIn` · -0.05 · 0 | `victory_burst` |
| **Lunge and hit** | lean away `bend` -0.6, back a little (0.18 s) · across with `bend` 0.7 `easeIn` (0.14 s) · recover | `emoji_fight` |
| **Take a blow** | starts **at** the contact: `bend` ±0.9 away, tall and thin, `wobble` 0.9 in 0.04 s · slide back `outExpo` · swing past upright · shake it off | `emoji_fight` |
| **Squash on impact** | `squash` 0.55–0.7 with `squashAngle` along the hit (0 sideways), held 0.1 s, then thrown off `outExpo` | `emoji_fight` |
| **Shuffle closer** | small hops: `bend` 0.25 rising, -0.15 landing, three times, each step longer | `warm_hug` |
| **Hug** | both `contact` 1, level, just into each other · both `bend` toward the other · rock together in slow `rotation` | `warm_hug` |
| **Sob** | in: `bend` 0.38, `bulge` -0.08, `squash` 0.12 `easeIn` (0.2 s) · out: `bend` -0.3, `bulge` 0.3, `squash` -0.08 `easeOut` (0.14 s) · repeat, smaller | `crying_rain` |
| **Hold it in, then crack up** | `bulge` 0.35, 0.5, 0.7, each let out only half way · then `bend` -0.4, `bulge` -0.2, thrown back | `laugh_explosion` |
| **Rage** | a tremble that grows from ±0.02 to ±0.05 `rotation` while scale and `bulge` climb · flattened for 0.15 s · tall | `rage_burst` |
| **Pant, sigh** | `bulge` 0.5 and `bend` -0.15 in · `bulge` -0.2 and `bend` 0.35 out · slower and smaller each time | `rage_burst` |
| **Look at something** | `rotation` and `bend` toward it, 0.15 s **before** it happens; hold still while it does | `emoji_fight` |

An object has a body language too: a trophy crouches under its weight, a candle leans from a breath, a cake swells with pride.
A stiff thing (a trophy, a gem, a bomb) uses `squash` and `rotation`, hardly any `bend`; a soft one uses everything.

## Two or more on stage

- **React after, not with.** The second one moves 0.05–0.15 s after the cause. Give a crowd one start each, 0.1–0.25 s apart.
- One acts, the others watch, then the reverse. Watching is a lean and a hold, not a loop.
- `bend` leans **on the page** (right is positive); an expression's lean follows `facing`. Set `facing` for two that meet.

## Send the effect out of the body

Particles, light, sound and touch come from the action, at its key: tears at `part: "eyes"`, a breath at `"mouth"`, steam at
`"top"`, dust at `"feet"` on the landing. Give the camera its own part: closer during the tell, back on the hit.
Put a sound on the tell, not only on the hit: that is what makes the hit expected.

Keep the face readable while it acts:

- What bursts out of a hero starts at its edges and flies outward (`"left"`, `"right"`, `"top"`, each with its own angles), not
  from its middle: from there it covers the face at the very moment that matters.
- A breath is small, quick and gone in 0.7 s. A slow puff of `smoke` under a mouth looks like a beard.
- Someone small can come from far away: `scale` 0.3 growing hop by hop. An entrance from outside the frame fails the framing gate (Q4b).
- An expression brings its own cue emoji. If the cue does not suit this hero, act the feeling with keys alone.

## Check the acting

Look at the strip with the particles ignored:

1. Can you name the verb in each frame from the **outline** of the emoji alone?
2. Is there a frame where it is clearly bent, puffed or flattened? If every frame shows the font's own drawing, it did not act.
   Fast poses fall between strip frames: call `render_recipe` with `times` at the tell, the hit and the overshoot.
3. Is the pose before the climax the opposite of the pose after it?
4. Is the last pose different from the first?
5. Is it still itself? A face past about `bend` 0.7 or `bulge` 0.8 is for one instant, not for a pose it holds.
