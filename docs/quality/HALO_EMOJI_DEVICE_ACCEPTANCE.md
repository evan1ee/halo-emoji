# Halo Emoji on a real iPhone

2026-12-19 · iPhone 16 (iPhone17,3) · iOS 27.2.1 (24B156) · working tree on `7c79067` with the P0 fixes, uncommitted.

## Recommendation: do not release yet

Every measurement on this phone passes, except the frame budget of a few recipes. Still missing:

1. **The review, which blocks release.** 3 of 10 blind touch questions are answered, 0 of 34 recipes are rated, 0 of 34 are accepted.
   The current state is in the [release acceptance](HALO_EMOJI_RELEASE_ACCEPTANCE.md).
2. **Decisions** on the recipes over the frame budget and on the `ai.battery_bolt` proposal ([list](#outstanding-decisions)).

Evidence: [iphone16_2026-12-19.json](evidence/device/iphone16_2026-12-19.json). How it was measured:
[device harness](../../tools/device-harness/README.md).

## Issues

| Id | Class | Issue | Evidence | Fix |
|---|---|---|---|---|
| D1 | **Blocker, fixed** | A swell silenced every touch after it. `EffectHapticsEngine` gave each swell an intensity curve that ended at 8 %; Core Haptics applies a curve to the whole pattern, and the last value stays | Full-strength taps after such a swell measured 1–3 mg, the noise of a still phone, 8 of 8 times. Without the curve they measured 4–13 mg. `bomb_explosion`, `meteor_impact` and `rocket_launch` lose their main impact | *Implemented:* the curve is gone from `EffectHapticsEngine.swift`; the swell's own attack and decay shape it. No recipe changed. See [D1 before and after](#d1-before-and-after) |
| D2 | Required refinement, **partly fixed** | 13 recipes exceeded the 8 ms frame-work budget in at least one of four sweeps, `victory_burst` by most (15.9 ms) | Cause found, see [D2](#d2-frame-budget) | *Implemented* in `EffectMetalCompositor.swift`: 11 over in the sweep before; 7 over in both sweeps after, 2 more on the line. The rest is what the recipes draw and stays as it is for now: [trade-offs](#recipes-over-the-budget) |
| D3 | Resolved | `victory_burst` was late on the display twice in the sweep before the fix | Later sweeps: 0 late frames, 0 hitches, no drop in quality level | With D2 |
| D4 | Accepted limitation | Quiet touches cannot be seen by the accelerometer with the phone on a table; only a person can say whether they are felt | Movement near noise in `crying_rain`, `diamond_glory`, `love_support` | Judge in the review |
| D5 | Resolved | After a reinstall iOS refused to start the harness: "profile has not been explicitly trusted". The signature is valid | Launch error | Trusted on the phone; the harness starts again |
| D6 | Required refinement, **fixed** | Rings showed a column of bright or dark specks where their ends meet (`mind_blown`, `firework_burst`, `energy_shield`). Present since the P0 joint fix; found while proving D2 | Up to 21 rows of the centre line in one frame | *Implemented:* both sides of a joint now settle a tie the same way. Test: `RuntimeIntegrityPixelTests.ringSeam`, which fails without the fix |
| D7 | Required refinement, open | Draft `ai.battery_bolt`: its lightning does not reach the battery | [Bolt drafts](#bolt-drafts) | Proposed, not applied |
| D8 | Required refinement, **fixed** | Sound left the engine 20–50 ms late, by a different amount in each show. Shows gave the sound hardware 50 ms of notice; it needs about 100 | [Sound timing](#sound-timing) | *Implemented:* 120 ms of notice (`ExperienceSession.lead`). All 34 recipes on schedule. Shows begin 70 ms later |

## What was checked

| Area | Finding | Status |
|---|---|---|
| Build, signing, installation | Two independent Release builds, one from a clean copy of the working tree. Both installed and run. A later reinstall may need trust again (D5) | Done |
| All 34 recipes, final build | Each played with sound and touch: at least 60.1 fps on the 60 Hz display, 0 late frames, 0 hitches, full quality throughout, worst frame 10.9 ms | Pass |
| Heat and endurance, final build | 10 min nonstop with sound and touch, 146 shows of the nine heaviest recipes: thermal state nominal, 0 hitches, worst frame 12.8 ms, memory 100–111 MB, mean p95 8.3 ms in the first half and 8.1 ms in the second | Pass |
| Memory | Up to 147 MB in a full sweep (207 MB before D2) | Pass |
| Responsiveness | From request to show time 0 with sound and touch: 246 ms median, 275 ms at worst (179 ms median before D8) | Pass |
| Reproducibility | 8 frames of each recipe: identical in order and shuffled, and identical between the two builds, in 34 of 34 | Pass |
| Replay | Three plays each of five recipes: the same touches each time, similar strength | Pass |
| Haptics off, sound on | Mid-show, vibration drops to noise: clear in `firecracker_burst` and `tornado_chaos`; the other four tried have little touch left after the switch to compare | Pass, 2 recipes |
| Sound off, haptics on | Mid-show, vibration goes on as before, clear in the same two | Pass, 2 recipes |
| Haptic timing | Averaged over 78 taps and thuds in 33 recipes, movement starts 7 ms after the planned moment (90 % range 6–9 ms) | Pass |
| Sound timing, leaving the engine | 34 of 34 recipes within 0.1 ms of plan, no gaps | Pass |
| Sound timing, leaving the speaker | Test tones heard by the phone's own microphone 1.4 ms before their planned moment (median of 64, 5th to 95th percentile 1.3–1.5 ms early). See the [uncertainty](#sound-timing) | Pass, built-in speaker |
| Sound by ear | No answers recorded | Not verified |
| Identity, rhythm, comfort, strength, coherence without sound | Needs a person. 3 blind answers, 0 ratings | **Not done** |

Once during the first sweep the phone was moved (`hat_trick`, `disco_dancer`); their touch numbers are not used.

## Review so far

The answers are kept as they were given: [first answer](evidence/device/review/review_2026-12-19_1759.json),
[all three](evidence/device/review/review_2026-12-20.json). Until 2026-12-20 this page wrongly counted one.

- **Workflow:** works. The answers were saved on the phone and survived reinstalls.
- **Touch only:** three answers, none right. `lightning_strike` was taken for `crying_rain`, `laugh_explosion` for `disco_dancer` and
  `bomb_explosion` for `heart_explosion`. The first came before the D1 fix, which does not affect that recipe. Three are too few to conclude from.
- **Sound, touch and picture together:** no ratings, so no conclusion about quality.

## Sound timing

Two different things were measured. Neither changed a recipe or its sound.

### Leaving the engine (audio API), all 34 recipes

The harness taps each show's mixed sound as it leaves the engine and finds the shift that best matches the sound the recipe should
make, on the clock picture and touch use. Checked with a known signal: with enough notice it reads −0.1 to 0.0 ms, and with 30 ms
added it reads 29.9 ms, eight times each.

| | Before D8 | After | After, repeated |
|---|--:|--:|--:|
| Shift from plan, smallest / median / largest | 19.9 / 25.4 / 49.8 ms | 0.0 / 0.0 / 0.0 ms | 0.0 / 0.0 / 0.0 ms |
| Gaps in the sound | 0 | 0 | 0 |

The sound itself is unchanged: recipes and synthesiser are byte for byte those of the baseline, and all 34 synthesise the same samples
each time. The output matches them with a correlation of at least 0.89; it stays below 1 because the hardware resamples the sound, which
shifts bright noise most.

### Leaving the speaker, test tones

40 ms chirps, scheduled the way the engine schedules a show, were heard by the iPhone's own microphone. Each of 16 separate starts
mixed chirps on time, chirps played 30 ms late and silent slots at scattered times. Negative means early.

| Microphone mode | Tones | n | Median | p5 to p95 | p95 of error | Spread (sd) |
|---|---|--:|--:|--:|--:|--:|
| Default | On time | 64 | −1.35 ms | −1.48 to −1.31 | 1.48 ms | 0.05 ms |
| Default | 30 ms late | 32 | 28.66 ms | 28.50 to 28.69 | 1.50 ms | 0.06 ms |
| Measurement | On time | 64 | −1.74 ms | −1.79 to −1.64 | 1.79 ms | 0.05 ms |
| Measurement | 30 ms late | 32 | 28.26 ms | 28.20 to 28.34 | 1.80 ms | 0.05 ms |

The added 30 ms reads as 30.0 ms in both modes. All 192 tones were far louder to the microphone than any of the 64 silent slots.

**Uncertainty.**

- *Random:* small. The medians of single starts stay within 0.2 ms of each other.
- *Systematic:* larger, and it decides the accuracy. The microphone has its own delay. iOS reports 1.6 ms (default) and 0.6 ms
  (measurement), which is taken off but could not be checked separately. Without it the tones read 0.3 ms late in default mode. If the
  real delay is longer than reported, the sound is earlier than shown by the difference.
- *Cross-check:* the two modes report different speaker delays (15.4 and 9.7 ms), yet agree within 0.4 ms.

**What this does not show.** Recipes were not recorded; that they leave the speaker on time follows from both measurements together.
Shows play in the `ambient` audio mode, which cannot use a microphone; iOS reports the same speaker, rate and 15.4 ms delay there as in
the default test. Bluetooth and headphones were not tested.

**Privacy.** The test ran once, after Start was tapped and the microphone allowed on the phone. About 80 seconds were heard, in 16 short batches. The
audio stayed in memory and was erased after each batch. Only [timings](evidence/device/speaker_timing_2026-12-19.json) were kept.

An earlier try with the motion sensor gave no valid figure: at 20 % volume it could not tell tones from silence.

## D2 frame budget

The same phone, on the same day, ran commit `002fa58`, the one the last performance record was made with: `victory_burst` took
2.3 ms there and `lightning_strike` 3.0 ms. The cost came with later versions of the recipes and the renderer, not with the phone or
iOS. Leaving out one part of the frame at a time showed where it goes:

| Cause | Recipes | Done |
|---|---|---|
| Slanted beams, rays and shards were drawn in an upright box. In `victory_burst` those boxes covered 18 screens for shapes that fill about a tenth of one | `victory_burst`, `diamond_glory` | Boxes turn with the shape |
| Smoke over smoke: 7 to 15 screens' worth per frame | `bomb_explosion`, `fire_and_ice_fight`, `meteor_impact`, `mind_blown` | A shader of its own; the layers stay |
| Auras around large emoji, repeated for each afterimage | `lightning_strike`, `rocket_launch`, `royal_crown` | Not computed under the emoji or beyond the aura's reach |

| Recipe, p95 ms | `002fa58` | Before | After | After, 2nd sweep |
|---|--:|--:|--:|--:|
| `victory_burst` | 2.2 | 15.9 | 7.3 | 7.2 |
| `lightning_strike` | 3.0 | 13.9 | 11.0 | 9.7 |
| `fire_and_ice_fight` | 9.7 | 11.8 | 7.8 | 8.3 |
| `bomb_explosion` | 7.3 | 11.8 | 11.0 | 10.8 |
| `rocket_launch` | 4.7 | 10.2 | 8.8 | 8.3 |
| `meteor_impact` | 4.4 | 10.0 | 9.3 | 9.3 |
| `mind_blown` | 4.1 | 9.5 | 9.5 | 9.1 |
| `frost_explosion` | 2.5 | 9.0 | 8.4 | 8.7 |
| `firecracker_burst` | 7.5 | 8.5 | 7.8 | 7.4 |
| `tidal_wave` | 2.6 | 8.3 | 8.1 | 8.0 |
| `rage_burst` | 2.9 | 8.3 | 7.4 | 6.8 |
| `emoji_fight` | 2.7 | 7.8 | 8.0 | 7.1 |
| `inferno_burst` | 4.8 | 7.8 | 6.8 | 6.3 |
| `royal_crown` | 2.9 | 7.7 | 6.8 | 6.2 |
| `diamond_glory` | 2.7 | 5.9 | 3.2 | 3.3 |

Across 34 recipes and 8 frames each, 134 pixels changed by more than 2 of 255, mostly along line joints (D6). Values are from one sweep
per build; repeated sweeps of one build differed by up to about 1.8 ms. So `victory_burst`, `fire_and_ice_fight`, `lightning_strike`
and `diamond_glory` clearly improved; smaller differences, and recipes near 8 ms, may fall either way.

### Recipes over the budget

Left unchanged on purpose. The budget is 8 ms, half of a 60 Hz frame; the frame itself is 16.7 ms. None of these dropped a frame,
heated the phone or lost quality here. [Heavy moments](evidence/device/over_budget_heaviest.jpg), from the Mac renderer.

| Recipe | p95, two sweeps | What costs | What cutting it would lose |
|---|---|---|---|
| `bomb_explosion` | 11.0 / 10.8 | 250 smoke puffs, about 15 screens of overlap | The volume and slow roll of the mushroom cloud, which is the aftermath of the story |
| `lightning_strike` | 11.0 / 9.8 | Aura of the ⚡ and its three afterimages | The electric glow and the slam of the ⚡ |
| `mind_blown` | 9.5 / 9.1 | 80 nebula puffs, about 7 screens | The cosmic plume, the recipe's main image |
| `meteor_impact` | 9.3 / 9.4 | 155 dust puffs, about 8 screens | The wall of dust along the horizon |
| `rocket_launch` | 8.8 / 8.3 | Aura of the 🚀 and its four afterimages | Engine glow and the sense of speed |
| `frost_explosion` | 8.4 / 8.7 | Frost at the edges, about 450 shards | How dense the frost and the shatter look |
| `tidal_wave` | 8.1 / 8.0 | Water body and foam | Depth of the wave |
| `emoji_fight` | 8.1 / 7.1 | Dust, auras and afterimages | Little; on the line already |
| `fire_and_ice_fight` | 7.8 / 8.3 | 140 steam puffs, about 10 screens | Little; on the line already |

Costs come from leaving parts out of one heavy frame. The losses are a reading of the recipes, not a viewer's judgement.

- **Ship as they are (recommended on this evidence):** the intended look stays, and the worst frame leaves about 4 ms spare on iPhone 16. The
  risk is slower phones, which were not tested; there the quality governor steps down by itself.
- **Make lighter versions:** more room for slower phones and battery, at the cost of the losses above. Each would need before and
  after frames and your approval.

## Bolt drafts

`bolt` layers draw since P0, so these three look different from when they were scored.
[Frames](evidence/device/drafts/bolt_drafts.jpg), from the Mac renderer. All stay drafts.

| Draft | What the bolt does | Assessment |
|---|---|---|
| `ai.battery_bolt` | Two thick bolts start on top of the ⚡ and end halfway to the 🪫 | **Needs a change.** The story is an arc into the battery, and it never arrives. [Proposal](evidence/device/drafts/battery_bolt_proposal.jpg): both bolts at `[0.5, 0.455]`, size 300. It passes the gates (creative mean 4.71) and is not applied; the draft is unchanged and the [proposed recipe](evidence/device/drafts/battery_bolt_proposal.v5.json) is kept apart from the drafts |
| `ai.stomping_tantrum` | A thin vertical crack under the face at the last stomp | Reads as a crack and fits the story, but is small. No change needed; decide by eye |
| `ai.storms_off` | Two short flashes under the cloud | Fits. No change needed; decide by eye |

## D1 before and after

Movement at the strongest touch that follows a swell, in mg. A still phone measures about 2.

| Recipe | Before | After |
|---|--:|--:|
| `bomb_explosion` | 2.0 | 8.7 |
| `disco_dancer` | phone was moved | 14.5 |
| `gratitude_burst` | 1.9 | 4.1 |
| `inferno_burst` | 1.7 | 14.1 |
| `meteor_impact` | 1.9 | 13.5 |
| `mind_blown` | 2.2 | 10.1 |
| `rage_burst` | 1.6 | 14.9 |
| `rocket_launch` | 1.7 | 13.5 |
| `tidal_wave` | 1.6 | 9.2 |
| `victory_burst` | 1.8 | 10.3 |
| `wilting_rose` | 1.6 | 2.7 |

`wilting_rose` is written softly (0.40 at most) and stays near what the sensor can see. A swell itself now rises and falls only by
its own envelope, and moved the phone as much or more than before; whether it still feels like a swell is for the review.

No automated test guards this: Core Haptics plays only on a phone, and the plan was right all along. The engine no longer makes
curves, and the harness's `swell` and `sweep` suites repeat the measurement.

## Per recipe

Touch is from the first run; for recipes marked "fixed after swell" see the table above.

Frame work is the p95 before the D2 fix and the higher of two sweeps after it, in ms. Sound leaves the engine on time in all 34. Touch is the strongest movement and the median delay (number
of touches the sensor could time). "Measured" covers measurements only. No recipe is accepted without a person's review.

| Recipe | Before | After | Touch | Swell | Measured | Status |
|---|---|---|---|---|---|---|
| `bomb_explosion` | 11.8 | 11.0 over | 6.4 mg, none on time | fixed after swell | Over budget (D2) | Pending review |
| `celebration_burst` | 3.0 | 2.7 | 11.4 mg, 27 ms (2) | no swell | Pass | Pending review |
| `crying_rain` | 3.1 | 2.3 | 2.8 mg, none on time | no swell | Pass, touch open (D4) | Pending review |
| `diamond_glory` | 5.9 | 3.3 | 3.4 mg, none on time | no swell | Pass, touch open (D4) | Pending review |
| `disco_dancer` | 3.9 | 3.3 | not measured (phone was moved) | fixed after swell | Pass | Pending review |
| `emoji_fight` | 7.8 | 8.0 over | 6.7 mg, 19 ms (4) | no swell | Over budget (D2) | Pending review |
| `energy_shield` | 5.1 | 4.4 | 7.0 mg, 16 ms (2) | no swell | Pass | Pending review |
| `fire_and_ice_fight` | 11.8 | 8.3 over | 8.4 mg, none on time | no swell | Over budget (D2) | Pending review |
| `firecracker_burst` | 8.5 | 7.8 | 9.1 mg, 20 ms (7) | no swell | Pass | Pending review |
| `firework_burst` | 2.5 | 3.3 | 9.7 mg, 20 ms (3) | no swell | Pass | Pending review |
| `frost_explosion` | 9.0 | 8.7 over | 9.4 mg, 14 ms (3) | no swell | Over budget (D2) | Pending review |
| `gratitude_burst` | 5.0 | 3.3 | 2.5 mg, none on time | fixed after swell | Pass | Pending review |
| `hat_trick` | 5.6 | 5.6 | not measured (phone was moved) | no swell | Pass | Pending review |
| `heart_explosion` | 5.0 | 4.5 | 15.4 mg, 28 ms (3) | no swell | Pass | Pending review |
| `heartbreak` | 3.3 | 3.4 | 16.6 mg, 21 ms (4) | no swell | Pass | Pending review |
| `inferno_burst` | 7.8 | 6.8 | 2.5 mg, none on time | fixed after swell | Pass | Pending review |
| `kiss_burst` | 4.3 | 4.1 | 11.8 mg, 24 ms (1) | no swell | Pass | Pending review |
| `laugh_explosion` | 3.4 | 3.1 | 7.5 mg, 16 ms (1) | no swell | Pass | Pending review |
| `lightning_strike` | 13.9 | 11.0 over | 28.3 mg, 14 ms (3) | no swell | Over budget (D2) | Pending review |
| `love_support` | 3.7 | 3.5 | 3.0 mg, none on time | swell comes last | Pass, touch open (D4) | Pending review |
| `meteor_impact` | 10.0 | 9.3 over | 8.0 mg, none on time | fixed after swell | Over budget (D2) | Pending review |
| `mind_blown` | 9.5 | 9.5 over | 2.5 mg, none on time | fixed after swell | Over budget (D2) | Pending review |
| `money_rain` | 4.4 | 3.6 | 8.6 mg, 18 ms (3) | no swell | Pass | Pending review |
| `rage_burst` | 8.3 | 7.4 | 7.6 mg, none on time | fixed after swell | Pass | Pending review |
| `red_envelope_rain` | 5.7 | 4.7 | 6.5 mg, 18 ms (1) | no swell | Pass | Pending review |
| `rocket_launch` | 10.2 | 8.8 over | 3.0 mg, none on time | fixed after swell | Over budget (D2) | Pending review |
| `rose_gift` | 2.4 | 2.8 | 7.1 mg, 29 ms (1) | no swell | Pass | Pending review |
| `royal_crown` | 7.7 | 6.8 | 6.8 mg, 13 ms (1) | no swell | Pass | Pending review |
| `surprise_party` | 2.5 | 2.4 | 9.2 mg, 19 ms (1) | no swell | Pass | Pending review |
| `tidal_wave` | 8.3 | 8.1 over | 2.9 mg, none on time | fixed after swell | Over budget (D2) | Pending review |
| `tornado_chaos` | 3.1 | 3.0 | 12.0 mg, 23 ms (2) | no swell | Pass | Pending review |
| `victory_burst` | 15.9 | 7.3 | 5.4 mg, none on time | fixed after swell | Pass | Pending review |
| `warm_hug` | 4.7 | 4.1 | 6.5 mg, 45 ms (1) | swell comes last | Pass | Pending review |
| `wilting_rose` | 6.3 | 6.1 | 2.8 mg, none on time | fixed after swell | Pass | Pending review |

## Outstanding decisions

| | Decision or action | Who | Blocks release |
|---|---|---|---|
| 1 | Finish the review on the phone at normal volume: hand button in the harness, ten blind questions, then one card per recipe | You | **Yes** |
| 2 | Recipes over the budget: ship as they are, or ask for lighter proposals | You | Yes, as a decision |
| 3 | `ai.battery_bolt`: take the proposal or not | You | No, it is a draft |
| 4 | Try a slower supported phone | Open | Recommended before release |

Recipes marked "adjust" in the review get a proposal with before and after, reviewed separately.

No library recipe was changed for this acceptance. [ADR-0033](../decisions/ADR-0033-expressive-capability-catalog.md) was reviewed separately on 2026-12-20.
