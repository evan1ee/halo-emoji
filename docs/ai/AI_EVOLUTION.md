# AI Evolution and Variation

> **Superseded (2026-12-10) by [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md).** This document describes the withdrawn AI Authoring Service and is kept as a record. Evolution and variation are authoring practice in the [Skill](AUTHORING_SKILL.md). What carries over: an edit changes only what the request asks for and leaves the rest byte-identical; each version is rendered and compared with the previous one ([`compare_renders`](MCP_SERVER.md#compare_renders)).

## Purpose

Refining a recipe by conversation ("make it warmer", "slower smoke", "add a thump at the end") and proposing
alternatives, without losing what the user already likes.

## Evolution (`recipes:evolve`)

- Input: the current recipe, an instruction and optional `lock` JSON Pointers (parts that must not change).
- The model returns an **RFC 6902 JSON Patch**, not a new recipe. The service applies it, rejects operations touching
  locked paths, validates, repairs (≤ 2 rounds, still as patches) and optimises.
- The result keeps `id`, increments `meta.revision` and is marked `meta.origin: ai`; variants get a new id, the
  requesting user's Creator ID as `meta.author`, and the source appended to `meta.lineage` (relation `variation`). Evolving someone
  else's recipe is a remix and follows [RECIPE_SHARING](../studio/RECIPE_SHARING.md) (public sources only).
- The response has both the patched recipe and the final combined patch, so the Studio can show a diff and undo.

```mermaid
stateDiagram-v2
  [*] --> Draft
  Draft --> Proposed: evolve(instruction)
  Proposed --> Draft: accept (patch applied)
  Proposed --> Draft: reject (patch dropped)
  Draft --> Draft: manual edit in Studio
  Draft --> Saved: save
  Saved --> Draft: open
```

### Why patches

- Unrelated parts stay byte-identical, so the user's manual tweaks are not overwritten.
- Patches are small, reviewable and cheap in tokens.
- The Studio's undo stack works the same for AI and manual edits.

## Variation (`recipes:vary`)

Returns 1–4 alternatives along one axis:

| Axis | Typically changes |
|---|---|
| `palette` | colors, washes, glyph tints |
| `energy` | counts, speeds, `variation.energy`, haptic intensity |
| `motion` | motion kinds and parameters, forces, curves |
| `sound` | audio cues, motifs and tracks |
| `any` | model's choice, at most two axes per variant |

This is **authoring-time** variation: each variant is a different recipe. It is distinct from **play-time** variation,
where one recipe looks a little different on each replay because of the seed and the variation profile
([VARIATION_SYSTEM](../multimodal/VARIATION_SYSTEM.md)). Neither ever uses the wall clock.

## Status

**Specified** (M4).
