# spec

The normative, language-neutral contracts. Runtimes, the Studio and the AI authoring tools implement these; they do not
redefine them ([AGENTS.md](../AGENTS.md) rule 1).

| Path | What | Version |
|---|---|---|
| [`recipe/v4/recipe.schema.json`](recipe/v4/recipe.schema.json) | Recipe JSON Schema (2020-12) | `schema: 4` |
| [`capabilities/capabilities.schema.json`](capabilities/capabilities.schema.json) | Schema of the registry file | — |
| [`capabilities/registry.json`](capabilities/registry.json) | Capability Registry: 195 capabilities, platform status, limits (generated) | `registry: 3` |
| [`moderation/blocklist.schema.json`](moderation/blocklist.schema.json) | Recipe hash blocklist, Ed25519-signed by Halo Trust & Safety | `revision` |
| [`conformance/experience_core_v1.json`](conformance/experience_core_v1.json) | SplitMix, noise, stream and variation vectors (moved from Halo in M1; checked by `packages/ios/Tests/HaloFXTests/EffectVariationTests.swift`) | `v1` |
| `conformance/` (golden plans) | Plan hashes per effect and seed | planned (M1) |

Explained in [RECIPE_SCHEMA](../docs/recipes/RECIPE_SCHEMA.md) and [CAPABILITY_REGISTRY](../docs/ai/CAPABILITY_REGISTRY.md).
The registry is generated (ADR-0005): the iOS side from `packages/ios/Sources/HaloFXCore/EffectCapabilities.swift`, the Web column from `spec/capabilities/platforms/web.json` (curated until the Web runtime exports its own, M3), spec-only limits from `spec/capabilities/spec-limits.json`.
