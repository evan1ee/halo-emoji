# Halo Emoji release acceptance

2026-12-20 · engine and recipes of `951e5f6`, review tooling added with this report · iPhone 16

## Recommendation: do not release yet

The measurements pass, apart from the frame budget. What is missing is people's judgement: no recipe, interaction, scene or proposal has been
reviewed, so none is accepted or rejected.

| Part | Done | Result |
|---|--:|---|
| Recognised by touch alone | 3 of 10 | 0 of 3 right |
| Six interactions without names | 0 of 12 clips | None |
| Recipes | 0 of 34 | None accepted |
| P2 and P3 scenes | 0 of 19 | None |
| Proposals | 0 of 2 | Undecided |
| Architecture decisions | 6 of 6 | [All accepted](#architecture-decisions) |

Answers so far: [review_2026-12-20.json](evidence/device/review/review_2026-12-20.json). How to continue: the hand button in the
[device harness](../../tools/device-harness/README.md).

## Release blockers

1. **The recipe review.** All 34 need a verdict.
2. **A second reviewer.** The [standard](HALO_EMOJI_ACCEPTANCE.md) asks for two people who did not make the effects, scoring anonymous clips.
   The review on the phone is one person's, shows the names, and does not replace that. The clips of round 2 show older recipes and must be rendered again.
3. **The frame budget.** Nine recipes exceed 8 ms in at least one of two sweeps. The standard says 8 ms, so either it or they must change.
   [Costs and choices](HALO_EMOJI_DEVICE_ACCEPTANCE.md#recipes-over-the-budget).

Not blocking, but open: the six interactions (no shipped recipe uses them), a slower phone, and the two proposals.

## Review workflow

The review on the phone asked only about touch. It now covers everything below (*implemented*: `tools/device-harness/Sources/ReviewView.swift`,
`ReviewAnswers.swift`). The three earlier answers are byte for byte the same after two installs. A file that cannot be read is set aside, never replaced.

## Recognised by touch alone

| Played | Taken for |
|---|---|
| `lightning_strike` | `crying_rain` |
| `laugh_explosion` | `disco_dancer` |
| `bomb_explosion` | `heart_explosion` |

Three answers are too few to conclude from, but none was right. If the other seven go the same way, touch alone does not tell these effects apart.

## Recipes

"Known" comes from [measurements](HALO_EMOJI_DEVICE_ACCEPTANCE.md#per-recipe), not from a viewer. No recipe was changed.

| Recipe | Review | Known |
|---|---|---|
| `bomb_explosion` | Not reviewed | Over the frame budget (11.0 ms); touch not recognised in the one blind try |
| `celebration_burst` | Not reviewed | Nothing |
| `crying_rain` | Not reviewed | Touch may be too weak to feel |
| `diamond_glory` | Not reviewed | Touch may be too weak to feel |
| `disco_dancer` | Not reviewed | Nothing |
| `emoji_fight` | Not reviewed | Over the frame budget (8.0 ms) |
| `energy_shield` | Not reviewed | Nothing |
| `fire_and_ice_fight` | Not reviewed | Over the frame budget (8.3 ms) |
| `firecracker_burst` | Not reviewed | Has a proposal |
| `firework_burst` | Not reviewed | Nothing |
| `frost_explosion` | Not reviewed | Over the frame budget (8.7 ms) |
| `gratitude_burst` | Not reviewed | Nothing |
| `hat_trick` | Not reviewed | Touch strength not measured |
| `heart_explosion` | Not reviewed | Nothing |
| `heartbreak` | Not reviewed | Nothing |
| `inferno_burst` | Not reviewed | Nothing |
| `kiss_burst` | Not reviewed | Nothing |
| `laugh_explosion` | Not reviewed | Touch not recognised in the one blind try |
| `lightning_strike` | Not reviewed | Over the frame budget (11.0 ms); touch not recognised in the one blind try |
| `love_support` | Not reviewed | Touch may be too weak to feel |
| `meteor_impact` | Not reviewed | Over the frame budget (9.3 ms) |
| `mind_blown` | Not reviewed | Over the frame budget (9.5 ms) |
| `money_rain` | Not reviewed | Nothing |
| `rage_burst` | Not reviewed | Nothing |
| `red_envelope_rain` | Not reviewed | Nothing |
| `rocket_launch` | Not reviewed | Over the frame budget (8.8 ms) |
| `rose_gift` | Not reviewed | Nothing |
| `royal_crown` | Not reviewed | Nothing |
| `surprise_party` | Not reviewed | Nothing |
| `tidal_wave` | Not reviewed | Over the frame budget (8.1 ms) |
| `tornado_chaos` | Not reviewed | Nothing |
| `victory_burst` | Not reviewed | Nothing |
| `warm_hug` | Not reviewed | Nothing |
| `wilting_rose` | Not reviewed | Nothing |

## Sound and touch

- **Measured:** sound leaves on time in all 34 recipes; touch starts about 7 ms after its moment.
- **Not judged:** whether any sound fits, or any touch feels right. The phone's volume read 0 at the last check; the review warns when it is down.
- **Likely weak:** the touches of `crying_rain`, `diamond_glory` and `love_support` barely move the phone.
- **Hard to tell apart:** the impact styles `light`, `medium` and `rigid` move the phone alike. They differ only in sharpness.
- **Fixed:** touches beyond the 28 a show plays, or the 8 with curves, were dropped without a warning. The validator now warns. No shipped recipe or draft reaches either limit.

## Interactions

Twelve silent clips, each interaction twice with another cast and mirrored, all with a cast of three. `merge` and
`split` hide part of theirs until the hand-over, so there the number on screen at the start is a clue. Not yet answered.

## P2 and P3 scenes

Scenes are tests of the engine, not products. The notes are an engineering reading of five still frames each, to say where to look first. They are not a verdict.

| Scene | Sound, touch | Look first at |
|---|---|---|
| `bloom`, `wings`, `fan`, `lotus` | None | Nothing stands out |
| `frost` | None | Once grown, the crystals only stand there |
| `splash` | Both | The splash is a few drops, not a crown |
| `rain` | Sound | Nothing stands out |
| `rebirth` | Sound | The dragon's egg hatches a chick, so the story may confuse |
| `portal` | None | **Weak:** the portals look like two flat pentagons, not openings |
| `flyin`, `campfire` | None | Nothing stands out |
| `flyby` | Both | **Weak picture:** a small rocket on black. It rests on its sound |
| `lagoon` | None | Crowded: water, bubbles, a window and two animals |
| `balloon` | Touch | Nothing stands out |
| `pinata` | Sound | Nothing stands out |
| `kite`, `leash`, `angler` | None | Nothing stands out |
| `tail` | None | The tail is often hidden behind the face |

Only 5 of the 19 have sound and 3 have touch, so these scenes can say little about either.

## Proposals

Neither is applied. The review plays both versions as A and B and says which is which only after a choice.

| Proposal | For | Against | Recommendation | Decision |
|---|---|---|---|---|
| [Firecracker](evidence/p1/drafts/firecracker_burst_proposal.v5.json) | Same moments, 9% smaller file | Sparks fall differently; a viewer gains nothing; the recipe is frozen and has no defect | **Reject** | Pending |
| [Battery and bolt](evidence/device/drafts/battery_bolt_proposal.v5.json) | Its lightning reaches the battery, which is the story | None found. It stays a draft | **Approve** | Pending |

## Architecture decisions

Each was checked against the code, its tests and the recorded evidence. Accepting one settles how the engine works, not whether an effect is good.

| ADR | Result | Found |
|---|---|---|
| [0033](../decisions/ADR-0033-expressive-capability-catalog.md) Catalog graded by execution | Accepted | Its rule "no silent loss" was broken by the touch limits; fixed |
| [0034](../decisions/ADR-0034-layers-attached-to-characters-and-events.md) Attached layers | Accepted | Matches |
| [0035](../decisions/ADR-0035-scenes-that-attach-repeat-and-react.md) Attach, repeat, react | Accepted | Matches. Recognition of the six hand-overs stays open |
| [0036](../decisions/ADR-0036-filled-growth.md) Filled growth | Accepted | Matches |
| [0037](../decisions/ADR-0037-scenes-that-cut-collide-flow-and-change.md) Cut, collide, flow | Accepted | Text corrected: only Debug builds check the rewritten shaders |
| [0038](../decisions/ADR-0038-jointed-bodies.md) Jointed bodies | Accepted | Matches |
