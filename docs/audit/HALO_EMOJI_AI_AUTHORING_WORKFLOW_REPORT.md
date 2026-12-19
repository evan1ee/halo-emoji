# Halo Emoji AI authoring workflow — audit and implementation report

- **Date:** 2026-12-18
- **Decision record:** [ADR-0032](../decisions/ADR-0032-creative-direction-diversity-and-evaluated-ai-drafts.md)
- **Scope:** the `halo-emoji-author` Skill, the local MCP server, the validators, the quality and diversity
  evaluation, delivery of AI output, and the tests around them. All findings were checked against source, not docs.

## 1. Audit findings (before this change)

| Area | Finding | Evidence |
| --- | --- | --- |
| Skill | It taught `expressions`, `actions` and `fx`. The library is built from `visual.layers`, character keyframes and audio/haptic tracks: 0 of 30 library recipes use expressions or actions, and 1 uses `fx`. Shapes, materials, modifiers and passes were never mentioned. `visual.text` was mandatory. | old `.claude/skills/halo-emoji-author/SKILL.md`, `recipes/library/*.v5.json` |
| Diversity | No fingerprint and no similarity measure. Nothing could see the identity audit's clusters (golden halo, ring-flash climax, falling from the top). | [identity audit](HALO_EMOJI_RECIPE_IDENTITY_AUDIT.md) |
| Quality | Only technical gates (Q1, Q2, Q4, budget). No timing, identity, composition or sound judgement, and no pointer to what to change. | `tools/spec-check/src/visual-gates.mjs` |
| MCP surface | 8 tools. Discovery returned ids and summaries only; there was no per-definition schema, no way to read library recipes, and no patch, fingerprint, evaluate or compare tool. Input errors were thrown, not returned as `isError` results. | old `tools/mcp-server/src/tools.mjs` |
| Delivery | `publish_recipe` defaulted to `recipes/library`, where a recipe also needs a catalogue entry, a CatalogueV5 mirror and frame evidence, so a successful publish failed `npm run check`. | `tools/spec-check/bin/check-all.mjs` |
| Renderer host | Chosen by existence. A debug build (≈12 s per render, against ≈1 s for release) or a stale build could be used silently. | old `resolveRenderBinary` |
| Plan inspection | `inspect` reported tracks but not compiled flashes or shakes, so flash comfort and A/V sync could not be checked on the plan. | `HaloFXRenderCLI.swift` |
| Docs | ADR-0029 named `AUTHORING_SKILL` and `MCP_SERVER` documents that do not exist. | ADR-0029 |

## 2. Architecture after the change

```text
prompt ─▶ Skill (creative director)
            brief ▸ 3 directions ▸ beat sheet
            │ discovery     list_capabilities · get_recipe_schema · list_showcase_examples · get_reference_recipe
            │ composition   patch_recipe (RFC 6902, requires kept in sync)
            │ evaluation    evaluate_recipe = validate ▸ compile ▸ determinism ▸ variation ▸ render dark+light
            │                                 ▸ gates T1–T11 ▸ fingerprint + diversity ▸ 7 creative dimensions
            │ review        keyframes (images) ▸ weakest findings with paths + strategy
            │ refinement    patch_recipe ▸ evaluate_recipe ▸ compare_recipes   (≤ 4 passes, then a new direction)
            └ delivery      publish_recipe ▸ recipes/drafts/<id>.v5.json + <id>.report.json
                            library/examples only with humanApproved (never set by AI)
npm run check (check 14) ─▶ drafts valid, reported, accepted, distinct; set has no habits
```

The technical source of truth is the code, schemas and tool output. The Skill's references
(`creative-direction.md` and `refinement.md`) hold creative knowledge only. The refinement strategies there use the
same ids the evaluator emits.

## 3. MCP capability matrix

All 13 tools are *implemented* in `tools/mcp-server/src/tools.mjs`. Each tool has a strict input schema
(`additionalProperties: false`), returns `isError` results with details for bad input, and returns
`structuredContent` over stdio.

| Stage | Tool | What it does | Tests |
| --- | --- | --- | --- |
| Discovery | `list_capabilities` | Filters capabilities by kind, platform or id; `detail` adds notes, evidence and which library recipes use each one. | `mcp-tools`, `mcp-workflow` |
| Discovery | `get_recipe_schema` | Returns the whole Schema 5, or one definition with its referenced definitions; lists definitions. | `mcp-workflow` |
| Discovery | `list_showcase_examples` | Lists library, examples and drafts with concept, cast, capabilities and archetypes. | `mcp-tools` |
| Discovery | `get_reference_recipe` | Reads a recipe by id or path under `recipes/`. | `mcp-workflow` |
| Authoring | `patch_recipe` | Applies RFC 6902 patches (add, remove, replace, move, copy, test); returns a skeleton when no recipe is given; recomputes `requires`. | `mcp-workflow` |
| Validation | `validate_recipe` | Schema plus semantic rules S1–S21; summarised schema errors. | `mcp-tools`, `schema-errors` |
| Validation | `hash_recipe` | Content hash and canonical size. | `mcp-tools` |
| Execution | `inspect_plan` | Compiles through HaloFXRender: tracks, flashes, shakes, budget. | `mcp-tools` (darwin) |
| Execution | `render_recipe` | Renders keyframes and frame metrics, and applies the visual gates. | `mcp-tools` (darwin) |
| Evaluation | `fingerprint_recipe` | Fingerprint, archetypes and nearest neighbours; `batch` collection report. | `mcp-workflow`, `fingerprint` |
| Evaluation | `evaluate_recipe` | The full acceptance pipeline; writes `evaluation.json`; records a receipt by content hash. | `mcp-tools`, `mcp-workflow`, `e2e-prompts` (darwin) |
| Improvement | `compare_recipes` | Changed paths, similarity, and per-dimension score deltas between two versions. | `mcp-workflow` |
| Delivery | `publish_recipe` | Drafts by default, gated on an accepted evaluation of the exact bytes; library and examples need human approval. | `mcp-tools`, `mcp-workflow` |

Protocol (`tools/mcp-server/bin/halo-emoji-mcp.mjs`, *implemented*):

- Version negotiation: 2025-11-25, 2025-06-18, 2025-03-26 and 2024-11-05.
- `ping` and server `instructions`.
- JSON-RPC errors: −32700 (parse), −32601 (unknown method) and −32602 (unknown tool).

## 4. Diversity and quality systems

- **Fingerprint** (`tools/spec-check/src/fingerprint.mjs`, *implemented*). It has eight weighted facets: motion .20,
  vocabulary .18, temporal .16, spatial .14, audio .14, palette .08, haptic .05 and text .05. The emoji themselves are
  excluded, so a glyph swap is caught as a clone. A rendered energy and lit signature adds 15% when metrics exist, and
  archetype detectors return the paths that cause each archetype.
- **Calibration** (*implemented as tests*, `fingerprint.test.mjs`). The thresholds are a duplicate at ≥ 0.80 and similar
  at ≥ 0.70. The nearest pair of distinct library recipes is 0.654; value-perturbed variants score ≥ 0.856; clones
  score 1.0. The current library has no collection habits. The pre-audit catalogue (`test/fixtures`) shows
  `sparkle-halo`, `long-silent-fade`, `anchored-hero` and `shape:glow`.
- **Evaluation** (`tools/spec-check/src/creative-quality.mjs`, *implemented*). Technical gates T1–T11 each block on
  their own. Seven creative dimensions are each scored from five checks. No dimension may fall below 2 and the mean
  must reach 3.2. A duplicate blocks; a similar recipe blocks unless declared in `meta.lineage`. Blind recognisability
  is always reported as a human check.

## 5. End-to-end prompt suite and results

The suite has 26 prompts (`tools/mcp-server/test/e2e/prompts.json`). Each one was authored through the Skill workflow
with the MCP tools, evaluated, reviewed frame by frame, refined and published to `recipes/drafts/`.

| Group | Draft (creative mean on acceptance) |
| --- | --- |
| Physical / Destructive | `ai.pressure_barrel` 4.71 · `ai.cinematic_firecracker` 4.71 · `ai.dud_bomb` 4.57 · `ai.meteor_sea` 5.0 |
| Celebration | `ai.birthday_wish` 4.57 · `ai.quiet_wish` 4.71 · `ai.loud_finale` 4.71 · `ai.surprise_party` 5.0 · `ai.lantern_lake` 4.71 |
| Emotional | `ai.living_heart` 4.71 · `ai.wilting_rose` 5.0 · `ai.stomping_tantrum` 4.86 · `ai.jack_in_the_box` 5.0 |
| Nature | `ai.butterfly_landing` 4.86 · `ai.dawn_bloom` 4.86 · `ai.whale_breach` 4.86 · `ai.battery_bolt` 4.86 |
| Magical | `ai.hat_trick` 5.0 · `ai.portal_step` 5.0 · `ai.phoenix_rebirth` 4.86 · `ai.black_hole` 5.0 |
| Character | `ai.contagious_laugh` 4.86 · `ai.happy_tears` 4.43 · `ai.storms_off` 4.86 · `ai.disco_dancer` 5.0 |
| Open prompt | `ai.unpoppable_bubble` 4.86 |

Diversity:

- The nearest draft-to-library pair is 0.645 (`ai.pressure_barrel` / `inferno_burst`).
- The nearest pair of drafts is 0.596 (`ai.dawn_bloom` / `ai.happy_tears`), measured on plan fingerprints.
- The 🎆 pair (`quiet_wish` and `loud_finale`) and the three same-category groups each stay under 0.60 pairwise.
- The finale has more than twice the particles, more sound cues and a harder haptic peak; the quiet wish never shakes
  the screen.

The evaluator and the frame review found these problems, and they were fixed during authoring:

- clipped emoji (Q4b) when cast members left the frame;
- dead air (Q2) in dark openings;
- stray beam wedges;
- a lens pass that distorted the hero;
- haze blobs read as artefacts;
- sound and haptics that missed the rendered peak;
- sparkle-halo reliance (replaced with comets, shards, foil confetti);
- a drafts-set habit of the `air` and `crackle` sound families, caught by check 14 mid-suite and resolved by the later
  drafts.

Gates run on 2026-12-18 (macOS, release HaloFXRender):

| Command | Result |
| --- | --- |
| `npm run check` | all checks passed. Check 14 output: "26 AI drafts valid, reported and distinct". |
| `npm test --workspace tools/spec-check` | 127 pass, 0 fail (baseline before this work: 112) |
| `npm run test:mcp` | 19 pass, 0 fail (baseline: 8). The e2e suite re-renders all 26 drafts in ≈ 22 s. |
| `npm run test:web` | 19 pass, 0 fail (no web changes) |

## 6. Known limitations

- **Interpretation is the model's.** The tests verify the tools and the delivered drafts, not how a model reads a
  brief; a different model or run produces different drafts.
- **Heuristic scores.** Creative dimensions measure structure, timing and rendered light. They expect sound and haptics
  on the rendered peak and measure peak coverage in lit pixels, so quiet effects (`happy_tears`, `wilting_rose` before
  its mist) can lose a point that is not a real flaw. Blind recognisability is a human check by design.
- **Proposed thresholds.** The 0.80 and 0.70 diversity thresholds and the 3.2 mean were calibrated on today's
  catalogue.
- **macOS only for rendering.** Render, inspect and evaluate need the macOS HaloFXRender host. On other platforms the
  render tests are skipped, and the drafts are still checked for validity, reports and diversity.
- **Update, 2026-12-19: four drafts were promoted.** With human approval, `ai.surprise_party`, `ai.wilting_rose`,
  `ai.hat_trick` and `ai.disco_dancer` moved to `recipes/library` without the `ai.` prefix (implemented:
  `spec/catalogue/v1.json`). 22 drafts remain. `ai.meteor_sea` was approved too, but stays a draft because its emoji ☄️
  belongs to `meteor_impact`. The figures elsewhere in this report describe the original 26 drafts.
- **Drafts are not catalogue entries.** No draft has had a human blind review. Promotion to the library still goes
  through `HALO_EMOJI_ACCEPTANCE` with `humanApproved`.

## 7. Remaining work

- Human blind-recognisability review of the 26 drafts, then promotion of the strongest through the library path
  (catalogue entry, CatalogueV5 mirror, frame evidence).
- Re-calibrate the diversity thresholds once the library grows beyond 30, using the drafts as additional negative and
  positive pairs.
- Let `evaluate_recipe` accept an author-declared climax time, so intentionally quiet peaks are not judged by the
  brightest frame.
