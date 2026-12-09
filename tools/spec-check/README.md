# tools/spec-check — reference validator and repository gate

**Status: implemented (M0).** The executable form of [RECIPE_VALIDATION](../../docs/recipes/RECIPE_VALIDATION.md)
until `@halo-fx/core` (M3) replaces it. Node 20+; depends only on `ajv` (and `mermaid` plus a Playwright Chromium for
the diagram check).

| Command (from the repository root) | Does |
|---|---|
| `npm run check` | Registry structure and unique ids; every recipe under `recipes/` (V0–V4, plus W1–W2 for recipes that declare `meta.sharing`); required documents (`required-docs.json`); relative Markdown links and `#anchors` |
| `npm test --workspace tools/spec-check` | Unit tests: one failing case per semantic and wire rule, V0 envelope, hashes, manifests, blocklist |
| `npm run check:mermaid` | Parses every Mermaid block with the real Mermaid parser in headless Chromium |
| `node tools/spec-check/bin/hash.mjs <file>…` | Prints each recipe's content hash and its signed manifest ([RECIPE_INTEGRITY](../../docs/security/RECIPE_INTEGRITY.md)) |
| `node tools/spec-check/bin/validate.mjs [--share] <file>…` | Validates recipe files; `--share` adds the wire rules W1 (32 KB) and W2 (author, permission). Prints problems as `[rule] JSON Pointer: message` |

## Files

| Path | Role |
|---|---|
| `src/load.mjs` | Loads the schema and registry (Ajv 2020-12, strict); V0 envelope; structural then semantic validation |
| `src/integrity.mjs` | Canonical JSON (RFC 8785), content hash, signed and ancestor manifests, blocklist matcher and signature verifier |
| `src/semantic.mjs` | Semantic rules S1–S5 and S8–S17 (S15–S17: lineage, attribution, remix permission), playability per platform (S6), estimated end time. S7 (budget) needs a compiler (M2) |
| `bin/check-all.mjs`, `bin/validate.mjs`, `bin/hash.mjs`, `bin/check-mermaid.mjs` | CLIs |
| `registry-bootstrap.py` | Generates registry revision 1 from a curated list; **temporary** until the registry is generated from the runtimes (M1) |
| `required-docs.json` | Documents that must exist |

## Rules for changes

A new validation rule needs a row in RECIPE_VALIDATION, an implementation in `semantic.mjs` and a failing case in
`test/` ([AGENTS.md](../../AGENTS.md)).
