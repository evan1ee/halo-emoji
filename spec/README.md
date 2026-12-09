# spec

The normative, language-neutral contracts. Runtimes, the Studio and the AI service implement these; they do not
redefine them ([AGENTS.md](../AGENTS.md) rule 1).

| Path | What | Version |
|---|---|---|
| [`recipe/v4/recipe.schema.json`](recipe/v4/recipe.schema.json) | Recipe JSON Schema (2020-12) | `schema: 4` |
| [`capabilities/capabilities.schema.json`](capabilities/capabilities.schema.json) | Schema of the registry file | — |
| [`capabilities/registry.json`](capabilities/registry.json) | Capability Registry: 178 capabilities, platform status, limits | `registry: 1` |
| [`moderation/blocklist.schema.json`](moderation/blocklist.schema.json) | Recipe hash blocklist, Ed25519-signed by Halo Trust & Safety | `revision` |
| `conformance/` | SplitMix, noise, stream and variation vectors; golden plans | planned (M1: `experience_core_v1.json` moves here from Halo) |

Explained in [RECIPE_SCHEMA](../docs/recipes/RECIPE_SCHEMA.md) and [CAPABILITY_REGISTRY](../docs/ai/CAPABILITY_REGISTRY.md).
Registry revision 1 is curated by `tools/spec-check/registry-bootstrap.py`; from M1 it is generated from the runtimes.
