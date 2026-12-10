# recipes

Schema 4 recipes checked by `npm run check` (structure and semantics; see
[RECIPE_VALIDATION](../docs/recipes/RECIPE_VALIDATION.md)).

| Folder | Contents | Status |
|---|---|---|
| [`examples/`](examples) | Hand-written examples of the format: `minimal`, `fire-and-smoke` (a shipped Halo recipe mapped to schema 4 by hand), `energy-pulse` (timeline, modules, audio, haptics), `minimal-snow-remix` (a shared remix: author, lineage, permission) | implemented |
| `library/` | AI-authored recipes published with their reports by the Halo FX MCP server ([MCP_SERVER](../docs/ai/MCP_SERVER.md#publish_recipe)) | planned (M4) |
| `presets/` | Built-in presets, migrated from Halo | planned (M1–M2) |
| `legacy/` | Halo's 55 schema 1–3 recipes, unchanged, as migrator test inputs | planned (M1) |

File names: `<name>.v4.json`. Ids follow [CONTRIBUTING](../CONTRIBUTING.md#naming-conventions) (`example.<name>` here).
All examples play on iOS once the M2 runtime exists and are not yet playable on Web (registry status `engine`).

Validate one file:

```bash
node tools/spec-check/bin/validate.mjs recipes/examples/minimal.v4.json
```
