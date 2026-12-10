# AI Generation

> **Superseded (2026-12-10) by [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md).** This document describes the withdrawn AI Authoring Service and is kept as a record. Generation is done by Claude Code with the [`halo-fx-author` Skill](AUTHORING_SKILL.md) and the [MCP tools](MCP_SERVER.md). What carries over: brief before recipe, validation with problems fed back by JSON Pointer, and deterministic optimisation passes (still planned for `@halo-fx/core`, M3). What is new: every draft is rendered and inspected.

## Purpose

How the service turns a prompt into one valid recipe (`recipes:generate`) and how it fits a recipe to a budget
(`recipes:optimize`).

## Pipeline

```mermaid
sequenceDiagram
  participant S as Studio
  participant A as AI service
  participant M as Model provider
  participant V as @halo-fx/core validator
  S->>A: generate {prompt, targets, tier, registry}
  A->>M: 1 brief: intent → effect brief (JSON)
  M-->>A: brief {subject, mood, palette, energy, beats, sound, haptics}
  A->>A: 2 capability slice for targets (+ presets by tag)
  A->>M: 3 recipe under JSON Schema constraint
  M-->>A: candidate recipe
  A->>V: 4 validate (V0–V4) + budget estimate
  alt problems
    A->>M: 5 repair with problems (rule, JSON Pointer, message), ≤ 2 rounds
    M-->>A: corrected candidate
    A->>V: validate again
  end
  A->>A: 6 optimise (deterministic) + compute requires
  A-->>S: recipe + diagnostics + explanation
```

Steps 1 and 3 may be a single model call for short prompts; the brief is kept as an internal artefact for logging and
evaluation.

## The effect brief

An internal, structured restatement of the intent. It keeps the creative reading separate from the vocabulary.

| Field | Example |
|---|---|
| `subject` | "a campfire that crackles and sends smoke upward" |
| `mood` | warm, calm |
| `palette` | ["#ff8a2b", "#ffd36b", "#5b4a44"] |
| `energy` | 0.6 (0–1) |
| `beats` | [{"at": 0.2, "what": "ignite"}, {"at": 1.4, "what": "flare"}] |
| `sound` | "soft crackle, low whoosh" |
| `haptics` | "gentle pulses on the flares" |
| `duration` | 3.2 s (≤ 5) |

## Rules the generator follows

- Use only capability ids in the slice. Prefer few layers that matter over many that do not.
- Respect `limits` (duration, particle budget, soft-fill screens, haptic comfort budget) before validation, not after.
- Sound and haptics are `optional` unless the prompt clearly makes them the point (`preferred`); never `required`
  ([AGENTS.md](../../AGENTS.md) rule 7).
- Set `variation.profile` to the closest profile ([VARIATION_SYSTEM](../multimodal/VARIATION_SYSTEM.md)) so replays vary naturally.
- Fill `meta.name`, `meta.summary` and `meta.tags` in the request locale, set `meta.origin` to `ai` and `meta.locale`;
  `meta.author` is the requesting user's Creator ID (from the token; never an account identifier), and sources used are recorded in `meta.lineage`.

## Optimisation

`recipes:optimize` is deterministic code in `@halo-fx/core` (M3), also run at the end of each generation:

1. **Target restriction.** Remove blocks whose capabilities are not playable on `targets` and report each removal as a
   warning. (The registry has no per-capability substitutes yet; adding them is an extension point of
   [CAPABILITY_REGISTRY](CAPABILITY_REGISTRY.md).)
2. **Budget fitting.** Scale counts proportionally until the estimated peak particles and soft-fill screens fit the
   tier budget; shorten the longest lives to the 4.95 s clamp.
3. **Haptic comfort.** Thin haptic events to the comfort budget and minimum spacing.
4. **`requires` computation.** Recompute `requires.capabilities` and `requires.registry` from the content.

Every change is returned as a JSON Patch so the Studio can show and undo it.

## Status

**Specified** (M4); optimisation passes are M3 in `@halo-fx/core`.
