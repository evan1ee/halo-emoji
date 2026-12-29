# Halo Emoji on a real iPhone

2026-12-29 · iPhone 16 (`iPhone17,3`) · iOS 27.2.1 (24B156) · Release build of v0.7.0 (`1203df0`) + D9/D10 Metal & cache optimizations + `-acceptance v070` harness.

Previous baseline: [iphone16_2026-12-19.json](evidence/device/iphone16_2026-12-19.json) (working tree on `7c79067`, pre-v0.6.0/v0.7.0).
Current evidence: [iphone16_2026-12-29.json](evidence/device/iphone16_2026-12-29.json) (includes `beforeFix` summary from the unoptimized `1203df0` pass earlier the same day). How it was measured:
[device harness](../../tools/device-harness/README.md).

## Recommendation: do not release yet

Determinism, 60 fps display pacing (`60.09 fps` median), digital audio output timing, mid-show sensory isolation, Canvas fallback stability, focus pull, and 120 s looping endurance all pass on iPhone 16. The D9/D10 optimization pass cut peak sweep memory from `449.3` to **`323.7 MB`**, improved **27 of 34** recipes, restored `disco_dancer` to `l0`, dropped `wilting_rose`/`crying_rain`/`hat_trick` below 8 ms, and cut 120 s loop memory from `322.3` to **`149.4 MB`** flat. Release remains blocked by:

1. **Human review on the phone.** Still 3 of 10 blind touch questions answered, 0 of 34 recipes rated, 0 of 34 accepted ([review state](HALO_EMOJI_RELEASE_ACCEPTANCE.md)). `review.json` pulled on 2026-12-29 is byte-for-byte identical to [review_2026-12-20.json](evidence/device/review/review_2026-12-20.json).
2. **Remaining v0.7.0 frame-budget and memory pressure (D9, D10).** **14 of 34 recipes** still exceed 8 ms p95 (down from 17 pre-fix, up from 9 on `2026-12-19`), **7 still drop to `l1`** (down from 8, up from 0), heavy shows still hit transient spikes up to **`323.7 MB`** in sweep and **`455.8 MB`** in 304 s endurance (`fire_and_ice_fight`, `rocket_launch`, `lightning_strike`, `bomb_explosion`).
3. **Decisions** on the remaining over-budget recipes, ADR-0043 3× policy, the `ai.battery_bolt` draft, and ADR-0054 ([list](#outstanding-decisions)).

## D9/D10 optimizations applied (2026-12-29)

All changes are pixel-faithful (no recipe/schema/registry edits; 65/65 macOS pixel/Metal tests passed):

- **Bounded caches & pools:** `EmojiTextureCache.limit = 12` (purge `gpu.textures` on `drawableSize` change), `EmojiGlyphCache.limit = 24`, `EffectGPU` idle pool caps (`8` buffers, `3` textures per key), `UIApplication.didReceiveMemoryWarningNotification` purge, `autoreleasepool` around `render(...)`, and removed redundant CPU `prewarmCharacters` when the Metal compositor is active.
- **Frame gate:** kept `EffectFrameGate.limit = 3` (`CAMetalLayer.maximumDrawableCount = 3` — setting it to `2` during diagnostics locked CoreAnimation to `30.0 fps` and was reverted before the final run).
- **Metal shaders (`EffectCompositor.metal`):** invisible-shape vertex culling, foot-lapping smoke quad clamping, `haloPuffs` early-out (`r2 > 1.08`, foot ellipse) + `half` math, sprite zero-alpha lighting guard + UV guard, FP16 texture sampling (`texture2d<half>` / `texture2d_array<half>`), and dedicated lightweight pipelines `haloCompDiscFragment` (Kinds 1–3), `haloCompRampFragment` (Kind 9), and `haloCompFireFragment` (Kind 10).

### Before vs after (same iPhone 16, same day)

| Metric | Pre-fix (`1203df0`) | Post-fix (final) | Change |
|---|--:|--:|--:|
| Recipes over 8 ms p95 (either sweep) | 17 / 34 | **14 / 34** | **−3** (`wilting_rose`, `crying_rain`, `hat_trick`) |
| Recipes dropping to `l1` | 8 / 34 | **7 / 34** | **−1** (`disco_dancer` stays `l0`) |
| Faster than pre-fix (max of S1/S2) | — | **27 / 34** | Up to `−3.50 ms` (`wilting_rose`) |
| Sweep median p95 (S1 / S2) | 8.21 / 8.26 ms | **6.76 / 6.61 ms** | **−1.45 / −1.65 ms** |
| Sweep hitches (S1 / S2) | 6 / 5 | **3 / 5** | **−27%** |
| Sweep late frames (S1 / S2) | 20 / 18 | **10 / 14** | **−37%** |
| Sweep median / min FPS | 60.09 / 53.9 fps | **60.09 / 53.7 fps** | 60 fps maintained |
| Sweep resident memory | 102.6–449.3 MB | **102.8–323.7 MB** | **−125.6 MB peak** |
| 304 s endurance hitches | 17 | **13** | **−4** |
| 304 s endurance mean p95 (H1 / H2) | 13.75 / 13.93 ms | **13.14 / 12.83 ms** | **−0.61 / −1.10 ms** |
| 304 s endurance memory | 117.9–505.1 MB | **117.7–455.8 MB** | **−49.3 MB peak** |
| 120 s loop endurance p95 / mem | 3.68 ms / 322.3 MB | **2.90 ms / 149.4 MB** | **−21% / −172.9 MB** |
| Digital audio match range | 0.921–1.000 | **0.959–1.000** | 0 gaps, `|lagMs| ≤ 0.042 ms` |

## Issues

| Id | Class | Issue | Evidence | Status |
|---|---|---|---|---|
| D1 | **Blocker, fixed (2026-12-19)** | A swell silenced every touch after it | Core Haptics curve removed from `EffectHapticsEngine.swift` | Fixed; verified in `2026-12-19` swell test |
| D2 | Required refinement, **improved, still open (see D9)** | Recipes over the 8 ms frame-work budget | 11 → 9 (`2026-12-19`) → 17 (`1203df0`) → **14 of 34 (post-fix)** | Open — [trade-offs](#recipes-over-the-budget) |
| D3 | Resolved (2026-12-19), **improved but open with D9** | Late display frames / hitches | 11 hitches / 38 late pre-fix → **8 hitches / 24 late post-fix** across two sweeps | Open with D9 |
| D4 | Accepted limitation | Quiet touches stay near accelerometer noise | `wilting_rose` 2.0 mg, `crying_rain` 2.2 mg, `rose_gift` 2.2 mg, `diamond_glory` 2.4 mg, `love_support` 2.5 mg | Judge in the review |
| D5 | Resolved | iOS reinstall trust prompt | Harnesses launched directly on 2026-12-29 | Resolved |
| D6 | Required refinement, fixed (2026-12-19) | Ring seam specks | `RuntimeIntegrityPixelTests.ringSeam` | Fixed |
| D7 | Required refinement, open | Draft `ai.battery_bolt`: bolt ends halfway to battery | [Proposal](evidence/device/drafts/battery_bolt_proposal.jpg) | Proposed, not applied |
| D8 | Required refinement, fixed (2026-12-19) | Sound left engine 20–50 ms late | `ExperienceSession.lead` = 120 ms; **2026-12-29: 34/34 within 0.042 ms, 0 gaps** | Fixed, re-verified |
| D9 | **Blocker, mitigated, still open** | Remaining frame-budget regression vs 2026-12-19 | **14/34 > 8 ms** (was 17); **7 step down to `l1`** (was 8); `bomb_explosion` `53.7 fps`; `fire_and_ice_fight` `16.75–18.69 ms` (5 hitches) | **Open** — heavier re-directed recipes + remaining fill/smoke cost |
| D10 | **Blocker, mitigated, still open** | Memory baseline improved, transient spikes remain on 4 heavy shows | Most recipes now `104–161 MB` (was `190–242 MB`); spikes remain on `fire_and_ice_fight` `323.7 MB` (`455.8 MB` endurance), `rocket_launch` `303.8 MB`, `lightning_strike` `267.5 MB`, `bomb_explosion` `208.4 MB` | **Open** — profile driver/TBDR spikes on slow `l0` frames |
| D11 | Finding (ADR-0043) | Earned 3× (`sharp`, `renderScale = 1.5`) never triggers on any catalogue recipe | Lightest post-fix recipe `love_support` is `2.56–3.26 ms` p95 (`2.56 × 2.25 = 5.76 > 5.6 ms`); `rose_gift` is `3.06–3.54 ms` | **Open** — policy/perf decision |

## What was checked (2026-12-29, final post-fix build)

| Area | Finding | Status |
|---|---|---|
| Build, signing, installation | Release build with `DEVELOPMENT_TEAM=RN9SLQ2637`, installed over existing app (`review.json` SHA-256 unchanged) | Done |
| Frame reproducibility (`frames`) | 34 of 34 recipes identical in order and reversed (`8/8` distinct frames each) | Pass |
| All 34 recipes, two full sweeps (`sweep` × 2) | Sound + haptics on (`volume: 0.20`); median p95 **`6.76 / 6.61 ms`**; **14/34 over 8 ms**; **7/34 dropped to `l1`**; hitches `3 / 5`; late frames `10 / 14`; median FPS `60.09`, lowest `53.66 fps` (`bomb_explosion`); worst frame `20.59 ms` | **Partial (D9)** |
| Memory (sweeps + endurance) | Sweeps: **`102.8–323.7 MB`** (most ≤ 161 MB); 304 s endurance: **`117.7–455.8 MB`** | **Partial (D10)** |
| Responsiveness | Request to show time 0 with sound & haptics: `256.98 ms` median, `334.52 ms` worst | Pass |
| Endurance (304.2 s, 9 heaviest recipes) | 68 shows, audio + haptics on; thermal state `0` (nominal) throughout; mean p95 `13.14 ms` (first half) vs `12.83 ms` (second half); `13` hitches; `l0/l1` | Pass thermal, **Partial D9/D10** |
| Mid-show toggle (`toggle`) | `firecracker_burst`: haptics off dropped `3.27 → 2.39 mg`, sound off kept `3.36 → 4.11 mg`. `tornado_chaos`: haptics off dropped `3.54 → 2.14 mg`, sound off kept `2.87 → 2.80 mg` | Pass |
| Sound timing, leaving the engine (`output`) | **34 of 34** recipes: worst `|lagMs| = 0.042 ms`, `0` gaps, waveform correlation **`0.959–1.000`** (48 kHz, `15.35 ms` reported output latency) | Pass |
| Sound timing, leaving the speaker | `speaker.json` recorded at `volume: 0.20` (`96` bursts, `3365` samples) stayed below accelerometer noise floor (`1.69 mg` burst median vs `1.96 mg` baseline p95). `2026-12-19` mic measurement (`1.35 ms` early median, [speaker_timing_2026-12-19.json](evidence/device/speaker_timing_2026-12-19.json)) remains the reference | Prior pass, built-in speaker |
| v0.7.0 P4–P6 suite (`v070`) | ADR-0043 3× sequence, 16-recipe GPU mode compare, 8-recipe Canvas fallback sweep, ADR-0050 focus & ADR-0051 120 s loop endurance | Measured — [details](#v070-p4p6-measurements) |
| Sound by ear (ADR-0049 rooms & loudness) | No human answers recorded yet | **Not verified** |
| Visual, acting, contact, touch judgement | Still 3 blind touch answers, 0 recipe ratings | **Not done** |

## Sound timing

- **Leaving the engine (2026-12-29, final build, v0.7.0 layered audio + ADR-0049 rooms & loudness):** all 34 catalogue recipes tapped digitally as they leave `AVAudioEngine` matched their synthesised sound with **0 gaps**, lag **`-0.042` to `0.000 ms`**, and correlation **`0.959–1.000`**.
- **Leaving the speaker:** at `volume: 0.20`, the accelerometer-only `speaker` check saw `1.69 mg` burst median vs `1.96 mg` baseline p95 (below noise floor). The 2026-12-19 microphone test ([speaker_timing_2026-12-19.json](evidence/device/speaker_timing_2026-12-19.json)) measured test tones `1.35 ms` early median (p5–p95 `−1.48` to `−1.31 ms`).
- **Still open:** listening to all 34 shows on a phone speaker and headphones at normal volume (ADR-0049 `gap.room`).

## v0.7.0 P4–P6 measurements

All measured via `-acceptance v070` on the final Release build ([iphone16_2026-12-29.json](evidence/device/iphone16_2026-12-29.json)).

### ADR-0043: GPU edge rebuild & earned 3× (`sharp`)

Persistent governor sequence (`rose_gift` ×2, `heart_explosion`, `laugh_explosion`, `emoji_fight`, `lightning_strike`, `bomb_explosion`, plus fallback `crying_rain` ×2, `heart_explosion`):

- `rose_gift` ran at **`3.04–3.55 ms`** p95 (and the lightest catalogue recipe `love_support` runs at `2.56–3.26 ms`). Because `sharp` requires `p95 × 2.25 ≤ 5.6 ms` (`p95 ≤ 2.49 ms`), **earned 3× (`renderScale = 1.5`) still never triggered on any catalogue recipe** on iPhone 16.
- Offscreen Metal `gpuCompare` shows 3× (`1170 × 2532`) costs **`1.68–2.72×`** the 2× (`780 × 1688`) peak GPU time:
  - Light recipes fit comfortably at 3×: `lantern_focus_loop_sharp` `0.53 → 1.27 ms`, `heartbreak` `0.80 → 1.72 ms`, `showcase.lantern_focus_loop` `1.18 → 1.98 ms`, `laugh_explosion` `1.09 → 2.34 ms`, `lagoon_focus` `1.26 → 2.77 ms`, `heart_explosion` `1.38 → 3.27 ms`, `rocket_launch` `2.66 → 5.99 ms` (at `0.85 s`), `lagoon` `3.53 → 6.11 ms`.
  - Heavy recipes exceed 60 Hz at 3×: `bomb_explosion` `10.10 → 22.17 ms`, `fire_and_ice_fight` `10.53 → 21.33 ms`, `mind_blown` `8.72 → 18.41 ms`, `lightning_strike` `7.51 → 15.92 ms`, `emoji_fight` `3.33 → 9.06 ms`, `meteor_impact` `3.98 → 8.76 ms`, `rage_burst` `3.62 → 8.55 ms`.
- **Conclusion:** 3× must **not** start unconditionally on the first show.

### ADR-0044, ADR-0045, ADR-0048: peak GPU comparison (`optionalPasses: true` vs `false`)

Median peak-frame Metal GPU time (ms) across 7 interleaved rounds (`2× Full` vs `2× Simple` with `optionalPasses: false`). Note that isolated offscreen bursts can pick slightly different peak timestamps (`t`) and DVFS states than the pre-fix run (e.g. `warm_hug` measured `2.95 ms` offscreen here even though its live sweep improved `3.97 → 3.54 ms`), while dedicated shaders gave large wins such as `rocket_launch` (`5.20 → 2.66 ms` at `0.85 s`), `lantern_focus_loop_sharp` (`1.00 → 0.53 ms`), `heartbreak` (`1.24 → 0.80 ms`), and `meteor_impact` (`5.73 → 3.98 ms`).

| Recipe | Peak `t` | 2× Full | 2× Simple | Δ Simple | 3× Full | 3× / 2× |
|---|--:|--:|--:|--:|--:|--:|
| `bomb_explosion` | 2.72 s | 10.10 ms | 9.19 ms | −9.0% | 22.17 ms | 2.19× |
| `meteor_impact` | 2.43 s | 3.98 ms | 3.40 ms | −14.8% | 8.76 ms | 2.20× |
| `fire_and_ice_fight` | 3.76 s | 10.53 ms | 8.98 ms | −14.7% | 21.33 ms | 2.03× |
| `mind_blown` | 2.48 s | 8.72 ms | 7.85 ms | −10.0% | 18.41 ms | 2.11× |
| `rage_burst` | 1.36 s | 3.62 ms | 2.58 ms | −28.9% | 8.55 ms | 2.36× |
| `emoji_fight` | 1.90 s | 3.33 ms | 1.65 ms | −50.6% | 9.06 ms | 2.72× |
| `lightning_strike` | 2.56 s | 7.51 ms | 6.47 ms | −13.9% | 15.92 ms | 2.12× |
| `rocket_launch` | 0.85 s | 2.66 ms | 1.85 ms | −30.4% | 5.99 ms | 2.26× |
| `heartbreak` | 2.76 s | 0.80 ms | 0.61 ms | −24.5% | 1.72 ms | 2.15× |
| `laugh_explosion` | 1.98 s | 1.09 ms | 0.62 ms | −43.7% | 2.34 ms | 2.14× |
| `heart_explosion` | 2.19 s | 1.38 ms | 1.23 ms | −11.0% | 3.27 ms | 2.37× |
| `warm_hug` | 3.07 s | 2.95 ms | 2.56 ms | −12.9% | 6.66 ms | 2.26× |
| `showcase.lantern_focus_loop` | 2.31 s | 1.18 ms | 1.09 ms | −7.6% | 1.98 ms | 1.68× |
| `lantern_focus_loop_sharp` | 1.87 s | 0.53 ms | 0.51 ms | −3.4% | 1.27 ms | 2.42× |
| `lagoon` | 1.91 s | 3.53 ms | 2.76 ms | −22.0% | 6.11 ms | 1.73× |
| `lagoon_focus` | 1.75 s | 1.26 ms | 1.23 ms | −2.3% | 2.77 ms | 2.20× |

### ADR-0045: live Canvas fallback sweep (with shutter streaks)

All 8 Canvas fallback runs stayed at `l0` with **0 hitches**:

| Recipe | p95 | Worst | FPS | Late | Memory |
|---|--:|--:|--:|--:|--:|
| `emoji_fight` | 3.08 ms | 5.13 ms | 58.8 | 6 | 283.0 MB |
| `lightning_strike` | 4.40 ms | 4.44 ms | 56.4 | 12 | 341.4 MB |
| `rocket_launch` | 3.50 ms | 3.55 ms | 60.1 | 0 | 445.9 MB |
| `heartbreak` | 1.92 ms | 1.97 ms | 60.1 | 0 | 289.1 MB |
| `laugh_explosion` | 2.94 ms | 2.99 ms | 60.1 | 0 | 269.9 MB |
| `bomb_explosion` | 5.02 ms | 5.87 ms | 55.9 | 13 | 259.0 MB |
| `warm_hug` | 2.53 ms | 2.63 ms | 60.1 | 0 | 292.3 MB |
| `showcase.lantern_focus_loop` | 0.67 ms | 0.68 ms | 60.1 | 0 | 262.0 MB |

Note: Canvas `p95` measures CPU recording time only (SwiftUI asynchronous rasterisation is reflected in display late frames on the 3 heaviest shows). Memory reflects the process watermark carried from the preceding Metal GPU comparison run.

### ADR-0050 (`stage.focus`) & ADR-0051 (`stage.loop`)

- **Frame-order determinism:** 4 of 4 pass (`showcase.lantern_focus_loop`, `lantern_focus_loop_sharp`, `lagoon`, `lagoon_focus`, `8/8` distinct frames each).
- **Focus pull overhead (3 live rounds each, Metal):**
  - `showcase.lantern_focus_loop` (`aperture: 0.65`) vs `lantern_focus_loop_sharp` (`aperture: 0`): p95 **`2.90–3.55 ms`** vs **`1.41–1.50 ms`** (0 hitches; 0 / 1 late frame), memory `149.4–178.0 MB`.
  - `lagoon_focus` (`aperture: 0.65`, liquid + masks + characters + particles) vs `lagoon`: p95 **`5.31–5.36 ms`** vs **`5.32–6.00 ms`** (0 hitches, 0 late frames), memory `178.6–184.2 MB`.
- **Loop endurance (120 s back-to-back):** `15` consecutive `7.2 s` plays of `showcase.lantern_focus_loop` with audio + haptics: p95 **`2.88–2.90 ms`** (median **`2.90 ms`**, worst `2.93 ms`), **0 hitches**, **`1` late display frame** (down from 4), thermal **`0` (nominal)**, memory completely flat at **`149.4 MB`** (down from `322.3 MB`).

### ADR-0046 / ADR-0052 / ADR-0053 (flex, jiggle, acting, contact)

All acting/contact catalogue recipes except `fire_and_ice_fight` ran cleanly at `l0`, `60.1 fps`, `0` hitches, deterministic `8/8`: `emoji_fight` `6.38–6.51 ms`, `laugh_explosion` `4.19–4.42 ms`, `heart_explosion` `4.69–4.87 ms`, `warm_hug` `3.51–3.54 ms`. `fire_and_ice_fight` (`16.75–18.69 ms`, 5 hitches, `324 MB` peak in sweep / `456 MB` in endurance) remains the heaviest acting show under D9/D10. Human visual review of the acting/contact motion on a real phone remains open.

## Recipes over the budget

The budget is `8 ms` (half of a `60 Hz` frame). After the D9/D10 optimization pass, **14 of 34 recipes** exceeded `8 ms` in both sweeps (down from **17** pre-fix; up from 9 on `2026-12-19`), and **7 stepped down to `l1`** (down from **8**; `disco_dancer` now stays `l0`):

| Recipe | 2026-12-19 p95 | Pre-fix S1 / S2 | Post-fix S1 / S2 | Rung | Max mem | Notes |
|---|--:|--:|--:|---|--:|---|
| `fire_and_ice_fight` | 11.8 | 15.45 / 16.26 | **18.69 / 16.75** | `l0` | 324 MB | 5 hitches, 0 late; `456 MB` endurance peak |
| `bomb_explosion` | 11.8 | 17.55 / 16.90 | **16.41 / 15.50** | `l1` | 208 MB | 0 hitches, 10 late (`53.7 fps`); 3× GPU `22.17 ms` |
| `lightning_strike` | 13.9 | 16.18 / 13.78 | **16.12 / 16.34** | `l0` | 267 MB | 1 hitch, 6 late (`58.1 fps`) |
| `rocket_launch` | 10.2 | 15.10 / 15.09 | **15.48 / 16.25** | `l0` | 304 MB | 1 hitch, 2 late (`59.0 fps`) |
| `frost_explosion` | 9.0 | 14.37 / 16.74 | **11.83 / 15.77** | `l0` | 180 MB | 1 hitch; mem `348 → 180 MB` |
| `meteor_impact` | 10.0 | 16.69 / 15.77 | **13.43 / 14.41** | `l1` | 198 MB | 0 hitches (`−2.28 ms` max vs pre-fix) |
| `inferno_burst` | 7.8 | 16.27 / 15.16 | **14.33 / 13.32** | `l1` | 169 MB | 0 hitches, 0 late (`−1.93 ms` max) |
| `mind_blown` | 9.5 | 12.69 / 11.60 | **12.53 / 12.99** | `l0` | 137 MB | 3× GPU `18.41 ms` |
| `tornado_chaos` | 3.1 | 12.23 / 12.08 | **12.30 / 11.64** | `l1` | 158 MB | 2 late; heavier v0.6/v0.7 recipe |
| `tidal_wave` | 8.3 | 11.15 / 10.61 | **11.10 / 9.97** | `l1` | 154 MB | Stepped down to `l1` |
| `rage_burst` | 8.3 | 12.08 / 11.72 | **10.42 / 10.50** | `l1` | 145 MB | `−1.58 ms` max vs pre-fix |
| `firecracker_burst` | 8.5 | 11.06 / 10.67 | **9.51 / 9.64** | `l0` | 134 MB | `−1.42 ms` max vs pre-fix |
| `victory_burst` | 15.9 | 12.67 / 12.14 | **9.34 / 9.51** | `l1` | 145 MB | `−3.16 ms` max vs pre-fix |
| `disco_dancer` | 3.9 | 10.41 / 10.70 | **8.56 / 8.46** | **`l0`** | 148 MB | `−2.14 ms` max; no longer drops to `l1` |

Now **under 8 ms** (dropped out of the over-budget list after optimization): `wilting_rose` (`10.03 → 6.52 ms`), `crying_rain` (`8.93 → 6.99 ms`), `hat_trick` (`8.56 → 7.30 ms`), and `energy_shield` (`8.00 → 7.28 ms`).

Note: the remaining gap vs `2026-12-19` mixes **recipe re-direction/re-acting** (`recipes/library/*.v5.json` added many more smoke/fire/particle layers since `951e5f6`, e.g. `tornado_chaos` 6→44 smoke puffs, `rocket_launch` 18→169 `volumetricFire`, `lightning_strike` 94→248 particles) and **new per-pixel renderer features** (`optionalPasses: false` saves `2.3–50.6%` peak GPU time).

## Per recipe

Final post-fix Sweep 1 / Sweep 2 p95 (ms), highest rung reached, total hitches / late frames across both sweeps, max resident memory, digital audio output lag (waveform match), and high-passed peak accelerometer movement in Sweep 2 (still phone noise ≈ 1–3 mg). No recipe is accepted without human review.

| Recipe | p95 S1 / S2 (ms) | Rung | Hitches / Late | Max Mem | Audio Lag (Match) | Touch Peak | Status |
|---|--:|---|--:|--:|--:|--:|---|
| `bomb_explosion` | 16.41 / 15.50 **over** | `l1` | 0 / 10 | 208 MB | +0.00 ms (0.996) | 5.1 mg | Over budget (D2/D9) |
| `celebration_burst` | 3.73 / 3.35 | `l0` | 0 / 1 | 112 MB | -0.02 ms (0.993) | 3.6 mg | Pass |
| `crying_rain` | 6.99 / 6.81 | `l0` | 0 / 0 | 134 MB | -0.02 ms (0.983) | 2.2 mg | Pass, touch weak (D4) |
| `diamond_glory` | 5.96 / 5.93 | `l0` | 0 / 0 | 150 MB | -0.02 ms (0.998) | 2.4 mg | Pass, touch weak (D4) |
| `disco_dancer` | 8.56 / 8.46 **over** | `l0` | 0 / 0 | 148 MB | -0.02 ms (0.997) | 7.4 mg | Over budget (D2/D9) |
| `emoji_fight` | 6.38 / 6.51 | `l0` | 0 / 1 | 161 MB | -0.02 ms (0.995) | 5.8 mg | Pass |
| `energy_shield` | 7.28 / 6.69 | `l0` | 0 / 0 | 153 MB | -0.02 ms (0.987) | 4.3 mg | Pass |
| `fire_and_ice_fight` | 18.69 / 16.75 **over** | `l0` | 5 / 0 | 324 MB | -0.02 ms (0.993) | 9.6 mg | Over budget (D2/D9/D10) |
| `firecracker_burst` | 9.51 / 9.64 **over** | `l0` | 0 / 0 | 134 MB | +0.00 ms (0.979) | 4.6 mg | Over budget (D2/D9) |
| `firework_burst` | 6.02 / 6.03 | `l0` | 0 / 2 | 104 MB | +0.00 ms (0.996) | 4.5 mg | Pass |
| `frost_explosion` | 11.83 / 15.77 **over** | `l0` | 1 / 0 | 180 MB | -0.02 ms (0.966) | 3.4 mg | Over budget (D2/D9) |
| `gratitude_burst` | 5.83 / 5.79 | `l0` | 0 / 0 | 138 MB | -0.02 ms (1.000) | 2.7 mg | Pass |
| `hat_trick` | 7.24 / 7.30 | `l0` | 0 / 0 | 161 MB | +0.00 ms (0.959) | 3.0 mg | Pass |
| `heart_explosion` | 4.87 / 4.69 | `l0` | 0 / 0 | 132 MB | -0.02 ms (0.999) | 6.0 mg | Pass |
| `heartbreak` | 3.54 / 3.57 | `l0` | 0 / 0 | 144 MB | +0.00 ms (0.992) | 8.5 mg | Pass |
| `inferno_burst` | 14.33 / 13.32 **over** | `l1` | 0 / 0 | 169 MB | +0.00 ms (0.998) | 7.9 mg | Over budget (D2/D9) |
| `kiss_burst` | 5.58 / 5.51 | `l0` | 0 / 0 | 132 MB | -0.02 ms (0.997) | 3.6 mg | Pass |
| `laugh_explosion` | 4.42 / 4.19 | `l0` | 0 / 0 | 134 MB | +0.00 ms (0.996) | 3.1 mg | Pass |
| `lightning_strike` | 16.12 / 16.34 **over** | `l0` | 1 / 6 | 267 MB | +0.00 ms (0.994) | 7.8 mg | Over budget (D2/D9/D10) |
| `love_support` | 3.26 / 2.56 | `l0` | 0 / 0 | 133 MB | +0.00 ms (0.999) | 2.5 mg | Pass, touch weak (D4) |
| `meteor_impact` | 13.43 / 14.41 **over** | `l1` | 0 / 0 | 198 MB | +0.00 ms (0.996) | 6.8 mg | Over budget (D2/D9) |
| `mind_blown` | 12.53 / 12.99 **over** | `l0` | 0 / 0 | 137 MB | -0.02 ms (1.000) | 7.8 mg | Over budget (D2/D9) |
| `money_rain` | 4.86 / 5.04 | `l0` | 0 / 0 | 148 MB | +0.00 ms (0.996) | 3.9 mg | Pass |
| `rage_burst` | 10.42 / 10.50 **over** | `l1` | 0 / 0 | 145 MB | -0.02 ms (0.996) | 8.0 mg | Over budget (D2/D9) |
| `red_envelope_rain` | 5.34 / 5.32 | `l0` | 0 / 0 | 130 MB | -0.02 ms (0.999) | 2.8 mg | Pass |
| `rocket_launch` | 15.48 / 16.25 **over** | `l0` | 1 / 2 | 304 MB | +0.00 ms (0.998) | 4.2 mg | Over budget (D2/D9/D10) |
| `rose_gift` | 3.54 / 3.06 | `l0` | 0 / 0 | 160 MB | -0.02 ms (0.999) | 2.2 mg | Pass, touch weak (D4) |
| `royal_crown` | 6.17 / 5.60 | `l0` | 0 / 0 | 158 MB | -0.02 ms (0.998) | 2.7 mg | Pass |
| `surprise_party` | 6.13 / 6.13 | `l0` | 0 / 0 | 149 MB | -0.02 ms (0.991) | 4.9 mg | Pass |
| `tidal_wave` | 11.10 / 9.97 **over** | `l1` | 0 / 0 | 154 MB | +0.00 ms (0.994) | 3.2 mg | Over budget (D2/D9) |
| `tornado_chaos` | 12.30 / 11.64 **over** | `l1` | 0 / 2 | 158 MB | +0.00 ms (0.994) | 3.3 mg | Over budget (D2/D9) |
| `victory_burst` | 9.34 / 9.51 **over** | `l1` | 0 / 0 | 145 MB | -0.04 ms (0.972) | 4.9 mg | Over budget (D2/D9) |
| `warm_hug` | 3.51 / 3.54 | `l0` | 0 / 0 | 133 MB | +0.00 ms (1.000) | 6.5 mg | Pass |
| `wilting_rose` | 6.52 / 6.52 | `l0` | 0 / 0 | 159 MB | +0.00 ms (0.997) | 2.0 mg | Pass, touch weak (D4) |

## Outstanding decisions

| | Decision or action | Who | Blocks release |
|---|---|---|---|
| 1 | Finish the human review on the installed iPhone 16 harness (hand button, normal volume): 10 blind touch questions, then 34 recipe cards | You | **Yes** |
| 2 | Decide next step for remaining 14 over-budget recipes (**D9**: e.g. trim particle/smoke counts in `recipes/library/*.v5.json` or accept `l1` on the 7 heaviest) and remaining transient memory spikes (**D10**: `fire_and_ice_fight` / `rocket_launch` / `lightning_strike`) | Engineering + You | **Yes** |
| 3 | Listen to all 34 shows on speaker and headphones (ADR-0049 `gap.room`) | You | Yes (audio quality) |
| 4 | ADR-0043 3× resolution policy: earned 3× never triggers on catalogue recipes (`D11`), and unconditional 3× blows past 60 Hz on heavy shows | You | No (keep 2× default) |
| 5 | `ai.battery_bolt` proposal and ADR-0054 HDR proposal | You | No |
| 6 | Test a slower supported phone (ADR-0016 reference) | Open | Recommended before release |

Historical 2026-12-19 data (D1 swell fix, D6 ring seam, D8 sound-lead fix, speaker microphone timing) stays preserved in [iphone16_2026-12-19.json](evidence/device/iphone16_2026-12-19.json) and [speaker_timing_2026-12-19.json](evidence/device/speaker_timing_2026-12-19.json).
