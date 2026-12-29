# Halo Emoji release acceptance

2026-12-29 · v0.7.0 (`1203df0`) + D9/D10 optimizations · iPhone 16 (`iPhone17,3`, iOS `27.2.1`)

## Recommendation: do not release yet

Determinism, 60 fps display pacing (`60.09 fps` median), digital audio output timing, mid-show toggle isolation, Canvas fallback stability, focus pull, and 120 s looping endurance all pass on iPhone 16. The D9/D10 optimization pass improved **27 of 34** recipes, reduced over-budget recipes from `17` to **`14`**, dropped `l1` step-downs from `8` to **`7`**, and lowered sweep peak memory from `449.3` to **`323.7 MB`**. Release remains blocked by missing human review **and** remaining heavy-recipe frame/memory spikes vs `2026-12-19`.

| Part | Done | Result |
|---|--:|---|
| Recognised by touch alone | 3 of 10 | 0 of 3 right (unchanged on phone) |
| Six interactions without names | 0 of 12 clips | None |
| Recipes | 0 of 34 | None accepted |
| P2 and P3 scenes | 0 of 19 | None |
| Proposals | 0 of 2 | Undecided |
| Architecture decisions (0033–0038) | 6 of 6 | [All accepted](#architecture-decisions) |
| On-device P4–P6 measurements | 2026-12-29 | [Complete](HALO_EMOJI_DEVICE_ACCEPTANCE.md#v070-p4p6-measurements) |

Answers so far: [review_2026-12-20.json](evidence/device/review/review_2026-12-20.json) (confirmed byte-for-byte identical when pulled on 2026-12-29). How to continue: the hand button in the [device harness](../../tools/device-harness/README.md) (already updated and installed on the iPhone 16).

## Release blockers

1. **The recipe review.** All 34 need a verdict.
2. **A second reviewer.** The [standard](HALO_EMOJI_ACCEPTANCE.md) asks for two people who did not make the effects, scoring anonymous clips. The review on the phone is one person's, shows the names, and does not replace that.
3. **Remaining v0.7.0 frame-budget and memory pressure (D9, D10).** After optimizations, **14 of 34 recipes exceed 8 ms** in both sweeps (down from 17 pre-fix, up from 9 on `2026-12-19`), **7 step down to `l1`** (down from 8, up from 0), `bomb_explosion` drops to `53.7 fps`, and transient resident memory spikes up to **`323.7 MB`** in sweeps and **`455.8 MB`** in endurance (down from `449.3 / 505.1 MB`). Earned 3× (`sharp`, ADR-0043) never triggers on any catalogue recipe. [Costs and choices](HALO_EMOJI_DEVICE_ACCEPTANCE.md#recipes-over-the-budget).

Not blocking, but open: listening check for ADR-0049 rooms & loudness, the six interactions (no shipped recipe uses them), a slower phone, the two proposals, and ADR-0054 HDR.

## Review workflow

`HaloFXDeviceHarness` was rebuilt with the D9/D10 optimizations and installed **over** the existing app on 2026-12-29; `Documents/acceptance/review.json` stayed byte-for-byte intact.

## Recognised by touch alone

| Played | Taken for |
|---|---|
| `lightning_strike` | `crying_rain` |
| `laugh_explosion` | `disco_dancer` |
| `bomb_explosion` | `heart_explosion` |

Three answers are too few to conclude from, but none was right.

## Recipes

"Known" comes from [2026-12-29 final iPhone 16 measurements](HALO_EMOJI_DEVICE_ACCEPTANCE.md#per-recipe), not from a viewer.

| Recipe | Review | Known |
|---|---|---|
| `bomb_explosion` | Not reviewed | Over budget (16.41 / 15.50 ms, `l1`, 0 hitches, 10 late); touch not recognised in blind try |
| `celebration_burst` | Not reviewed | Under budget (3.73 / 3.35 ms, 1 late frame) |
| `crying_rain` | Not reviewed | Under budget (6.99 / 6.81 ms); touch weak (2.2 mg) |
| `diamond_glory` | Not reviewed | Under budget (5.96 / 5.93 ms); touch weak (2.4 mg) |
| `disco_dancer` | Not reviewed | Slightly over budget (8.56 / 8.46 ms, `l0`) |
| `emoji_fight` | Not reviewed | Under budget (6.38 / 6.51 ms, 1 late frame) |
| `energy_shield` | Not reviewed | Under budget (7.28 / 6.69 ms) |
| `fire_and_ice_fight` | Not reviewed | Over budget (18.69 / 16.75 ms, 5 hitches, 324 MB peak; 456 MB endurance) |
| `firecracker_burst` | Not reviewed | Over budget (9.51 / 9.64 ms); has a proposal |
| `firework_burst` | Not reviewed | Under budget (6.02 / 6.03 ms, 2 late frames) |
| `frost_explosion` | Not reviewed | Over budget (11.83 / 15.77 ms, 1 hitch, 180 MB peak) |
| `gratitude_burst` | Not reviewed | Under budget (5.83 / 5.79 ms) |
| `hat_trick` | Not reviewed | Under budget (7.24 / 7.30 ms) |
| `heart_explosion` | Not reviewed | Under budget (4.87 / 4.69 ms) |
| `heartbreak` | Not reviewed | Under budget (3.54 / 3.57 ms) |
| `inferno_burst` | Not reviewed | Over budget (14.33 / 13.32 ms, `l1`) |
| `kiss_burst` | Not reviewed | Under budget (5.58 / 5.51 ms) |
| `laugh_explosion` | Not reviewed | Under budget (4.42 / 4.19 ms); touch not recognised in blind try |
| `lightning_strike` | Not reviewed | Over budget (16.12 / 16.34 ms, 1 hitch, 6 late, 267 MB peak); touch not recognised in blind try |
| `love_support` | Not reviewed | Under budget (3.26 / 2.56 ms); touch weak (2.5 mg) |
| `meteor_impact` | Not reviewed | Over budget (13.43 / 14.41 ms, `l1`) |
| `mind_blown` | Not reviewed | Over budget (12.53 / 12.99 ms) |
| `money_rain` | Not reviewed | Under budget (4.86 / 5.04 ms) |
| `rage_burst` | Not reviewed | Over budget (10.42 / 10.50 ms, `l1`) |
| `red_envelope_rain` | Not reviewed | Under budget (5.34 / 5.32 ms) |
| `rocket_launch` | Not reviewed | Over budget (15.48 / 16.25 ms, 1 hitch, 2 late, 304 MB peak) |
| `rose_gift` | Not reviewed | Under budget (3.54 / 3.06 ms); touch weak (2.2 mg) |
| `royal_crown` | Not reviewed | Under budget (6.17 / 5.60 ms) |
| `surprise_party` | Not reviewed | Under budget (6.13 / 6.13 ms) |
| `tidal_wave` | Not reviewed | Over budget (11.10 / 9.97 ms, `l1`) |
| `tornado_chaos` | Not reviewed | Over budget (12.30 / 11.64 ms, `l1`, 2 late) |
| `victory_burst` | Not reviewed | Over budget (9.34 / 9.51 ms, `l1`) |
| `warm_hug` | Not reviewed | Under budget (3.51 / 3.54 ms) |
| `wilting_rose` | Not reviewed | Under budget (6.52 / 6.52 ms); touch weak (2.0 mg) |

## Sound and touch

- **Measured (2026-12-29, final build):** digital audio output leaves `AVAudioEngine` within **`0.042 ms`** of schedule with **`0` gaps** and correlation **`0.959–1.000`** across all 34 v0.7.0 recipes. Mid-show toggle drops vibration to noise floor cleanly when haptics are disabled.
- **Speaker check:** at `volume: 0.20`, accelerometer-only speaker bursts (`1.69 mg` median) stayed below baseline noise (`1.96 mg` p95); `speaker_timing_2026-12-19.json` (`1.35 ms` early median via mic) remains the reference.
- **Not judged:** whether any sound fits (ADR-0049 rooms & loudness), or any touch feels right.
- **Likely weak:** `wilting_rose` (2.0 mg), `crying_rain` (2.2 mg), `rose_gift` (2.2 mg), `diamond_glory` (2.4 mg), and `love_support` (2.5 mg).
- **Hard to tell apart:** `light`, `medium`, and `rigid` impact styles.

## Interactions

Twelve silent clips, not yet answered.

## P2 and P3 scenes

Not yet reviewed by a person. On `2026-12-29`, `lagoon` (`5.32–6.00 ms`) and `lagoon_focus` (`5.31–5.36 ms`) ran cleanly with 0 hitches and 0 late frames on iPhone 16.

## Proposals

Neither is applied.

| Proposal | For | Against | Recommendation | Decision |
|---|---|---|---|---|
| [Firecracker](evidence/p1/drafts/firecracker_burst_proposal.v5.json) | Same moments, 9% smaller file | Sparks fall differently; a viewer gains nothing | **Reject** | Pending |
| [Battery and bolt](evidence/device/drafts/battery_bolt_proposal.v5.json) | Its lightning reaches the battery, which is the story | None found. It stays a draft | **Approve** | Pending |

## Architecture decisions

| ADR | Result | Found |
|---|---|---|
| [0033](../decisions/ADR-0033-expressive-capability-catalog.md) Catalog graded by execution | Accepted | Matches |
| [0034](../decisions/ADR-0034-layers-attached-to-characters-and-events.md) Attached layers | Accepted | Matches |
| [0035](../decisions/ADR-0035-scenes-that-attach-repeat-and-react.md) Attach, repeat, react | Accepted | Matches. Recognition of the six hand-overs stays open |
| [0036](../decisions/ADR-0036-filled-growth.md) Filled growth | Accepted | Matches |
| [0037](../decisions/ADR-0037-scenes-that-cut-collide-flow-and-change.md) Cut, collide, flow | Accepted | Matches |
| [0038](../decisions/ADR-0038-jointed-bodies.md) Jointed bodies | Accepted | Matches |
