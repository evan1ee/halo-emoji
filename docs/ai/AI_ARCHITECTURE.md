# AI Architecture — authoring with Claude Code, the Halo FX Skill and MCP

## Purpose

How effects are authored with AI. Since [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)
there is **no AI service**: Claude Code is the author, a Skill holds the knowledge, a local MCP server executes and
inspects against the real engine, and published recipes go to the Recipe Library. The earlier service design
(HTTP API, model-provider abstraction, hosting) is superseded; the migration is in
[AUTHORING_MIGRATION_PLAN](AUTHORING_MIGRATION_PLAN.md).

## Components

| Component | Is | Never | Doc |
|---|---|---|---|
| **Claude Code** | The AI author: understands the brief, designs, writes the recipe, inspects renders, refines | Trusted: its recipes are validated like any other | — |
| **`halo-fx-author` Skill** | Creative and technical knowledge: format, vocabulary, composition, choreography, light, determinism, budgets, the quality standard, examples | Executes anything; restates the specification as its own | [AUTHORING_SKILL](AUTHORING_SKILL.md) |
| **Halo FX MCP server** | Local execution and inspection: capabilities, schema, validation, rendering, frames, images, comparison, profiling, publishing | Holds creative or effect-specific logic; renders with anything but the engine; talks to the network | [MCP_SERVER](MCP_SERVER.md) |
| **Halo FX Engine** | The runtime: reader, compiler, plan, renderer, budgets | Knows about AI | [SYSTEM_ARCHITECTURE](../architecture/SYSTEM_ARCHITECTURE.md) |
| **Recipe Library** | The production output: approved recipes with their reports | Accepts a recipe without its checks | [RECIPE_LIBRARY](../studio/RECIPE_LIBRARY.md) |

## Architecture

```mermaid
flowchart TB
  Brief["Brief (natural language)"] --> CC
  subgraph Machine["Author's machine"]
    CC["Claude Code"]
    Skill["halo-fx-author Skill"]
    MCP["Halo FX MCP server (stdio)"]
    Val["Reference validator<br/>tools/spec-check"]
    Host["Render host (macOS)<br/>real EffectRenderer"]
    Skill -.knowledge.-> CC
    CC <-->|tools · images| MCP
    MCP --> Val
    MCP --> Host
  end
  MCP -->|human-approved| Lib[("recipes/library/<br/>recipe + report")]
  Lib -->|review, merge, ship| Apps["Halo apps (iOS, Web)<br/>validate again before play"]
```

## The authoring loop

```mermaid
flowchart LR
  B["Brief"] --> D["Design note"] --> R["Recipe JSON"] --> V["validate_recipe"]
  V -->|problems| R
  V -->|ok| Rn["render_recipe"] --> I["inspect_render<br/>critique vs quality standard"]
  I -->|weak| R
  I -->|good| P["profile_recipe"]
  P -->|over budget| R
  P -->|ok| A{"Human approval"}
  A -->|no| R
  A -->|yes| Pub["publish_recipe"]
```

Generating JSON is never the end: rendering and visual inspection are mandatory, and each change is checked against
the previous render (`compare_renders`).

## Key design decisions

1. **The registry is the world model.** The author uses only capabilities the registry marks playable from a recipe;
   both validators reject anything else ([ADR-0005](../decisions/ADR-0005-capability-registry.md)). New expressive
   power comes from new capabilities through the specification, never from prompts or tools.
2. **Recipes only.** AI output is schema 4 recipes and reports, never code ([ADR-0008](../decisions/ADR-0008-ai-generates-recipes-only.md)).
3. **The real renderer only.** No preview renderer exists outside the engine.
4. **Knowledge and execution are separate.** The Skill says how to author; the MCP server provides the tools. Neither
   contains the other's concerns, and neither redefines the specification.
5. **Validate everywhere.** The MCP server, the Studio and every runtime validate independently (AGENTS.md rule 5).
6. **People approve.** Publishing needs a human approval; release needs the audit and acceptance (AGENTS.md rule 16).
7. **Local, no retention.** Prompts and drafts stay on the author's machine; no Halo server receives them.

## Status

| Part | Status |
|---|---|
| Specification, Capability Registry, reference validator | **Implemented** (`spec/`, `tools/spec-check`) |
| Runtime reader and renderer the MCP server drives | **Implemented** (`HaloFXCore/EffectRecipeReader.swift`, `HaloFXVisual/EffectRenderer.swift`) |
| Render host, MCP server, Skill, library folder | **Specified**; [migration plan steps 2–7](AUTHORING_MIGRATION_PLAN.md#6-increments) |
| `sky_lanterns` benchmark | **Planned**; source analysis in [SKY_LANTERNS_BENCHMARK](SKY_LANTERNS_BENCHMARK.md) |

## Superseded documents

[AI_AUTHORING_SPECIFICATION](AI_AUTHORING_SPECIFICATION.md), [AI_GENERATION](AI_GENERATION.md),
[AI_COMPOSITION](AI_COMPOSITION.md), [AI_EVOLUTION](AI_EVOLUTION.md), [AI_VALIDATION](AI_VALIDATION.md) and
[PROMPT_ENGINEERING](PROMPT_ENGINEERING.md) describe the withdrawn service. They are kept as records; each says which
of its ideas carry over.

## Extension points

More MCP tools that expose existing engine functions (for example Light-theme metrics, chat-size framing, review
videos through `EffectReviewVideoTests`' writer); more Skill examples as recipes pass review; Web renders once the Web
runtime plays recipes (M3).
