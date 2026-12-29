# Expressive capability audit

2026-12-19 · audited at registry revision 20, updated for 25 (P1 to P3) · Schema 5 · iOS runtime. This replaces the conclusions of the three
`HALO_EMOJI_CINEMATIC_*` documents, which describe registry revision 15.

**Verdict.** The foundation is sufficient for most performances and the architecture is right: pure data, one clock, any
moment drawable at once. The audit found it undependable: the validator accepted 30 parameters the engine ignored. Those are
fixed ([P0 remediation](#p0-remediation)). It was also less composable than it looked; since
[P1](#p1-let-parts-attach-repeat-and-react) parts attach, swallow, multiply, repeat and set each other off, and characters take,
become, guard and move one another. Since [P2](#p2-new-primitives) things also grow, flow, hide, collide and come back together, the
camera has depth, and sound and touch change while they last. Since [P3](#p3-jointed-bodies) they also
hang, swing and trail. No person has judged the P2 and P3 scenes yet.

Every claim below marked *measured* comes from running the engine: 442 fields, 287 capabilities, 82 effect parameters, 156
casting combinations, 84 time references and 60 curve eases, each compiled twice with one change, and rendered where it
should be visible. *Judged* means I looked at rendered frames or read the source.

| Deliverable | Where |
|---|---|
| 1 Inventory, 3 completeness matrix | [EXPRESSIVE_CAPABILITY_MATRIX.md](EXPRESSIVE_CAPABILITY_MATRIX.md) (generated) |
| 2 Taxonomy | [taxonomy.json](../../spec/capabilities/taxonomy.json), tables in the matrix |
| Canonical catalog | [catalog.json](../../spec/capabilities/catalog.json) |
| 4 Gaps, 6 missing primitives, 7 missing modules | [What is lost](#what-is-silently-lost), [What is missing](#what-is-missing) |
| 5 Composition | [Ten concepts](#ten-concepts) |
| 8 AI and MCP | [AI authoring](#ai-authoring) |
| 9 Performance and determinism | [Performance and determinism](#performance-and-determinism) |
| 10 Roadmap | [Roadmap](#roadmap), [P0 remediation](#p0-remediation) |
| 11 Conformance tests | [Conformance](#conformance) |
| 12 ADRs | [ADRs](#adrs) |

## P0 remediation

*Implemented* 2026-12-19. All nine items are fixed in the runtime, the validator or both. No capability id, registry revision
or recipe size limit changed.

| Item | Root cause | Fix | Regression test |
|---|---|---|---|
| `fix.time-refs` | Character times were parsed as plain numbers; a reference became "absent" | Parsed as time references. Event times are solved before the character tracks, which never affect them | `characterTimes`, `carriedLayers` |
| `fix.haptics` | Schema 5 had its own lossy parser that mapped nine kinds onto five and dropped the rest | One shared realisation for Schemas 3 to 5, `EffectStage.performTouch` | `hapticVocabulary`, `hapticPattern`, `hapticRangeAndBudget` |
| `fix.casting` | The solver read `actor` where the recipe had cast `actors` | `repel` moves a whole group; an action whose needed cast is missing is refused (S19) | `repel`, `missingCast` |
| `fix.curves` | Curves knew six eases of the schema's eleven; the camera was compiled before events and named curves existed | `EffectCurve` takes every ease; the camera compiles last, named curves first | `eases`, `curvesFollow` |
| `fix.nested-layers` | Layer extras were parsed for `visual.layers` only | Applied to carried and touched layers too. A second source of motion there has no meaning and is refused (S5) | `nestedLayers`, `carriedLayers` |
| `fix.gains` | Never parsed | `gain`, `motifs`, default jitter and `minimumTier` (with its fallback) play | `mix`, `minimumTier` |
| `fix.output` | Light `rim` reached the GPU buffer but no shader read it; sparks were always embers; a `bolt` layer had no path; `combustion` had no compositor branch | The emoji shader weights each light's rim; coloured sparks are plain sparks; bolts get a seeded path; the compositor draws the layered flame | `rim`, `coloursAndBolts`, `combustion`, `output` |
| `fix.units` | Units undocumented, so fractions were written for points | Units in the schema; the validator warns below 4 points; `tornado_chaos` and two drafts converted (fraction × 390) | `units` |
| `fix.ring` | The flat ring's tile ended at the stroke, not the glow; neighbouring quads of a polyline both drew their shared joint | The tile covers the glow; each pixel at a joint belongs to one quad | `ringGlow`, `tiltedRing` |

Tests: `packages/ios/Tests/HaloFXCoreTests/RuntimeIntegrityTests.swift` and
`packages/ios/Tests/HaloFXTests/RuntimeIntegrityPixelTests.swift`.

**The 34 library recipes** (*measured*, three seeds and two tiers, every part of the plan compared with the code before the fix):
29 changed their touch, as intended. Two changed anything else: `firecracker_burst` (its sparks take their colours) and
`tornado_chaos` (dust curves and working vortices). Sound, characters, camera and passes are identical in all 34. Frames drawn
alone equal frames drawn in sequence, and the Mac renderer is as fast as before. Evidence:
[all recipes](../quality/evidence/p0/library-before-after.jpg), [the fixed capabilities](../quality/evidence/p0/capabilities-before-after.jpg),
[the audit's original measurements](../quality/evidence/p0/before).

**Since measured.** Frame rate and memory on iPhone 16 are under each later item; what touch does to the phone is in
[Touch and gestures](#touch-and-gestures). How the new haptics feel is still for a person to say.

## System by system

| System | State | Main limit |
|---|---|---|
| Primitive actions | 33 actions on a baked 60 Hz solver, six of them hand-overs (P1.7), and reassembly (P2) | Artwork does not blend in a hand-over |
| Compound actions | Templates of whole scenes, repeated and staggered (P1.5) | They do not nest |
| FX modules | 12 library FX, all distinct | None attaches to a moving particle |
| Particles | 30 shapes, 47 variants, 12 materials; attach to characters and events (P1.1); three generations (P1.4) | 500 live |
| Motion | 9 motions, 12 modifiers, keyframes with springs and paths; targets can be characters (P1.1) | Vortices and attractors share one anchor per field |
| Physics | Gravity, drag, gusts, curl, vortices, attractors, springs, moving colliders, liquid (P2), jointed chains (P3) | Particles do not touch each other; no cloth or soft bodies |
| Environment | Settling, frost, sky, fog | Surroundings do not react to characters |
| Lighting, materials | 8 moving lights that can cast shadows (P2), bloom, beams, volumetric fire | Materials do not apply to characters |
| Composition | Planes, depth under the camera, masks (P2), acts, beats, washes | A mask cannot be a glyph's outline |
| Timeline | Acts, beats, tempo, curves, remap, events from actions, keyframes, FX, landings, captures and waves (P1.6) | Little |
| Audio | 52 synthesized sounds, 4 rooms, per-send variation; they move, bend, filter and duck (P2) | Left and right only |
| Haptics | 9 kinds, 5 styles, synchronized; curves (P2) | `light`, `medium` and `rigid` move the phone alike; how it feels is not judged |
| Character expression | 26 expressions, each with its own body language (`acting`), squash, melt, glow, ghosts | All 34 shows act with it |
| Multi-emoji | 12 characters, attack/block/dodge/give/hug, and hand-overs (P1.7) | Two-body staging |
| Recipe schema | 681 documented parameters | Six are labels that play nothing by design |
| Renderer, compiler | Metal compositor, Canvas fallback, WebGPU player | The web player is a development build, without touch; gestures, formed text and variation are wired |
| Seed | Same seed, same performance; versioned per-send variation | None known |

## What is silently lost

As the audit found it; all fixed since. All *measured*. The recipe validated, and the engine dropped the value without a message.

| Loss | Effect on recipes today | Fix |
|---|---|---|
| Haptic `style`, `every`, `count`, `timingJitter`; nine kinds play as five | `style` in 28 of 34 library recipes, `every` in 11, `count` in 10 |  |
| Vortex and attractor radii are design points, undocumented | All four vortices ever written are under 1 point wide: `tornado_chaos`, `ai.black_hole`, `ai.portal_step` |  |
| `characters[].start` and keyframe `t` ignore beats, acts and events | None yet; it blocks "enter on the hit" |  |
| `motion`, `curves`, `stretch`, `glyphs`, `forceField`, `subEmitters` on nested layers | `tornado_chaos`, two drafts | `fix.nested-layers` |
| Five eases on camera, force-field, light and pass curves; event times on camera curves | None yet | `fix.curves` |
| Light `rim`; `sparks` colours; `bolt` layers | `rim` is written in all 34 library recipes; `bolt` layers in three drafts | `fix.output` |
| `audio.gain`, `audio.motifs`, `haptics.gain`, `variation.pitch/timing/gain`, `quality.minimumTier` | None |  |
| `repel` with `actors`; casting fields an action does not read | None |  |

Rendering also showed two ring defects (*judged*, `fix.ring`): a flat ring's glow ends in a visible square, and the tilted
shockwave in `bomb_explosion` shows bright beads where its segments overlap.

## Ten concepts

Rendered from library recipes, drafts and three new attempts in
[concepts/](../../spec/conformance/expressive/concepts). *Judged* from frames in one seed, on a Mac.

| Concept | Verdict | Built from | What stops it being excellent |
|---|---|---|---|
| Firecracker detonation | Strong | Fuse, flash, paper, smoke, thud | Little since P1.5: the crackle is two repeats |
| Multi-stage fireworks | Good | Launch, three generations, lights | Not judged again since P1.4 allowed the third stage |
| Phoenix resurrection | Good, led by the glyph | Fire, dissolve, glow, glyph blend | Not judged again since wings can open and pieces can gather (`rebirth` shows the second) |
| Butterfly flight | Good | Smooth path, gusts, petals | The glyph's own wings do not flap: an emoji stays whole |
| Heartbeat and emotion | Strong | Keyframes, beats, expressions, haptics | Little |
| Black hole | Good | Lens, vortex, accretion ring | Not judged again since P1.3 made it swallow |
| Liquid splash | Good | One body of liquid, waves, drops | Was weak until P2. Its crown is a few drops, not a thin sheet |
| Lightning discharge | Strong | Branching strokes, flash, late thunder | Little |
| Magical portal | Good | Masks, swirl, helix, rings | `portal` goes in at one and out of the other since P2; the two copies are timed by hand |
| Flower blooming | Good | Filled petals, leaves, a visitor | A bud opens into a shaded flower since P2; the stem is still a glowing line |

So three are strong and seven good; before P2 one could not tell its story and one was weak. None of the ten needed
a generic particle template, and the strong ones share primitives but no look. That is evidence the architecture
works; the weak ones shared missing *primitives*, not missing effects.

## What is missing

**Was hard to compose, implemented in P1.** Attaching, capture, deeper emission, repeating and staggering, events from more than
actions, and six actions between characters ([ADR-0034](../decisions/ADR-0034-layers-attached-to-characters-and-events.md),
[ADR-0035](../decisions/ADR-0035-scenes-that-attach-repeat-and-react.md)).

**Was missing, implemented in P2.** Filled growth, liquid, masks, reassembly, colliders, camera depth, moving sound and touch curves
([ADR-0036](../decisions/ADR-0036-filled-growth.md), [ADR-0037](../decisions/ADR-0037-scenes-that-cut-collide-flow-and-change.md)).

**Was missing, implemented in P3.** Joints ([ADR-0038](../decisions/ADR-0038-jointed-bodies.md)). No primitive on that roadmap was missing then; [P4 to P6](#p4-to-p6-how-well-it-is-drawn-proposed) were added on 2026-12-24.

| Range asked for | Today |
|---|---|
| Physical behaviours | Wide for gas, fire, debris, splashes and ropes; none for soft bodies |
| Motion languages | Wide, including springs, anticipation, gusts and paths |
| Temporal structures | Acts, beats, tempo and repeats (P1.5) |
| Environmental interaction | Settling, striking surfaces, disturbing water |
| Materials | Good for light, fire and water, weak for cloth |
| Emotions | 26 named, 12 distinct movement patterns; context carries the rest |
| Visual composition | Good layering, depth and concealment |
| Audio identity | Good palette; a mix that moves and makes room |
| Haptics | Nine kinds, five styles, rhythms, curves |

## AI authoring

| Step | Before | Now |
|---|---|---|
| Discover | A flat list of 312 ids | `explore_capabilities`: domains, families, search |
| Understand, inspect limits | Schema definitions | Contract, ranges, caveats, "does it play" per parameter |
| Find combinations | Read whole recipes | Compatibility rules, what the library uses it with, and valid partners no recipe has tried (`untried`, `combine`) |
| Compose, validate | `patch_recipe`, `validate_recipe` | Also warns about values that will not play |
| Render, evaluate, refine | `evaluate_recipe`, `compare_recipes` | A value that will not play lowers the score of the part it was meant for |
| Know when to stop | Guess | `gaps: true` says what not to fake |

*Implemented* 2026-12-20, the last two items this section asked for. Each kind of lost value is one failed check in
`tools/spec-check/src/creative-quality.mjs`; a recipe that loses nothing scores as before. `tools/spec-check/src/combine.mjs` puts
two capabilities' own examples in one recipe and suggests the pair only if the validator accepts it. A suggestion is technically
valid; whether it is a good idea is not judged.

## Performance and determinism

- **Random access** holds everywhere: effects are closed-form, or baked once per send. Every proposal below keeps this. Live
  simulation (`gap.live`) would break it, and nothing on the roadmap needs it.
- **Per-send seed** (ADR-0031): new randomness must draw from its own stream so existing sends keep their performance.
- **Cross-device**: plans are pinned by golden hashes; pixels differ within rasteriser noise. The mobile tier draws liquid without
  refraction; Canvas draws it as a wave and round drops.
- **iPhone 16 measurements** (existing evidence, 2026-12-17, not repeated here): worst p95 5.93 ms against an 8 ms budget,
  no hitches recorded, 82–170 MB. About 2 ms of headroom, so at most one new full-screen pass per effect.
- **Sync**: sight, sound, touch and characters share one clock and can all start on the same event.
- **Reduced motion**: a still frame without flashes or shakes. Masks and growth must look complete at the poster time.
- **Cost of what was added since**: measured on the phone, under each item below.

## Roadmap

Ordered by expressive value for cost. Value is 1–5; cost is S, M or L relative to other items. Details, determinism and
performance of each are in `gaps` in the [catalog](../../spec/capabilities/catalog.json).

### P0. Make what exists play (done)

| Item | Value | Cost | Unlocks | After |
|---|--:|---|---|---|
| `fix.time-refs` Characters follow beats and events | 5 | S | Characters that enter on the hit, on the beat, after the blast. |  |
| `fix.units` Units in the schema | 4 | S | Tornados, portals and black holes that really turn. |  |
| `fix.haptics` The whole haptic vocabulary plays | 4 | M | Distinct touch identities. |  |
| `fix.casting` Actions honour the cast they accept | 3 | S | Crowds that scatter. |  |
| `fix.curves` One ease vocabulary | 3 | S | Springy cameras and lights. |  |
| `fix.ring` Clean rings | 3 | S | Shockwaves, pulses and ripples that look like light. |  |
| `fix.nested-layers` Layers mean the same everywhere | 3 | M | Snow that fades, leaves that swirl and settle. |  |
| `fix.gains` Mix controls play | 2 | S | Melodies; a quiet effect. |  |
| `fix.output` Plan values reach the picture | 2 | S | Coloured sparks: magic, celebration, energy. |  |

### P1. Let parts attach, repeat and react

In order. Each milestone lands alone and must meet the [shared bar](#p1-shared-bar) as well as its own criterion.

| Milestone | Gap | Value | Cost | Needs | Done when | State |
|---|---|--:|---|---|---|---|
| P1.1 Layers attach | `gap.anchors` | 5 | M |  | A layer is born at, follows and homes in on a moving character within 0.3 points (2.5 for one frame at an instant change of speed) | **Implemented** ([ADR-0034](../decisions/ADR-0034-layers-attached-to-characters-and-events.md)) |
| P1.2 Passes and shapes attach | `gap.anchors` | 4 | S | P1.1 | A lens or shockwave stays centred on a moving character within 1 point; branches, helices and rings start from one; a plan without anchors is unchanged | **Implemented** ([ADR-0035](../decisions/ADR-0035-scenes-that-attach-repeat-and-react.md)) |
| P1.3 Fields that consume | `gap.capture` | 3 | S | P1.1 | No captured particle is drawn after it enters the radius; its exit can time an event or a child | **Implemented** |
| P1.4 Generations | `gap.generations` | 4 | M |  | Three generations from one recipe entry; over 500 live particles is refused, not thinned | **Implemented** |
| P1.5 Choreography | `gap.choreography` | 4 | M |  | `firecracker_burst`'s crackle, rewritten with `repeat` as a draft, expands to the same times in both validators | **Implemented**; the [firecracker proposal](../quality/evidence/p1/drafts/firecracker_burst_proposal.v5.json) awaits review |
| P1.6 Events from more than actions | `gap.events` | 4 | M | P1.3 | Keyframes, FX and bounces emit; cycles are refused; event times do not depend on the seed unless documented | **Implemented**; landing, capture and arrival times can depend on the seed (documented in the ADR) |
| P1.7 Six interactions | `gap.interactions` | 5 | M | P1.1, P1.3 | Absorb, merge, split, shield, carry and throw are told apart in a blind review with names hidden | **Implemented**; the blind review is **not done**, so the criterion is open |

*Implemented* 2026-12-24: the web player, a development build, plays all seven as iOS does. [capabilities.json](../../packages/web/player/compare/capabilities.json) records it for 290 capabilities.

#### P1 shared bar

1. The 34 library recipes keep their plan vectors and draw identical frames on a Mac and on iPhone 16.
2. Frames are the same in any order of time, and a new seed stream never shifts an existing one.
3. On iPhone 16: 60 fps with no late frames or hitches; p95 at most 8 ms for new probes; no growth in memory or thermal state over five minutes.
4. Both validators refuse what cannot play; every new field has a probe, and the catalog grades it from evidence.
5. Recipes that use it stay drafts until a person has reviewed them.

#### P1.1 evidence

*Measured* on iPhone 16, iOS 27.2.1, Release, 2026-12-19 ([data](../quality/evidence/p1/layer_anchors_iphone16_2026-12-19.json)).
[Before and after](../quality/evidence/p1/layer-anchors-before-after.jpg): the probe [aura.json](../../spec/conformance/expressive/concepts/aura.json).

| | V1 | P1.1 |
|---|--:|--:|
| 34 recipes: lowest screen rate, late frames, hitches | 60.1 fps, 0, 0 | 60.1 fps, 0, 0 |
| 34 recipes: median p95, worst frame | 4.3 ms, 10.9 ms | 4.3 ms, 10.2 ms |
| 34 recipes: memory, median start | 75–147 MB, 246 ms | 75–147 MB, 247 ms |
| Recipes whose frames are identical (8 moments each) | | 34 of 34 |

| Probe | Layers at fixed places | Attached |
|---|--:|--:|
| `aura`, 53 live particles: median p95, plan build | 1.6 ms, 0.18 ms | 1.6 ms, 0.23 ms |
| The same filled to 481: median p95, plan build | 3.0 ms, 0.18 ms | 3.3 ms, 1.14 ms |

Over five minutes (69 shows recorded) memory went from 86 to 84 MB, with nominal thermal state and no late frames. Recipes over 8 ms went from eight to six
between the two sweeps; that is variation between runs, not an improvement, since their frames are identical.

Tests: `packages/ios/Tests/HaloFXCoreTests/LayerAnchorTests.swift`, `layerAnchors` in `packages/ios/Tests/HaloFXTests/RuntimeIntegrityPixelTests.swift`,
and `tools/spec-check/test/v5-cinematic-semantic.test.mjs`. To repeat the measurement: `-acceptance anchors` in `tools/device-harness`.

#### P1.2–P1.7 evidence

*Measured* on iPhone 16, iOS 27.2.1, Release, 2026-12-19 ([data](../quality/evidence/p1/scenes_iphone16_2026-12-19.json)).

| | V1 | P1 |
|---|--:|--:|
| 34 recipes: lowest screen rate, late frames, hitches | 60.1 fps, 0, 0 | 60.1 fps, 0, 0 |
| 34 recipes: median p95, worst frame | 4.3 ms, 10.9 ms | 4.1 ms, 11.8 ms |
| 34 recipes: over 8 ms (the same ones, left as they are) | 8 | 7 |
| 34 recipes: memory, median start | 75–147 MB, 246 ms | 75–147 MB, 248 ms |
| Recipes whose frames are identical (8 moments each) | | 34 of 34 |

| Scene | Median p95 | Highest p95 | Plan build |
|---|--:|--:|--:|
| `lens`: attached lens, ring, shockwave and branch | 2.8 ms | 3.9 ms | 0.59 ms |
| `capture`: a black hole that swallows | 1.8 ms | 1.9 ms | 1.42 ms |
| `generations`: shells, stars, crackle | 1.5 ms | 2.1 ms | 0.13 ms |
| `events`: a landing, its wave, three reactions | 2.4 ms | 2.4 ms | 0.50 ms |
| `repeat`: one scene four times, in beats | 2.4 ms | 3.0 ms | 0.36 ms |
| `handover`: five of the six hand-overs in a row | 1.7 ms | 2.3 ms | 0.86 ms |

66 shows back to back, about five minutes: memory 108 to 100 MB, nominal thermal state, no late frames. One sweep each, so small
differences between the V1 and P1 columns are variation between runs.

Pictures, rendered on a Mac: [scenes](../quality/evidence/p1/scenes.jpg), [capture before and after](../quality/evidence/p1/capture-before-after.jpg),
[the six hand-overs](../quality/evidence/p1/hand-overs.jpg), and [the shipped firecracker above its `repeat`
proposal](../quality/evidence/p1/firecracker-repeat-proposal.jpg), which keeps the times but not every particle.

Tests: `SceneAnchorTests`, `CaptureTests`, `GenerationTests`, `ExpansionTests`, `WorldEventTests` and `HandoverTests` in
`packages/ios/Tests/HaloFXCoreTests`, four pixel tests in `RuntimeIntegrityPixelTests.swift`, and
`tools/spec-check/test/v5-cinematic-semantic.test.mjs`. To repeat the measurement: `-acceptance scenes` in `tools/device-harness`.

### P2. New primitives

**P2.1 Filled growth: implemented** ([ADR-0036](../decisions/ADR-0036-filled-growth.md), registry 23). Accepted when a flower covers
its disc without holes, mirrored wings match at every moment, wings stay within 1 point of a moving character, the 34 shipped recipes
draw the same frames, and each scene's p95 stays under 8 ms on iPhone 16. *Measured* there
([data](../quality/evidence/p2/scenes_iphone16_2026-12-20.json)): five scenes, 80 plays, p95 at most 2.8 ms, no late frame, steady
memory; 34 of 34 shipped recipes identical. Pictures from a Mac: [scenes](../quality/evidence/p2/scenes.jpg),
[the flower before and after](../quality/evidence/p2/bloom-before-after.jpg). Tests: `BladeTests`, `RuntimeIntegrityPixelTests`. Not yet
judged by a person. Left out: a filled stem, and free filled paths.

**P2.2–P2.8: implemented** ([ADR-0037](../decisions/ADR-0037-scenes-that-cut-collide-flow-and-change.md), registry 24). *Measured* on
iPhone 16 ([data](../quality/evidence/p2/scene_capabilities_iphone16_2026-12-20.json)); p95 is the median and the worst of four plays.

| Item | Accepted when | Scene and p95 |
|---|---|---|
| P2.2 Liquid | It covers without gaps, drops join, strike and vanish into it, and it stays without refraction | `splash`: 5.96 / 6.17 ms |
| P2.3 Reassembly | It plays `shatter` backwards on the same pieces and ends as the whole glyph | `rebirth`: 1.47 / 1.48 ms |
| P2.4 Masks | Outside is untouched, inside identical to an uncut picture, and all five kinds of content are cut | `portal`: 4.38 / 4.41 ms |
| P2.5 Moving sound | Level, side, pitch and filter follow their curves, and other tracks dip under an impact | `flyby`: 2.76 / 3.08 ms |
| P2.6 Touch curves | The phone moves more as the curve rises and less as it falls | 2.0, 3.5, 2.0 milli-g at start, middle, end; silence is 1.1 |
| P2.7 Colliders | Nothing is ever inside one, also when it moves, and a landing can emit | `rain`: 1.65 / 1.65 ms |
| P2.8 Camera depth | Depth 0.5 does not move and near moves more than far; shadows point away from the light | `flyin`: 2.27 / 2.93 ms; `campfire`: 1.76 / 2.51 ms |
| Together | Liquid, masks, colliders and depth in one scene | `lagoon`: 5.75 / 5.89 ms |

- **Every scene** draws the same frames in any order, at 60 fps with no late frame. 76 shows back to back kept memory
  at 140 MB in every round and the thermal state nominal.
- **The 34 shipped recipes** draw identical frames. One sweep before P1 and one after P2: median p95 4.34 and 4.36 ms, worst
  frame 10.86 and 11.3 ms, no late frame in either. Six to eight recipes exceed 8 ms in a sweep, as before.
- **Costs.** Liquid adds about 20–40 MB while it shows. `rain` takes 9 ms to prepare, once, because 381 particles are followed in advance.
- **Found on the phone only**: Core Haptics refused to start a touch with both curves, so nothing was felt. Fixed (12 points a curve
  instead of 16); `-acceptance feel` in `tools/device-harness` checks it.

Pictures from a Mac: [the scenes](../quality/evidence/p2/scene-capabilities.jpg),
[the splash before and after](../quality/evidence/p2/splash-before-after.jpg). Tests: `SceneCapabilityTests`, `SceneRulesTests`,
`SceneCapabilityPixelTests`, `v5-cinematic-semantic.test.mjs`. All eight scenes are probes, not library effects. No person has judged
how any of it looks, sounds or feels.

Left out: free glyph-shaped masks, particles that touch each other, liquid in a container, sound in front of or behind the listener.

### P3. Jointed bodies

**P3 (`gap.joints`): implemented** ([ADR-0038](../decisions/ADR-0038-jointed-bodies.md), registry 25): strings, ropes, ribbons, metal chains
and tails in one block, `visual.chains`. *Measured* on iPhone 16 ([data](../quality/evidence/p3/jointed_bodies_iphone16_2026-12-20.json));
p95 is the median and the worst of three plays.

| Accepted when | Result |
|---|---|
| A small swing takes as long as theory says, within 3%, and neither gains nor dies down | Holds for 2, 12 and 32 links |
| No link stretches by 2%, thrown about at seven times its gravity with a weight on it | Holds |
| No joint lies inside a collider | Holds; the rope rests on its surface |
| Both ends are where the characters are, at every moment, also while they pop in | Within 1 point at the carried end, 1.5 at the hand |
| A blow gives the speed it says, and none is lost | Within 8%; none lost at any of 239 times tried |
| Same chain for any seed, the same frames in any order | Holds; turbulent wind varies with the seed |
| Both renderers draw one outline without seams | Over 90% alike (links over 40%: Canvas fills their holes) |
| 60 fps on iPhone 16, p95 under 8 ms | `balloon` 1.54 / 1.54 ms, `pinata` 1.39 / 1.40, `kite` 1.37 / 1.37, `leash` 2.36 / 2.49, `tail` 1.41 / 1.42, `angler` (with liquid and depth) 6.17 / 6.36; no late frame |
| The 34 shipped recipes draw identical frames | 34 of 34; sweep median p95 4.14 ms, no late frame, seven recipes over 8 ms as before |

- **Costs.** A scene takes 1–4 ms to prepare, once. The heaviest recipe the schema allows (8 chains of 32 links that all carry
  something) takes 110 ms, then plays at 1.6 ms.
- **Found while testing**: a blow at some times fell between two steps and was lost; an entrance yanked whatever hung on the
  character; a loose rope was still rippling when it appeared. All three are fixed and have a test, or a check in one.

Pictures from a Mac: [the six scenes](../quality/evidence/p3/jointed-bodies.jpg). Tests: `ChainTests`, `SceneRulesTests`,
`SceneCapabilityPixelTests`. The scenes are probes, not library effects, and no person has judged them.

Left out: cloth and soft bodies, chains that touch each other, a chain that pulls back on its holder, and glyphs that bend.

### Touch and gestures

*Implemented* 2026-12-20. The catalog had 18 capabilities that nothing automatic had observed. Now it has three.

- **Gestures** (3): a tap, a long press and a drag are each drawn and compared, and their answer lies where the finger is
  (`ExpressivePixelTests`).
- **Touch** (15): *measured* with the accelerometer of an iPhone 16, six plays each against six of silence
  ([felt.json](../../spec/conformance/expressive/felt.json)). All nine kinds move the phone in every play. A curve changes when it
  moves; `heavy` and `soft` differ from `medium`. `light`, `medium` and `rigid` overlap, so they stay "insufficiently tested": the
  engine gives them equal strength and changes only the sharpness (0.6, 0.5 and 0.9), and 100 samples a second may be too few
  to show it.
- A first recording struck each short touch once a show and confirmed 9 of 15. Hits fell between samples, so the recording
  kept strikes them eight times. The criterion did not change.

### P4 to P6. How well it is drawn (proposed)

P0 to P3 asked what a recipe can express. A review of rendered frames on 2026-12-24 asked how good the result looks, and found that
the engine lacks picture quality and acting, not effects. The gaps are recorded; **sharpness, highlights, motion blur, bending, named places, smoke, sound and depth of field are implemented, each in part**, and so is a part that repeats ([ADR-0051](../decisions/ADR-0051-a-part-that-repeats.md)). The
[image quality advice](../quality/HALO_EMOJI_ACCEPTANCE.md#image-quality-advice-toolsspec-checksrcimage-qualitymjs) measures the first three.

| Item | Phase | Value | Cost | Unlocks |
|---|---|--:|---|---|
| `gap.glyph-sharpness` Emoji as crisp as the screen, on every phone. **Mostly closed**, see [ADR-0043](../decisions/ADR-0043-emoji-edges-rebuilt-once.md) | P4 | 2 | S | The last 14 of 34 recipes, which need 3x drawing |
| `gap.motion-blur` Motion blur on emoji particles. On characters it is **done**, see [ADR-0045](../decisions/ADR-0045-fast-characters-leave-a-streak.md) | P4 | 1 | S | Fast swarms of emoji |
| `gap.highlights` Linear light, exposure and HDR output. The curve and the dither are **done**, see [ADR-0044](../decisions/ADR-0044-highlights-keep-their-colour.md) | P4 | 2 | M | Truer mixing of light, and brighter peaks on HDR screens |
| `gap.smoke` Smoke that rolls on the fallback, and is measured on a phone | P6 | 1 | S | The same smoke on every phone |
| `gap.room` A listening test of rooms and loudness | P6 | 1 | S | Sound a person has judged, not only a meter |
| `gap.focus` Focus on everything, and measured on a phone | P6 | 1 | S | A focus pull over fire, grass and water |

**Measured on iPhone 16 (2026-12-29, v0.7.0 `1203df0` + D9/D10 optimizations).** Evidence:
[iphone16_2026-12-29.json](../quality/evidence/device/iphone16_2026-12-29.json), report:
[HALO_EMOJI_DEVICE_ACCEPTANCE.md](../quality/HALO_EMOJI_DEVICE_ACCEPTANCE.md#v070-p4p6-measurements).

- **Determinism & digital audio:** 34/34 catalogue recipes and 4/4 focus/loop pairs reproducible (`8/8` distinct frames); 34/34 audio outputs left `AVAudioEngine` with 0 gaps, worst `|lagMs|` `0.042 ms`, correlation `0.959–1.000`. Human listening (ADR-0049) remains open.
- **ADR-0043 (`sharp` 3×):** 3× GPU costs `1.68–2.72×` of 2× (`bomb_explosion` `22.17 ms`, `fire_and_ice_fight` `21.33 ms`, `mind_blown` `18.41 ms` at 3×); earned 3× never triggers on any catalogue recipe (`love_support` `2.56–3.26 ms` > `2.49 ms` threshold).
- **ADR-0045 / ADR-0048 (`optionalPasses: false`):** cuts peak Metal GPU time `2.3–50.6%` (`emoji_fight` −50.6%, `laugh_explosion` −43.7%, `rocket_launch` −30.4%, `rage_burst` −28.9%, `bomb_explosion` −9.0%, `mind_blown` −10.0%). Canvas fallback ran 8 shows with 0 hitches (`0.67–5.02 ms` CPU recording p95; late display frames on 3 heaviest).
- **ADR-0050 (`stage.focus`) & ADR-0051 (`stage.loop`):** `showcase.lantern_focus_loop` `2.90–3.55 ms` vs `1.41–1.50 ms` sharp; `lagoon_focus` `5.31–5.36 ms` vs `5.32–6.00 ms` sharp (0 hitches, 0 late on focus). 120 s back-to-back loop endurance held median `2.90 ms`, 0 hitches, 1 late frame, thermal nominal, flat `149.4 MB` (down from `322.3 MB`).
- **D9/D10 status after optimizations:** 27/34 recipes faster, median p95 `8.21/8.26 → 6.76/6.61 ms`, over-8 ms `17 → 14` (vs 9 on 2026-12-19), `l1` drops `8 → 7` (`disco_dancer` stays `l0`), late frames `20/18 → 10/14`, hitches `6/5 → 3/5`, sweep memory peak `449.3 → 323.7 MB`, 304 s endurance `505.1 → 455.8 MB` (`17 → 13` hitches).

### Not planned

| Item | Value | Cost | Unlocks | After |
|---|--:|---|---|---|
| `gap.live` Live GPU simulation | 1 | L | Nothing above needs it. |  |

Rules for all of it: the registry and schema change first; shipped effects keep their plans unless a fix is meant to change
them and a person reviews the new frames; a new primitive must unlock at least two of the ten concepts or an emotion nothing
expresses today.

## Conformance

*Implemented.* `ExpressiveConformanceTests` (plans, about 3 s, portable), `ExpressivePixelTests` (frames, about 21 s, needs a
GPU), [expressive-catalog.test.mjs](../../tools/spec-check/test/expressive-catalog.test.mjs) (9 tests), and check 15 of
`npm run check`. They fail when a field has no probe, a capability changes behaviour, a generated file is stale, or a library
recipe loses anything at all.

They do not judge beauty or how a touch feels, and compare sound by plan, not by ear. They also revealed that the golden plan
hash cannot see the colours of passes. *Implemented* 2026-12-20: `PassColorTests` pins them for every effect that has passes, in
`spec/conformance/golden_pass_colors_v1.json`. It is a file of its own, so no hash recorded for V1 was rewritten.

## ADRs

- [ADR-0033](../decisions/ADR-0033-expressive-capability-catalog.md): this catalog. Accepted; its P0 fixes are implemented.
- [ADR-0034](../decisions/ADR-0034-layers-attached-to-characters-and-events.md): attached layers. Accepted; implemented as P1.1.
- [ADR-0035](../decisions/ADR-0035-scenes-that-attach-repeat-and-react.md): the rest of P1. Accepted; implemented as P1.2–P1.7.
- [ADR-0036](../decisions/ADR-0036-filled-growth.md): filled growth. Accepted; implemented as P2.1.
- [ADR-0037](../decisions/ADR-0037-scenes-that-cut-collide-flow-and-change.md): the other seven P2 items. Accepted; implemented as P2.2–P2.8.
- [ADR-0038](../decisions/ADR-0038-jointed-bodies.md): jointed bodies. Accepted; implemented as P3.
