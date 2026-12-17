# Halo Emoji v1.0 — Catalogue Acceptance Report

**Date:** 2026-12-17 · **Base:** `b96fa9b` (main); final engineering pass on `a0ae3e9` (§12) · **Scope:** the 30 Schema 5
recipes in `recipes/library/` (`EffectLibrary.haloEmoji`), iOS only. **Decision: NOT RELEASE-READY** — every automated
gate passes (§4, §12), 0 recipes FAIL; all 30 are BLOCKED on the blind human review, and on-device audio and
accessibility are NOT TESTED (§10). The cinematic architecture merged since changes every recipe and the renderer, so its
iPhone 16 performance is also NOT TESTED (§13).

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
| Other sync: transient beats ≤ 60 ms from an onset; continuous haptics inside a sounding voice | `diamond_glory` flash+impact 80 ms, `victory_burst` impact 120 ms | 0 ms at report time; the later automated check (`HaloEmojiCatalogueV1Tests.avSync`) found `emoji_fight` 79 ms and `firecracker_burst` 279 ms; both fixed in the recipes (§12). 30/30, seeds 1/42/99, no known-issue exemptions | **PASS** (fixed) |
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

## 4. Test results (final tree `a0ae3e9` + §12; Node 22.17.0)

| Gate | Result | Status |
|---|---|---|
| `npm run check` | all checks passed; Halo Emoji visual gates 30/30 in Dark and Light | **PASS** |
| `npm test --workspace tools/spec-check` | 96/96 | **PASS** |
| `npm run test:mcp` | 8/8 | **PASS** |
| `npm run test:web` | 9/9 (fails to start on Node 20.10, the shell default: `--experimental-strip-types`; `engines` requires ≥ 22) | **PASS** |
| `swift test` | 172 tests / 24 suites + 63 tests / 16 suites, 0 issues, 0 known issues, no skips | **PASS** |

The Swift failures this report first recorded at `b96fa9b` (legacy `V1CatalogueTests`; golden plans, portable golden
plans and plan vectors red since `15a5ab9`) were a reflection-hash artefact and a stale test target, fixed in `52f3c17`
without re-recording any golden plan. Root cause: `docs/quality/CONFORMANCE_BASELINE_15A5AB9.md`.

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
| `firework_burst` | yes | PASS (0.068 · 0.00) | PASS | PASS | PASS (🤩 lead, ✨) | PASS 3.03 ms · 61.0 (re-run after rework) | BLOCKED | **BLOCKED** |
| `celebration_burst` | yes | PASS (0.032 · 0.00) | PASS | PASS | PASS (🎉) | PASS 3.31 ms · 60.8 | BLOCKED | **BLOCKED** |
| `firecracker_burst` | yes | PASS (0.131 · 0.00) | PASS | PASS (fixed, §12) | PASS (🧨🧨🧨) | PASS 5.93 ms · 60.6 (re-run after rework) | BLOCKED | **BLOCKED** |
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
| `emoji_fight` | yes | PASS (0.033 · 0.00) | PASS | PASS (fixed, §12) | PASS (😵😤) | PASS 0.86 ms · 60.7 (re-run; cold 3.56 ms) | BLOCKED | **BLOCKED** |
| `lightning_strike` |  | PASS (0.081 · 0.00) | PASS | PASS | PASS (⚡) | PASS 0.51 ms · 60.9 | BLOCKED | **BLOCKED** |
| `inferno_burst` |  | PASS (0.071 · 0.00) | PASS | PASS | PASS (🔥) | PASS 3.80 ms · 60.9 | BLOCKED | **BLOCKED** |
| `tidal_wave` |  | PASS (0.133 · 0.00) | PASS | PASS | PASS (🌊🏄) | PASS 2.71 ms · 60.5 | BLOCKED | **BLOCKED** |
| `fire_and_ice_fight` |  | PASS (0.145 · 0.00) | PASS | PASS | PASS (🔥❄️) | PASS 1.03 ms · 61.0 | BLOCKED | **BLOCKED** |
| `tornado_chaos` |  | PASS (0.048 · 0.00) | PASS | PASS | PASS (🌪️🍃💫) | PASS 4.16 ms · 60.8 | BLOCKED | **BLOCKED** |
| `meteor_impact` |  | PASS (0.109 · 0.00) | PASS | PASS | PASS (💥) | PASS 1.04 ms · 60.8 | BLOCKED | **BLOCKED** |
| `energy_shield` | yes | PASS (0.214 · 0.00) | PASS | PASS | PASS (🛡️) | PASS 0.38 ms · 60.8 | BLOCKED | **BLOCKED** |
| `frost_explosion` |  | PASS (0.093 · 0.00) | PASS | PASS | PASS (🥶❄️) | PASS 3.20 ms · 60.8 | BLOCKED | **BLOCKED** |
| `rocket_launch` | yes | PASS (0.052 · 0.00) | PASS | PASS | PASS (🌙🚀) | PASS 4.87 ms · 60.9 (cold first play 4.78 ms after the prewarm fix; was 44.6 ms) | BLOCKED | **BLOCKED** |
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
| `emoji_fight` | swoosh ×2, boom, fanfare → swoosh ×2, clap+bang on the hit, bell | PASS after fix (§12: swooshes crest on the strike and the dodge) |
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
| Zero hitches | **`rocket_launch` first play in a process: p95 44.6 ms** (repeats 4.7–4.9 ms). A lazily created resource that `firecracker_burst` does not use; it is hidden in the full sweep because 25 effects ran first. The harness has no per-frame hitch counter, so other first-use stalls cannot be ruled out. | **FAIL** (superseded by the next row) |
| Zero hitches (re-run 2026-12-17, after fix) | Cause: the C4 flame sprites (`EffectFlameSprites.images`) were generated lazily in the first flame frame (42.3 ms on the main thread). `ExperienceSession` now builds them off the main thread before the clock starts (`EffectRenderer.prewarm`, implemented in `packages/ios/Sources/HaloFXVisual/EffectRenderer+Emoji.swift`). Cold first play of all 30 recipes, one fresh process each: max p95 5.66 ms, max worst frame 5.66 ms, 0 frames over 16.7 ms; `rocket_launch` after a `firecracker_burst` warm-up: 4.80 ms, worst 4.82 ms (was 44.1 ms). Harness now reports `worstFrameMs` and `hitches`. Evidence: `docs/performance/evidence/release_sweep.json`, last run. | **PASS** |
| Re-run after `ca0310e` and §12 (2026-12-17) | `firecracker_burst`, `firework_burst`, `emoji_fight`, one fresh process each: cold p95 4.94 / 2.28 / 3.56 ms, second play 5.93 / 3.03 / 0.86 ms, worst frame ≤ 6.03 ms, 0 hitches, L0, 60.6–61.0 fps. Evidence: `release_sweep.json`, last run. | **PASS** |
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
2. ~~**`rocket_launch` cold first-play hitch**~~ — fixed by prewarming the flame sprites (§7); cold p95 4.78 ms.
3. ~~**`firecracker_burst` Q1**~~ — fixed by a composition change (detonation glow), not a threshold change; Q1 0.0255.
   Both re-measured on iPhone 16 after the rework: PASS (§7).
4. ~~**Swift golden / plan-vector gates red since `15a5ab9`**~~ — fixed in `52f3c17`: entirely a hash artefact (nil
   optional fields hashed by label); no plan changed, nothing re-recorded.
5. ~~**`V1CatalogueTests` (legacy Schema 3 contract) red**~~ — fixed in `52f3c17`: retargeted to the Schema 5 catalogue.
6. ~~**v5 audio fields still ignored**~~ — **implemented**: `gainJitter`, `timingJitter`, `variants` weights and pitch
   ranges now play on the v5 path, drawn per seed from the stage's audio stream (`AudioCueSpec.realize` in
   `packages/ios/Sources/HaloFXCore/EffectRecipeV5.swift`), jitter capped at the Schema 3/4 bounds (30 ms, ±25 %).
   Tested in `HaloEmojiReduceMotionTests` and `HaloEmojiCatalogueV1Tests`. The new catalogue A/V sync test finds two
   recipe beats with no onset within 60 ms, independent of seed: `emoji_fight` impact on `lunge_1.peak` (79 ms after
   its swoosh) and `firecracker_burst` impact at 0.34 s (no sound). Fixed in the recipes, exemptions removed (§12).
7. **On-device audio and accessibility by a person** (glitches, drift, sync as felt, Reduce Motion, muted) — NOT
   TESTED. The harness now reports hitches (§7) but still plays muted.
8. **iPhone 16 performance of the compositor** — NOT TESTED. The sweeps in §7 and §12 measured the earlier renderer (§13).

## Implemented · verified · release-ready

| Capability | Implemented | Verified | Release-ready |
|---|---|---|---|
| Physical-model synthesis (`EffectSynth`) | yes | headroom, determinism, sync (automated) | no — on-device audio and blind review pending |
| v5 audio `envelope` / `loop`, `quality.poster` | yes (this work) | unit-tested; the catalogue uses them | yes, on the v5 path |
| v5 audio `variants`, pitch ranges, `gainJitter`, `timingJitter` | yes | unit-tested; catalogue determinism, drift, headroom | yes, on the v5 path |
| 30-recipe Schema 5 catalogue | yes | Schema, capabilities, Q1/Q2/Q4a/Q4b (30/30), A/V sync (30/30), Reduce Motion, iPhone 16 perf (30/30 before the compositor, not since) | no — §10 items 1, 7 and 8 |
| Halo Emoji visual gates in `npm run check` | yes (record only) | unit-tested on committed evidence | the thresholds are still "proposed" |
| Swift conformance (golden plans, plan vectors) | yes | green since `52f3c17`; Halo Emoji vectors re-recorded in §12 | yes |

## 11. Next milestone

**Not ready for Web M3.** The automated iOS baseline is green and recorded, but the catalogue has not passed human
acceptance, and `audio.tracks` is `web: planned` in the registry. Items 1–3 and 5 of the earlier order are done
(`52f3c17`, §7, `ca0310e`, §12). Remaining order:
1. Run blind review round 2; rework recipes scoring below 3 on any criterion or below 4 on mean.
2. On-device audio and accessibility check on iPhone 16 by a person (§10 item 7).
3. Then Web M3, against the green, recorded iOS baseline.

## 12. Final engineering pass (2026-12-17)

Scope: the two A/V sync failures (§10 item 6), conformance evidence, and a full gate run. No Web M3 work, no new recipes,
no threshold or gate changes.

**Working tree.** Clean at start (`ca0310e`); the `firecracker_burst` / `firework_burst` rework and frame metrics were
already committed. `a0ae3e9` (docs-only audit, not part of this pass) landed during the pass. Changed here: the two
recipes (both mirrors, byte-identical), `HaloEmojiCatalogueV1Tests.swift`, `plan_vectors_halo_emoji_v1.json`,
`release_sweep.json` and this report. Neither recipe's `meta.revision` was bumped, as with the earlier same-day reworks.

**`emoji_fight` — root cause.** The haptic on `lunge_1.peak` (0.65 s) is on the right frame: the solved tracks put the
fighters closest at 0.65–0.67 s, attacker at full extension while the defender dodges. The sound was wrong. The lunge
swoosh was anchored to `lunge_1.start` (0.40 s), the start of the windup, so it crested (`swoosh` swells for 0.11 s) at
0.51 s while the fist was still pulling back. The only nearby onset was the dodge swoosh at 0.57 s (80 ms early).
**Fix:** each swoosh now starts 0.11 s before the extreme of its own motion, so it crests on it. Lunge:
`lunge_1.peak − 0.11` = 0.54 s, the exact strike launch (attack phase u = 0.28), cresting at full extension. Dodge:
`evade_1.peak − 0.11` = 0.64 s, cresting at the dodge's widest point (0.75 s), 10 ms from the haptic. No other cue,
haptic, motion or visual changed.

**`firecracker_burst` — root cause.** The 0.34 s light `impact` haptic had no visual event: between ignition and the
first bang (0.62 s) the only visuals are the burning fuse's continuous sparks and glints. It is a fuse sputter written as
a discrete impact, so no audio transient could match it. The `fizz` voice is at full level from 0.03 to 0.62 s.
**Fix:** that beat is now a light `pattern` (`haptic.pattern`, already required): taps at 0.34 / 0.42 / 0.50 s, ending
before the first bang. It is checked as a continuous haptic inside the sounding fizz. Ignition (0.06 s) and all 16
detonation beats are unchanged.

**Test.** The `unsyncedBeats` / `withKnownIssue` exemption in `HaloEmojiCatalogueV1Tests.avSync` is deleted. Every
recipe is held to the unchanged 60 ms rule. No `withKnownIssue`, `XCTExpectFailure` or skip remains in the Swift tests.

**Conformance evidence.**
- Plan vectors were re-recorded with `HALO_WRITE_HALO_EMOJI_PLAN_VECTORS=1`. Exactly 96 hashes changed
  (`emoji_fight` 48, `firecracker_burst` 48); the other 28 recipes are unchanged.
- Two independent re-records gave byte-identical files (same SHA-256).
- Golden plans, portable golden plans and `plan_vectors_v1.json` are untouched and pass.
- Frame metrics are unchanged. Re-rendering both recipes at HEAD and after the fix (HaloFXRender, seed 42, 390×844,
  0.1 s, Dark and Light) gives identical metrics and budgets, and they match the committed evidence field for field.

**Commands** (exit codes; npm under Node 22.17.0):

| Command | Exit | Result |
|---|---|---|
| `npm run check` | 0 | all checks passed; visual gates 30/30 Dark and Light |
| `npm test --workspace tools/spec-check` | 0 | 96/96 |
| `npm run test:mcp` | 0 | 8/8 |
| `npm run test:web` | 0 | 9/9 (exit 1 on the shell default Node 20.10: unsupported flag) |
| `swift test` | 0 | 172 + 63 tests, 0 issues. Includes A/V sync (30), golden plans, portable golden plans, plan vectors (both), catalogue v1 (Schema 5 and `V1CatalogueTests`), flash comfort (ceiling 0.2, no exemptions), Reduce Motion |
| `xcodebuild … -destination 'generic/platform=iOS Simulator' build` (`tools/device-harness`) | 0 | BUILD SUCCEEDED |
| `xcodebuild … -configuration Release -destination id=<iPhone 16> build` | 0 | BUILD SUCCEEDED (team passed on the command line; project unchanged) |
| `devicectl … -- -halo-emoji-sweep -halo-emoji-only <id>` ×3 | — | §7 re-run row; console detached by `timeout` after `HALO_EMOJI_SWEEP_DONE` |

**Physical iPhone 16.** Automated, muted performance: PASS for all 30 (§7). On-device audio (glitches, drift, sync as
felt), Reduce Motion and muted playback by a person: **NOT TESTED**. Blind review: **BLOCKED** (§8). No human-review
score or device listening result is recorded here.

**Recommendation: NO-GO for v1.0 iOS acceptance.** Engineering is complete: every automated gate is green and there
are no known recipe defects. Acceptance still requires the blind review (§10 item 1) and a person's on-device audio and
accessibility check (§10 item 7).

## 13. Cinematic architecture (after §12)

The 30 recipes now use lights, bloom and, for some, a camera, and the player draws them with `EffectMetalCompositor`
(ADR-0028, amendment). What this changes in the sections above:

- **Visual gates (§5, §6):** re-recorded through the compositor; 30/30 PASS. They supersede the frame metrics of §12.
- **A/V sync:** 30/30 PASS (`HaloEmojiCatalogueV1Tests.avSync`, no exemptions). `emoji_fight` keeps the swoosh times of §12;
  `firecracker_burst` keeps its fuse `pattern` haptic, while its detonation sounds and haptics now come from templates, so the
  cue list in §12 describes the earlier recipe.
- **Plan vectors:** re-recorded for the merged recipes.
- **iPhone 16 performance (§7, §12):** NOT TESTED for the compositor. Run the `tools/device-harness` sweep again.
- **Blind review (§8):** the round 2 clips show the earlier recipes and renderer and must be rendered again.
