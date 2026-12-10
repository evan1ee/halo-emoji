# Capability Registry

## Purpose

The Capability Registry is the single list of what a recipe may ask for, and where each item plays. It is shared by
the validator, the AI authoring tools (the Halo FX MCP server and Skill), the Studio and every runtime ([ADR-0005](../decisions/ADR-0005-capability-registry.md)).

- Schema: [`spec/capabilities/capabilities.schema.json`](../../spec/capabilities/capabilities.schema.json)
- Data: [`spec/capabilities/registry.json`](../../spec/capabilities/registry.json) (revision 3, 195 capabilities, generated)

## Structure

| Field | Meaning |
|---|---|
| `registry` | Integer revision. Increases whenever an entry is added or its status changes |
| `recipeSchema` | The recipe schema this registry describes (4) |
| `platformStatus` | The meaning of each status value |
| `limits` | Numeric limits shared by validators and the AI (duration, budget, intensity, audio, haptics, variation ceilings, interaction, message length) |
| `capabilities[]` | Entries: `id`, `kind`, `summary`, `platforms {ios, web}`, `evidence` (source paths), optional `layers`, `softFill`, `thinnedInLowPower`, `legacyTrail`, `schemaVersion`, `stage`, `notes` |

### Platform status

| Status | Meaning | Validator |
|---|---|---|
| `recipe` | Playable from a schema 4 recipe | playable |
| `engine` | Implemented in the engine but not yet addressable from a recipe on that platform | not playable |
| `degraded` | Plays with reduced fidelity | playable, with a warning |
| `planned` | Designed, not implemented | not playable |
| `unsupported` | Not available and not planned | not playable |

A recipe is playable on a platform only if **every** capability it requires is `recipe` or `degraded` there
([AGENTS.md](../../AGENTS.md) rule 4).

### Kinds in revision 1

| Kind | Count | Kind | Count |
|---|---|---|---|
| shape | 29 | sound | 52 |
| shape-variant | 5 | acoustic-space | 4 |
| material | 7 | audio | 1 |
| motion | 9 | haptic | 9 |
| modifier | 11 | haptic-style | 5 |
| wash | 4 | interaction | 3 |
| module | 9 | variation-profile | 8 |
| pass | 10 | text | 1 |
| timeline | 4 | quality-tier | 3 |
| renderer | 3 | simulation | 1 |

## Lifecycle

```mermaid
flowchart LR
  A["Proposal<br/>(capability request issue)"] --> B["planned"]
  B --> C["engine<br/>(implemented, not in recipes)"]
  C --> D["recipe<br/>(schema + validator + runtime)"]
  D --> E["deprecated<br/>(kept; never reused)"]
```

Rules:

1. Ids are permanent: `kind.name`, lowercase first segment; never renamed or reused ([AGENTS.md](../../AGENTS.md) rule 8).
2. A capability reaches `recipe` on a platform only with evidence (a source path) and a conformance case.
3. Revisions 1–2 were curated from the Halo source. **Implemented (M1):** from revision 3 the registry is generated (ADR-0005): the iOS side from `packages/ios/Sources/HaloFXCore/EffectCapabilities.swift`, the Web column from `spec/capabilities/platforms/web.json` (curated until the Web runtime exports its own, M3), spec-only limits from `spec/capabilities/spec-limits.json`.
   `HaloFXCoreTests` (`CapabilityRegistryTests`) fails when the committed file differs, on Linux and Apple CI; regenerate
   with `HALO_WRITE_REGISTRY=1 swift test --filter CapabilityRegistryTests` on macOS, which bumps `registry`.

## Consumers

| Consumer | Use |
|---|---|
| `tools/spec-check` (now), `@halo-fx/core` (M3) | Semantic validation (unknown ids, playability per platform) |
| AI authoring ([ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)) | `list_capabilities` and `get_recipe_schema` in the [MCP server](MCP_SERVER.md); the [Skill](AUTHORING_SKILL.md) explains the vocabulary by id |
| Studio | Palettes of what can be added; badges for platform support |
| Runtimes | Startup self-check: the runtime's manifest must match its `recipe` entries |

## Extension points

Per-capability parameter schemas (for richer AI guidance), substitutes for target restriction, cost hints per tier, a
`deprecated` flag with a `replacedBy` pointer.
