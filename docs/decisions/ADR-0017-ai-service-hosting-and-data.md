# ADR-0017: AI service hosting, authentication and data policy

- **Status:** Superseded by [ADR-0029](ADR-0029-claude-code-authoring-skill-and-mcp.md) (no AI service is built)
- **Date:** 2026-12-09

## Context

[ADR-0008](ADR-0008-ai-generates-recipes-only.md) defines what the AI service does. Where it runs, how clients
authenticate and what it keeps were open.

## Decision

1. **Provider:** Anthropic Claude is the default model provider, behind a provider abstraction (`ModelProvider`) so
   others can be added without API changes.
2. **Hosting:** the service runs centrally inside Halo's backend infrastructure. Clients never call model providers
   directly.
3. **Authentication:** Halo's backend issues **short-lived, user-scoped tokens** (minutes, bound to the signed-in user
   and to the AI scopes). The service never sees Halo account credentials.
4. **Secrets:** provider API keys live only on the server (the backend secret store), never in apps or recipes.
5. **Data:** **no prompt or output retention by default.** Operational logs hold metrics only (latency, validity,
   repairs, token counts). Storing prompts and outputs for quality evaluation requires the user's **explicit opt-in**,
   is revocable, and is kept separately with a fixed retention period set by Halo's privacy policy.

## Consequences

- Rate limits and quotas are enforced per user from the token.
- Evaluation sets come from opt-in data and synthetic prompts only.

## Alternatives considered

- **A separate deployment outside Halo's backend.** Rejected for now: duplicates auth and operations.
- **Client-side provider calls.** Rejected: exposes keys and bypasses validation.
