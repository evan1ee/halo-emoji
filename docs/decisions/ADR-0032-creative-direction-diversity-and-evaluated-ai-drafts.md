# ADR-0032: Creative direction, diversity measurement and evaluated AI drafts

- **Status:** Accepted
- **Date:** 2026-12-18
- **Extends:** [ADR-0029](ADR-0029-claude-code-authoring-skill-and-mcp.md) (Claude Code authoring through a Skill
  and a local MCP server)

## Context

ADR-0029 gave Claude Code a Skill and an MCP server that validate, inspect and render recipes. An audit of that
workflow against the code found five gaps:

1. **Homogenisation had no measure.** The [identity audit](../audit/HALO_EMOJI_RECIPE_IDENTITY_AUDIT.md) found the old
   catalogue collapsing into a few looks (golden halo, shockwave-ring climax, falling from the top). The tools could not
   tell an AI author that a new recipe repeated one of them, or that it cloned a library recipe with the glyph swapped.
2. **Quality stopped at technical gates.** `render_recipe` applied the visual gates (Q1, Q2, Q4) and the budget. No
   tool judged timing, emoji identity, composition or sound design, and none pointed at the recipe paths to change.
3. **The Skill steered toward the wrong vocabulary.** It pushed `expressions`, `actions` and `fx`; the 30 library
   recipes are built from `visual.layers`, character keyframes and audio/haptic tracks, which the Skill never taught.
4. **Editing and comparison were missing.** Authors rewrote whole recipes to change one value, and versions could not
   be compared.
5. **Publishing broke the repository gate.** `publish_recipe` defaulted to `recipes/library`, where a recipe also needs a
   catalogue entry, a CatalogueV5 mirror and committed frame evidence, so a successful publish failed `npm run check`.
   The renderer host was also chosen by existence rather than freshness: a stale or debug build (about 12 s per render
   against about 1 s for release) could be used without warning.

## Decision

1. **Recipe fingerprints and a diversity verdict.**
   *Implemented:* `tools/spec-check/src/fingerprint.mjs`.
   A fingerprint describes how a recipe performs, not which emoji it casts. It has eight facets: motion, vocabulary
   (shapes and looks), spatial, temporal, audio (with sound families), haptic, palette and text. A 16-bin rendered
   energy signature is added when frame metrics exist. Archetype detectors name the retired anti-patterns, with the
   recipe paths that cause them: `ring-flash-climax`, `static-centred-hero`, `sparkle-halo`, `screen-rain`,
   `no-anticipation`, `long-silent-fade` and `flat-hero`. Composition similarity of 0.80 or more is a **duplicate**;
   0.70 or more is **similar**.
   The thresholds were calibrated on the library and the pre-audit catalogue (git `002fa58`, kept as a test fixture):
   - The nearest pair of distinct library recipes is 0.654.
   - Value-perturbed variants score at least 0.856; glyph-swapped clones score 1.0.
   - The library has no collection habits; the pre-audit catalogue shows four.

   These are proposed thresholds and are revisited as the catalogue grows.
2. **Evidence-based quality evaluation with no averaging past a failure.**
   *Implemented:* `tools/spec-check/src/creative-quality.mjs`.
   - **Technical gates T1–T11** each block on their own: validity, iOS playability, compile, budget, visual gates in
     dark and light, plan and render determinism, variation stability, flash comfort (≤ 0.2), A/V sync (≤ 0.06 s),
     preferences and wire size.
   - **Seven creative dimensions:** emoji identity, motion, temporal arc, visual impact, composition, sensory and
     originality. Each is scored 0–5 from five checks on the compiled plan and the rendered frames. No dimension may
     fall below 2, and the mean must reach 3.2.
   - **Findings point at fixes.** Every failed check names the responsible recipe paths and a refinement strategy.
   - **Diversity can block.** A duplicate blocks. A similar recipe blocks unless its nearest neighbour is in
     `meta.lineage`, which marks a deliberate remix.
   - **Blind recognisability stays human.** Whether an effect reads as its idea with the name hidden (AGENTS.md
     rule 5) cannot be scored automatically, and every evaluation says so.
3. **A complete, composable MCP surface (13 tools).**
   *Implemented:* `tools/mcp-server/src/tools.mjs` and `tools/mcp-server/bin/halo-emoji-mcp.mjs`.
   - **Discovery:** `list_capabilities` (with notes, evidence and library usage), `get_recipe_schema` (per
     definition), `list_showcase_examples` and `get_reference_recipe`.
   - **Authoring:** `patch_recipe` applies RFC 6902 patches and keeps `requires` in sync.
   - **Checking and rendering:** `validate_recipe`, `hash_recipe`, `inspect_plan` (which now reports compiled flashes
     and shakes) and `render_recipe`.
   - **Judging:** `fingerprint_recipe`, `evaluate_recipe` (the whole acceptance pipeline in one call) and
     `compare_recipes`.
   - **Delivery:** `publish_recipe`.

   Every tool declares a strict input schema. A bad input returns an `isError` result with details; an unknown tool,
   a malformed request or an unknown method returns a JSON-RPC error (MCP 2025-11-25); results carry
   `structuredContent`. Schema errors are summarised so a type-discriminated `oneOf` reports only the branch the recipe
   chose (`summarizeSchemaErrors` in `tools/spec-check/src/load.mjs`). The renderer host prefers a fresh release build,
   flags a binary older than the Swift sources as stale, and can be overridden with `HALO_RENDER_BIN`.
4. **AI output lands in `recipes/drafts`, evaluated and reported.** `publish_recipe` writes there by default, and only
   for the exact bytes of an accepted evaluation. It writes `<id>.v5.json` and `<id>.report.json`. The report records
   the prompt summary, gates, scores and diversity verdict; it holds no machine paths, and the raw prompt never goes
   into the recipe (AGENTS.md rule 4).
   Publishing to `library` or `examples` still needs `humanApproved: true`, which an AI never sets. A library publish
   also returns the follow-up work the catalogue needs.
   `npm run check` (check 14) holds every draft to these rules:
   - it validates;
   - it carries a matching, accepted report;
   - it does not duplicate the library or an earlier draft.

   Once there are three drafts or more, the set as a whole must show no collection habits.
5. **The Skill is a creative director, not a schema tutor.** *Implemented:* `.claude/skills/halo-emoji-author/`
   (`SKILL.md`, `references/creative-direction.md`, `references/refinement.md`). Its pipeline runs: brief, three
   directions, beat sheet, discovery through MCP, composition with `patch_recipe`, evaluation, frame review, targeted
   refinement (at most four passes, then a new direction), acceptance and delivery to drafts. The user is never asked a
   technical question. Technical truth stays in code, schemas and tool outputs; the Skill holds creative knowledge only.
6. **An end-to-end prompt suite proves the workflow.**
   *Implemented:* `tools/mcp-server/test/e2e/prompts.json` and `tools/mcp-server/test/e2e-prompts.test.mjs`.
   The suite has 26 prompts:
   - four each for physical/destructive, celebration, emotional, nature, magical and character effects;
   - a second 🎆 prompt with the opposite intention;
   - one open "surprise me" prompt.

   Each prompt was authored through the Skill and the tools. The suite re-evaluates every draft through the full
   render pipeline. It checks that each draft's report matches its bytes and prompt, that every draft is distinct from
   the library and the other drafts, and that same-emoji and same-category contrasts differ.

## Consequences

- An AI author gets a measured answer to "is this new, and is it good?", with the paths to change. A recipe that clones
  the library, or repeats a retired look, is refused before it reaches a person.
- `npm run check` stays green after an AI publish, because drafts have their own place and rules.
- The scores are heuristics over plan and render evidence. They catch structural and timing weaknesses; they do not
  replace the human acceptance in [HALO_EMOJI_ACCEPTANCE](../quality/HALO_EMOJI_ACCEPTANCE.md). Some checks are
  deliberately conservative: haptics and sound are expected on the rendered peak, and peak coverage is measured in
  lit pixels. Quiet, intimate effects can score 4 where 5 would be wrong for them.
- The thresholds are calibrated on today's catalogue and are revisited as it grows.
- The open-prompt surprise, and the interpretation of a brief, depend on the model running the Skill. The node tests
  verify the tools and the delivered drafts, not the model's choices.

## Alternatives considered

- **Random variety injection** (shuffle shapes, palettes and timings to look different). Rejected: it produces
  difference without intention, and the fingerprint would rightly call the results noise around the same structure.
- **Image-only similarity** (compare rendered frames). Rejected as the primary measure: two different shows can light
  the same pixels, and one recipe renders differently per seed. The rendered signature is a 15% supplement.
- **A single averaged quality score.** Rejected: a high mean must never hide a failed technical gate or one collapsed
  dimension.
