# Halo FX MCP Server

- **Status:** specified (2026-12-10, [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)).
  Planned at `tools/mcp-server`; increments in [AUTHORING_MIGRATION_PLAN §6](AUTHORING_MIGRATION_PLAN.md#6-increments).
- **Role:** the execution and inspection interface between Claude Code and the Halo FX Engine. It runs, measures and
  reports; it never designs. How to author is the [Skill](AUTHORING_SKILL.md)'s job.

## Principles

1. **The real implementation only.** Every tool calls existing Halo FX code: the reference validator
   (`tools/spec-check`), the runtime reader (`EffectRecipeReader`), the renderer (`EffectRenderer`,
   `EffectPassLayer`), the budget (`EffectCost`, `EffectBudget`) and the gates (`visual-gates.mjs`). No simplified
   renderer, no second validator.
2. **No creative logic.** No templates, presets, palettes, "improve" or "fix" operations, and nothing specific to an
   effect. Tools take a recipe and return facts.
3. **Local and light.** A stdio MCP server (Node ≥ 22) with no network access, no API keys and no model calls. It
   writes only under `.halo-fx/` (git-ignored scratch: runs, frames, reports) and, through `publish_recipe`, under
   `recipes/library/`.
4. **Deterministic.** Same recipe, seed, intensity, stage size, tier and theme give the same frames and measures
   (AGENTS.md rule 3). Every result names those inputs and the recipe's content hash.
5. **Recipes are untrusted.** Every tool that takes a recipe validates it first, with both validators, and refuses
   whole (AGENTS.md rules 4 and 5).
6. **Honest results.** A measure that could not be taken is reported as missing with its reason (for example a shader
   pass that does not draw offscreen), never estimated silently.

## Architecture

```mermaid
flowchart LR
  CC["Claude Code"] <-->|MCP stdio| S["tools/mcp-server<br/>(Node)"]
  S -->|in process| V["tools/spec-check<br/>load.mjs · semantic.mjs · integrity.mjs · visual-gates.mjs"]
  S -->|subprocess, JSON| H["HaloFXRender (macOS)<br/>EffectRecipeReader → EffectLibrary.register →<br/>EffectScript → EffectPassLayer + EffectRenderer → PNG"]
  S --> Runs[(".halo-fx/runs/&lt;runId&gt;/<br/>recipe.json · manifest.json · frames/*.png")]
  S -->|publish_recipe| Lib[("recipes/library/")]
  V -.reads.-> Spec[("spec/")]
  H -.reads.-> Spec
```

**Render host (`HaloFXRender`).** A macOS executable target in the Swift package (Apple targets only, no product, so
apps never link it). It registers the draft recipe in a copy of `EffectLibrary.complete` (so native presets, archived
ones included, can be rendered by id as references), builds the show exactly as `ExperienceSession` does (variation
from the seed with `EffectVariation.make`, the tier, the intensity), maps show time through `timeline.remap`, and draws
each frame as `EffectPlayer`'s Canvas path does: `EffectPassLayer` around a `Canvas` calling `EffectRenderer.draw`,
on the theme's page colour (black for Dark, white for Light), through `ImageRenderer`. It writes PNGs and one JSON
manifest; the MCP server never parses images itself except to tile and diff them.

**Runs.** Each render is a run with an id (`<recipe id>-<first 8 hex of content hash>-<seed>-<variant>`), holding the
exact recipe bytes, the inputs and the manifest. Later tools refer to runs by id, so an inspection always matches the
recipe it came from.

## Common inputs

| Field | Meaning | Default |
|---|---|---|
| `recipe` | A schema 4 recipe as JSON | — |
| `path` | A recipe file in the repository, instead of `recipe` | — |
| `effect` | A preset id (release or archived), instead of a recipe: for references | — |
| `seed` | Show seed | `42` (the audit's seed) |
| `intensity` | `subtle`, `normal`, `epic` | `normal` |
| `tier` | `mobile`, `high`, `experimental` | `high` |
| `theme` | `dark`, `light` | `dark` |
| `size` | Stage in points | `[390, 844]` (the audit's stage) |
| `scale` | Pixel scale of saved frames | `2` |

## Tools

### list_capabilities

Discover what the engine can play. Reads `spec/capabilities/registry.json`.

- In: `family` (optional prefix such as `shape`, `pass`, `motion`, `audio.sound`), `platform` (`ios`, `web`),
  `playable` (only capabilities playable from a recipe on that platform).
- Out: per capability `id`, `summary`, `layers`, `platforms`, `softFill`, `thinnedInLowPower`, `notes`; the registry
  revision; `limits` (budget, tiers, duration, haptics, variation ceilings).

### get_recipe_schema

The current format and its authoring constraints.

- In: `section` (optional `$defs` name such as `layer`, `pass`, `timeline`).
- Out: the JSON Schema (whole or the section), the units table from
  [RECIPE_SPECIFICATION](../recipes/RECIPE_SPECIFICATION.md#units-unchanged-from-halo), the semantic rule list from
  [RECIPE_VALIDATION](../recipes/RECIPE_VALIDATION.md), the registry `limits` and the registry revision.

### validate_recipe

Structure and semantics, twice.

- In: `recipe` or `path`; `share` (also apply the wire rules W1 and W2).
- Runs: the reference validator (`validateRecipeText`, plus `checkShareable` when asked) and the runtime reader
  (`HaloFXRender validate`, which calls `EffectRecipeReader.read` and `EffectLibrary.register`).
- Out: `ok` (both agree it is valid), `reference` (`problems` with rule and JSON Pointer, `capabilities`, `playable`
  per platform, `estimatedEnd`), `runtime` (`problems`, `fallback`), `contentHash`. A disagreement between the two is
  reported as such: it is a bug in one of them, to be fixed in the specification order (AGENTS.md rule 1).

### render_recipe

Render the whole show through the real renderer, measure it and keep keyframes.

- In: common inputs; `times` (seconds) or `keyframes` (count, default 8).
- Does: validates (refuses on problems); renders every 0.1 s at 390×844, scale 1, and measures each frame as
  `EffectFrameMetricsTests` does (read at 98×211); saves PNGs at the keyframe times at `scale`.
- Default keyframes: 0.2 s, the anticipation, the peak (most `energy + lit`), the act and beat times of the timeline,
  `quality.poster`, and 0.3 s before the end; filled evenly to the count.
- Out: `runId`, `contentHash`, `duration`, the frame series (`t`, `lit`, `energy`, `boxW`, `boxH`, `flat`,
  `motion`, `glyph`), the gate results Q1, Q2 and Q4 from `visual-gates.mjs` with their thresholds, the script
  summary (particles per layer, passes kept and fitted away at the tier, washes, cues, haptic events), keyframe paths,
  and `passesRendered` per keyframe.

### capture_frames

More frames from an existing run (same recipe bytes and inputs).

- In: `runId`; `times`, or `every` (seconds), or `around` (a time and a window, for motion detail); optional
  `theme`, `scale`, `size` (for chat-size framing) that make a sibling run.
- Out: frame paths with their times and measures.

### inspect_render

Return rendered images for visual inspection.

- In: `runId`; `frames` (times; default the keyframes); `sheet` (one contact sheet image, default true);
  `annotate` (time and measures under each frame, default true); `crop` (a region, for detail).
- Out: MCP image content (PNG), plus the measures of each frame as text. A contact sheet is capped at 12 frames and
  2048 px on its long side, so the image stays readable and small.

### compare_renders

Compare two recipe versions, or a recipe and a native preset.

- In: `left` and `right`, each a `runId` or render inputs; `times` (default: the union of both keyframe sets,
  aligned by show time; `normalise: true` aligns by share of each show's duration instead).
- Out: a side-by-side sheet image (left | right | luma difference) per time; per time the measure deltas and the
  mean absolute luma difference; the gate results of both; when both are recipes, a structural diff (layers, counts,
  passes, timings) of the two documents.

### profile_recipe

Performance and resource use.

- In: common inputs; `tiers` (default `mobile`, `high`).
- Out, per tier: `EffectCost` (peak particles, peak soft fill in screens, track samples) against `EffectBudget`
  scaled for the tier, with pass or fail (gate Q8); passes kept at the tier; haptic events against the registry
  limits; duration against 5 s; and the host's frame draw time (p50, p95, max over the show, in ms). The host timing
  is a Mac Canvas measurement, useful for comparing versions, **not** a device result: the device budget is checked
  with `tools/device-harness` ([PERFORMANCE_BUDGETS](../performance/PERFORMANCE_BUDGETS.md)).

### publish_recipe

Put an approved recipe into the repository's Recipe Library.

- In: `runId` (the run whose recipe is published), `approvedBy` (a pseudonymous Creator ID or a repository
  handle of the human who approved, never an email or a name; AGENTS.md rule 13), `notes`.
- Refuses unless all hold:
  1. `validate_recipe` is clean on both validators, and with `share` when the recipe declares `meta.sharing`;
  2. the run's content hash equals the recipe's, and a `profile_recipe` result for that hash passes Q8 at `mobile`
     and `high`;
  3. gates Q1, Q2 and Q4 pass, or the report records an explicit, reasoned waiver from the approver for one of them
     (the gates are calibrated proposals, [EFFECT_QUALITY_PROCESS](../quality/EFFECT_QUALITY_PROCESS.md#stage-3-automated-visual-gates-from-rendered-frames));
  4. the id is namespaced `ai.<name>` and does not collide with a preset, or is the same id with a higher
     `meta.revision`;
  5. `meta.origin` is `ai`; `meta.author` is present; `meta.lineage` keeps every earlier author (AGENTS.md rule 12);
     `assets` is empty (rule 2);
  6. `approvedBy` is given.
- Writes `recipes/library/<id>.v4.json` (the exact bytes) and `recipes/library/reports/<id>.report.json`: the
  content hash, inputs, both validation results, gate results, profile, the keyframe times inspected, the design note
  and the approver. Never commits, pushes or touches the release catalogue (`HaloFXLibrary/Resources/EffectRecipes.json`,
  `spec/catalogue/v1.json`).

## Errors

Every tool returns either its result or `{ error, problems? }` with a reason a person can act on. A render host that
is not built yet is built once with `swift build --product HaloFXRender` (or reported if the Swift toolchain is
missing); the server never installs anything.

## Security

- Inputs are recipes (data), bounded by the 256 KB envelope (V0) before parsing.
- Paths are resolved inside the repository; nothing outside it is read or written.
- The server opens no network connection and holds no secrets.
- `publish_recipe` writes files only; review and merge stay with people.

## Registration

A root `.mcp.json` registers the server for Claude Code in this repository:

```json
{ "mcpServers": { "halo-fx": { "command": "node", "args": ["tools/mcp-server/src/server.mjs"] } } }
```

## Status

Specified. Implemented parts will be listed here with their source paths as they land.
