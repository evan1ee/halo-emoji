# Effect Quality Process

- **Status:** proposed (2026-12-10). Nothing here is implemented yet, except where a source path is given.
- **Why:** the 30 v1.0 release effects ([ADR-0027](../decisions/ADR-0027-official-v1-catalogue.md)) were written as
  recipes and shipped in 0.2.0 without any visual review. The gates that ran (budgets, plan features, similarity census)
  check structure, not appearance. The [acceptance tests](EFFECT_ACCEPTANCE.md) define a human video review (V1) but
  nothing enforces it, so it never ran.

## 1. What the release effects look like (2026-12-10)

Observation from contact sheets of all 30, Dark, seed 42, 390×844, at 0.4, 1.0, 1.6, 2.4 and 3.4 s
(`EffectRenderEvidenceTests` with `HALO_EFFECT_RENDER_EFFECTS`). One reviewer, still frames: it finds faults, it does
not accept anything.

| Problem | Effects |
|---|---|
| **The hero is clip-art.** An emoji or flat icon sits in the centre and particles spray around it: an icon plus confetti, not a scene | `bomb_explosion`, `crying_rain`, `rage_burst`, `laugh_explosion`, `energy_shield`, `diamond_glory`, `royal_crown`, `victory_burst`, `gratitude_burst`, `love_support`, `kiss_burst`, `heart_explosion`, `heartbreak`, `rose_gift`, `red_envelope_rain`, `rocket_launch` |
| **The stage is mostly empty.** The subject covers a small part of the screen; no foreground, background or depth | most; worst: `kiss_burst`, `impact_explosion`, `meteor_impact`, `mind_blown`, `energy_shield`, `rose_gift` |
| **Line-drawing primitives** stand in for real forms: a single polyline wave, a stacked helix for a tornado, stick-figure lightning, polyline arms for a hug, tiled stick cracks for ice | `tidal_wave`, `tornado_chaos`, `lightning_strike`, `warm_hug`, `freeze_blast`, `frost_explosion` |
| **Flat fills and artefacts.** A flash drawn as a uniform full-stage rectangle; solid unshaded starburst polygons; grey blobs for smoke | `bomb_explosion`, `rocket_launch` (flat full-stage fill), `impact_explosion`, `rage_burst`, `laugh_explosion` (flat starbursts), `inferno_burst`, `rocket_launch` (smoke) |
| **No arc.** The peak is at about 1 s and the stage is empty or near-empty from 1.6 to 2.4 s; or the same frame holds for the whole show | empty early: `impact_explosion`, `firework_burst`, `firecracker_burst`, `bomb_explosion`; static: `diamond_glory`, `royal_crown`, `love_support`, `gratitude_burst` |
| **Variants of each other** | `freeze_blast` ≈ `frost_explosion`; `royal_crown` ≈ `victory_burst` ≈ `diamond_glory` ≈ `gratitude_burst` (glyph + god rays); `rage_burst`, `laugh_explosion`, `impact_explosion` share one starburst |

Fair to say: `celebration_burst`, `money_rain`, `inferno_burst` and `firework_burst` read clearly. None reaches the
level of the audit's "exceptional" effects (`sky_lanterns`, `black_hole`, `aurora`, now archived).

## 2. Why the process let this through

1. **No visual gate ran.** The 30 have no visual score; Gate D was "specified". A specified gate is not a gate.
2. **Release did not depend on acceptance.** ADR-0027 point 4 says an effect is not "released" until it is accepted,
   but the release library, the 0.2.0 tag and Halo's pin don't check that.
3. **Recipes were written blind.** The author tuned JSON numbers without watching the result each iteration.
4. **No design brief.** Nothing said what each effect should look like at its peak, what its hero is made of, or
   how it should use the screen; the brief was a name and a meaning.
5. **The automated gates measure the wrong things for quality:** particle counts, cue counts and similarity say
   nothing about composition, motion quality or artefacts.

## 3. The process

An effect moves through five stages. Each stage has an artefact that is committed and checked. Failing any stage sends
the effect back; the bar is never lowered (AGENTS.md rule 16).

```mermaid
flowchart LR
  B["1 Brief"] --> D["2 Build with a review loop"] --> A["3 Automated visual gates"] --> H["4 Blind human review"] --> P["5 Device run"] --> R["Accepted record"]
  A -->|fail| D
  H -->|fail| D
  P -->|fail| D
```

### Stage 1: Brief (before any recipe)

One page per effect, reviewed before building:

- **Message:** what the reader should feel, in one sentence, readable in under 1 s without the text.
- **Arc:** anticipation, peak and resolve, with times (the peak no earlier than 0.8 s, the resolve done by 4.5 s).
- **Hero:** what the main subject is and how it is drawn as a lit, shaded, moving form. An emoji or flat icon may
  appear only as a supporting accent, never as the hero.
- **Stage use:** the peak frame's composition (foreground, mid, background), at chat size and full screen.
- **Sound and touch beats:** on the anticipation, the peak and the resolve.
- **References:** the team's own sketches or storyboards (clean room, AGENTS.md rule 9).
- **Capabilities needed:** anything the engine can't draw yet is recorded as engine work, not faked with lines.

### Stage 2: Build with a review loop

A review kit renders the effect every iteration, so nothing is tuned blind:

- a contact sheet (8 moments), at 3 seeds × 3 intensities, Dark and Light;
- a 60 FPS video at chat size and full screen, with its two nearest neighbours beside it.

Partly implemented: contact sheets (`packages/ios/Tests/HaloFXTests/EffectRenderEvidenceTests.swift`). The video and
the side-by-side are new.

### Stage 3: Automated visual gates (from rendered frames)

These catch the failures in §1 before a person spends time on them. They are necessary, not sufficient: passing
them says nothing about motion quality or craft.

**Implemented for Q1, Q2 and Q4 (2026-12-10), as a record, not yet a release gate.**
`packages/ios/Tests/HaloFXTests/EffectFrameMetricsTests.swift` renders each show every 0.1 s (Dark, seed 42) and writes
per-frame measures to [`frame_metrics.json`](../audit/effects/evidence/frame_metrics.json);
`tools/spec-check/src/visual-gates.mjs` evaluates them, and `npm run check` §12 reports the result. The thresholds are
calibrated so that the audit's eight effects rated exceptional (`sky_lanterns`, `disco_ball`, `fireworks`,
`prism_beam`, `black_hole`, `aurora`, `solar_eclipse`, `phoenix`) all pass, and the check fails if one stops passing.

**Result for the release: 5 of 30 pass** (`gratitude_burst`, `impact_explosion`, `inferno_burst`, `money_rain`,
`royal_crown`). 24 fail Q1, 6 fail Q2 and 11 fail Q4; `npm run check` prints the list. The automated result agrees
with the visual reading in §1, with two exceptions: `impact_explosion` passes Q1 on a full-screen flash although its
show is empty after 1.6 s, and `celebration_burst` and `money_rain`, which read clearly, split on Q1.

Planned: the same measures in Light; temporal motion quality; Q5–Q8 from the plan.

| Id | Gate | Fails when |
|---|---|---|
| Q1 | Stage use | Median mean luma over 20–70% of the show < 0.06 (calibrated: reference minimum 0.064) |
| Q2 | Arc, no dead air | More than 15% of the frames between 0.3 s and 75% of the show have under 1% of the stage lit (reference maximum 0.14) |
| Q3 | Flat fills | Not automated: a uniform-colour measure does not separate faults from the full-screen tinted light the reference effects also use (measured 2026-12-10). Stays with human review (Craft) |
| Q4 | Clip-art hero | Glyphs and emblems are more than 25% of the drawn area within 0.3 s of the peak (reference maximum 0.18). Open: since emblems are lit (C1), a brief may make one the hero (briefs rule 2); Q4 is revised to count emoji glyphs only once a redesign with a lit emblem hero passes human review |
| Q5 | Flash safety | More than 3 flashes per second (EFFECT_ACCEPTANCE F7) |
| Q6 | Distinct | Rendered similarity ≥ 0.85 to any release effect, Dark and Light; temporal fingerprint once built |
| Q7 | Sensory | Fewer than one cue on each of anticipation, peak and resolve, or fewer than 2 haptic events (F5) |
| Q8 | Budget | Over `EffectBudget` at any tier (P3, implemented) |

### Stage 4: Blind human review on video

Two reviewers who did not build the effect watch it on video, Dark and Light, at chat size and full screen, beside
its two nearest neighbours, without being told its name. Each scores 1–5:

| Criterion | 5 means |
|---|---|
| Readability | The message is clear in under 1 s, without the text |
| Composition | Uses the screen with a clear focal point and depth |
| Motion | Eased, with anticipation, follow-through and secondary motion; nothing linear or robotic |
| Light and colour | Light-led (glow, bloom, additive light), harmonious, strong in both themes |
| Craft | No artefacts, popping, clipping, flat fills or clip-art |
| Arc | A build, one peak and a resolve that lands |
| Sound and touch | They land on the beats and add to the moment |
| Distinct | Nobody would mistake it for another release effect |

**Pass:** both reviewers give every criterion ≥ 3 and a mean ≥ 4. An AI pre-review of the video may screen effects out
before human review; it never accepts one.

**The kit (implemented 2026-12-10).** Each round is run like this:

1. Render the videos. `EffectReviewVideoTests` writes each effect as a 60 FPS H.264 video, 780×1688, Dark and Light,
   with half a second of empty page before and after. Each video is named by an anonymous code (`HKS-16-dark.mp4`), and
   the names are kept in a separate `key.json` that reviewers don't open. A new `HALO_REVIEW_SALT` gives new codes for
   each round. Kits go under `review/`, which git ignores.

   ```bash
   TEST_RUNNER_HALO_REVIEW_DIR=$PWD/review/round-1 xcodebuild test-without-building -scheme HaloFX-Package -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:HaloFXTests/EffectReviewVideoTests
   ```

2. Give each reviewer a blank score sheet.

   ```bash
   node tools/spec-check/bin/review.mjs sheet review/round-1 reviewer-a
   ```

3. Score the round. The tool reads every `scores-*.csv` and applies the rule above. An effect is PASS, FAIL, or OPEN
   while it has fewer than two complete sheets.

   ```bash
   node tools/spec-check/bin/review.mjs result review/round-1
   ```

Not yet in the kit: the Metal passes (shockwave, ripple, swirl, shimmer, fog: the kit draws with `EffectRenderer` only,
so an effect that depends on a pass looks weaker in it than on a device), the two nearest neighbours shown beside each
effect, chat-size framing, and sound.

### Stage 5: Device run

EFFECT_ACCEPTANCE P1, P2 and F4 on the reference devices.

### The record, and enforcement

Each accepted effect has a record in `spec/catalogue/acceptance/<id>.json`: build, brief, gate results, both
reviewers' scores, device run. `npm run check` will:

- refuse an effect in the release library without a complete record;
- refuse a record older than the effect's current recipe hash, so a change to an effect means a new review.

Until an effect has a record it is a **candidate**: it can play, but it is not released and is not offered in the
release picker.

## 4. Applying it to the 30

1. Write the 30 briefs, grouped by what they communicate, merging the variants in §1.
2. List the engine capabilities the briefs need that the recipe vocabulary lacks (lit shaded hero forms in place of
   glyphs, tapered and glowing strokes, volumetric smoke, bloom), and build those first.
3. Build the review kit and gates Q1–Q5; calibrate them.
4. Redesign in waves of about 6, each wave through the whole process before the next.

Decided 2026-12-10: the redesigns keep the 30 ids, since none was ever accepted ([ADR-0027
amendment](../decisions/ADR-0027-official-v1-catalogue.md#amendment-2026-12-10-redesign-before-acceptance-keeps-the-id)).
The briefs are in [V1_REDESIGN_BRIEFS](../catalogue/V1_REDESIGN_BRIEFS.md), with the engine capabilities they need.
