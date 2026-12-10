# AI Authoring Migration Plan: from the AI Service to Skill + MCP

- **Status:** accepted plan ([ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)), 2026-12-10.
  Nothing in it is implemented yet unless a source path is given.
- **Principle:** Claude Code is the AI author. The `halo-fx-author` Skill is the creative and technical knowledge.
  The Halo FX MCP server is the execution and inspection interface. The Halo FX Engine is the rendering runtime. The
  Recipe Library is the production output. No separate AI service.

## 1. What was planned for the AI Service

Inventory of the repository on 2026-12-10. Everything is documentation; no service code exists.

| Planned item | Where it was specified | Built? |
|---|---|---|
| `services/ai-authoring/` TypeScript/Node HTTP service (`api/`, `src/`, `prompts/`, `eval/`) | [services/ai-authoring/README](../../services/ai-authoring/README.md), [MODULE_ARCHITECTURE](../architecture/MODULE_ARCHITECTURE.md) | No (README only) |
| HTTP API v1: `recipes:generate`, `:compose`, `:evolve`, `:vary`, `:optimize`, `:validate`, `GET /v1/capabilities` | [AI_AUTHORING_SPECIFICATION](AI_AUTHORING_SPECIFICATION.md) | No |
| Pipeline: intent → capability context → schema-constrained model call → validate → repair (≤ 2) → optimise | [AI_ARCHITECTURE](AI_ARCHITECTURE.md), [AI_GENERATION](AI_GENERATION.md) | No |
| Composition and evolution (JSON Patch) endpoints | [AI_COMPOSITION](AI_COMPOSITION.md), [AI_EVOLUTION](AI_EVOLUTION.md) | No |
| Versioned prompts and an evaluation set (≥ 200 prompts, validity, repair rate, preference) | [PROMPT_ENGINEERING](PROMPT_ENGINEERING.md), [ROADMAP M4](../../ROADMAP.md#m4--ai-authoring-with-claude-code) | No |
| Service guarantees and defence in depth | [AI_VALIDATION](AI_VALIDATION.md) | No (the reference validator exists) |
| `ModelProvider` abstraction, Claude default, server-side keys | [ADR-0008](../decisions/ADR-0008-ai-generates-recipes-only.md), [ADR-0017](../decisions/ADR-0017-ai-service-hosting-and-data.md) | No |
| Hosting in Halo's backend, user-scoped tokens, quotas, request limits | [ADR-0017](../decisions/ADR-0017-ai-service-hosting-and-data.md), [SECURITY_MODEL](../security/SECURITY_MODEL.md#ai-authoring) | No |
| Studio AI client (prompt, evolve, vary in the app) | [STUDIO_ARCHITECTURE](../studio/STUDIO_ARCHITECTURE.md), [ADR-0011](../decisions/ADR-0011-studio-in-halo-app.md) | No |
| Opt-in evaluation data and retention | [ADR-0019](../decisions/ADR-0019-evaluation-data-consent-and-retention.md) | No |
| API versioning (`/v1`, ≥ 6 months) | [RELEASE_PROCESS](../quality/RELEASE_PROCESS.md), [ADR-0009](../decisions/ADR-0009-distribution-and-versioning.md) | No |

## 2. Remove, replace or keep

| Planned item | Fate | Replacement |
|---|---|---|
| The service, its deployment, hosting, auth, quotas, secret store | **Removed** | None needed: Claude Code runs on the author's machine |
| `ModelProvider`, provider keys, API integration | **Removed** | Claude Code is the model and the agent |
| HTTP API v1 and its versioning | **Removed** | MCP tools (local, versioned with the repository) |
| Intent understanding, design, generation, composition, evolution, variation | **Moved to the Skill** (as authoring practice) and done by Claude Code | [AUTHORING_SKILL](AUTHORING_SKILL.md) |
| Prompt engineering (`prompts/`) | **Replaced** by the Skill's content | [AUTHORING_SKILL](AUTHORING_SKILL.md) |
| Schema-constrained output + validation + bounded repair | **Replaced** by `validate_recipe` (two validators) and the authoring loop | [MCP_SERVER](MCP_SERVER.md#validate_recipe) |
| Deterministic optimisation (budget fitting, target restriction, `requires`) | **Kept as specified for `@halo-fx/core`** (M3); until then the Skill teaches it and `profile_recipe` measures it | [MCP_SERVER](MCP_SERVER.md#profile_recipe) |
| Capability discovery (`GET /v1/capabilities`) | **Replaced** | [`list_capabilities`](MCP_SERVER.md#list_capabilities), [`get_recipe_schema`](MCP_SERVER.md#get_recipe_schema) |
| Rendering (the service never rendered) | **New, mandatory** | [`render_recipe`](MCP_SERVER.md#render_recipe), [`capture_frames`](MCP_SERVER.md#capture_frames), [`inspect_render`](MCP_SERVER.md#inspect_render), [`compare_renders`](MCP_SERVER.md#compare_renders) |
| Evaluation set (validity, repair, preference) | **Replaced** by the quality process: gates Q1–Q8, blind human review, benchmark | [EFFECT_QUALITY_PROCESS](../quality/EFFECT_QUALITY_PROCESS.md), [SKY_LANTERNS_BENCHMARK](SKY_LANTERNS_BENCHMARK.md) |
| Studio AI client | **Removed from M5**; the Studio keeps editing, preview, save and share | — |
| Evaluation data policy (ADR-0019) | **Kept** for any evaluation content committed to the repository | — |
| "AI output is recipes only, never code" (ADR-0008) | **Kept** | [ADR-0029 §8](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md#decision) |
| Validation at every boundary (AGENTS.md rule 5) | **Kept**: the MCP server, the Studio and every runtime validate independently | — |

## 3. Responsibilities

```mermaid
flowchart LR
  Brief["Natural-language brief"] --> CC["Claude Code<br/>(the AI author)"]
  Skill["halo-fx-author Skill<br/>knowledge: how to author"] -.loaded by.-> CC
  CC <-->|tools| MCP["Halo FX MCP server<br/>validate · render · inspect · compare · profile · publish"]
  MCP --> Val["Reference validator<br/>tools/spec-check"]
  MCP --> Host["Render host (macOS)<br/>EffectRecipeReader → EffectLibrary → EffectScript → EffectRenderer"]
  MCP --> Gates["visual-gates.mjs · EffectCost"]
  MCP -->|approved only| Lib[("Recipe Library<br/>recipes/library/")]
  Spec[("spec/: schema, registry, limits")] -.read by.-> Val & Host & MCP
```

| Responsibility | Claude Code | Skill | MCP server | Engine |
|---|---|---|---|---|
| Understand the brief, its meaning and emotional impact | does | teaches how | — | — |
| Design composition, choreography, lighting, arc | does | teaches how; examples | — | — |
| Choose capabilities | does | explains them | lists them, from the registry | defines what plays |
| Write the JSON recipe | does | format, idioms, pitfalls | — | — |
| Validate | calls | explains problems and fixes | runs both validators | reader (`EffectRecipeReader`) |
| Render, capture, inspect, compare | calls, then looks | says what to look for | drives the real renderer; returns images and measures | `EffectRenderer`, `EffectPassLayer` |
| Judge quality and refine | does | the quality standard | gates Q1, Q2, Q4, Q8 as numbers | — |
| Performance | reads the profile | budgets and cost model | `EffectCost` vs `EffectBudget`, frame timing | — |
| Publish | asks for approval, then calls | the approval rules | enforces the gates; writes files | — |

The MCP server contains **no effect-specific or creative logic**: no templates, no "make it better" operations, no
default palettes. The Skill contains **no executable tooling**: it never re-states schema rules as its own; it cites
the specification.

## 4. Existing engine capabilities reused

| Need | Reused implementation |
|---|---|
| Structural and semantic validation, playability per platform, estimated end | `tools/spec-check/src/load.mjs` (`validateRecipeText`), `semantic.mjs` |
| Runtime acceptance (versions, `requires`, lowering, `EffectRecipe.problems`) | `packages/ios/Sources/HaloFXCore/EffectRecipeReader.swift` |
| Registering a draft beside the presets without shadowing one | `EffectLibrary.register` (`HaloFXCore/EffectLibrary.swift`); `EffectLibrary.complete` (`HaloFXArchive`) for native references |
| Composing the plan with seed, intensity, tier, variation | `EffectScript.init(effect:seed:size:intensity:…:in:)` (`HaloFXCore/EffectScript.swift`), `EffectVariation.make` |
| Drawing a frame, passes included | `EffectRenderer.draw` and `EffectPassLayer` (`HaloFXVisual`), as composed by `EffectPlayer`'s Canvas path |
| Frame measures (lit, energy, box, flat, motion, glyph share) | `EffectFrameMetricsTests.measure` and `glyphShare` |
| Visual gates Q1, Q2, Q4 | `tools/spec-check/src/visual-gates.mjs` (`evaluateEffect`) |
| Budget (Q8) | `EffectCost.measure`, `EffectBudget.standard` (`HaloFXCore/Modules/EffectBudget.swift`) |
| Contact sheets and review video | `EffectRenderEvidenceTests`, `EffectReviewVideoTests` |
| Device timing | `tools/device-harness` (`HaloFXProfiler`) |
| Content hash, sharing rules, attribution | `tools/spec-check/src/integrity.mjs`, `checkShareable` |
| Repository gate for library recipes | `npm run check` (every JSON under `recipes/` is validated) |

## 5. Missing infrastructure

| Gap | Why it is needed | Smallest addition |
|---|---|---|
| **G1 Render host** | Today frames are rendered only inside test bundles (`#if canImport(UIKit)`, iOS Simulator), by preset id, through environment variables. A draft recipe cannot be rendered without editing a test. | A macOS executable target (`HaloFXRender`, planned at `packages/ios/Tools/HaloFXRender`, in the Apple targets, no product) that reads a recipe or a preset id and writes PNG frames and a JSON manifest. It reuses the code paths in §4 and the frame measures, moved from the test into `HaloFXVisual` so tests and host share them. `HaloFXVisual` already builds on macOS. |
| **G2 MCP server** | Claude Code needs stable tools with image results. | `tools/mcp-server` (Node ≥ 22, stdio, no new runtime dependency beyond what `tools/spec-check` uses), calling `tools/spec-check` in process and the render host as a subprocess. Registered in a root `.mcp.json`. |
| **G3 Skill** | Authoring knowledge. | `.claude/skills/halo-fx-author/` (SKILL.md plus reference files and example recipes). |
| **G4 Recipe Library folder** | A production destination that is repository-reviewed and gated. | `recipes/library/<id>.v4.json` plus `recipes/library/reports/<id>.report.json`; `npm run check` learns to skip `*.report.json` when validating recipes and to check that every library recipe has a report matching its content hash. |
| **G5 Pass rendering check** | The review kit notes that shader passes may not appear in offscreen renders ([EFFECT_QUALITY_PROCESS stage 4](../quality/EFFECT_QUALITY_PROCESS.md#stage-4-blind-human-review-on-video)). | The host renders through `EffectPassLayer`; if a pass does not draw offscreen, the manifest says so per frame (`passesRendered: false`), so nothing is judged on a picture that is missing a pass. |
| **G6 Web renders** | The Web runtime does not play recipes yet. | None now. Web portability is checked by validation (`playable.web`) and later by plan conformance (M3). |
| **G7 Expressive gaps** | Found by the benchmark. | Recorded in [SKY_LANTERNS_BENCHMARK §4](SKY_LANTERNS_BENCHMARK.md#4-capability-gaps-and-the-smallest-extensions); added through the spec in order (AGENTS.md rule 1). |

## 6. Increments

Each step ends with `npm run check` and `npm test --workspace tools/spec-check` passing, and no change to any golden
plan or release effect (AGENTS.md rule 11).

| Step | Delivers | Done when |
|---|---|---|
| 1 | This plan, [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md), the specs ([MCP_SERVER](MCP_SERVER.md), [AUTHORING_SKILL](AUTHORING_SKILL.md), [SKY_LANTERNS_BENCHMARK](SKY_LANTERNS_BENCHMARK.md)); service docs marked superseded | **Done (2026-12-10)** |
| 2 | G1 render host: `render` and `validate` subcommands, frame measures shared with the test | Rendering `sky_lanterns` by id reproduces its committed `frame_metrics.json` entry within rounding |
| 3 | G2 MCP server with `list_capabilities`, `get_recipe_schema`, `validate_recipe`, `render_recipe`, `capture_frames`, `inspect_render` | Claude Code renders `recipes/examples/energy-pulse.v4.json` and sees its frames |
| 4 | `compare_renders`, `profile_recipe` | Native `sky_lanterns` and a draft recipe side by side at matching times |
| 5 | G3 Skill, first version | The tornado brief in §7 runs end to end |
| 6 | Benchmark run and its report | [SKY_LANTERNS_BENCHMARK](SKY_LANTERNS_BENCHMARK.md) filled with renders and measured differences |
| 7 | G4 library folder, `publish_recipe`, the gate in `npm run check` | A recipe is published with its report; a recipe without one fails the gate |
| 8 | Capability extensions from the benchmark, one by one, through the spec | Each with a registry entry, validator rule, runtime support and a test |

## 7. Definition of done

Given the brief *"Create a cinematic tornado with swirling debris, atmospheric clouds, layered depth, dynamic
lighting, organic motion and a dramatic ending"*, Claude Code, with the Skill loaded and the MCP server running,
without further help:

1. writes a design note (meaning, arc with times, hero, depth plan, light plan, sound and touch beats, capabilities);
2. writes a complete schema 4 recipe;
3. validates it (`validate_recipe`: both validators clean);
4. renders it (`render_recipe`) and inspects frames across the arc (`inspect_render`);
5. names concrete weaknesses against the [quality standard](AUTHORING_SKILL.md#quality-standard), refines and
   re-renders, comparing versions (`compare_renders`), until the standard and gates are met;
6. verifies performance (`profile_recipe`: within `EffectBudget` at `high` and `mobile`);
7. saves the recipe and its report, and publishes only after a human approves (`publish_recipe`).

The existing release effect `tornado_chaos` is a useful comparison and a cautionary one: the audit lists it among
effects drawn with line primitives ([EFFECT_QUALITY_PROCESS §1](../quality/EFFECT_QUALITY_PROCESS.md#1-what-the-release-effects-look-like-2026-12-10)).
