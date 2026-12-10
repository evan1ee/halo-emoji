# ADR-0029: AI authoring through Claude Code, a Halo FX Skill and a local MCP server; no AI service

- **Status:** Accepted
- **Date:** 2026-12-10
- **Supersedes:** [ADR-0017](ADR-0017-ai-service-hosting-and-data.md) in full; the service parts of
  [ADR-0008](ADR-0008-ai-generates-recipes-only.md) (its "recipes only, never code" rule stands); the AI-service calls
  in [ADR-0011](ADR-0011-studio-in-halo-app.md).

## Context

ADR-0008 and ADR-0017 planned a hosted TypeScript AI Authoring Service (M4): an HTTP API with generate, compose,
evolve, vary, optimise and validate endpoints, a model-provider abstraction, server-side keys, user-scoped tokens,
quotas and an evaluation pipeline. None of it was built (`services/ai-authoring/` holds only a README).

Two facts changed the case for it:

1. **Blind generation is the failure the quality audit found.** The 30 v1.0 effects were written as recipes without
   anyone watching the result ([EFFECT_QUALITY_PROCESS §2](../quality/EFFECT_QUALITY_PROCESS.md#2-why-the-process-let-this-through)).
   The planned service validated structure and estimated budgets but never rendered (ADR-0008: "never renders"), so it
   would have produced recipes the same blind way, faster.
2. **An agent that can run tools already exists.** Claude Code can read the specification, write JSON, call local
   tools, look at rendered images and iterate. What it lacks is Halo FX knowledge (how to author) and Halo FX tools
   (validate, render, inspect, profile, publish against the real engine).

## Decision

1. **No AI service.** The planned `services/ai-authoring` service, its HTTP API, provider abstraction, hosting,
   tokens, quotas and server-side evaluation pipeline are withdrawn. No model API integration, API keys or AI backend
   are added to Halo FX, and no standalone AI Studio frontend is built.
2. **Claude Code is the AI author.** It receives a natural-language brief and carries it from design to a published
   recipe on the author's machine.
3. **The `halo-fx-author` Skill is the creative and technical knowledge**: the recipe format, the capability
   vocabulary, composition, choreography, lighting, determinism, budgets, the quality standard and worked examples.
   It is authoring guidance, kept apart from the normative specification (`spec/`, `docs/recipes/`), which it cites
   and never redefines (AGENTS.md rule 1). Specified in [AUTHORING_SKILL](../ai/AUTHORING_SKILL.md).
4. **The Halo FX MCP server is the execution and inspection interface**: a lightweight, local (stdio) server that
   exposes the existing implementation: the reference validator (`tools/spec-check`), the runtime reader
   (`EffectRecipeReader`), the real renderer (`EffectRenderer` and `EffectPassLayer`), the budget measure
   (`EffectCost`) and the visual gates (`visual-gates.mjs`). It holds no creative logic and no second renderer.
   Specified in [MCP_SERVER](../ai/MCP_SERVER.md).
5. **The Halo FX Engine stays the rendering runtime.** No renderer, compiler or validator is duplicated for authoring.
   The only engine-side addition is a thin macOS command-line host for the existing renderer, so the MCP server can
   drive it outside the test runner.
6. **Rendering and visual inspection are mandatory.** An authored recipe is not finished when it validates; it is
   finished when its rendered frames have been inspected, its weaknesses fixed and the checks below pass.
7. **Publishing is gated.** `publish_recipe` writes to the repository's recipe library only when the recipe passes both
   validators, has a render of its exact content hash, passes the budget and the automated visual gates, carries the
   attribution rules (ADR-0018, ADR-0021) and a human has approved it. Entry into the release catalogue still goes
   through the [audit](../audit/EFFECT_QUALITY_AUDIT.md) and [acceptance](../quality/EFFECT_ACCEPTANCE.md) (AGENTS.md
   rule 16); an AI pre-review may screen an effect out, never accept one.
8. **ADR-0008's rule stands:** AI output is schema 4 recipes (or patches to them) and reports, never Swift,
   TypeScript, shader source or scripts.

## Consequences

- No hosting, authentication, quotas, secret store or provider contracts for Halo to run. The cost is the author's own
  Claude Code use.
- Prompts and outputs stay on the author's machine; nothing reaches a Halo server, so ADR-0017's data policy has
  nothing to govern. AGENTS.md rule 15 and [ADR-0019](ADR-0019-evaluation-data-consent-and-retention.md) still apply to
  any evaluation content committed to the repository (none without opt-in).
- AI authoring is a creator and team workflow, not an in-app feature. Halo users get AI-authored effects as published
  recipes. In-app natural-language prompting leaves the Studio's M5 scope; bringing it back needs a new ADR.
- Rendering for authoring runs on macOS (the Canvas path of the iOS engine). The Web runtime does not yet play recipes
  (registry status `engine`), so Web parity is checked by validation and, from M3, by plan conformance, not by Web
  renders.
- Quality evidence improves: every published recipe carries the validation, render, gate and budget results that
  produced it.
- The registry, schema and validator remain the limits of what the AI can express. Missing expressive power is found
  by authoring (starting with the [sky_lanterns benchmark](../ai/SKY_LANTERNS_BENCHMARK.md)) and added through the
  specification, never through prompts or the MCP server.

## Alternatives considered

- **Build the planned service.** Rejected: operational weight for a blind generator; it would not render.
- **Service plus server-side rendering.** Rejected: duplicates infrastructure an agent can run locally and still
  needs a renderer host.
- **A simplified renderer for previews (for example in Node).** Rejected: it would drift from the engine, and the
  audit's lesson is that only the real picture counts.
- **Skill only, no MCP.** Rejected: the agent would shell out to test runners with environment variables
  (`HALO_FRAME_METRICS_FILE`, `HALO_EFFECT_RENDER_DIR`) that render presets by id, not draft recipes, and could not
  get images back in a stable form.
