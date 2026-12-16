# Halo Emoji Quality & Acceptance Standard

**Status:** Implemented (automated gates & rubric in `tools/spec-check`); physical-device acceptance runs target iPhone 16 (ADR-0016, ADR-0030).

## Core Principle

> **An effect must remain recognizable even when its recipe name and description are hidden.**

Quantity never overrides visual, emotional, or interaction quality (`AGENTS.md` Rule 16).

## Automated Gates (`tools/spec-check/src/visual-gates.mjs`)

| Gate | Measure | Pass Condition |
|---|---|---|
| **Q1** | Stage energy (median mean luma over 20–70% of duration) | ≥ 0.018 (emoji-centered stage; calibrated via `HaloFXRender`) |
| **Q2** | Dead air (share of frames between 0.3 s and 75% duration with < 1% lit) | ≤ 0.15 |
| **Q4a** | No custom clip-art illustrations | Zero deprecated `shape.emblem.*` layers; `assets` is empty (`[]`) |
| **Q4b** | Native emoji presence & framing | Rendered native emoji height ≥ 48 px on 390 pt stage; zero edge clipping |

## 5-Dimension Blind Human Review (`tools/spec-check/src/review.mjs`)

Two non-author reviewers score anonymous 60 FPS renders (Dark & Light themes) from 1–5 on `HALO_EMOJI_CRITERIA` (minimum ≥ 3 per criterion, mean ≥ 4):

1. **Emoji Quality (`emoji_quality`):** Native glyph crispness, character identity, clear visual hierarchy over FX.
2. **Expression Quality (`expression_quality`):** Emotional readability, smooth transitions, natural squash/stretch and overlay cues.
3. **FX Quality (`fx_quality`):** Procedural impact, cohesion, particle/pass polish, budget compliance.
4. **Interaction Quality (`interaction_quality`):** Clear choreography, contact/collision alignment, timely reactions.
5. **Recipe Quality (`recipe_quality`):** Narrative clarity, pacing, audio/haptic sync, deterministic replay.
6. **Blind Recognizability (`blind_recognizability`):** Reviewer identifies the intended emotion/experience without seeing the recipe name or summary.

## Performance & Accessibility Acceptance

- **iPhone 16 reference (ADR-0016):** 60 FPS sustained (p95 frame time ≤ 8 ms, zero hitches) verified via `tools/device-harness`.
- **Deterministic replay:** Identical recipe + seed + stage size produces identical `CharacterTrack`s, `EventTable`, particle counts, audio cues, and haptic beats (`RecipeV5IngressTests.swift`).
- **Accessibility & reader's choice:** Graceful Reduce Motion fallback and full visual playback when sound or haptics are disabled (`AGENTS.md` Rule 7).
