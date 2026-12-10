# Effect Acceptance Tests

## Purpose

The tests every effect must pass before it enters the release catalogue
([ADR-0025](../decisions/ADR-0025-curated-first-release-catalogue.md)). They apply to the candidates from the
[Effect Quality Audit](../audit/EFFECT_QUALITY_AUDIT.md), to redesigned effects and to new ones. Archived effects are
not tested and carry no guarantee ([ADR-0026](../decisions/ADR-0026-archive-without-compatibility.md)).

An effect is accepted when **every** test below passes, on the build that will ship. A failure means redesign or
replacement, never an exception. The record of each run (build, device, result, reviewer) is kept next to the
effect's entry in the release catalogue.

How an effect gets here, from brief to accepted record: [EFFECT_QUALITY_PROCESS](EFFECT_QUALITY_PROCESS.md) (proposed).

Status column: **implemented** (with a source path), **specified** (defined here, tooling to build), **proposed**
(the number needs agreement).

## Visual

| Id | Test | Pass when | Status |
|---|---|---|---|
| V1 | Human review on video (Gate D, extended) | Two reviewers who did not author the effect watch it at 60 FPS, Dark and Light, at chat size and full screen, with its two nearest neighbours. Each scores it ≥ 4 on the audit's visual scale, and their one-sentence descriptions differ from the neighbours' | specified (Gate D from Halo's diversity guidelines; the video harness is new) |
| V2 | Light Mode stands on its own | Legible and attractive on a light background without depending on a dark veil | specified |
| V3 | Distinct from the rest of the release | Rendered census (Gate A) similarity to every other release effect < 0.85 in both themes; temporal fingerprint (Gate B) once built | Gate A implemented (`packages/ios/Tests/HaloFXTests/EffectSimilarityCensusTests.swift`); Gate B specified |
| V4 | No artefacts | Frame-by-frame review of the whole show at 3 seeds and 3 intensities: no popping, clipping, stray discs or empty frames | specified |
| V5 | Reduce Motion | With Reduce Motion the effect is not shown and its fallback sentence carries the message (today's behaviour, `packages/ios/Sources/HaloFXUI/EffectPlayer.swift`); a reduced variant, if one is added, passes V1 | behaviour implemented; variant review specified |

## Performance

| Id | Test | Pass when | Status |
|---|---|---|---|
| P1 | 60 FPS on the reference device | iPhone 13, `mobile` tier, on screen: p95 effect work ≤ 8 ms and no hitch longer than one frame (`XCTHitchMetric`) over 10 plays ([ADR-0016](../decisions/ADR-0016-platform-minimums-and-performance-targets.md)) | specified (M2 device gate) |
| P2 | 120 FPS only when earned | The 120 FPS opt-in is enabled for the effect only if p95 ≤ 4 ms on a ProMotion device | specified |
| P3 | Within budget at every tier | Peak particles, soft fill and track samples within `EffectBudget` for `mobile`, `high` and `experimental` | implemented (`packages/ios/Sources/HaloFXCore/Modules/EffectBudget.swift`) |
| P4 | Sustained play | 10 plays back to back cause no tier downgrade and no thermal state above `fair` | proposed |
| P5 | Fallback rate | Under Low Power Mode at 30 FPS the effect still passes V1 at score ≥ 3 | proposed |

## Functional

| Id | Test | Pass when | Status |
|---|---|---|---|
| F1 | Determinism | Golden plan hashes for the conformance seed set are identical across runs and builds ([AGENTS](../../AGENTS.md) rule 3) | specified (M1 plan-hash baseline) |
| F2 | Lifecycle | Ends within 5 s; `stop` at any time leaves no layer, sound or haptic running | duration implemented (`EffectPlayer.maximumDuration`); `stop` specified |
| F3 | Sound and haptics are optional | Correct with sound off, haptics off, both off; haptics within the registry limits (≤ 28 events, spacing ≥ 0.045 s) | limits implemented (`EffectHapticsEngine`); the matrix specified |
| F4 | Multimodal sync | Audio within ±20 ms and haptics within ±30 ms of the visual beat at p95 on the reference devices ([CROSS_MODAL_SYNCHRONIZATION](../multimodal/CROSS_MODAL_SYNCHRONIZATION.md)) | specified (M2 probes) |
| F5 | Complete sensory design | At least one sound cue on each main beat and at least two haptic events, so the effect is not picture-only | proposed (the audit's "sensory design pass") |
| F6 | Fallback | On a device or runtime missing a capability, the declared fallback plays and the reason is reported (rule 4) | specified |
| F7 | Accessibility | The fallback sentence is read by VoiceOver; nothing flashes more than 3 times per second | specified |
| F8 | Cross-platform | Where the effect ships on the web, plan-hash parity with iOS (level 2, [CROSS_PLATFORM_VALIDATION](CROSS_PLATFORM_VALIDATION.md)) | specified (M3) |
