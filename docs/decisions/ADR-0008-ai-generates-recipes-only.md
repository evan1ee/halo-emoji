# ADR-0008: The AI service generates validated recipes only, in TypeScript

- **Status:** Accepted; the service (standalone TypeScript service, provider abstraction) superseded by
  [ADR-0029](ADR-0029-claude-code-authoring-skill-and-mcp.md). The rule that AI outputs recipes only, never code, stands
- **Date:** 2026-12-09

## Context

Users will describe effects in natural language. Model-written code or shaders cannot be validated for safety,
performance or cross-platform behaviour, and cannot run offline on the client without review.

## Decision

- The Halo FX AI Authoring Service outputs **schema 4 recipes** (or JSON Patches to recipes) and diagnostics. It never
  outputs Swift, TypeScript, Metal, WGSL or GLSL.
- It is a standalone TypeScript/Node service. It reuses `@halo-fx/core` (schema, registry, migrator, validator), the
  same code as the Web runtime.
- Model output is constrained by the JSON Schema (structured output or tool use). Then the service validates it
  structurally and semantically and repairs it in a bounded loop. Only valid recipes are returned.
- Clients validate again before playing ([AI_VALIDATION](../ai/AI_VALIDATION.md)). The service is not trusted.
- Models are reached through a provider abstraction. The default provider is Anthropic Claude, configured by model id.

## Consequences

- AI creativity is bounded by the registry. New expressive power comes from new capabilities, not from prompts.
- Playback never depends on the service: generated recipes are stored and played offline.

## Alternatives considered

- **Generate shader or script code.** Rejected for security, review cost and portability.
- **Python service.** A richer ML ecosystem, but it would need a second validator implementation that could drift from
  the runtime's. Embeddings or evaluation tooling in Python can still sit beside it as offline jobs.
