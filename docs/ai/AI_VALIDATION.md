# AI Validation

> **Superseded (2026-12-10) by [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md).** This document describes the withdrawn AI Authoring Service and is kept as a record. The guarantees below (V0–V4, budget, registry revision) are now enforced locally by [`validate_recipe`](MCP_SERVER.md#validate_recipe), [`profile_recipe`](MCP_SERVER.md#profile_recipe) and [`publish_recipe`](MCP_SERVER.md#publish_recipe), with rendering added. Clients still re-validate before every play (AGENTS.md rule 5).

## Purpose

What the service guarantees about every recipe it returns, and how clients re-check it.

## Guarantees

Every `recipe` in a successful response:

1. Passes V0 (envelope: ≤ 256 KB, UTF-8, JSON), V1 (version), V2 (JSON Schema), V3 (semantic rules against the
   registry) and V4 (every capability playable on each requested target), as defined in
   [RECIPE_VALIDATION](../recipes/RECIPE_VALIDATION.md).
2. Passes V5 (budget) **by estimate** for the requested tier; the exact V5 check needs the compiled plan and runs on
   the client.
3. Uses no capability newer than the client's `registry` revision.

If these cannot be met within the repair budget, the service returns `422 unsatisfiable`, never a partial recipe.

## Defence in depth

```mermaid
flowchart LR
  M["Model output"] --> SV["Service validation<br/>(@halo-fx/core)"]
  SV -->|valid| Net["Network"]
  Net --> CV["Studio validation<br/>(same rules, client registry)"]
  CV --> Save["Saved on device"]
  Save --> RV["Runtime validation<br/>before every compile"]
  RV --> Play["Play / fallback"]
```

Clients never trust the service's `diagnostics`; they re-validate ([AGENTS.md](../../AGENTS.md) rule 5). Shared code
keeps the results identical: the same schema and registry files and the same conformance cases.

## Measured quality

Logged per request, as metrics only (no prompt text or recipes; opt-in samples are handled under
[ADR-0019](../decisions/ADR-0019-evaluation-data-consent-and-retention.md)): first-pass validity, problems by rule,
repairs, final validity, budget headroom, latency and tokens. Alerts fire when first-pass validity drops by more than
5 points week over week.

## Status

**Specified** (M4). The reference validator exists now in [`tools/spec-check`](../../tools/spec-check/README.md).
