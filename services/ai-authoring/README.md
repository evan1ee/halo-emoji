# services/ai-authoring — Halo FX AI Authoring Service

**Status: specified (M4).** A stateless TypeScript/Node HTTP service that generates, composes, evolves, varies,
optimises and validates schema 4 recipes. It generates recipes only, never code or rendering
([ADR-0008](../../docs/decisions/ADR-0008-ai-generates-recipes-only.md)).

| Read | For |
|---|---|
| [AI_ARCHITECTURE](../../docs/ai/AI_ARCHITECTURE.md) | Pipeline and components |
| [AI_AUTHORING_SPECIFICATION](../../docs/ai/AI_AUTHORING_SPECIFICATION.md) | HTTP API v1 |
| [PROMPT_ENGINEERING](../../docs/ai/PROMPT_ENGINEERING.md) | Prompts and evaluation |
| [AI_VALIDATION](../../docs/ai/AI_VALIDATION.md) | Guarantees |
| [SECURITY_MODEL](../../docs/security/SECURITY_MODEL.md#ai-service) | Auth, data, limits |

Planned layout:

```text
services/ai-authoring/
  api/        request/response JSON Schemas (contract tests)
  src/        server, pipeline (brief → generate → validate → repair → optimise), provider adapters
  prompts/    versioned prompt parts
  eval/       validity, preference, evolution and adversarial sets
```

Depends on `@halo-fx/spec` and `@halo-fx/core`. Until `@halo-fx/core` exists, [`tools/spec-check`](../../tools/spec-check/README.md)
is the validator contract it must match.
