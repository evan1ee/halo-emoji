---
name: halo-emoji-author
description: Author and validate declarative Halo Emoji Schema 5 recipes via the local halo-emoji-mcp server.
---

# Halo Emoji Recipe Authoring Skill

Author declarative **Schema 5** JSON recipes (`"format": "halo-emoji.recipe"`, `"schema": 5`) using the local `halo-emoji-mcp` tools. Schemas and `validate_recipe` enforce structure, native emoji constraints, `assets: []`, duration ≤ 5.0 s, and capability registration.

## Workflow
1. **Brief:** Define the core emotion, narrative arc, and target blind recognizability (recognizable with title/description hidden).
2. **Discover:** Call `list_capabilities` (by kind: `emoji`, `expression`, `fx`, `interaction-action`, `sound`, `haptic`) and `list_showcase_examples`.
3. **Compose:**
   - Assign native emoji `characters[]` with clear staging, roles, and `enter`/`exit` transitions.
   - Layer reusable `expressions[]`, multi-character `actions[]` (chaining via `emits` + `{ "on": "<eventId>", "offset": ... }`), and procedural `fx[]`.
   - Bind optional/preferred `audio.tracks` and `haptics.tracks` to peak/contact events.
   - Declare `requires.registry`, `requires.capabilities`, and a safe `requires.fallback`.
4. **Verify:** Call `validate_recipe` until `ok: true` and `playable.ios: true`. Call `hash_recipe` when sharing (≤ 32 KB canonical JSON).
5. **Taste check:** Confirm all 6 criteria (`emoji_quality`, `expression_quality`, `fx_quality`, `interaction_quality`, `recipe_quality`, `blind_recognizability`).
