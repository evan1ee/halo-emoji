---
name: halo-emoji-author
description: Author, validate, visually inspect, and publish declarative Halo Emoji Schema 5 recipes via the local halo-emoji-mcp server.
---

# Halo Emoji Recipe Authoring Skill

Author declarative **Schema 5** JSON recipes (`"format": "halo-emoji.recipe"`, `"schema": 5`) using the local `halo-emoji-mcp` tools. Schemas, `validate_recipe`, and `HaloFXRender` enforce structure, native emoji constraints, `assets: []`, duration ≤ 5.0 s, capability registration, `EffectBudget`, and automated visual gates (`Q1`, `Q2`, `Q4a`, `Q4b`).

## Workflow
1. **Brief:** Define the core emotion, narrative arc, and target blind recognizability (recognizable with title/description hidden).
2. **Discover:** Call `list_capabilities` (by kind: `emoji`, `expression`, `fx`, `interaction-action`, `sound`, `haptic`) and `list_showcase_examples`.
3. **Compose:**
   - Assign native emoji `characters[]` with clear staging, roles, and `enter`/`exit` transitions.
   - Layer reusable `expressions[]`, multi-character `actions[]` (chaining via `emits` + `{ "on": "<eventId>", "offset": ... }`), procedural `fx[]`, and optional `visual.layers[]` for physics-rich effects (e.g., spherical fireworks).
   - **Always include topic-matched message support (`visual.text`)** — whenever a user describes a Halo Emoji, automatically design `visual.text` and declare `"text.formation"` in `requires.capabilities`:
     - **Position (`position`: `"top" | "center" | "bottom"` and/or exact `anchorY`: `0.18…0.82`):** Place the message in clean negative space so it never collides with the hero characters or peak FX (e.g., `"position": "bottom"` / `anchorY: 0.66–0.74` for upper-sky effects like fireworks or rain; `"position": "top"` / `anchorY: 0.24–0.30` for center/lower clashes like fights, hugs, or ground launches; `"position": "center"` / `anchorY: 0.43` when framed by a perimeter).
     - **Reveal timing (`delay`: `0…2.5` s):** Sync message assembly with the effect's dramatic beat (e.g., `0.45` s as the main firework bursts or clash peaks).
     - **Appearance & display (`shape`, `spawn`, `hold`, `disperse`, `colors`, `additive`, `minBackdrop`):** Match the topic's material, physics, and palette (e.g., fireworks → `spark`/`burst`/`shimmer`/`crackle` additive; fire → `ember`/`bottom`/`heatRise`/`emberAscend` additive; ice → `crystal`/`edgeFreeze`/`freezeLock`/`shatter`; love → `heart`/`swirl`/`heartbeat`/`floatUp`; celebration → `confetti`/`corners`/`gentleBob`/`flutterDown`).
   - Bind optional/preferred `audio.tracks` and `haptics.tracks` to peak/contact events.
   - Declare `requires.registry`, `requires.capabilities`, and a safe `requires.fallback`.
4. **Validate & Inspect Plan:** Call `validate_recipe` until `ok: true`, `playable.ios: true`, and `warnings` is empty, then call `inspect_plan` to confirm the Swift `EffectRecipeReader` + `EffectScript` compilation, character tracks, and `EffectBudget` pass.
5. **Render & Visual Inspection (Mandatory, ADR-0029 §6):** Call `render_recipe` to render keyframes through the real `HaloFXRender` engine host and evaluate automated visual gates (`Q1` energy, `Q2` dead air, `Q4a` no clip-art emblems/assets, `Q4b` native emoji legibility ≥ 48 px and zero clipping). Inspect the returned keyframe PNGs and iterate until both the gates and visual polish pass.
6. **Taste Check & Gated Publish (ADR-0029 §7):** Confirm all 6 criteria (`emoji_quality`, `expression_quality`, `fx_quality`, `interaction_quality`, `recipe_quality`, `blind_recognizability`), add `meta.author` and `meta.sharing` (≤ 32 KB canonical JSON), and call `publish_recipe` only after explicit human approval (`humanApproved: true`).
