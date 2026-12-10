# AI Authoring Specification (API v1)

> **Superseded (2026-12-10) by [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md).** This document describes the withdrawn AI Authoring Service and is kept as a record. No HTTP API will be built. The local MCP tools replace these endpoints ([MCP_SERVER](MCP_SERVER.md)); the mapping is in [AUTHORING_MIGRATION_PLAN §2](AUTHORING_MIGRATION_PLAN.md#2-remove-replace-or-keep).

## Purpose

This is the HTTP contract between authoring clients (the Studio) and the Halo FX AI Authoring Service. All bodies are
JSON. All recipes are schema 4.

## Common request fields

| Field | Type | Meaning |
|---|---|---|
| `targets` | `("ios" \| "web")[]` | Platforms the result must play on. Default `["ios"]` until the Web runtime plays recipes |
| `tier` | `mobile \| high \| experimental` | Budget to fit. Default `high` |
| `locale` | BCP 47 | The language of the prompt and of `meta.name` |
| `registry` | integer | The client's registry revision. The service never uses capabilities newer than this |
| `seedHint` | integer? | Echoed in the response for previews; does not affect generation |

## Common response

```json
{
  "recipe": { "format": "halo-fx.recipe", "schema": 4, "...": "..." },
  "patch": null,
  "diagnostics": {
    "valid": true,
    "problems": [],
    "warnings": [],
    "capabilities": ["shape.spark", "audio.sound.zap"],
    "playable": { "ios": true, "web": false },
    "estimatedEnd": 2.9,
    "budget": { "peakParticles": 210, "peakSoftFillScreens": 1.8 }
  },
  "explanation": "One sentence on what was made or changed, in the request locale.",
  "usage": { "repairs": 0, "modelLatencyMs": 3100 }
}
```

`explanation` is for display only. Clients never parse it.

## Endpoints

| Method and path | Body | Returns |
|---|---|---|
| `GET /v1/capabilities?targets=ios,web` | — | The registry slice: capabilities playable on all targets, plus `limits` and `registry` |
| `POST /v1/recipes:generate` | `{prompt, targets, tier, locale, registry, style?: {mood, palette, intensity}}` | `recipe` |
| `POST /v1/recipes:compose` | `{prompt?, sources: [{presetId \| recipe, role?: "base" \| "accent" \| "finale", at?: TimeRef}], targets, tier}` | `recipe` |
| `POST /v1/recipes:evolve` | `{recipe, instruction, lock?: JSONPointer[], targets, tier}` | `recipe` + `patch` (RFC 6902) |
| `POST /v1/recipes:vary` | `{recipe, count: 1–4, axis?: "palette" \| "energy" \| "motion" \| "sound" \| "any", targets, tier}` | `variants: [{recipe, patch, explanation}]` |
| `POST /v1/recipes:optimize` | `{recipe, targets, tier}` | `recipe` + `patch` (deterministic; no model call) |
| `POST /v1/recipes:validate` | `{recipe, targets}` | `diagnostics` only (deterministic) |

## Errors

| HTTP | `error.code` | When |
|---|---|---|
| 400 | `invalid_request` | Body fails the request schema, or the recipe input fails V0/V2 |
| 401 / 403 | `unauthorized` / `forbidden` | Missing or invalid token |
| 413 | `too_large` | Request > 512 KB, prompt > 2,000 characters, or recipe > 256 KB |
| 422 | `unsatisfiable` | Valid output could not be produced within the repair budget, or the intent needs capabilities that are not available. `error.problems` and `error.missingCapabilities` explain why |
| 429 | `rate_limited` | Quota exceeded; `Retry-After` is set |
| 503 | `provider_unavailable` | All providers failed |

## Limits (initial)

| Limit | Value |
|---|---|
| Model calls per request | ≤ 3 (1 generation + 2 repairs); `vary` ≤ 1 + 2 per variant |
| Requests per user | 30 per hour, 200 per day (configurable per plan) |
| Timeout | 30 s server-side; clients show progress |

## Design decisions

- Colon-verb resource style (`recipes:generate`) keeps one resource with clear actions.
- `optimize` and `validate` are deterministic, so the Studio can call them freely, and they are also available offline
  in the client cores.

## Status

**Specified** (M4). The request and response JSON Schemas will live in `services/ai-authoring/api/` when it is implemented.
