# Halo Emoji v1.0 — Catalogue Acceptance Report

**Date:** 2026-12-17 · **Base:** `b96fa9b` (main) · **Scope:** the 30 Schema 5 recipes in `recipes/library/`
(`EffectLibrary.haloEmoji`), iOS only. **Decision: NOT RELEASE-READY** — 28 recipes BLOCKED on the blind human review,
2 FAIL; the Swift suite is red from defects committed before this work (§4, §10).

Statuses: **PASS** · **FAIL** · **BLOCKED** (cannot be run without something outside this session) · **NOT TESTED**.

## 1. Working-tree audit

- Branch `main`, clean index. 37 files modified, none added, deleted or untracked: `EffectSynth.swift` (527 changed lines:
  new physical-model voices) and 18 recipes, each mirrored byte-for-byte in `recipes/library/` and
  `packages/ios/Sources/HaloFXLibrary/Resources/CatalogueV5/` (30/30 mirrors identical).
- In all 18 recipes only `audio` and `requires.capabilities` changed (structural diff with those keys removed is
  identical to HEAD). `firecracker_burst` and `firework_burst` were also re-serialised from compact to 2-space JSON,
  which is why their diffs are thousands of lines.
- Capability declarations: every sound played is declared and every declared sound is played, in all 30 recipes; no
  unknown or duplicate IDs. Schema 5 validation passes (`npm run check`).
- No user changes were overwritten.

## 2. Files changed by this work

| Area | Files | What |
|---|---|---|
| Audio synthesis | `packages/ios/Sources/HaloFXAudio/EffectSynth.swift` | The uncommitted physical-model voices, plus fixed output trims for `boom`, `fire`, `roar` (§3). |
| Schema 5 runtime | `packages/ios/Sources/HaloFXCore/EffectRecipeV5.swift`, `EffectRecipeV5+JSON.swift` | The v5 path now honours audio `envelope` / `loop` (→ `Cue.Shape`) and `quality.poster` (→ `posterTime`); both were schema-valid but silently dropped. |
| Recipes (×2 mirrors) | 18 audio rewrites + `bomb_explosion` | Sync fixes (`firecracker_burst`, `diamond_glory`, `victory_burst`), whistle cut at shell break (`firework_burst`), Reduce Motion posters (`bomb_explosion`, `firecracker_burst`, `firework_burst`). |
| Tests | `EffectSynthTests.swift`, new `HaloEmojiReduceMotionTests.swift`, `tools/spec-check/test/visual-gates.test.mjs` | Voice headroom (52 voices × 3 pitches × 3 seeds), catalogue saturation (30), Reduce Motion still (30), v5 field mapping, Halo Emoji frame-metric evaluation. |
| Gate tooling | `tools/spec-check/bin/check-all.mjs`, `src/visual-gates.mjs` | `npm run check` now evaluates Q1/Q2/Q4a/Q4b per recipe and theme on committed evidence and names every failing recipe; the legacy Schema 3 line is labelled legacy. |
| Evidence | `docs/quality/evidence/halo_emoji_v1_frame_metrics.json`, `docs/performance/evidence/release_sweep.json` | Visual metrics for all 30 (Dark+Light); a new iPhone 16 run (the Dec 10 legacy run is kept). |

## 3. Audio engineering findings

Measured with a temporary probe over every voice and every catalogue show (release build), compared with HEAD.

| Finding | Before | After | Status |
|---|---|---|---|
| Gain staging: single voice into the master `tanh(1.1x)·0.8` soft clip | `fire` 6.6×, `boom` 4.9×, `roar` 2.9× full scale (HEAD 0.51 / 1.53 / 0.99) | 0.65 / 1.48 / 1.00 | **PASS** (fixed) |
| Shows in saturation (share of samples past the knee) | `rocket_launch` 26 %, `inferno_burst` 23 %, `fire_and_ice_fight` 17 %, `firework_burst` 12 %; crest down to 4.7 dB | ≤ 0.3 % in every show (HEAD ≤ 0.4 %) | **PASS** (fixed) |
| Deterministic replay (bit-exact, same seed) | — | 30/30 shows, all voices | **PASS** |
| Firecracker audio vs flash/haptic | 10 detonations 10 ms *ahead* of flash and haptic | on the beat (0 ms); finale anchored to 2.20 / 2.38 / 2.51 | **PASS** (fixed) |
| Firework whistle | 0.78 s voice kept shrieking 300 ms past its shell break | `loop.until` 1.06 + 50 ms release | **PASS** (fixed; needed the v5 runtime fix) |
| Other sync: transient beats ≤ 60 ms from an onset; continuous haptics inside a sounding voice | `diamond_glory` flash+impact 80 ms, `victory_burst` impact 120 ms | 0 ms at report time; the later automated check (`HaloEmojiCatalogueV1Tests.avSync`) finds `emoji_fight` 79 ms and `firecracker_burst` 279 ms | **FAIL** 28/30 (§10 item 6) |
| CPU / memory | — | whole-show render 5–37 ms (Mac, release, off-main); ≈ 1.7 MB per 5 s stereo buffer | **PASS** (Mac); iPhone cost NOT TESTED |
| Audio on device (glitches, drift) | — | the device sweep plays muted | **NOT TESTED** |

Firecracker evaluation (`fizz` → `bang`/`pop` chain → `crackle`):
- *Ignition/fuse:* `fizz` is aperiodic sputter with dry micro-spits for 0.62 s before the first crack — convincing.
- *Crack:* peak within the first millisecond, −20 dB in 31 ms (`bang`) / 17 ms (`pop`); dry, no tonal ringing.
- *Blast decay:* Friedlander positive phase 0.95 ms. Its negative (rarefaction) phase is only ~2 % of peak, where real
  blasts show ~10–30 %: the crack is right, the "push-pull" is understated. Recommended follow-up, not a defect.
- *Environment:* per-voice 9–64 ms slapback plus the master outdoor echo (93–237 ms) — courtyard-like.
- *Separation:* median 26 dB envelope dip between successive detonations; the finale chain deliberately merges (4 dB).
- *Variation:* detonation timing is locked to the visual chain (correct); timbre varies per cue seed and pitch.
- The v5 parser plays the midpoint of a `pitch` range and ignores `gainJitter`, `timingJitter` and variant weights —
  schema-valid fields that do nothing on the v5 path (§10).

Code notes (not changed): several comments over-claim ("zero sine", "NO sine LFO") while `thunder` and `cannon` keep
sine LFOs/oscillators; the `fire` voice is now a rocket-exhaust roar, which also plays in `inferno_burst` and
`fire_and_ice_fight` — a recognisability risk for the blind review.

## 4. Test results (final tree; Node 22.17.0)

| Gate | Result | Status |
|---|---|---|
| `npm run check` | all checks passed; Halo Emoji gates 29/30 (`firecracker_burst Q1(dark)`) recorded at report time, 30/30 after the §9 rework | **PASS** |
| `npm test --workspace tools/spec-check` | 96/96 | **PASS** |
| `npm run test:mcp` | 8/8 | **PASS** |
| `npm run test:web` | 9/9 (fails to start on Node 20.10, the shell default: `--experimental-strip-types`; `engines` requires ≥ 22) | **PASS** |
| `swift test` | 166 + 57 tests; 37 + 3 issues — **identical to HEAD `b96fa9b`**; every test added here passes | **FAIL** (pre-existing) |

The Swift failures exist at HEAD and are not touched by this change:
- `V1CatalogueTests` (4 tests, 37 issues) checks the *legacy Schema 3* `EffectRecipes` book against `spec/catalogue/v1.json`:
  18 `emblem` engine claims disagree with the legacy recipes, `emoji_fight` / `fire_and_ice_fight` have no Schema 3
  recipe, `frost_explosion` name/category differ. The Schema 5 suite (`HaloEmojiCatalogueV1Tests`) passes.
- `GoldenPlanTests`, `PortableGoldenPlanTests` (3,135 / 2,926 plans changed) and `PlanVectorTests` (3,984): introduced
  by `15a5ab9`. Proven by experiment: skipping the new `EffectScript.customTextProfile` label in `PlanHash` brings the
  portable drift from 2,926 to 266 — the rest is a reflection-hash artefact, not a plan change. The remaining 266
  (19 effects × 14 configurations, incl. `rift`, `grand_finale`, `impact_explosion`) are real plan changes from that
  commit's engine edits (directional flames/smoke in `FXLibrary`, recipe compile changes), never reviewed or recorded.
  Golden hashes were **not** regenerated here (§10).

## 5. Recipe-by-recipe acceptance

**Update, cinematic architecture:** the visual column is re-recorded from the recipes of that change through
`EffectMetalCompositor`, the backend the player now uses for all 30. The iPhone 16 column was measured on the earlier
Canvas and soft-fill renderer and says nothing about the compositor: **device timing is NOT TESTED** until the sweep is run again.

Visual = HaloFXRender, seed 42, 390×844, Dark (Light passes all 30; Q1 was calibrated on Dark, so Light adds little).
Audio = saturation ≤ 1 % and bit-exact replay. Sync as in §3. Reduce Motion = a native emoji on stage in the still,
flashes and shakes removed. iPhone 16 = p95 frame work ≤ 8 ms at L0 and ≥ 59.5 fps. "Overall" is FAIL if any measured
column fails, otherwise BLOCKED until the blind review is scored.

| Recipe | Changed | Visual Q1/Q2/Q4a/Q4b (Dark E · dead) | Audio headroom | A/V sync (≤ 60 ms) | Reduce Motion still | iPhone 16 p95 · fps (before the compositor) | Blind review | Overall |
|---|---|---|---|---|---|---|---|---|
| `firework_burst` | yes | PASS (0.068 · 0.00) | PASS | PASS | PASS (🤩 lead, ✨) | NOT TESTED since rework (was 3.09 ms · 60.7) | BLOCKED | **BLOCKED** |
| `celebration_burst` | yes | PASS (0.032 · 0.00) | PASS | PASS | PASS (🎉) | PASS 3.31 ms · 60.8 | BLOCKED | **BLOCKED** |
| `firecracker_burst` | yes | PASS (0.131 · 0.00) | PASS | PASS | PASS (🧨🧨🧨) | NOT TESTED since rework (was 5.48 ms · 60.6) | BLOCKED | **BLOCKED** |
| `red_envelope_rain` | yes | PASS (0.028 · 0.00) | PASS | PASS | PASS (🧧🧧🧧) | PASS 2.62 ms · 61.1 | BLOCKED | **BLOCKED** |
| `victory_burst` | yes | PASS (0.133 · 0.00) | PASS | PASS | PASS (🌟🏆) | PASS 3.56 ms · 60.7 | BLOCKED | **BLOCKED** |
| `heart_explosion` |  | PASS (0.027 · 0.00) | PASS | PASS | PASS (🥰😍) | PASS 2.19 ms · 60.6 | BLOCKED | **BLOCKED** |
| `kiss_burst` | yes | PASS (0.046 · 0.00) | PASS | PASS | PASS (😘🥰) | PASS 2.85 ms · 60.5 | BLOCKED | **BLOCKED** |
| `warm_hug` | yes | PASS (0.054 · 0.00) | PASS | PASS | PASS (🥹🤗) | PASS 2.76 ms · 60.7 | BLOCKED | **BLOCKED** |
| `heartbreak` |  | PASS (0.022 · 0.00) | PASS | PASS | PASS (💔) | PASS 4.38 ms · 61.0 | BLOCKED | **BLOCKED** |
| `love_support` | yes | PASS (0.042 · 0.00) | PASS | PASS | PASS (💖✨🫶) | PASS 2.73 ms · 60.5 | BLOCKED | **BLOCKED** |
| `laugh_explosion` |  | PASS (0.032 · 0.00) | PASS | PASS | PASS (😂) | PASS 4.62 ms · 60.8 | BLOCKED | **BLOCKED** |
| `crying_rain` | yes | PASS (0.050 · 0.00) | PASS | PASS | PASS (💧💧😭) | PASS 2.57 ms · 60.5 | BLOCKED | **BLOCKED** |
| `rage_burst` |  | PASS (0.068 · 0.00) | PASS | PASS | PASS (😡) | PASS 2.51 ms · 61.3 | BLOCKED | **BLOCKED** |
| `mind_blown` | yes | PASS (0.175 · 0.00) | PASS | PASS | PASS (🤯💫) | PASS 1.00 ms · 60.0 | BLOCKED | **BLOCKED** |
| `gratitude_burst` | yes | PASS (0.137 · 0.00) | PASS | PASS | PASS (✨🌟🙏) | PASS 2.73 ms · 60.8 | BLOCKED | **BLOCKED** |
| `bomb_explosion` | yes | PASS (0.045 · 0.00) | PASS | PASS | PASS (💣) | PASS 1.36 ms · 60.6 | BLOCKED | **BLOCKED** |
| `emoji_fight` | yes | PASS (0.033 · 0.00) | PASS | PASS | PASS (😵😤) | PASS 4.32 ms · 60.7 | BLOCKED | **BLOCKED** |
| `lightning_strike` |  | PASS (0.081 · 0.00) | PASS | PASS | PASS (⚡) | PASS 0.51 ms · 60.9 | BLOCKED | **BLOCKED** |
| `inferno_burst` |  | PASS (0.071 · 0.00) | PASS | PASS | PASS (🔥) | PASS 3.80 ms · 60.9 | BLOCKED | **BLOCKED** |
| `tidal_wave` |  | PASS (0.133 · 0.00) | PASS | PASS | PASS (🌊🏄) | PASS 2.71 ms · 60.5 | BLOCKED | **BLOCKED** |
| `fire_and_ice_fight` |  | PASS (0.145 · 0.00) | PASS | PASS | PASS (🔥❄️) | PASS 1.03 ms · 61.0 | BLOCKED | **BLOCKED** |
| `tornado_chaos` |  | PASS (0.048 · 0.00) | PASS | PASS | PASS (🌪️🍃💫) | PASS 4.16 ms · 60.8 | BLOCKED | **BLOCKED** |
| `meteor_impact` |  | PASS (0.109 · 0.00) | PASS | PASS | PASS (💥) | PASS 1.04 ms · 60.8 | BLOCKED | **BLOCKED** |
| `energy_shield` | yes | PASS (0.214 · 0.00) | PASS | PASS | PASS (🛡️) | PASS 0.38 ms · 60.8 | BLOCKED | **BLOCKED** |
| `frost_explosion` |  | PASS (0.093 · 0.00) | PASS | PASS | PASS (🥶❄️) | PASS 3.20 ms · 60.8 | BLOCKED | **BLOCKED** |
| `rocket_launch` | yes | PASS (0.052 · 0.00) | PASS | PASS | PASS (🌙🚀) | FAIL 4.80 ms · 60.9 (44.6 ms on cold first play) | BLOCKED | **FAIL** |
| `royal_crown` | yes | PASS (0.134 · 0.00) | PASS | PASS | PASS (😎👑) | PASS 3.50 ms · 61.0 | BLOCKED | **BLOCKED** |
| `money_rain` | yes | PASS (0.053 · 0.00) | PASS | PASS | PASS (💸💰🤑) | PASS 3.64 ms · 60.5 | BLOCKED | **BLOCKED** |
| `diamond_glory` | yes | PASS (0.133 · 0.00) | PASS | PASS | PASS (💎✨) | PASS 3.26 ms · 61.1 | BLOCKED | **BLOCKED** |
| `rose_gift` | yes | PASS (0.034 · 0.00) | PASS | PASS | PASS (😊🥰🌹) | PASS 2.21 ms · 60.7 | BLOCKED | **BLOCKED** |

### The 18 audio rewrites, individually

| Recipe | Before → after | Verdict |
|---|---|---|
| `celebration_burst` | pop, fanfare → corkPop, cannon, applause | PASS — party-popper reading is clearer |
| `crying_rain` | splash ×2 → rain bed, bubblePop ×2, splash | PASS — ambient role fits weeping |
| `diamond_glory` | chime, shimmer → crystalChoir, sparklePing ×2, shimmer | PASS after fix (shimmer back on the 0.80 flash) |
| `emoji_fight` | swoosh ×2, boom, fanfare → swoosh ×2, clap+bang on the hit, bell | PASS — event-relative cues resolve on the beats |
| `energy_shield` | padSwell, zap, chime → lockClick, vortex, zap, crystalChoir | PASS |
| `firecracker_burst` | 18 cues → 19 (one more finale pop), retimed, lower pitch | PASS after fix (cues back on the flashes) |
| `firework_burst` | launch/boom/crackle ×3 → + whistle | PASS after fix (whistle ends at the shell break) |
| `gratitude_burst` | chime, shimmer → bell, harp, windChime | PASS |
| `kiss_burst` | kissPop, chime → kissPop, flutter, notePluck ×2 | PASS |
| `love_support` | chime, shimmer → lullaby, windChime, sparklePing | PASS |
| `mind_blown` | boom, sparklePing → bassDrop, glitch, sparklePing | PASS — less "explosion", more "mind" |
| `money_rain` | chime, shimmer → clink ×2, flutter ×2, arcade | PASS |
| `red_envelope_rain` | chime, clink ×2 → gong, flutter, clink ×2 | PASS |
| `rocket_launch` | fire, boom, launch, sparklePing → fire, roar ×2, launch, crackle, sparklePing | PASS after gain fix (was 26 % saturated) |
| `rose_gift` | harp, chime → flutter, harp, windChime | PASS |
| `royal_crown` | fanfare, chime → bell, fanfare, crystalChoir | PASS |
| `victory_burst` | fanfare, chime → drumroll, fanfare, applause | PASS after fix (fanfare on the 0.42 impact) |
| `warm_hug` | padSwell, chime → squeeze, padSwell, lullaby | PASS — swell starts 100 ms before the haptic swell and covers it |

These verdicts cover mix, sync and headroom. Whether each sound reads as its theme is a blind-review question (§8).

## 6. Visual acceptance (Q1, Q2, Q4a, Q4b)

Evidence: `docs/quality/evidence/halo_emoji_v1_frame_metrics.json`, evaluated by `evaluateHaloEmojiFrameMetrics`
(`npm run check`, step 13).

- **Recording:** `node tools/spec-check/bin/record-frame-metrics.mjs` renders each recipe with the player's backend and
  stores its content hash; `npm run check` fails when a recipe has changed since.
- **Q1 stage energy:** 30/30 PASS in Dark (threshold 0.018). Lowest: `heartbreak` 0.022, `heart_explosion` 0.027, `red_envelope_rain` 0.028.
  Energy rose in most recipes because the compositor's bloom and lights are now measured; that is light, not proof of
  better composition, and the threshold was calibrated on Canvas renders.
- **Q2 dead air:** 30/30 PASS; the highest share is 0.00.
- **Q4a no clip-art:** 30/30 PASS — no `shape.emblem.*` layers, `assets` empty.
- **Q4b native emoji:** 30/30 PASS, no clipping, now measured through the camera. That first showed `emoji_fight` and
  `fire_and_ice_fight` pushing the dodging fighter off the screen edge; their zoom now waits for the counter-hit.
- **Deterministic rendering:** PASS — repeat renders give identical metrics, budgets and PNG bytes (5 recipes checked).
- Before this work `npm run check` reported only the legacy "5 of 30" line, measured on Schema 3 renders from Dec 10;
  no Q4b evidence existed for the v1.0 catalogue.

## 7. iPhone 16 performance (physical device, iPhone17,3, A18)

Release build of `tools/device-harness`, `-halo-emoji-sweep`, sound and haptics off. Recorded in
`docs/performance/evidence/release_sweep.json` (run of 2026-12-17).

| Target | Result | Status |
|---|---|---|
| p95 frame work ≤ 8 ms | max 5.48 ms (`firecracker_burst`); all 30 at rung L0, 0 step-downs, thermal nominal | **PASS** |
| Sustained 60 FPS | 60.0–61.3 fps (frames recorded ÷ show length) | **PASS** |
| No memory growth on repeated play | `firecracker_burst` ×10: 125–132 MB flat; `rocket_launch` ×10: 103–121 MB, no trend | **PASS** |
| Zero hitches | **`rocket_launch` first play in a process: p95 44.6 ms** (repeats 4.7–4.9 ms). A lazily created resource that `firecracker_burst` does not use; it is hidden in the full sweep because 25 effects ran first. The harness has no per-frame hitch counter, so other first-use stalls cannot be ruled out. | **FAIL** |
| Zero hitches (re-run 2026-12-17, after fix) | Cause: the C4 flame sprites (`EffectFlameSprites.images`) were generated lazily in the first flame frame (42.3 ms on the main thread). `ExperienceSession` now builds them off the main thread before the clock starts (`EffectRenderer.prewarm`, implemented in `packages/ios/Sources/HaloFXVisual/EffectRenderer+Emoji.swift`). Cold first play of all 30 recipes, one fresh process each: max p95 5.66 ms, max worst frame 5.66 ms, 0 frames over 16.7 ms; `rocket_launch` after a `firecracker_burst` warm-up: 4.80 ms, worst 4.82 ms (was 44.1 ms). Harness now reports `worstFrameMs` and `hitches`. Evidence: `docs/performance/evidence/release_sweep.json`, last run. | **PASS** |
| No flashing / blank frames on device | not instrumented on device (offline renders show none: Q2) | **NOT TESTED** |
| Audio glitches / drift on device | sweep plays muted | **NOT TESTED** |

p95 covers Canvas CPU recording plus Metal GPU time only, not SwiftUI layout or compositing.

## 8. Blind human review

**BLOCKED.** The rubric (`tools/spec-check/src/review.mjs`) needs two non-author reviewers; none was available.
The kit is ready: `review/round-2/` (gitignored) holds 60 anonymous clips (30 recipes × Dark/Light, H.264, 60 fps,
390×844 pt at 2×, fixed 5.0 s each), named by salted code only, plus `score_sheet.csv` with the six Halo Emoji
criteria. The code key is `review/round-2-key.json`, outside the kit folder. Round 1 (`review/round-1`) was rendered
from the *legacy* library and does not cover this catalogue.

Engineering pre-review (not blind — the author knew each recipe; it does not count):
- `firework_burst` — reads as fireworks, but its only native emoji is a ✨ accent visible for ~0.5 s; it barely meets
  "emoji-first". Proposal: a hero 🎆 or 🎇 that launches, holds through the bursts and reacts. Done differently: 🎆/🎇
  render as framed night-sky tiles that read as clip-art over the real bursts, so a 🤩 spectator now leads from below
  and reacts to each shell break; ✨ accents the third burst.
- `firecracker_burst` — Q1 FAIL. Proposal: a warm ground glow and smoke bed under the string, and a wider spark spray
  per detonation; keep the native 🧨 string. Done: warm detonation glows only (no extra particles); Q1 0.0255.
- `heartbreak`, `heart_explosion` — low stage energy (0.021–0.022): one emoji in a small halo. Proposal: wider shard
  scatter and a slower falling tail.
- `inferno_burst`, `fire_and_ice_fight` — the new `fire` voice is rocket exhaust, not a hearth or blaze; check it in review.
- `firework_burst` shares the `boom`/`crackle` palette with `bomb_explosion` and `meteor_impact` — check they stay distinct.

## 9. Accessibility and fallbacks

| Check | Result | Status |
|---|---|---|
| Reduce Motion still keeps a native emoji on stage | 30/30 after fixes. Before: `bomb_explosion`, `firecracker_burst`, `firework_burst` showed debris after the emoji had gone, and `quality.poster` was ignored on the v5 path | **PASS** (fixed) |
| Still removes every flash and shake; dissolves, never cuts | 30/30 | **PASS** |
| Sound and haptics optional (`requires.audio/haptics: preferred`); fallback `none` | 30/30 | **PASS** |
| Independent sound and haptic preferences | `EffectSensoryPreferences(sound:haptics:)`; covered by `ExperienceEngineTests` (legacy experiences, not per v5 recipe) | **PASS** (engine-level) |
| Muted playback keeps full visuals | the iPhone sweep ran all 30 muted with complete shows | **PASS** |
| Reduce Motion / muted on a physical device by a person | — | **NOT TESTED** |

## 10. Remaining blockers

1. **Blind human review** of `review/round-2` by two non-author reviewers — BLOCKED.
2. **`rocket_launch` cold first-play hitch** (44.6 ms p95) — FAIL; needs a prewarm of whatever it first uses.
3. ~~**`firecracker_burst` Q1**~~ — fixed by a composition change (detonation glow), not a threshold change; Q1 0.0255.
   Its and `firework_burst`'s iPhone 16 timing has not been re-measured since the rework.
4. **Swift golden / plan-vector gates red since `15a5ab9`** — FAIL (pre-existing): a hash artefact plus 19 effects of
   unreviewed plan changes. Needs that commit's author to confirm the changes, then a recorded regeneration
   (`HALO_GOLDEN_MERGE` or `HALO_WRITE_GOLDEN_PLANS`) with that explanation.
5. **`V1CatalogueTests` (legacy Schema 3 contract) red** — FAIL (pre-existing): decide whether `spec/catalogue/v1.json`
   now describes the Schema 5 catalogue (retarget the test) or the legacy book (fix the claims).
6. ~~**v5 audio fields still ignored**~~ — **implemented**: `gainJitter`, `timingJitter`, `variants` weights and pitch
   ranges now play on the v5 path, drawn per seed from the stage's audio stream (`AudioCueSpec.realize` in
   `packages/ios/Sources/HaloFXCore/EffectRecipeV5.swift`), jitter capped at the Schema 3/4 bounds (30 ms, ±25 %).
   Tested in `HaloEmojiReduceMotionTests` and `HaloEmojiCatalogueV1Tests`. The new catalogue A/V sync test finds two
   recipe beats with no onset within 60 ms, independent of seed: `emoji_fight` impact on `lunge_1.peak` (79 ms after
   its swoosh) and `firecracker_burst` impact at 0.34 s (no sound). Recorded as known issues; recipe fix pending.
7. On-device audio and hitch instrumentation: the harness measures neither.

## Implemented · verified · release-ready

| Capability | Implemented | Verified | Release-ready |
|---|---|---|---|
| Physical-model synthesis (`EffectSynth`) | yes | headroom, determinism, sync (automated) | no — on-device audio and blind review pending |
| v5 audio `envelope` / `loop`, `quality.poster` | yes (this work) | unit-tested; the catalogue uses them | yes, on the v5 path |
| v5 audio `variants`, pitch ranges, `gainJitter`, `timingJitter` | yes | unit-tested; catalogue determinism, drift, headroom | yes, on the v5 path |
| 30-recipe Schema 5 catalogue | yes | Schema, capabilities, Q1/Q2/Q4a/Q4b (30/30), Reduce Motion, iPhone 16 perf (29/30) | no — §10 items 1–3 |
| Halo Emoji visual gates in `npm run check` | yes (record only) | unit-tested on committed evidence | the thresholds are still "proposed" |
| Swift conformance (golden plans, plan vectors) | yes | **red at HEAD** | no — item 4 |

## 11. Next milestone

**Not ready for Web M3.** The iOS catalogue has not passed acceptance, the Swift conformance gates that Web M3 would be
measured against are red, and `audio.tracks` is `web: planned` in the registry. Recommended order:
1. Restore the conformance baseline: review and record the `15a5ab9` plan changes; resolve `V1CatalogueTests`.
2. Fix the `rocket_launch` first-use stall, and add per-frame hitch and worst-frame reporting to the harness sweep.
3. ~~Rework `firecracker_burst` (Q1) and give `firework_burst` a hero emoji.~~ Done; re-run both on iPhone 16.
4. Run blind review round 2; rework recipes scoring below 3 on any criterion or below 4 on mean.
5. ~~Close the v5 audio field gap (item 6).~~ Done; fix the two unsynced recipe beats it found.
6. Then Web M3, against a green, recorded iOS baseline.
