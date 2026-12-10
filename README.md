# Halo FX

Halo FX is a multimodal experience engine. It plays short effects (picture, sound and touch together) from declarative
JSON **Effect Recipes**, on native renderers: Swift, Metal, AVFoundation and Core Haptics on iOS first, then TypeScript,
WebGPU/WebGL 2 and Web Audio on the web.

It is extracted from the effects engine in the Halo app
([`evan1ee/halo@feat/effect-modules`](https://github.com/evan1ee/halo/tree/feat/effect-modules)). That engine already
plays 183 effects on iOS and 119 on the web. This repository makes it an independent, versioned product with three parts:

| Part | What it is | Where |
|---|---|---|
| **Halo FX Engine** | Runtimes that validate, compile and play recipes offline | [`packages/`](packages/README.md) |
| **Halo FX AI authoring** | Claude Code with the `halo-fx-author` Skill and a local Halo FX MCP server: designs, validates, renders, inspects and refines recipes on the real engine; no AI service ([ADR-0029](docs/decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)) | [docs/ai](docs/ai/AI_ARCHITECTURE.md) |
| **Halo FX Studio** | The creation page inside the Halo app (it uses the engine) | [docs/studio](docs/studio/STUDIO_ARCHITECTURE.md) |

## Status: Milestone 1 in progress (extracting the iOS engine)

The iOS engine has moved here with its history, unchanged: the Swift package `HaloFX` ([`Package.swift`](Package.swift),
sources in [`packages/ios`](packages/ios/README.md)). Halo still ships its own frozen copy until it depends on this
package ([Milestone 1](ROADMAP.md#m1--extract-the-ios-engine)). What already works in this repository:

- [`packages/ios`](packages/ios/README.md): the engine and its tests, extracted from Halo at `7404580` (byte-identical
  except the test module name and the conformance path). macOS CI: [`.github/workflows/ios.yml`](.github/workflows/ios.yml).
- [`spec/conformance/experience_core_v1.json`](spec/conformance/experience_core_v1.json): the cross-platform SplitMix,
  noise, stream and variation vectors.

- [`spec/recipe/v4/recipe.schema.json`](spec/recipe/v4/recipe.schema.json): the Recipe JSON Schema (schema 4).
- [`spec/capabilities/registry.json`](spec/capabilities/registry.json): the machine-readable Capability Registry (195
  capabilities, each with its iOS and Web status and the source files it comes from), generated from the runtimes.
- [`tools/spec-check`](tools/spec-check/README.md): the reference structural and semantic recipe validator, with tests,
  plus the repository gate (registry, example recipes, required documents, links and anchors, Mermaid diagrams).
- [`recipes/examples`](recipes/README.md): schema 4 recipes, including a translation of a shipped Halo recipe.

```bash
npm install
```

```bash
npm run check
```

```bash
npm test --workspace tools/spec-check
```

```bash
npm run check:mermaid
```

The Mermaid check needs Playwright with Chromium (CI installs it).

## Read first

1. [Halo App architecture audit](docs/audit/HALO_APP_ARCHITECTURE_AUDIT.md): what exists today, with evidence.
2. [System architecture](docs/architecture/SYSTEM_ARCHITECTURE.md): how the parts fit together.
3. [Recipe specification](docs/recipes/RECIPE_SPECIFICATION.md): the format that everything else exchanges.
4. [Migration plan](docs/integration/MIGRATION_PLAN.md): how code moves from Halo to Halo FX.
5. [Roadmap](ROADMAP.md) and [Project foundation report](docs/PROJECT_FOUNDATION_REPORT.md).

The full index is [docs/README.md](docs/README.md). Architecture decisions are recorded in [docs/decisions](docs/decisions/README.md).

## Principles

- **One specification, native backends.** Platforms share the recipe format, the Capability Registry, the random-number
  and noise specification, and conformance tests. They do not share rendering code ([ADR-0002](docs/decisions/ADR-0002-ios-first-native-backends.md)).
- **A frame is a function of time.** A recipe compiles once into an immutable execution plan, and every modality reads
  that plan against one clock ([ADR-0003](docs/decisions/ADR-0003-precomposed-deterministic-execution-plan.md)).
- **Recipes are data, never code.** AI and people write JSON. Runtimes validate everything they play, whatever its source
  ([ADR-0008](docs/decisions/ADR-0008-ai-generates-recipes-only.md)).
- **Capabilities are discovered, not assumed.** Anything that authors recipes reads the registry
  ([ADR-0005](docs/decisions/ADR-0005-capability-registry.md)).
- **Offline first.** Playing an effect never needs the network.

## License

Proprietary. All rights reserved. See [LICENSE](LICENSE) and [ADR-0010](docs/decisions/ADR-0010-proprietary-license.md).
