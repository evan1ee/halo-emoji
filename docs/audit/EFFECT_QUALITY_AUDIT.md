# Effect Quality Audit: the first-release catalogue

- **Date:** 2026-12-09
- **Decision:** [ADR-0025](../decisions/ADR-0025-curated-first-release-catalogue.md) (quality first: about 30 effects in
  the first release, the rest archived)
- **Scope:** all 183 effects in the extracted engine (`packages/ios/Sources/HaloFX`): 128 hand-written choreographies
  and 55 recipes. 175 have measured evidence. The 8 newest showcase recipes have none yet (§6).
- **Results (generated):** [effects/EFFECT_SCORES.md](effects/EFFECT_SCORES.md) and
  [effects/scores.json](effects/scores.json). If this page and the generated table disagree, the table is right.

## 1. Summary

| | Count |
|---|---:|
| Effects audited with evidence | 175 |
| Release candidates | **30** |
| Archived | 145 (118 below the visual bar, 15 family caps, 7 category caps, 5 below the cut) |
| Not yet auditable (no evidence) | 8 |
| Candidates over the 60 FPS budget on the measured device (GPU path required) | 2: `aurora`, `lighthouse` |
| Candidates within the 120 FPS budget today | 6 |
| Category below its floor | `fun` (2 of 3) |

The 30 are **candidates**, not the release. Each one ships only after it passes the
[acceptance tests](../quality/EFFECT_ACCEPTANCE.md), including a human visual review on video (Gate D) and on-screen
timing on the iPhone 13 reference. Until then the list can change.

## 2. Evidence

| Evidence | Coverage | Status | Where |
|---|---|---|---|
| Script features (counts, kinds, motions, materials, cues, haptics) at seed 42, 390×844 | 175 | verified (Halo audit harness) | [`effects/evidence/features.json`](effects/evidence/features.json) |
| Rendered similarity census, Dark and Light, 175×175 | 175 | verified (`EffectSimilarityCensusTests`) | [`effects/evidence/ios_similarity_census.json`](effects/evidence/ios_similarity_census.json) |
| Frame cost, iPhone 16, offscreen raster at 3×, p50/p95/max, both themes | 175 | verified offscreen; **on-screen not measured** | [`effects/evidence/device_perf_iphone16.json`](effects/evidence/device_perf_iphone16.json) |
| Visual family, category, recipe tier, render description | 175 | observation (Halo auditor) | [`effects/evidence/catalogue.json`](effects/evidence/catalogue.json) |
| Visual quality score 1–5 with a note | 175 | **observation**: an AI review of four still Dark frames per effect | [`effects/visual_review.json`](effects/visual_review.json) |

The first four come unchanged from Halo's diversity audit (`evan1ee/halo`, `docs/effects/audit/`, at commit `7404580`;
the catalogue was converted from its Markdown table to JSON). The contact sheets that the visual review used are in
the same Halo folder (`evidence/dark_*.jpg`).

**Not verified:** motion between frames, sound and haptic quality (only their schedules were read), Light Mode (the
Light census is dominated by the shared navy veil, so it is not used), on-screen frame pacing, and any device other
than the iPhone 16.

## 3. Criteria

Each effect gets four scores from 1 to 5. The total weights them: **0.40 visual + 0.25 originality + 0.20 performance
+ 0.15 technical potential**. Implemented in [`tools/spec-check/src/effect-audit.mjs`](../../tools/spec-check/src/effect-audit.mjs).

| Criterion | Measured from | 5 | 4 | 3 | 2 | 1 |
|---|---|---|---|---|---|---|
| **Visual quality (V)** | Visual review | exceptional | strong | competent | weak | broken |
| **Originality (O)** | Nearest neighbour in the rendered Dark census; −1 for the Centre-glyph halo template (38% of the originals) | < 0.55 | < 0.65 | < 0.75 | < 0.83 | ≥ 0.83 |
| **Performance (P)** | Worst p95 frame time of Dark and Light, iPhone 16 | ≤ 4 ms (120 FPS) | ≤ 5.5 ms | ≤ 8 ms (60 FPS) | ≤ 11 ms | > 11 ms |
| **Technical potential (T)** | 1, +1 each: ≥ 5 cues and ≥ 2 haptic events; advanced materials; ≥ 2 motion models at ≥ 5%; not the halo template | | | | | |

The frame thresholds are the [ADR-0016](../decisions/ADR-0016-platform-minimums-and-performance-targets.md) budgets.
They are measured on an iPhone 16, which is faster than the iPhone 13 reference, so a pass here is necessary, not
sufficient.

## 4. Selection rules

In a fixed order: visual-5 effects first (so a cap never drops an exceptional effect for a weaker one), then by total.

1. **Visual floor:** only V ≥ 4. Quality is not traded for count.
2. **No variants:** an effect whose rendered similarity to an earlier pick is ≥ 0.85 is a variant, not a new effect.
3. **Family cap:** at most 4 per visual family, and at most 3 from the Centre-glyph halo template.
4. **Categories:** every picker category gets at least 3 if enough effects pass the floor (seated first), and at
   most 6.
5. **Target:** 30.

The selection is deterministic: the same evidence gives the same list, and `npm run check` fails if the committed
results are stale.

## 5. Results

By category (generated table: [EFFECT_SCORES](effects/EFFECT_SCORES.md)):

| Category | Release candidates |
|---|---|
| celebrate | `sky_lanterns`, `disco_ball`, `fireworks`, `blow_candles`, `golden_rain` |
| magic | `prism_beam`, `black_hole`, `aurora`, `phoenix`, `star_shower`, `glitch_rain` |
| nature | `solar_eclipse`, `fireflies`, `glow_forest`, `holiday_lights`, `spring_sprout`, `ocean_wave` |
| mood | `rainbow`, `fired_up`, `sun_after_rain`, `mind_blown` |
| support | `rocket_launch`, `lighthouse`, `standing_ovation`, `shield_up` |
| love | `love_bubbles`, `red_thread`, `forever_infinity` |
| fun | `freeze`, `boom` |

Findings:

1. **All 8 exceptional effects are in:** `sky_lanterns`, `disco_ball`, `fireworks`, `prism_beam`, `black_hole`,
   `aurora`, `solar_eclipse`, `phoenix`. They are full-scene, light-led effects, not glyph templates.
2. **The halo template is nearly gone:** 2 of 30 (`mind_blown`, `boom`), against 66 of 175 in the catalogue.
3. **Ten visual families are represented**, none with more than four effects.
4. **`fun` is the weakest category.** Only 3 `fun` effects reach V ≥ 4 and none reaches 5. The third, `mic_drop`, is
   blocked by the Beam / stage cap. The fix is new `fun` effects designed to the bar, not a lower bar.
5. **Performance is the main modernisation work.** `aurora` (9.7 ms) and `lighthouse` (10.6 ms) exceed the 60 FPS
   budget and need a GPU path before they can ship. 22 more are between 4 and 8 ms: they meet 60 FPS but need a GPU
   path for 120 FPS. Their cost is soft fill (glow, beam, smoke), which is what the Metal soft-fill renderer moves to
   the GPU ([PERFORMANCE_BUDGETS](../performance/PERFORMANCE_BUDGETS.md)).
6. **Ten candidates need a sensory design pass** (thin sound or haptics, or a single motion model), including
   `disco_ball`, `aurora` and `solar_eclipse`.
7. **Strong effects in the archive** that are close to the line: `balloons`, `magic_wand`, `golden_fields`,
   `diwali_lamps`, `constellation`, `heartbeat`, `jellyfish`, `dragon_flight` and `mic_drop` lost to a cap, not to
   quality. They are first in line for the next release.

## 6. Not yet audited: the 8 showcase recipes

`event_horizon`, `rift`, `explosion`, `fire_and_smoke`, `energy_shield`, `disintegrate`, `grand_finale` and
`tidal_wave` (schema 3, added in Halo `c6a9f27`) use fields, shapes and Metal passes, so they are the effects closest
to the GPU-first direction. They have no renders, census row or timing yet. They enter through the same audit once
measured, and may displace the lowest-ranked candidates. Measuring them needs a macOS run of the audit harness (Halo's
diversity audit §1.4).

### 6.1 Update, 2026-12-10 (R1): measured in this repository, and superseded as a selection

ADR-0027 replaced this audit's selection with the official v1.0 catalogue: the release is the 30 named recipes, and
`tidal_wave` and `energy_shield` were redefined as two of them. The other six showcase recipes are archived
(`HaloFXArchive`). The audit's own candidate work (GPU paths for `aurora` and `lighthouse`, the sensory pass for its
ten thin candidates, new `fun` effects) therefore no longer gates a release: those effects are archived and `fun` is
not a v1.0 category. It is kept as input for the next release.

Measured now, for the 30 release effects and the 8 showcase recipes (observation; plan and simulator evidence only):

| Evidence | Where | Generated by |
|---|---|---|
| Plan features in the audit's terms (counts, kinds, motions, materials, cues, haptics, passes, peak particles and soft fill), seed 42, 390×844 | [`effects/evidence/r1_features.json`](effects/evidence/r1_features.json) | `packages/ios/Tests/HaloFXCoreTests/R1EvidenceTests.swift` (checked on every test run) |
| Nearest neighbour in the rendered Dark census among all 209 effects | [`effects/evidence/r1_similarity.json`](effects/evidence/r1_similarity.json) | `packages/ios/Tests/HaloFXTests/R1CensusEvidenceTests.swift` (`HALO_R1_CENSUS_FILE`) |

Findings for the release:

1. **Sensory threshold.** 12 of the 30 are below the technical-potential term "≥ 5 cues and ≥ 2 haptic events"
   (`releaseBelowSensoryBar` in the features file); most have 4 cues. Changing their sound or touch changes the playback
   experience, so it ships under new ids (AGENTS.md rule 11). Product decision, open.
2. **Variants by this audit's rule 2.** Five release pairs render at ≥ 0.85 similarity: `love_support`~`gratitude_burst`
   (0.947), `bomb_explosion`~`love_support` (0.928), `victory_burst`~`royal_crown` (0.921), `kiss_burst`~`love_support`
   (0.871), `heart_explosion`~`kiss_burst` (0.854). The census ignores shader passes and colour identity is reduced by the
   mean-removed cosine; Gate D decides whether they read as different on video.
3. **Showcase recipes** (archived): `event_horizon`, `rift` and `grand_finale` are highly original (≤ 0.51), but sparse in
   sound (2–4 cues) and particles (25–107 at peak). First candidates for a later release once they pass the acceptance tests.

Not measured: frame time (the iPhone 13 and ProMotion on-screen runs are device gates), Light Mode, motion between
frames, and listening or feeling the sound and haptics.

## 7. Limits of this audit

- The visual score is one reviewer's judgement from four still frames. It ranks effects. It does not decide the
  release: Gate D (two human reviewers, blind, on video, Dark and Light) does.
- Similarity uses the Dark census only; Light was not reviewed.
- Performance is offscreen on an iPhone 16. The iPhone 13 on-screen run is an M2 gate.
- Sound and haptics were scored by their schedules, not by listening or feeling.

## 8. Reproduce

```bash
node tools/spec-check/bin/effect-audit.mjs
```

```bash
node tools/spec-check/bin/effect-audit.mjs --check
```
