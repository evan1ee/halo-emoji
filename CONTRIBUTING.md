# Contributing to Halo FX

Halo FX is proprietary; contributions come from the Halo team and invited collaborators. Read
[AGENTS.md](AGENTS.md) for the invariants that every change must respect.

## Repository layout

| Path | Contents | Language |
|---|---|---|
| `spec/` | Normative, language-neutral contracts: Recipe JSON Schema, Capability Registry, conformance vectors | JSON |
| `recipes/` | Example recipes now; the preset library from M1 | JSON |
| `packages/ios/` | Swift package `HaloFX` (from M1) | Swift, Metal |
| `packages/web/` | npm packages `@halo-fx/*` (from M3) | TypeScript |
| `services/ai-authoring/` | Withdrawn AI service (README only; [ADR-0029](docs/decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)) | — |
| `tools/` | Developer tooling: `spec-check`; the Halo FX MCP server (planned, `tools/mcp-server`, [MCP_SERVER](docs/ai/MCP_SERVER.md)) | JavaScript |
| `docs/` | Architecture, specifications, ADRs, plans | Markdown |

A directory exists only when it has a purpose now. Planned packages have a `README.md` that gives their scope and
status, never empty source folders.

## Naming conventions

- **Repository and packages:** Swift module and product prefix `HaloFX` (`HaloFXCore`, `HaloFXRuntime`); npm scope
  `@halo-fx/` (`@halo-fx/core`, `@halo-fx/runtime-web`).
- **Documents:** `UPPER_SNAKE_CASE.md` inside a topic folder; ADRs are `ADR-NNNN-kebab-title.md`.
- **Recipe ids:** `^[a-z0-9][a-z0-9_.-]*$`. Presets use bare snake_case ids that match the Halo wire ids (`fireworks`).
  User recipes use `user.<uuid>`, AI recipes `ai.<uuid>`, examples `example.<name>`.
- **Capability ids:** dotted, `<family>.<name>[.<variant>]` (`shape.confetti.petal`, `audio.sound.boom`, `pass.lens`).
  Capability ids are permanent: a capability is deprecated, never renamed.
- **Recipe JSON keys:** lowerCamelCase. Units are part of the key's documented meaning, never of its name: positions are
  stage fractions, sizes are design points (a 390-point-wide stage), times are seconds, angles are radians.

## Making a change

1. For an architectural change, write or amend an ADR first ([docs/decisions](docs/decisions/README.md)).
2. Change the specification before any runtime: schema, registry, then the validation rules in
   [RECIPE_VALIDATION](docs/recipes/RECIPE_VALIDATION.md) and `tools/spec-check`.
3. Add a failing test, then make it pass. Every validation rule has a failing case in `tools/spec-check/test`.
4. Run the gate and report the real result:

   ```bash
   npm run check
   ```

   ```bash
   npm test --workspace tools/spec-check
   ```

5. Mark every document statement about the engine as implemented, specified or planned. Never describe planned work as
   existing.

## Commits and pull requests

Conventional Commits (`feat(spec): …`, `docs(ai): …`, `fix(validator): …`). One concern per pull request. The pull
request template asks which specification versions the change touches.
