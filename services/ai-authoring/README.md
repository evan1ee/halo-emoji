# services/ai-authoring — withdrawn

**Status: withdrawn (2026-12-10), never built.** The planned hosted AI Authoring Service (a TypeScript/Node HTTP
service with a model-provider abstraction) is replaced by AI authoring in Claude Code
([ADR-0029](../../docs/decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)):

| Replaced by | For |
|---|---|
| [AI_ARCHITECTURE](../../docs/ai/AI_ARCHITECTURE.md) | Claude Code, the Skill, the MCP server, the engine and the library |
| [AUTHORING_MIGRATION_PLAN](../../docs/ai/AUTHORING_MIGRATION_PLAN.md) | What happened to each planned part |
| [MCP_SERVER](../../docs/ai/MCP_SERVER.md) | The local tools (planned at `tools/mcp-server`) |
| [AUTHORING_SKILL](../../docs/ai/AUTHORING_SKILL.md) | The authoring knowledge (planned at `.claude/skills/halo-fx-author`) |

Nothing will be added to this folder. It is kept so that older links resolve; it can be deleted once no document
points here.
