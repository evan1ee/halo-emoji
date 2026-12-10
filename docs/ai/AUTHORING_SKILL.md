# The `halo-fx-author` Skill

- **Status:** specified (2026-12-10, [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)).
  Planned at `.claude/skills/halo-fx-author/`.
- **Role:** the creative and technical knowledge Claude Code uses to author Halo FX effects: not only valid recipes,
  but visually sophisticated, distinctive scenes. It executes nothing; the [MCP server](MCP_SERVER.md) does.

## Boundaries

- **Authoring guidance, not specification.** The schema, registry, validation rules and limits live in `spec/` and
  [docs/recipes](../recipes/RECIPE_SPECIFICATION.md). The Skill links to them and asks the MCP server for the current
  values (`get_recipe_schema`, `list_capabilities`); it never copies a limit or a rule as its own, so it cannot drift.
- **Recipes only.** It never asks for code, shader source, scripts, URLs or assets (AGENTS.md rule 2; ADR-0008).
- **Portable.** It authors for both iOS and Web semantics: no platform-specific behaviour, and it reports
  `playable.web` honestly while the Web runtime plays no recipes.
- **Clean room.** Examples and references are the team's own (AGENTS.md rule 9).

## Layout

```text
.claude/skills/halo-fx-author/
  SKILL.md                     when to use it; the workflow; the rules that are never broken
  reference/
    recipe-format.md           how to read the schema: units, spans, TimeRefs, layers, modules, passes, washes
    capabilities.md            the vocabulary by family, what each looks like and costs (from the registry, by id)
    design-principles.md       meaning first; hero as a lit form; one idea per effect; restraint
    composition.md             stage use, focal point, depth planes, framing at chat size and full screen
    choreography.md            arc, timing, acts and beats, anticipation, follow-through, secondary motion, endings
    particles-and-modifiers.md populations, emitters, motion types, forces and fields, modifiers, materials
    spatial-motion.md          paths: wave, orbit, spring, bezier, gust, vortices, attractors, curl; parallax
    light-and-layering.md      back / light / front, additive light, glow, bloom, vignette, backdrop, flashes
    events.md                  beats, sound and haptic tracks on the beats, interaction responses
    determinism.md             seeds, named streams, variation profiles and ceilings, what never to rely on
    performance.md             the cost model (soft fill, not count), tiers, Low Power thinning, passes per tier
    quality.md                 the quality standard below, the gates and how to read the measures
    review-checklist.md        what to look for in frames, per criterion, with the fixes that usually work
  examples/
    *.v4.json                  production-quality recipes, each with a design note and its rendered keyframes
```

## Workflow (SKILL.md)

Every authoring task follows these steps; rendering and inspection are not optional.

1. **Read the brief for meaning.** What should the reader feel, in one sentence, readable in under 1 s without text.
2. **Write the design note** before any JSON (template below).
3. **Choose capabilities** from `list_capabilities` (playable on iOS from a recipe). Anything missing is recorded as
   a capability gap, not faked with primitives.
4. **Write the complete recipe**: `format`, `schema`, `id` (`ai.<name>`), `meta` (name, summary, origin `ai`,
   author), `stage`, `timeline`, `visual`, sound and haptics as `optional` or `preferred` only (AGENTS.md rule 7),
   `variation`, `quality.poster`.
5. **Validate** (`validate_recipe`) and fix every problem at its JSON Pointer.
6. **Render** (`render_recipe`), then **inspect** (`inspect_render`) the contact sheet and the peak, anticipation and
   ending frames at full size.
7. **Critique in writing** against each [quality criterion](#quality-standard): what is weak, where (time and
   region), why, and the change that should fix it.
8. **Refine and re-render**; use `compare_renders` against the previous run so each change is seen, not assumed.
   Check other seeds (at least 3) and `intensity: subtle` and `epic`, and Light.
9. **Profile** (`profile_recipe`) at `mobile` and `high`.
10. **Stop** when every criterion scores at least 3 and the mean is at least 4 in the self-review, the gates pass and
    the profile passes; or report honestly that the engine cannot express the brief, with the gaps.
11. **Save** the recipe and report; **publish** only after a human approves (`publish_recipe`).

### Design note template

| Field | Content |
|---|---|
| Message | The feeling, in one sentence |
| Hero | The main subject and how it is drawn as a lit, shaded, moving form (never an emoji or flat icon) |
| Arc | Anticipation, peak (no earlier than 0.8 s) and resolve (done by 4.5 s), with times; acts and beats |
| Depth | Background, midground and foreground: what is in each, scale and speed per plane |
| Light | Key light, additive layers, glow and bloom, backdrop and vignette, flashes (≤ 3 per second) |
| Motion | The motion language: paths, forces, easing, secondary motion, what follows through |
| Ending | How it resolves: settle, disperse, fade, hold; nothing simply stops |
| Sound and touch | Cues and haptics on anticipation, peak and resolve |
| Capabilities | Ids used; gaps found |
| Budget | Expected peak particles and soft fill at `high` and `mobile` |

## Content requirements by topic

| Topic | Must teach |
|---|---|
| Effect design | One idea per effect; the hero is a form, not a symbol; avoid the generic icon-plus-particle-spray; distinct from every release effect ([EFFECT_QUALITY_PROCESS §1](../quality/EFFECT_QUALITY_PROCESS.md#1-what-the-release-effects-look-like-2026-12-10) lists the failures to avoid) |
| Composition | Use of the stage at the peak; a clear focal point; at least two depth planes; the rule of where the eye goes first; legibility at chat size |
| Timeline and choreography | Acts and beats as the skeleton; `timing.start` with TimeRefs instead of hard-coded delays; staggering; overlap between phases so there is no dead air (Q2); a resolve that lands |
| Particles and modifiers | Emitter choice; spans for organic variety; `count` vs `fixedCount`; trail, sway, twinkle, spin, flip, bob, beats, orient, facing; materials |
| Spatial choreography | Motion types and when each reads as natural; force fields (curl, vortices, attractors, wind) for swirling and organic flow; parallax through correlated size and speed per plane |
| Lighting and layering | The three layers and blend modes; light-led design; glow and bloom; backdrop and vignette to set mood; flashes sparingly; strong in Dark and in Light |
| Event-driven effects | Beats that drive particles (`modifiers.beats`), sound and haptic tracks on the same beats; interaction rules |
| Randomization and determinism | Seeds and named streams ([VARIATION_SYSTEM](../multimodal/VARIATION_SYSTEM.md)); variation profiles within the registry ceilings; nothing depends on the clock |
| Performance | Soft fill dominates frame cost ([PERFORMANCE_BUDGETS](../performance/PERFORMANCE_BUDGETS.md#why-soft-fill-not-particle-count)); tier scaling; passes per tier and `identity`/`substitute`; Low Power thinning |
| Visual quality | The standard below, with the measures that indicate each problem |
| Examples | At least four complete recipes of different families (elemental, celebration, emotion, cosmic), each with its design note, keyframes and report |

## Quality standard

Every generated effect is evaluated on these ten criteria, 1 to 5, in the self-review after each render. They extend
the blind review's criteria ([EFFECT_QUALITY_PROCESS stage 4](../quality/EFFECT_QUALITY_PROCESS.md#stage-4-blind-human-review-on-video))
for authoring; the human review remains the acceptance step.

| Criterion | 5 means | Evidence |
|---|---|---|
| Composition | The peak frame uses the stage with a clear focal point; nothing important is cut off or crowded | Peak frame; `boxW`, `boxH` |
| Visual hierarchy | The hero reads first, supporting elements second, ambience last | Peak and anticipation frames |
| Spatial depth | At least two depth planes with distinct scale, speed, brightness and blur | Contact sheet; parallax visible across frames |
| Motion quality | Eased, with anticipation, follow-through and secondary motion; nothing linear or robotic | Frames around the peak (`capture_frames around`); `motion` series |
| Temporal progression | A build, one peak and a resolve; no dead air | `energy` and `lit` series; gate Q2 |
| Lighting | Light-led: glow, bloom, additive light; mood from backdrop and vignette; strong in both themes | Dark and Light keyframes; `energy` |
| Originality | Not mistakable for a release effect; not an icon plus spray | Comparison with the nearest release effects (`compare_renders`); gate Q4 |
| Visual cohesion | One palette, one material language, one motion language | Contact sheet |
| Ending and transitions | Phases hand over without popping; the ending resolves rather than stops | Last 1 s of frames; frame-to-frame `motion` |
| Performance | Within budget at `mobile` and `high`, with headroom | `profile_recipe`; gate Q8 |

**Pass for publishing:** every criterion ≥ 3, mean ≥ 4, gates Q1, Q2, Q4 and Q8 pass (or a reasoned waiver), and a
human approves. An AI review may reject an effect; it never accepts one into the release catalogue (AGENTS.md rule 16).

## Status

Specified. The Skill is written in step 5 of the [migration plan](AUTHORING_MIGRATION_PLAN.md#6-increments), after
the MCP tools it relies on exist, so its examples carry real renders.
