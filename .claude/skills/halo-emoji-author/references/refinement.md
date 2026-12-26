# Refinement

`evaluate_recipe` returns `weakest[]`: dimensions sorted by score, each with findings that name a **strategy**, the
recipe **paths** responsible and the evidence. Work on the lowest dimension first, change only the listed paths
(plus what they need to stay coherent), re-evaluate, and `compare_recipes` to confirm the dimension improved and no
other one dropped. Keep what already works.

Technical gate failures (`T*`) come before any creative work; a high creative score never compensates for one.

## Technical gates

| Gate | Typical cause | Fix |
|---|---|---|
| T1-valid | Schema or semantic rule (problem names the rule and path) | Fix the named path; look up the field with `get_recipe_schema` `def` |
| T2-playable-ios | A capability iOS cannot play | Choose a different technique; never ship half a recipe |
| T3-compiles | Reader/runtime rejection | Read the problem text; usually a timing reference or an id mismatch |
| T4-budget | Too many particles or soft fill | Fewer, larger, better-placed particles; shorten lives; cut repeated layers |
| T5-visual-gates | Q1 dim, Q2 dead air, Q4b emoji too small/clipped | Q1: a light source or brighter core at the peak. Q2: something visible between beats. Q4b: scale or move the hero into the safe area |
| T6-deterministic | Should not happen with data-only recipes | Report it: it is an engine bug, not an authoring one |
| T7-variation-stable | Cue counts change across per-send seeds | Avoid timing that depends on random spans at cue boundaries |
| T8-flash-comfort | Flash brighter than the ceiling | Lower strength; use light and bloom for brightness instead |
| T9-av-sync | A flash or strong shake without a sound cue | Add the cue at the same time (within 0.06 s) or soften the visual peak |
| T10-preferences | Sound or haptics marked required | Set `requires.audio`/`haptics` to `preferred` or `optional` |
| T11-wire-size | Over 32 KB canonical | Merge layers, use templates, drop decorative repetition |

## Creative strategies

| Strategy | Symptom | What to change | What to keep |
|---|---|---|---|
| `emoji-behaviour` | The effect happens around a static emoji; no emotional beat | Hero keyframes: a tell, an action and a settled pose from the moves in [acting.md](acting.md); an expression with `acting`; a face change at the turning point, a look (tint, glow, wobble) that follows the feeling | Particles that already support the action |
| `screen-presence` | Small emoji, mostly black frame, dead stretches, a climax that changes little | Hero scale first, then missing materials: a body behind the core, dust or spray at the contact, embers or smoke after it; a light with a long decay; the camera push and snap. See "Fill the frame" in craft.md. Never haze or a bigger glow to move the number | The idea and the beats |
| `hero-staging` | Hero small, clipped, or off stage at the peak | Hero scale, position, start/duration, z-order; move peak FX out of its silhouette | Timing of the beats |
| `motion-language` | Lifeless; all particles move one way; purely ballistic | Particle directions, forces (drag, wind, vortex), motion types, sub-emitters; camera or shake as secondary motion | Palette and sound |
| `anticipation-climax` | No build-up; flat energy; few beats | Add a tell before the peak (tremble, inhale, fuse, wind-up) with its own sound; make the peak a contrast (quiet before loud) | The climax content itself if it reads well |
| `resolution` | Early peak then only fading; cuts off at full energy | Add an aftermath beat (settle, echo, reaction, falling debris, a final gesture) and let energy land | Everything before the climax |
| `impact` | Dim or small peak | A light source at the peak, a pass or wash, a brighter core, more coverage at the climax only | The quiet parts: contrast is impact |
| `composition-hierarchy` | Crowded, hazy, one depth layer, generic layout | Remove or merge layers, establish one focal point, use back/light/front depth, replace generic rain/halo with a caused source | The hero's action |
| `palette` | Scattered hues | Two or three related hues plus a neutral, chosen from the subject's material | Shapes and motion |
| `sound-identity` | Too few cues, nothing on the peak, one sound family | A phrase (tell → build → hit → tail) from two or more families chosen by meaning; a cue on the peak; the missing layer from [sound.md](sound.md) | Visual timing (move sound to the picture, not the reverse) |
| `haptic-meaning` | No haptic on the peak; buzz away from the beats | One strong haptic at the climax, lighter ones on sound beats, none in silence | Audio |
| `plays-as-written` | A value the engine ignores; the same text is in `warnings` | Correct the value, use a field that plays, or remove it. Never leave it in as a wish | Everything that plays |
| `image-quality` | Advice in `imageQuality`, never blocking | `clipping` only: overlap fewer bright layers at that moment, or lower their light and bloom. `sharpness` has `cause: engine`: change nothing. `strobing`: an emoji jumps between keys with no time between them for its streak; give that way time | Hero scale and speed. Never shrink or slow the emoji to pass these |
| `composition-strategy` | Diversity `similar`/`duplicate`, or several anti-patterns | Change the underlying strategy in the shared facets the report names (behaviour, spatial layout, pacing, sound identity). If the strategy is the concept, return to step 2 and pick another direction | The emoji and the user's wish |

## When to stop refining

- Accepted, but weaker than the reference strip: not finished. Name the difference (size, layers, light, camera,
  aftermath) and make one more pass on it.
- Four passes without acceptance: the concept is the problem. Go back to the three directions and take another one.
- A pass that raises one dimension and lowers another by the same amount is a trade, not progress: undo it and try a
  different change for the same finding.
- If the frames look right but a rendered check disagrees, describe what the frames show in the delivery report; do
  not tune the recipe only to move a number.
