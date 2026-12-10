# Native vs Recipe Benchmark: `sky_lanterns`

- **Status:** planned run; §2 to §4 are a source analysis (2026-12-10), not yet confirmed by renders. The run is step 6
  of the [migration plan](AUTHORING_MIGRATION_PLAN.md#6-increments) and needs the MCP tools.
- **Question:** is the declarative recipe system expressive enough for cinematic-quality AI authoring? `sky_lanterns`
  is the test because it is the audit's top-rated effect (mean 4.70, "lanterns rise and recede in depth; beautiful and
  calm", [EFFECT_SCORES](../audit/effects/EFFECT_SCORES.md)), a calibration reference for the visual gates, and a
  hand-written choreography, not a recipe.
- **Rule:** the recipe version is a benchmark, id `ai.bench.sky_lanterns`. It never replaces the native effect,
  which is archived and keeps its plan ([ADR-0026](../decisions/ADR-0026-archive-without-compatibility.md)); a
  conversion is adopted only when exact (AGENTS.md rule 11).

## 1. Procedure

1. Claude Code reads the native source (`packages/ios/Sources/HaloFXArchive/Library/Express/ExpandedA.swift`,
   `skyLanterns()`) and writes its own design note of the effect: composition, depth, light, motion, arc.
2. It writes the recipe with the [Skill](AUTHORING_SKILL.md) and validates it.
3. It renders both (`render_recipe` with `effect: "sky_lanterns"` and with the recipe), seeds 42, 7 and 1234, Dark
   and Light, intensity `normal`, tier `high`.
4. It compares at the audit's times 0.4, 1.0, 1.6, 2.4 and 3.4 s (`compare_renders`), plus the peak.
5. It iterates on the recipe until no further change brings it closer; then it lists what still differs and why.
6. It records each difference as either an authoring fix (the vocabulary can express it) or a capability gap, and
   proposes the smallest extension for each gap.

**Pass for the benchmark:** the recipe passes the same gates as the native effect, a blind reviewer cannot reliably
tell which is which at the five times, and every remaining difference is explained.

### Reference measures (native, seed 42, Dark, 390×844)

From [`frame_metrics.json`](../audit/effects/evidence/frame_metrics.json): duration 4.78 s; Q1 energy 0.124 (gate ≥ 0.06);
Q2 dead share 0.061 (≤ 0.15); Q4 glyph share 0 (≤ 0.25); peak at 2.1 s.

| t (s) | lit | energy | box w × h | motion |
|---|---|---|---|---|
| 0.4 | 0.003 | 0.037 | 0.56 × 0.89 | 0.007 |
| 1.0 | 0.096 | 0.067 | 0.91 × 0.92 | 0.021 |
| 1.6 | 0.268 | 0.112 | 1.00 × 1.00 | 0.053 |
| 2.4 | 0.316 | 0.132 | 1.00 × 1.00 | 0.060 |
| 3.4 | 0.228 | 0.108 | 1.00 × 0.68 | 0.055 |

## 2. The native composition (source analysis)

| Element | Native construction | Effect on screen |
|---|---|---|
| Mood | `backdrop` 0.66, navy (0.04, 0.04, 0.12); amber vignette at 0.15 s, strength 0.2, 3.9 s; cathedral acoustics | Twilight sky, warm edges |
| Lanterns | `max(9, count(20))` lanterns; depth plane = index mod 3 | Three interleaved depth planes |
| Depth | Per plane, correlated: rise speed 0.17–0.23 / 0.23–0.29 / 0.29–0.36 × stage height per s; radius 13–18 / 20–26 / 28–36 pt | Far lanterns are small and slow, near ones large and fast: parallax |
| One lantern = three particles sharing one draw | `glow` (back, size radius × 2.8), `orb` trail 5 = `orb.skyLantern` (front, size radius), and on every second lantern a twinkling `spark` (light) starting just below it at 0.85 × its speed | A paper lantern with its own halo and an ember trailing beneath it |
| Shared motion | Same origin, velocity (dx ±6 pt/s), delay 0–1.35 s, life 2.9–3.6 s, phase and `wave` drift (amplitude 12–26 pt, 0.9–1.7 Hz) for the three parts | Halo and body sway together |
| Ambient | 55 twinkling sparks over 10–100% of the height, rising 20–60 pt/s, 1.6–2.6 s | Embers in the air |
| Sound and touch | `breeze`, `padSwell`, a six-note pentatonic `harp` motif; one gentle `swell` haptic | Calm, rising |

## 3. Expected mapping to schema 4

| Native | Recipe | Exact? |
|---|---|---|
| Backdrop, vignette, acoustic space | `stage.backdrop`, `visual.washes.vignettes`, `stage.space: "cathedral"` | Yes |
| Lantern body | layer `shape: "orb.skyLantern"`, `layer: "front"`, area emitter `x [0.08, 0.92]`, `y` just below the stage, `motion: wave` | Yes per particle |
| Depth planes | Three body layers, one per plane, each with its own `size` and `velocity.y` span | Equivalent distribution; different random order, so not plan-identical |
| Halo | Three `glow` layers on `back`, one per plane | **No**: drawn independently, each halo lands somewhere other than its lantern (gap C1) |
| Ember under every second lantern | A `spark` layer on `light` | **No**: not attached to a lantern, and no "every second" subset (gap C1) |
| Ambient sparks | `spark` layer, `twinkle: true` | Yes |
| Speeds as a share of stage height; start offsets in points × scale | Velocities in design points × `min(w, h) / 390`; positions in stage fractions | Same at 390 × 844; different on other aspect ratios (gap C2) |
| `max(9, count(20))` | `count: 20` scaled by intensity | Equivalent at the current intensity factors (subtle gives 11) |
| Sound, haptic | `audio.tracks` (or the legacy `motifs`) with `harp`, `breeze`, `padSwell`; `haptics` `swell` | Expected yes; confirm by listening |

## 4. Capability gaps and the smallest extensions

Ranked by visual impact. Each is a proposal; it enters through the schema, registry, validation rules and reference
validator, in that order (AGENTS.md rule 1), and must not change the random draws of any existing field (rule 3).

| Id | Gap | Why it matters beyond this effect | Smallest extension (proposal) |
|---|---|---|---|
| **C1** | **Attached companion particles.** A layer cannot spawn particles that share another particle's draw (origin, velocity, timing, phase, motion). | Every compound object needs it: a lantern and its halo, a meteor and its glow, a debris chunk and its dust, a firework shell and its trail. Without it a recipe either loses the halo or gets halos floating apart from their bodies. | `layer.companions`: up to 4 entries `{ shape, layer, colors?, sizeScale, offset?, velocityScale?, delay?, lifeScale?, every? }`. Each companion copies its parent particle's draws and transforms them; any extra randomness (colour pick) comes from a new named stream, so parents draw exactly as before. Budget counts companions. |
| **C2** | **Stage-relative units for speed and offsets.** Velocities and offsets are in design points scaled by the short side. Native shows can move by shares of the stage height. | Rising and falling effects (lanterns, rain, balloons, confetti) cover a different share of a tall or wide stage in the same time; their timing changes with the device. | An optional `velocity.units: "stage"` (and `emitter.units`) meaning shares of the stage height (y) and width (x) per second. Default unchanged. |
| C3 | **Subset of a population** ("every second lantern"). | Accents on some members only. | Covered by C1's `every`; no separate feature. |

Not gaps (expressible today): correlated depth planes (one layer per plane), wave drift, twinkle, backdrop and
vignette, the sound and haptic design.

**Expected verdict to confirm by rendering:** with C1 the recipe system expresses `sky_lanterns` faithfully at
390 × 844; without it, the strongest visual cue of the effect, each lantern's own warm halo, cannot be reproduced.
C1 is therefore the first architecture extension to make for cinematic authoring.

## 5. Results

Not run yet. This section will hold the rendered comparisons (contact sheets and measure deltas), the final recipe,
the reviewer's judgement and the confirmed gap list.
