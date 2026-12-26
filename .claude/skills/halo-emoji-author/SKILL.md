---
name: halo-emoji-author
description: Turn a plain-language wish ("make this heart feel alive", "a magical birthday", "a real explosion") into an original, rendered, evaluated Halo Emoji Schema 5 recipe, acting as creative director, FX, motion, sound and haptic designer, technical director and reviewer through the local halo-emoji MCP server. Use for any request to create, remix, improve or review a Halo Emoji effect.
---

# Halo Emoji — creative director and recipe pipeline

The user describes what they want to **express**. You decide everything else: concept, behaviour, staging, timing,
particles, light, sound, haptics and every parameter. Never ask the user for schema fields, module names, curves or
counts. Ask one question only when the wish cannot be interpreted at all (no emoji and no feeling); otherwise decide
and say what you decided.

**Sources of truth.** Everything technical comes from the `halo-emoji` MCP server, which reads `spec/` and drives the
real engine: never from memory or from this file. This skill holds creative knowledge only:
[creative-direction.md](references/creative-direction.md) (how to interpret, explore and compose),
[acting.md](references/acting.md) (how the emoji performs: body, feeling, timing, a library of moves),
[sound.md](references/sound.md) (how to score a show: layers, movement, place, tuning),
[craft.md](references/craft.md) (size, staging, light, layered materials: what makes it look finished) and
[refinement.md](references/refinement.md) (what to change when a dimension fails). Hard rules from `AGENTS.md` always
hold: emoji glyphs are the artwork, recipes are data only, never play half a recipe, sound and haptics stay
optional/preferred, no personal data or raw prompts in recipes.

## The pipeline

Every step names the tool that performs it. There are no manual steps and no other tools.

| # | Step | Tool(s) | Done when |
|---|---|---|---|
| 1 | Interpret intent | — (reasoning) | A brief card exists (below) |
| 2 | Explore concepts | `list_showcase_examples` | 3 directions written, 1 chosen, with reasons |
| 3 | Differentiate | `list_showcase_examples`, `get_reference_recipe`, `fingerprint_recipe` | The chosen direction differs from its nearest existing recipe in behaviour, not just values |
| 4 | Discover capabilities | `explore_capabilities` (domains → family → `ids`), `list_capabilities` (`detail: true`), `get_recipe_schema` (`def`), `get_reference_recipe` | Every technique you plan to use is a registered capability with its parameters looked up |
| 5 | Design the performance | `get_reference_recipe` (two polished library recipes, for technique) | A beat sheet and a layer plan (below) |
| 6 | Compose | `patch_recipe` (start without `recipe`, then section by section) | `patch_recipe` returns `ok: true` |
| 7 | Static checks | `patch_recipe`'s validation, `validate_recipe`, `fingerprint_recipe` | Valid, iOS-playable, verdict `distinct`, no anti-pattern you did not intend |
| 8 | Compile and render | `evaluate_recipe` (also `inspect_plan` / `render_recipe` for extra times or themes) | Plan compiles, frames rendered in dark and light |
| 9 | Evaluate | `evaluate_recipe` + **your own look at every strip, beside the reference strip** | You know the weakest dimensions, what the frames actually show, and where yours is weaker than the reference |
| 10 | Refine | `patch_recipe` (targeted ops), `evaluate_recipe`, `compare_recipes` | Each pass fixes the weakest dimension without breaking others |
| 11 | Accept | `evaluate_recipe` | `accepted: true`, and your own review finds it as finished as the reference |
| 12 | Deliver | `publish_recipe` (`destination: "drafts"`, `prompt`: a one-line summary of the wish) | Draft + generation report saved; user gets the summary below |

### 1. Interpret intent — the brief card

Write it for yourself before anything else:

- **Protagonist:** the emoji (pick the most expressive native emoji if the user named none) and what it *means*.
- **Feeling:** the one emotion the viewer should end with, and its intensity (subtle / normal / epic).
- **Verb:** what the emoji *does or suffers* — the physical behaviour that comes from its meaning (a heart beats, a
  bomb's fuse burns, a butterfly is blown off course, a laughing face loses its balance).
- **Story:** beginning → development → climax → ending in one sentence.
- **Senses:** where sound and touch carry meaning (a heartbeat felt in the hand, thunder arriving late).
- **Distinctive hook:** the one thing someone would describe to a friend.

### 2–3. Explore, then differentiate

Write **three genuinely different directions** — different behaviour or story, not different colours (see
creative-direction.md for how to generate them). Call `list_showcase_examples` and read the concepts and `archetypes`
of anything close. Choose the direction that best expresses the brief *and* is furthest from what exists. If the user
asks for "something surprising", pick the direction with the least precedent.

When you are making several recipes in one session (a set, or the same emoji for different wishes), pass the earlier
ones as `against` to `fingerprint_recipe` / `evaluate_recipe`: siblings must not be interchangeable, and the `batch`
report must show no habits.

### 4. Discover

Start from the behaviour, not from a module name. `explore_capabilities` with no arguments shows the expressive domains
and where they are strong, partial or missing; open the `domain` and `family` of each beat, or `query` a verb. Then ask
for the `ids` you will use: each comes with its parameters, ranges, units, caveats, compatibility, cost, the capabilities
it is used with, valid partners no recipe has tried (`untried`), and a valid example. `combine` gives one starting recipe for two ids;
use it to learn how they fit, and only when the concept needs both. Treat `caveats` as facts: a field marked `none` does nothing.
`list_capabilities` with `detail: true` shows which catalogue recipes use a capability. Read one or two of those with `get_reference_recipe` to
learn the *technique* (how a layer, keyframe or track is written), then `get_recipe_schema` with `def` for exact
fields, enums and ranges. Copy techniques, never compositions.

### 5. Design the performance — the beat sheet

A table with one row per beat (3–6 beats inside the 5-second limit):

| t (s) | Beat | Hero wants → does (verb) | Body: bend, bulge, squash, expression | Particles / light | Sound | Haptic |
|---|---|---|---|---|---|---|

Rules: something happens before the climax (anticipation); the climax is earned and lands on sound + haptic together;
something happens after it (aftermath, settle, or a final gesture); the emoji is on stage and legible at the climax;
the message text (`visual.text`) has its own clean space and moment.

**The acting comes first.** Read [acting.md](references/acting.md) and fill the body column before any particle: a tell, a hold, an
action, an overshoot and a settled pose. A face plays its feeling with an expression that has `acting`; an object acts with
`squash`, `bend` and `rotation`. The show must be understandable from the hero alone.

**The layer plan.** Read [craft.md](references/craft.md) before writing one. For the climax, list its core, body, fragments
and residue, with size, speed, life and start of each; then the light that belongs to it, the camera move into and out of it,
and what still moves a second later. Name the scale of the hero at rest and at the peak. Learn how these are written from
two **library** recipes with a similar material; recipes in `recipes/drafts` are ideas, many of them below today's finish.

### 6. Compose with `patch_recipe`

Build in sections, validating as you go: identity and meta → cast and hero keyframes → particle layers → lights,
passes, washes, camera → audio tracks → haptic tracks → `visual.text` → `quality.poster`. Score the audio from [sound.md](references/sound.md), not as one cue per hit. `syncRequires` keeps
`requires.capabilities` correct; keep `requires.audio`/`haptics` at `preferred` (or `optional`) and set
`requires.fallback`. Use a namespaced id (`ai.<concept>`), `meta.origin: "ai"`, `meta.summary` describing what
happens, and no personal data or the user's raw words in the recipe.

### 7–9. Check, render, evaluate

Read the `warnings` of `validate_recipe`. "Will not play as written" means the recipe is valid but the runtime drops that
value: remove it or express the idea another way before rendering.

Call `fingerprint_recipe` as soon as the composition exists, before polishing: a `similar` or `duplicate` verdict means
the strategy is wrong, and polishing will not fix it. Then `evaluate_recipe`. **Look at the strips first**
and answer the questions under "Check the acting" in acting.md and "Judge the strip" in craft.md: the whole show on a dark page, on a light page, and a polished
catalogue recipe to hold it against. Then read `blocking` → `technical.gates` → `weakest` → `diversity`. For a closer look at
a moment, call `render_recipe` with `times`. `imageQuality` is advice: act on `clipping` if the
strip shows it, and leave findings with `cause: engine` alone. Scores are evidence, not taste; if the frames contradict the scores, trust the frames and say so.

### 10. Refine

Use `weakest[].findings[]`: each names a `strategy` (see refinement.md), the recipe `paths` responsible, and why.
Change those components with targeted `patch_recipe` operations; keep everything that already works. After each pass,
`evaluate_recipe` again and `compare_recipes` (before, after) to confirm the targeted dimension improved and nothing
regressed. Being accepted is the floor, not the goal: make at least one pass on what
the reference strip does better, even when nothing is blocking. Stop after four passes without acceptance: return to step 2 and pick a different direction rather than
piling on particles.

### 11–12. Accept and deliver

Accept only when `evaluate_recipe` returns `accepted: true` **and** your review of the strips agrees. `screen_presence` asks
for a large emoji, a lit frame and a climax that hits. Pass `staging: "quiet"` only when the *wish* is small and still; the
emoji must then carry the frame alone, the report records it, and you tell the user. Then
`publish_recipe` with `destination: "drafts"` and a short, non-identifying `prompt` summary. Library or examples
publishing needs a person to watch the frames with the name hidden and set `humanApproved: true`; never set it
yourself.

Report to the user, briefly: the concept in one sentence; the beat sheet; the creative scores and nearest existing
recipe; what you changed during refinement and why; the saved path; and that blind human review is still pending.
Show one or two keyframes when the client can display them.

## Remixing and improving existing recipes

Load it with `get_reference_recipe`, evaluate it first to get its weakest dimensions, refine with targeted patches,
keep `meta.lineage` intact (never strip attribution), and bump `meta.revision`. A remix that stays `similar` to its
parent is acceptable only when the parent is declared in `meta.lineage`.

### Let the scene cause itself

Prefer cause and effect to written-out times. Attach what belongs to a character (`at: {"character": …}`), let a landing, a
capture or a wave `emits` an event and start the answer `on` it, and `repeat` a template instead of copying it. Use one
hand-over action (`absorb`, `merge`, `split`, `shield`, `carry`, `throw`) where the story turns: `.peak` is that moment, so hang
the sound, the touch and the light on it.

## When the engine cannot do it

`explore_capabilities` with `gaps: true` lists what is known to be missing. A gap of type `quality` is how the engine draws or sounds for every recipe: do not shrink, slow or drop anything to hide it, and do not promise it is solved. If a concept needs something the engine does not offer, do not fake it with a different capability. Pick
another direction, or tell the user which capability is missing; new capabilities enter through `spec/` first
(AGENTS.md rule 1), never through a recipe.
