# Recipe Schema

## Purpose

This document describes the JSON Schema that defines the structure of a schema 4 recipe, how it is used, and how it
evolves. The file is [`spec/recipe/v4/recipe.schema.json`](../../spec/recipe/v4/recipe.schema.json) (JSON Schema draft 2020-12).

## What the schema checks, and what it leaves to semantics

| The schema checks | Semantic validation checks ([RECIPE_VALIDATION](RECIPE_VALIDATION.md)) |
|---|---|
| Required keys, types, closed objects | Names exist in the registry (shapes, materials, sounds, passes, modules, profiles…) |
| Spans, points, colours, TimeRef and param shapes | Shapes are drawable on their layer |
| Enumerations that are structure (`layer`, `emitter.type`, `motion.type`, `ease`, `on`) | References resolve (beats, acts, named curves) |
| Numeric ranges (units 0…1, non-negative times) | Bounds that come from the registry limits (jitter, comfort, ceilings, duration) |
| `maxItems` everywhere; `assets` empty; `extensions` keys namespaced | Combinations (emitter vs velocity, beam needs a point, touch only in interaction…) |

## Key definitions (`$defs`)

| Definition | Shape |
|---|---|
| `span` | `number` or `[low, high]` |
| `point`, `vector` | `[a, b]` |
| `color` | `[r,g,b(,a)]` in 0…1, or `#RRGGBB(AA)` |
| `timeRef` | `number ≥ 0`, `{at, offset?}` or `{act, u?}` |
| `param` | `number`, `{curve: [[timeRef, value, ease?], …]}` or `{ref, scale?}` |
| `layer` | an emitter (see [RECIPE_SPECIFICATION](RECIPE_SPECIFICATION.md#layers-particle-emitters)) |
| `fieldBlock`, `shapeBlock`, `environmentBlock`, `pass` | module blocks |
| `audioEvent`, `hapticEvent`, `interaction`, `variation`, `quality` | experience blocks |

## Using the schema

- **Validators:** `tools/spec-check` (Ajv, strict mode), and from M2 and M3 the runtime validators. Runtimes embed the
  schema file; they do not fetch it.
- **AI structured output:** the service passes the schema (or a provider-compatible subset) as the response format or
  tool input schema ([AI_GENERATION](../ai/AI_GENERATION.md)).
- **Editors:** recipes may set `"$schema": "../../spec/recipe/v4/recipe.schema.json"` for autocompletion. The key is
  ignored at run time.
- **Types:** `@halo-fx/spec` generates TypeScript types from the schema (M3). Swift uses hand-written `Codable` models,
  checked against the same example and invalid fixtures.

## Design decisions

- **Closed objects** (`additionalProperties: false`) to catch typos and injection of unknown fields.
- **Vocabulary as strings, not enums**, so registry revisions do not require schema releases.
- **Arrays are bounded** to cap parse and compile cost before any semantic work.

## Status

**Specified and tested** (`npm run check` validates the examples; `npm test --workspace tools/spec-check` covers
rejections).

## Extension points

Minor versions add optional keys. A schema 5 is needed only for breaking structural changes, with a 4 → 5 migrator
([RECIPE_VERSIONING](RECIPE_VERSIONING.md)).
