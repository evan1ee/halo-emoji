# Recipe Validation

## Purpose

This document defines when a recipe is valid, where it is checked, and the rule ids that every implementation reports.
The reference implementation is [`tools/spec-check/src/semantic.mjs`](../../tools/spec-check/src/semantic.mjs), and
each rule has a failing case in [`tools/spec-check/test`](../../tools/spec-check/test/semantic.test.mjs).

## Pipeline

```mermaid
flowchart LR
  In["bytes"] --> V0["V0 Envelope<br/>≤ 256 KB, UTF-8, JSON, depth ≤ 32"]
  V0 --> V1["V1 Version<br/>schema 1–3 → migrate; > supported → reject"]
  V1 --> V2["V2 Structure<br/>JSON Schema"]
  V2 --> V3["V3 Semantics<br/>S1–S17 vs registry"]
  V3 --> V4["V4 Platform<br/>every capability playable here (S6)"]
  V4 --> V5["V5 Budget<br/>compiled cost ≤ tier budget (S7)"]
  V5 --> OK["playable"]
  V1 & V2 & V3 & V4 & V5 -->|fail| FB["fallback or refuse, with problems"]
```

V0–V4 run without compiling. V5 needs the compiled plan (the runtime's `EffectCost.measure`, and the module `cost`
bounds during compilation).

## Semantic rules

| Rule | Checks | Severity |
|---|---|---|
| **S1** | Every name resolves in the registry: shape (and variant), material, motion, sound, acoustic space, haptic kind and style, pass, module operator, environment kind, gesture, variation profile; `text` has a `profile` | error |
| **S2** | A shape is drawable on its layer (`shape.*.layers`) | error |
| **S3** | Every TimeRef label and every curve `ref` is defined | error |
| **S4** | Acts end at or after they start; beats and acts do not share a label | error |
| **S5** | Combinations: area emitters take `velocity.x/y`, point and touch emitters take `speed/angle`; `beam` and `orbit` need a point emitter; `touch` only in interaction; `stroke` needs `stroke.points`; kind blocks only on their kind; `glyph` needs `visual.glyphs`; fields cannot carry `stroke` or `beam`; `morph` needs points and target; `accumulate` needs a layer; audio events need a sound; an interaction must do something | error |
| **S6** | Platform: every used capability has status `recipe` or `degraded` on the target platform | error on that platform (play the fallback) |
| **S7** | Budget: compiled cost within the tier budget; a module block over budget is skipped | error at authoring; at run time the block is skipped and logged |
| **S8** | Jitter bounds: pitch ratio ≤ 1 + 2 × 0.12, timing ≤ 0.03 s, gain ≤ 0.25 | error |
| **S9** | Haptic comfort: Σ intensity × duration of non-optional continuous events ≤ 1.2 | error |
| **S10** | No audio or haptic tracks together with a time remap | error |
| **S11** | Variation within the ceilings (energy [0.75, 1.25] ordered; eventJitter 0.2; hue 15; warmth 0.15; wind 60; flicker 0.3; flickerRate 4) | error |
| **S12** | Content ends by 5 s (`maxDurationSeconds`) | error (the runtime would clamp it; authors must not rely on that) |
| **S13** | If `requires.capabilities` is given, it covers every capability used | error |
| **S14** | `requires.registry` ≤ the validator's registry revision | error (use the fallback) |
| **S15** | Lineage: ancestors are distinct and never the recipe itself; `meta.parentHash` equals the last entry's hash and `meta.rootHash` its root (or its hash) | error |
| **S16** | Attribution: a derived or shared recipe has `meta.author`; creator ids are pseudonymous Creator IDs (`cr_` + 26 base32), never account identifiers; `anonymous` has no id | error |
| **S17** | Remix permission: every ancestor by someone other than the next creator was `public` when derived from | error |

Wire rules, applied in addition when a recipe is shared ([ADR-0013](../decisions/ADR-0013-custom-recipes-on-the-wire.md),
[ADR-0018](../decisions/ADR-0018-recipe-ownership-attribution-and-sharing.md)):

| Rule | Checks |
|---|---|
| **W1** | Canonical JSON ≤ 32 KB |
| **W2** | `meta.author` and `meta.sharing` present |

Warnings (planned): a deprecated capability; a large soft fill on the mobile tier; a missing `quality.poster` when the
recipe has flashes or shakes.

## Where validation runs

| Place | Levels | Why |
|---|---|---|
| Halo FX MCP server (AI authoring, [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)) | V0–V4 with both the reference validator and the runtime reader; V5 measured on the compiled plan (`profile_recipe`) | Never render or publish an invalid recipe |
| Studio, before preview and save | V0–V5 locally | Immediate diagnostics; offline |
| Runtime, before every compile | V0–V5 | **The runtime trusts no one** ([ADR-0008](../decisions/ADR-0008-ai-generates-recipes-only.md)) |
| CI (`npm run check`) | V0–V4 for every recipe in `recipes/` | Presets and examples stay valid |

## Output

`{ ok, problems: [{rule, path (JSON Pointer), message}], capabilities: [ids], playable: {ios, web}, estimatedEnd }`.
Paths are JSON Pointers, so the Studio can highlight the field and the AI repair loop can target it.

## Design decisions

- **Rule ids are part of the specification.** Every implementation must report the same rule for the same input. This
  is tested by shared invalid fixtures (M2/M3: `spec/conformance/validation/*.json` with expected rule lists).
- **Reject, do not coerce.** Runtimes may clamp values defensively at run time, but validation never silently fixes a
  recipe. Fixing is the author's or the AI repair loop's job.

## Status

S1–S5, S8–S17 and W1–W2: **implemented in the reference validator** (`tools/spec-check`, with a failing case for each). S6 is computed (`playable`), but the
reference CLI does not fail on it. S7 needs a compiler (M2). V0 (size, JSON, nesting depth) is implemented. Halo's Swift `problems` covers roughly S1–S5 and S8–S11 for schemas 1–3.

Swift (M2, `packages/ios/Sources/HaloFXCore/EffectRecipeReader.swift`): V0 size, JSON, V1 version (1–3 migrate), V2
structure against the embedded schema (`RecipeSchemaValidator`, the same file as `spec/recipe/v4`, checked by
`npm run check`), `requires` (runtime, registry, capabilities the iOS runtime plays), S4 for schema 4 input, then the
compiler's semantic checks. Not yet in Swift: the S12 duration estimate (the runtime clamps at 5 s) and S13 declared-use
coverage. Shipped legacy recipes carry 35 S4/S12 findings that migration keeps; they are pinned in
`spec/conformance/migration_v4.json` and check-all §9.
