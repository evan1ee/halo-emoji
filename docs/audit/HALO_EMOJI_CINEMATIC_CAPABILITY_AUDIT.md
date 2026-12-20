# Halo Emoji — Cinematic FX Capability & Architecture Audit

> Superseded on 2026-12-19 by [EXPRESSIVE_CAPABILITY_AUDIT.md](EXPRESSIVE_CAPABILITY_AUDIT.md). Kept as a record of registry revision 15.

*Date: 2026-12-17 · Scope: Full source, schema, registry, renderer, and device-evidence audit of `halo-emoji` (iOS SwiftPM runtime, Schema 5 recipe system, Capability Registry rev 15, and `@halo-fx/core` Web portable core).*

*Status labels (per `AGENTS.md`): **Implemented** (verified in source with file path), **Specified** (declared in `spec/` schema or registry, not wired in runtime), **Planned** (marked `planned` in `spec/capabilities/registry.json` or ADRs), **Unverified** (requires physical-device or implementation-level validation).*

**Authoritative references (not duplicated here):**
- Capability Registry (rev 15, 286 entries): [spec/capabilities/registry.json](../../spec/capabilities/registry.json)
- Schema 5 contract: [spec/recipe/v5/recipe.schema.json](../../spec/recipe/v5/recipe.schema.json)
- Prior baseline audits: [HALO_APP_ARCHITECTURE_AUDIT.md](./HALO_APP_ARCHITECTURE_AUDIT.md), [EFFECT_QUALITY_AUDIT.md](./EFFECT_QUALITY_AUDIT.md)
- Acceptance & device evidence: [HALO_EMOJI_V1_ACCEPTANCE_REPORT.md](../quality/HALO_EMOJI_V1_ACCEPTANCE_REPORT.md), [release_sweep.json](../performance/evidence/release_sweep.json), [metal_timing.json](../performance/evidence/metal_timing.json)
- Companion deliverables: [HALO_EMOJI_CINEMATIC_GAP_ANALYSIS.md](./HALO_EMOJI_CINEMATIC_GAP_ANALYSIS.md), [HALO_EMOJI_CINEMATIC_ROADMAP.md](./HALO_EMOJI_CINEMATIC_ROADMAP.md)

---

## Executive Verdict

**Can the current Halo Emoji architecture achieve cinematic-quality effects without major architectural changes?**

**NO.**

The engine has a solid deterministic foundation (`frame = f(plan, t)`), respectable procedural building blocks in its legacy Schema 4 core (`FlowFieldModule`, `ShapeGrowthModule`, `EnvironmentModule`, `LightSurfaceModule`, `EffectChoreography`), and verified 60 FPS headroom on iPhone 16 for the current 30-effect catalogue (max p95 5.42 ms, 0 hitches after flame-sprite prewarm). However, **two fundamental architectural ceilings** prevent it from producing film-quality cinematic VFX:

1. **The Schema 5 Compiler Disconnect (P0):** Although `spec/recipe/v5/recipe.schema.json` declares Schema 5 an additive superset of Schema 4, the actual iOS Schema 5 parser and compiler (`packages/ios/Sources/HaloFXCore/EffectRecipeV5+JSON.swift` and `EffectRecipeV5.swift`) **silently drop** `timeline`, `stage`, `visual.fields`, `visual.shapes`, `visual.environment`, `visual.passes`, `variation`, `interaction`, `modifiers.depth`, `fx[].params`, `fx[].layer`, and `actions[].params`. Consequently, **0 of the 30** v1.0 catalogue recipes use flow fields, procedural shapes, environment modules, shader passes, bloom, or named timelines.
2. **The Split Canvas/Metal Renderer Ceiling (P0):** `EffectMetalRenderer` (`packages/ios/Sources/HaloFXVisual/EffectMetalRenderer.swift`) renders only a narrow subset of soft fills (4 `back` kinds, 6 `light` kinds, 0 `front` kinds, 0 characters, 0 bloom). Worse, SwiftUI cannot apply `.distortionEffect` or `.colorEffect` to a `UIViewRepresentable` (`CAMetalLayer`), so **any** effect using `bloom`, any distortion/color pass (`shockwave`, `lens`, `swirl`, `shimmer`, `dissolve`, `grade`), or any `.burst`/`.bolt`/`.flame` on `light` falls back completely to CPU-recorded SwiftUI `Canvas` (`EffectPlayer.swift:194-220`, `EffectSoftShape.swift:406-415`, `EffectPassLayer.swift:65-67`). There is no unified GPU render-to-texture pipeline, no HDR bloom, no 2D dynamic lighting/normal shading, and no per-particle shader extensibility.

### Direct Answers to Core Audit Questions

| Question | Verdict | Technical Evidence |
|---|---|---|
| **Is the current Action Library sufficient?** | **NO** (`INSUFFICIENT`) | `InteractionLibrary.swift` implements 20 character-only kinematic macros (move/relation/combat/affection) baked at 60 Hz. Zero physical, particle, or elemental actions (`ignite`, `burn`, `explode`, `shatter`, `dissolve`, `freeze`, `swirl`, `collapse`, `reassemble`). |
| **Is the current FX system sufficient?** | **NO** (`INSUFFICIENT`) | Schema 5 exposes only 12 hardcoded `FXLibrary` presets (`FXLibrary.swift`) with no `params` support; `PyroFXModules.swift` is unused by recipes; v4 modules (`FlowFieldModule`, `ShapeGrowthModule`, `EnvironmentModule`, `LightSurfaceModule`) are unreachable from Schema 5. No sub-emitters, no particle collisions, no fluid/volumetric shaders. |
| **Is the current Recipe system sufficient?** | **NO** (`INSUFFICIENT` in v5 runtime; `SUFFICIENT WITH EXTENSIONS` in schema) | Schema 5 JSON Schema has rich structure, but `EffectRecipeV5+JSON.swift` drops 10+ top-level/nested blocks. Even once wired, recipes lack reusable sub-compositions/macros, time-varying emission rates, particle-to-character parent attachment, and FX-triggered events. |
| **Is the renderer sufficient?** | **NO** (`INSUFFICIENT`) | Split Canvas + partial Metal soft-fill backend; `render.metal.softfill` currently fails the M6 timing gate on `[ios-9, macos-8]` (`npm run check`); no render-to-texture graph; Canvas bloom (`EffectRenderer.swift:65-83`) is SDR blur-and-multiply; no dynamic lighting, refraction, or motion blur; Web has **no** renderer or recipe interpreter (`@halo-fx/core` is RNG/noise/variation only). |
| **What is the single biggest limitation?** | **Dual architectural fracture** | (1) Schema 5 silently discards the engine's own cinematic modules (`fields`, `shapes`, `environment`, `passes`, `timeline`); (2) the split SwiftUI Canvas / `CAMetalLayer` architecture makes Metal acceleration mutually exclusive with shader passes and bloom. |
| **What should be implemented first?** | **Schema 5 ↔ v4 Engine Parity** | Wire `timeline`, `stage`, `visual.fields`, `visual.shapes`, `visual.environment`, `visual.passes`, `variation`, `modifiers.depth`, and `fx[].params` into `EffectRecipeV5+JSON.swift` and `EffectRecipeV5.swift`. This unlocks existing deterministic engine capabilities immediately before touching the renderer. |

### Subsystem Capability Verdicts

| Subsystem | Verdict | Summary |
|---|---|---|
| **FX Engine (Core Simulation & Primitives)** | `INSUFFICIENT` | Strong closed-form motion + compile-time baked flow fields and procedural shapes exist in v4, but lack sub-emitters, inter-particle/obstacle collisions, volumetric fire/smoke/water shaders, and dynamic 2D lighting—and are disconnected from v5. |
| **Action Library (`InteractionLibrary`)** | `INSUFFICIENT` | Expressive for 2-character comic slapstick (`attack`, `dodge`, `recoil`, `hug`), but purely kinematic emoji transforms. Cannot drive FX physics, state changes, fragmentation, or environmental forces. |
| **Composition System** | `INSUFFICIENT` | Has a deterministic 60 Hz event DAG (`actions[].emits` → `{on, offset}`), but no nested/reusable sub-recipes, no continuous parent-child attachment for particles, no conditional branching, no shared scene-wide force fields, and no `timeline` acts/beats in v5. |
| **Renderer (iOS)** | `INSUFFICIENT` | Hybrid Canvas + partial Metal soft-fill + SwiftUI stitchable passes cannot run together; lacks unified Metal offscreen compositor, HDR bloom, 2D lighting, refraction, and GPU particle rendering for front/complex kinds. |
| **Renderer (Web)** | `NOT IMPLEMENTED` | `packages/web/core/` (`@halo-fx/core`) implements only `SplitMix`, `valueNoise`/`fbm`, `EffectStreams`, and `EffectVariation`. Zero Web recipe interpreter, zero Web renderer (`ios:true web:false` on all 46 recipes in `npm run check`). |
| **Recipe Schema (`v5`)** | `SUFFICIENT WITH EXTENSIONS` | Clean declarative data-only contract with good limits and validation (`tools/spec-check`). Needs reusable macro/group blocks, emission-rate curves, sub-emitters, and dynamic-light/material parameters. |
| **Recipe Compiler (`EffectRecipeV5`)** | `INSUFFICIENT` | Silently drops `timeline`, `stage`, `visual.fields`, `visual.shapes`, `visual.environment`, `visual.passes`, `variation`, `interaction`, `modifiers.depth`, `fx[].params`, `fx[].layer`, and `actions[].params`. |
| **Determinism & Seeded Variation** | `SUFFICIENT` | `SplitMix` + `EffectNoise.derive` named streams + closed-form `f(plan, t)` + compile-time baking guarantee bit-exact cross-device replay and arbitrary-timestamp scrubbing. |
| **Performance Governance (iPhone 16)** | `SUFFICIENT WITH EXTENSIONS` | `EffectQualityGovernor` (ADR-0020) and `EffectBudget` work well for current catalogue (≤5.42 ms p95, 0 hitches), but `EffectBudget.standard` (500 particles / 12 screens soft fill) and Canvas overdraw will bottleneck cinematic scenes without unified Metal rendering. |

---

## 1. Existing Architecture Audit

### 1A. FX Engine Audit

Evaluated against `EffectScript+Particle.swift`, `FlowFieldModule.swift`, `ShapeGrowthModule.swift`, `EnvironmentModule.swift`, `LightSurfaceModule.swift`, `EffectAdvanced.swift`, `EffectSoftShape.swift`, `EffectFlameSprites.swift`, `EffectPuffSprites.swift`, `FXLibrary.swift`, `PyroFXModules.swift`, and `EffectRecipeV5+JSON.swift`.

| Capability | 1. Exists? | 2. Completeness | 3. Available to v5 Recipe Authors? | 4. Composable? | 5. Deterministic? | 6. Quality Limitations | 7. Cinematic? |
|---|---|---|---|---|---|---|---|
| **Particle systems** | Yes (`EffectScript.swift`, `EffectStage.swift`) | Implemented (29 kinds + 47 variants; `back`/`light`/`front` layers) | Partially (`visual.layers` works; `fx.*` wraps 12 fixed presets; `modifiers.depth` dropped in v5) | Moderate (independent layers; no sub-emitters or emitter-rate curves) | Yes (fixed 20-draw contract + `SplitMix`) | No spawn-over-time curves, no size/color-over-life curves (hardcoded per kind), 500 live particle budget (`EffectBudget.standard`) | **No** (stylized) |
| **Procedural geometry** | Yes (`ShapeGrowthModule.swift`, `EffectSoftShape.swift`) | Implemented (5 operators: `branch`, `fragments`, `morph`, `helix`, `ring`) | **No** (`visual.shapes` dropped by `EffectRecipeV5+JSON.swift`; only `fx.energy.lightning` makes a 7-segment unbranched bolt) | Limited (fragments can feed into `FlowFieldModule.Forces` in v4) | Yes (build-time generation) | `fragments` uses uniform diamond `shape.shard` particles rather than true clipped Voronoi polygons; `branch` is static once generated | **Partial** (good base, blocked in v5) |
| **Motion & animation** | Yes (`EffectScript+Particle.swift`) | Implemented (10 closed-form motions + `track` + 12 modifiers) | Partially (via `visual.layers`; `fx.*` hardcodes `.ballistic`) | Low (one `Motion` enum per particle; only `sway`/`bob` compose on top) | Yes (`O(1)` pure `position(at:)`) | Cannot blend two motions (e.g., `orbit` + `gust`) without baking a track | **Partial** |
| **Physics-based movement** | Partial (`EffectScript+Particle.swift`, `FlowFieldModule.swift`) | Partial (gravity, exponential drag, damped spring, floor bounce, Euler flow integration) | Partially (`gravity`/`drag`/`bounce`/`spring` via `visual.layers`; flow fields dropped in v5) | Low (each particle independent; no rigid body, no angular momentum transfer) | Yes (closed-form or 30 Hz baked tracks) | No mass/inertia variation, no wall/character collisions, bounce is flat horizontal floor only | **No** |
| **Forces & acceleration** | Partial (`FlowFieldModule.swift`) | Implemented in v4 (3D curl noise, Rankine vortices, radial attractors/repellers, wind, coupling) | **No** (`visual.fields` silently dropped in `EffectRecipeV5+JSON.swift`) | Per-`fieldBlock` only (not shared across layers/characters) | Yes (30 Hz semi-implicit Euler baked to `ParticleTrack`) | Attractors/vortices are static in space (cannot follow a moving character or animate strength over time) | **Partial** (strong in v4, dead in v5) |
| **Gravity & attraction** | Partial (`EffectScript+Particle.swift`, `FlowFieldModule.swift`, `InteractionLibrary.swift`) | Implemented (constant `gravity` per layer; radial `attractors` in v4 `FlowFieldModule`; kinematic `relation.attract` for characters) | Gravity yes; radial attractors **No** in v5 | Limited | Yes | No inverse-square gravity well with event-horizon capture, no animated attractor strength | **No** |
| **Fluid-like movement** | Minimal (`FlowFieldModule.swift`) | Partial (divergence-free curl noise advects discrete particles in v4) | **No** (dropped in v5) | Per-block only | Yes (baked tracks) | No Eulerian velocity/density grid, no advection of textures/color, no splashes/surface tension/ripples (`tidal_wave.v5.json` fakes water with `fx.magic.sparkles` + `fx.fire.smoke`) | **No** |
| **Collision & interaction** | Minimal (`EffectScript+Particle.swift`, `EnvironmentModule.swift`) | Partial (horizontal `bounce` floor; `accumulate` ground line in v4; no particle-particle or particle-character collision) | Floor bounce via `visual.layers`; `accumulate` **No** in v5 | No | Yes | No bounding-box/SDF collision with emojis, no debris splitting on impact, no mutual repulsion | **No** |
| **Explosion & fragmentation** | Partial (`FXLibrary.swift`, `PyroFXModules.swift`, `ShapeGrowthModule.swift`) | Partial (`fx.impact.explosion` emits 1 comic `.burst` + `.flame` + `.spark`; `ShapeGrowthModule.fragments` emits `.shard` disc) | `fx.impact.explosion` & `fx.impact.debris` yes; `fragments` **No** in v5; `PyroFXModules` **No** | Manual multi-cue stacking only | Yes | `fx.impact.explosion` uses a comic jagged `.burst` polygon (`EffectRenderer+Figures.swift:52-72`) with black outline; no volumetric fireball expansion, no emoji shattering into textured pieces | **No** |
| **Fire & smoke** | Partial (`EffectFlameSprites.swift`, `EffectPuffSprites.swift`, `EffectAdvanced.swift`) | Implemented (8-frame 64×128 fBm flame sprites; 4× 128×128 fBm smoke puff sprites; 5-lobe `billow`) | Yes (via `fx.fire.flames`/`fx.fire.smoke` or `visual.layers` with `material.combustion`/`billow`) | Limited (cannot couple heat shimmer pass or dynamic firelight in v5) | Yes | Fixed 8-frame 64×128 low-res flame loop; `billow` smoke is 5 rotating sprite stamps with fixed top-down lighting (never lit by nearby fire/flashes); no volumetric self-shadowing | **Partial** (good stylized base, not cinematic) |
| **Light & illumination** | Minimal (`EffectRenderer+Light.swift`, `EffectAdvanced.swift`) | Partial (additive `light` layer, `shape.glow`, `shape.beam`, `shape.ray`, `material.dust` beam-cone check) | Partially (`fx.light.glow` yes; `beam`/`ray`/`dust` via `visual.layers`) | Very low | Yes | **No 2D dynamic point lights**: explosions/flashes do not illuminate smoke, debris, or emoji characters; `material.dust` only tests `LightCone` cones | **No** |
| **Glow & bloom** | Partial (`EffectRenderer.swift:65-83`, `LightSurfaceModule.swift`) | Implemented in v4 (`pass.bloom`: blurred + `ColorMatrix`-gained additive copy of `light` layer on Canvas) | **No** (`visual.passes` dropped in `EffectRecipeV5+JSON.swift`; 0/30 v5 recipes use bloom) | Incompatible with `EffectMetalRenderer` (`EffectSoftShape.swift:409`) | Yes | SDR 8-bit blur-and-multiply (no HDR threshold/knee, no separable Kawase/mip-chain GPU bloom); forces full Canvas fallback | **No** |
| **Trails & motion blur** | Minimal (`EffectSoftShape.swift:369-376`, `FXLibrary.swift:411-425`) | Partial (2-segment straight-line `trail` behind `.spark`/`.comet`/`.drop`; `fx.motion.trail` spawns discrete `.comet`s along character path) | Yes | Low | Yes | Trails are 2 rigid straight segments (look faceted on curved paths); **zero** velocity-based motion blur on emojis, shards, or fast debris | **No** |
| **Distortion & displacement** | Implemented in v4 (`EffectPasses.metal:41-71`) | Implemented (5 SwiftUI stitchable Metal shaders: `swirl`, `lens`, `shockwave`, `ripple`, `shimmer`) | **No** (`visual.passes` dropped in `EffectRecipeV5+JSON.swift`) | Max 3 distortions per tier; forces Metal soft-fill off (`EffectPassLayer.swift:65`) | Yes (pure function of uniforms) | Only whole-stage distortion (cannot mask distortion to a flame plume or shockwave behind front emojis); unreachable from Schema 5 | **Partial** (strong primitives, blocked in v5 + compositor) |
| **Transparency & compositing** | Partial (`EffectRenderer.swift`, `EffectMetalRenderer.swift`) | Implemented (3 fixed layers: `back` normal, `light` `plusLighter`, `front` normal; characters between `light` and `front`) | Yes | Fixed order only | Yes | **No** `screen`, `multiply`, `overlay`, `softLight`, or `destinationOut` (masking/alpha-cutout) blend modes; characters cannot be interleaved with `light` or behind `back` | **No** |
| **Depth & layering** | Partial (`EffectRecipeReader.swift`, `EmojiLibrary.swift`) | Partial (`characters[].zIndex` in v5; `modifiers.depth` C6 in v4) | `zIndex` yes; `modifiers.depth` **No** (dropped in `EffectRecipeV5+JSON.swift:74-86`) | Limited (characters always sit in one band between `light` and `front`) | Yes | No depth-of-field blur (except hardcoded `material.defocus` snowflake), no atmospheric perspective/fog-by-depth, no parallax camera | **No** |
| **Camera-like effects** | Minimal (`EffectRenderer.swift:133-145`) | Partial (`wash.shake` 2D translation; `wash.vignette`; `wash.flash`) | Yes | Additive shake sum | Yes | **No** camera zoom/dolly, roll/rotation, chromatic aberration, lens flare, exposure/tone-mapping, or depth-of-field rack focus | **No** |
| **Material appearance** | Partial (`EffectMaterials.swift`, `EffectAdvanced.swift`) | Implemented (7 opt-in materials: `combustion`, `ember`, `billow`, `paper`, `foil`, `dust`, `defocus`) | Via `visual.layers` (partially via `fx.*`) | Fixed per-kind bindings | Yes | No glass/refraction, ice/subsurface, liquid/specular, metallic reflections, or emissive-with-rim shaders on particles or emojis | **No** |
| **Environmental effects** | Partial (`EnvironmentModule.swift`) | Implemented in v4 (`accumulate`, `frost`, `sky` gradient) | **No** (`visual.environment` dropped in `EffectRecipeV5+JSON.swift`) | Limited | Yes | `frost` is thin branching strokes (`width: 1.2`), not crystalline ice refraction; `sky` is a 2-stop vertical gradient; no weather/wind coupling across layers | **No** |

---

### 1B. Action Library Audit

Inspected `packages/ios/Sources/HaloFXCore/InteractionLibrary.swift` (447 lines) and `ExpressionLibrary.swift` (320 lines).

#### Actual Implementation Assessment
`InteractionLibrary` defines **20 actions** (`InteractionActionKind`) executed by `InteractionSolver.solve(tracks:actions:)` at 60 Hz and baked into 30 fps linear `CharacterKeyframe`s:
- **Movement (6):** `move.approach`, `move.retreat`, `move.orbit`, `move.jump`, `move.dodge`, `move.fly`
- **Relationships (4):** `relation.face-each-other`, `relation.attract`, `relation.repel`, `relation.group`
- **Actions/Reactions (10):** `action.attack`, `action.dodge`, `action.block`, `action.hit`, `action.recoil`, `action.celebrate`, `action.hug`, `action.kiss`, `action.give`, `action.receive`

**Critical architectural findings:**
1. **Character-only kinematics, not a general Action system:** Every single action operates exclusively on `CharacterTrack` (`x, y, scaleX, scaleY, rotation, flipX`). None can affect particles, FX emitters, force fields, shaders, or the camera.
2. **Hardcoded timing & easing curves:** Easing is hardcoded inside each `switch` case (e.g., `action.attack` hardcodes 0–28% windup, 28–55% lunge, 55–100% return; `move.orbit` hardcodes `y` flattening `0.65` and `angle = u * 2π * intensity`). `ActionSpec` has no `ease` field, and `actions[].params` from the JSON Schema is **not parsed** (`EffectRecipeV5+JSON.swift:202-218`).
3. **Stateless overwrite bug / poor composability:** In `InteractionSolver.solve` (lines 175–204), each 60 Hz step re-samples the base `CharacterTrack` and applies active actions as additive/multiplicative offsets *only while `active`*. When `move.approach` or `move.fly` finishes (`t > act.end`), the character **snaps back** to its base track position unless the author manually placed a matching keyframe!
4. **Fixed event midpoint:** `emits` always fires at `peakT = startT + (endT - startT) * 0.5` (`InteractionLibrary.swift:147, 155`), never at actual geometric contact or configurable phase.

#### Coverage Against Cinematic Behavioral Categories

| Category | Status | Actual Implementation / Gap |
|---|---|---|
| **Launch** | Missing | No ballistic/rocket launch action with thrust acceleration & recoil; `move.fly` is a fixed `easeInOut` + `sin` arc. |
| **Impact** | Partial | `action.attack` + `action.hit` + `action.recoil` exist for characters; no velocity-proportional impact impulse or shockwave coupling. |
| **Explosion** | Missing (Action) | Handled only as static `fx.impact.explosion`; no action that blows characters/particles outward from an epicenter. |
| **Burst** | Missing (Action) | Only `fx.*` presets; no character/emitter burst action. |
| **Scatter** | Missing | No radial/cone scatter action for groups of characters or particles. |
| **Fragment** | Missing | No action to break a character/shape into flying pieces (`ShapeGrowthModule.fragments` is v4-only and uses uniform shards, not the character glyph). |
| **Attract** | Partial | `relation.attract` moves 2 characters toward midpoint during `active` window; snaps back after end. No gravity-well physics. |
| **Repel** | Partial | `relation.repel` pushes 1 actor horizontally (`a.x`) only (`InteractionLibrary.swift:232-241`), ignoring `y` and multi-actor repulsion. |
| **Orbit** | Partial | `move.orbit` orbits 1 actor in a hardcoded 0.65-aspect ellipse; no spiral-in, angular momentum, or multi-body orbit. |
| **Spiral** | Missing | Not in `InteractionLibrary` (exists only as `motion.orbit` inward spiral on v4/v5 raw `visual.layers`). |
| **Swirl** | Missing | Not in `InteractionLibrary` (exists only as v4 `FlowFieldModule` vortex / `pass.swirl`, both dropped in v5). |
| **Flow** | Missing | Not in `InteractionLibrary` (v4 `FlowFieldModule` dropped in v5). |
| **Rise / Fall** | Missing | Only `move.jump` (symmetric `abs(sin)` hop) and `expression.sad.droop`. No buoyancy rise or gravity fall action. |
| **Bounce** | Missing (Action) | `move.jump` is sinusoidal; physical restitution bounce exists only on particle `motion.bounce`. |
| **Shake** | Partial | `expression.angry.furious` shakes a character; `wash.shake` shakes the screen. No directional impact jitter action. |
| **Pulse** | Partial | `expression.love.loving` / `confidence.proud` scale-pulse characters; no rhythmic beat-locked pulse action. |
| **Expand / Contract** | Missing | Must be hand-keyframed on `scale`; no compression-before-detonation action. |
| **Transform** | Minimal | `keyframes[].emoji` and `expression.glyphSwap` do instant hard-cut swaps; no morph/crossfade/dissolve transform. |
| **Dissolve** | Missing | `pass.dissolve` exists in Metal (`EffectPasses.metal:116-120`) but is dropped in v5 and applies to the whole layer, not a target character. |
| **Ignite / Burn** | Missing | No state-machine or progressive burn-along-path action (e.g., burning fuse). |
| **Freeze** | Missing | No progressive freeze/crystallize action on a character or region (`EnvironmentModule.frost` is v4-only screen-edge strokes). |
| **Shatter** | Missing | No emoji/object shatter into clipped fragments. |
| **Collapse** | Missing | No implosion/singularity collapse action. |
| **Reassemble** | Missing | No reverse-fragmentation/reassembly action (`timeline.remap` reversal is dropped in v5 and forbidden with audio/haptics). |

**Verdict:** The Action Library is **a collection of 20 basic character-animation macros**, not an expressive physical/cinematic action system.

---

### 1C. Composition System Audit

Evaluated against `EffectRecipeV5.swift`, `InteractionLibrary.swift`, `FXLibrary.swift`, `EffectChoreography.swift`, and `recipes/library/firecracker_burst.v5.json`.

| Dimension | Current Implementation | Limitation |
|---|---|---|
| **Sequential actions** | Supported via `start: { "on": "act1.end", "offset": 0 }` (DAG depth ≤ 8, `InteractionLibrary.swift:141`). | Only `actions` emit events. `fx`, `characters`, and `visual.layers` cannot emit events. |
| **Parallel actions** | Supported (multiple actions active on overlapping intervals). | Order-dependent overwrite; non-persistent offsets snap back at `act.end`. |
| **Nested compositions** | **Not implemented.** Flat arrays (`characters`, `actions`, `fx`, `visual.layers`). | Cannot define a reusable `"detonation"` sub-composition and stamp it 10 times; `firecracker_burst.v5.json` ballooned to **59,876 bytes / 3,324 lines** of duplicated JSON layers. |
| **Time offsets** | `{ "on": eventId, "offset": s }` works in v5; `{ "at": beat, "offset": s }` and `{ "act": id, "u": 0..1 }` exist in v4 `EffectChoreography` but are **dropped in v5**. | Authors must hardcode literal timestamps across 30+ blocks when `timeline` is unavailable. |
| **Event-driven transitions** | `actions[].emits` fires at `peakT` (hardcoded 50% midpoint) with actor centroid `(x, y)`. | No contact-detection events, no particle-death/impact events, no FX-phase events (e.g., `fuse.done` → `detonate`). |
| **Conditional behavior** | **Not implemented** (intentional for static determinism). | Acceptable if compile-time parameters/macros exist, which currently do not. |
| **Cross-layer interaction** | **Minimal.** `material.dust` reads `script.lights` (`LightCone`s); `FXAnchor.character` samples character pose at emission time. | No dynamic light casting from `light` layer onto `back`/`front`/characters; no force field affecting both particles and characters. |
| **Synchronization** | Strong (`ExperienceClock` + single compiled `EffectScript` for visual/audio/haptics). | In v5, `visual.washes` (`t: Double`) only accepts literal seconds, not `RecipeTimeRef` (`EffectRecipeV5+JSON.swift:36-46`), breaking event-synced flashes/shakes. |
| **Shared environmental forces** | **Not implemented.** `FlowFieldModule` forces are scoped to a single `fieldBlock` (and dropped in v5). | Cannot define one global wind, gravity, or blast wave that acts coherently on smoke, sparks, debris, and emojis together. |
| **Parent-child relationships** | **Partial.** `FXAnchor.character` resolves emission origin at each particle's `emitTime`, and `ExpressionLayer` overlays follow the parent character. | Once emitted, particles/glows/flames do **not** track a moving parent (`fx.light.glow` only samples 2 fixed points at `start` and `start + 0.35*dur`, `FXLibrary.swift:401-409`). Characters cannot parent other characters (e.g., fuse tip attached to spinning bomb). |
| **Secondary motion** | **None.** | No follow-through/drag on child objects, no explosion shockwave perturbing existing smoke/debris. |

**Firecracker 10-Stage Stress Test:**
To reproduce a 10-stage firecracker sequence today, `recipes/library/firecracker_burst.v5.json` had to bypass `FXLibrary` almost completely and hand-author **3,324 lines** of raw `visual.layers` (fuse stroke, dozens of manual spark/flash/confetti/smoke layers per cracker). Even at 59.9 KB (nearly 2× the 32 KB wire-sharing limit W1!), it still lacks a progressive burning fuse tip coupled to dynamic light, heat-distorted shockwaves, and coherent wind-driven smoke.

---

### 1D. Renderer Audit

Evaluated against `EffectPlayer.swift`, `EffectRenderer.swift`, `EffectRenderer+Light.swift`, `EffectRenderer+Figures.swift`, `EffectRenderer+Emoji.swift`, `EffectMetalRenderer.swift`, `EffectMetalSurface.swift`, `EffectPassLayer.swift`, and `Shaders/EffectPasses.metal`.

| Dimension | Actual Implementation | Ceiling / Limitation |
|---|---|---|
| **SwiftUI integration** | `EffectPlayer` uses `TimelineView` + `Canvas(rendersAsynchronously: true)` + `EffectPassLayer` + optional `EffectMetalSurface` (`UIViewRepresentable`). | `EffectPassLayer` cannot wrap `EffectMetalSurface` (`EffectPassLayer.swift:65-67`). |
| **Core Animation** | `CAMetalLayer` backs `EffectMetalSurfaceView`; no `CAEmitterLayer` (intentionally avoided for determinism). | Appropriate; `CAEmitterLayer` is non-deterministic. |
| **Canvas rendering** | Primary renderer for all `front` particles, characters, text, vignettes, bloom, and any show disqualified from Metal. | CPU-recorded Core Graphics / SwiftUI display lists; heavy overdraw on large soft fills (`EffectCost` tracks soft-fill screen area because particle count had 0.05 correlation with iPhone 16 frame time, `EffectBudget.swift:3-4`). |
| **Metal availability & integration** | `EffectGPU` (shared device/queue/pools) + `EffectMetalRenderer` (runtime-compiled SDF quad shader) + `EffectPasses.metal` (3 SwiftUI stitchable shaders). | **Two disconnected Metal stacks** that cannot compose with each other! |
| **GPU acceleration** | Only `below` (backdrop/flash), 4 `back` kinds (`glow`, `smoke`, `bokeh`, `stroke`), and 6 `light` kinds (`spark`, `comet`, `flash`, `bokeh`, `stroke`, `star`) run on `EffectMetalRenderer`. | All 19 other particle kinds + all `front` layer + all emojis + all `bloom` run on Canvas. In the legacy sweep, only 10/30 effects used Metal (`release_sweep.json:14-15`). `npm run check` reports: `Metal device timing: all effects pass on [], not on [ios-9, macos-8]`. |
| **Particle rendering** | Instanced quads in Metal (64-byte `Instance` struct, 1 SDF + 1 puff texture array) vs per-particle `Path` / `Image` calls in Canvas. | Metal shader cannot draw textured flames, emojis, shards, rings, bolts, or ribbons. |
| **Blend modes** | `normal` (`over`) and `plusLighter` (additive) only. | Missing `screen`, `multiply`, `overlay`, `softLight`, premultiplied alpha masks. |
| **Lighting models** | None (flat gradients + baked top-down light in `EffectPuffSprites` + `LightCone` scalar lookup for `material.dust`). | No 2D point/area lights, no normal-mapped smoke/debris lighting, no rim lighting on emojis from nearby FX. |
| **Blur & glow** | `drawBloom` (`EffectRenderer.swift:65-83`) draws the `light` layer up to 2 extra times into a `drawLayer` with `.blur(radius:)` + `.colorMatrix` gain. | SDR clipping (no HDR emissive buffer > 1.0), expensive on Canvas, incompatible with Metal soft-fill path. |
| **Distortion** | 5 stitchable Metal shaders (`swirl`, `lens`, `shockwave`, `ripple`, `shimmer`) via SwiftUI `.distortionEffect`. | Whole-stage only, forces Canvas fallback, dropped in Schema 5. |
| **Shader support** | Fixed 3-function `EffectPasses.metal` + hardcoded string shader in `EffectMetalRenderer.swift:211-307`. | No modular shader pipeline for fire/plasma/water/ice/refraction materials. |
| **Texture support** | `EffectPuffSprites` (4× 128×128 RGBA8 uploaded to Metal `texture2d_array`); `EffectFlameSprites` (8× 64×128 CPU `CGImage`s only); `EmojiGlyphCache` (CoreText `CGImage`s only). | Flame sprites and emoji glyphs are **never** uploaded to Metal textures. |
| **Render-to-texture (RTT)** | Offscreen texture exists in `EffectMetalRenderer.renderPixels` for tests only; **no** on-screen RTT pass graph. | Cannot render scene to an offscreen HDR texture → extract brights → mip-chain bloom → apply localized distortion → tone-map to drawable. |
| **Layer compositing** | Fixed 4-band order: `below` → `back` → `light` (+ bloom) → `characters` → `front` → `vignettes` → `text`. | Cannot sandwich an emoji between front/back parts of a 3D-looking orbit or portal, or distort only the background behind a front character. |
| **High particle counts** | `EffectBudget.standard` caps at 500 live particles / 12 screens soft fill. | On Canvas, 1,000+ particles or overlapping soft/blurred layers quickly breach the 8 ms p95 budget; instanced Metal can easily handle 2,000–5,000 textured quads in <2 ms if unified. |

#### Exact Visual Requirements That Justify a Unified Metal Backend
We do **not** recommend Metal simply for raw speed. Four specific cinematic visual requirements **cannot** be achieved cleanly or within an 8 ms iPhone 16 budget on SwiftUI `Canvas`:
1. **True HDR Bloom & Tone Mapping:** Distinguishing incandescent cores (intensity > 1.0: lightning, explosion flash, fire heart) from normal highlights via an offscreen `rgba16Float` buffer and mip-chain Kawase bloom.
2. **Coherent Distortion + Soft-Fill Compositing:** Running shockwave/heat-shimmer/gravitational-lens distortion *on top of* GPU-rendered fire, smoke, and sparks without forcing a full CPU Canvas fallback.
3. **Dynamic 2D Lighting on Smoke, Debris, & Emojis:** Sampling a small list of 2D point lights (e.g., flash/fire/lightning positions) in fragment shaders with procedural normal maps so smoke plumes glow orange from within during an explosion.
4. **High-Density Layered Particles + Motion-Stretched Sprites:** Rendering 1,000–3,000 velocity-stretched sparks, embers, droplets, and soft-lit smoke puffs with zero CPU `Path` recording overhead.

---

## 2. Cinematic Quality Benchmark (12 Categories)

Target: **perceptually convincing cinematic presentation within an emoji-based messaging experience** (2D/procedural/shader/layered techniques, not photorealistic 3D).

| Category | Current Achievable Tier (v5 Runtime) | Current Achievable Tier (v4 Core) | Minimum Capabilities Needed for Cinematic Quality |
|---|---|---|---|
| **Fire** | Basic approximation / Low Stylized (`fx.fire.flames` 8-frame 64×128 sprite) | Stylized (`combustion` + `pass.shimmer` + `pass.bloom`) | Animated procedural/shader fire plume with multi-octave turbulence, black-body HDR core + bloom, localized heat-shimmer distortion, dynamic warm point light illuminating smoke & emoji. |
| **Explosion** | Basic approximation (`fx.impact.explosion` uses comic `.burst` polygon) | Stylized (`PyroFXModules` + `pass.shockwave` + `pass.bloom`) | Sub-frame HDR flash + tone-mapped overexposure, radial refraction shockwave pass, expanding billowing fireball-to-smoke transition (lit from inside), velocity-stretched debris/sparks, damped camera shake + chromatic flash. |
| **Smoke** | Stylized (`EffectPuffSprites` + 5-lobe `billow`) | Stylized+ (`FlowFieldModule` curl noise + `billow`) | Curl-noise advected plumes (in v5), normal-mapped/lit smoke puffs reacting to nearby flashes/fire, soft density-based dissipation, depth layering behind/in front of emoji. |
| **Electricity** | Basic approximation (`fx.energy.lightning` = 7-segment unbranched polyline) | Stylized (`ShapeGrowthModule.branch` + `pass.bloom`) | Multi-generation recursive branching (`branch` in v5), progressive leader-stroke propagation + high-frequency return-stroke flicker, HDR cyan/white core bloom, impact flash + corona sparks + dynamic blue lighting on target emoji. |
| **Water** | Basic approximation (`tidal_wave` fakes water with sparkles + smoke) | Basic approximation (`shape.drop` + `pass.ripple`) | Layered refractive/caustic wave shader, velocity-stretched splash droplets with gravity/bounce, expanding surface ripples (`pass.ripple`), foam/spray particles, wet specular sheen. |
| **Light** | Basic approximation (`fx.light.glow` = 2 static radial discs) | Stylized (`shape.beam` + `material.dust` + `pass.bloom`) | Volumetric light shafts/god-rays with animated noise occlusion, HDR mip-chain bloom, anamorphic/radial lens flare on bright peaks, 2D dynamic light casting onto scene elements. |
| **Magic** | Stylized (`fx.magic.sparkles` + `fx.light.glow`) | Stylized+ (`pass.ring` + `FlowFieldModule` + `pass.bloom`) | Layered counter-rotating rune/plasma rings (`pass.ring`), curl/vortex particle ribbons, localized spatial warp (`pass.swirl`/`lens`), HDR bloom, multi-stage charge → compress → burst choreography. |
| **Ice** | Basic approximation (`frost_explosion` = diamond shards + white glow) | Stylized (`EnvironmentModule.frost` + `pass.grade` + `shape.shard`) | Crystalline frost-growth shader with specular facets & refraction, freeze-over desaturation/tint pass on target emoji, Voronoi ice shatter into refractive shards, cold mist (`billow` + sink). |
| **Wind** | Basic approximation (`tornado_chaos` = orbiting glyphs + sparks) | Stylized (`FlowFieldModule` curl/vortex + `motion.gust`) | Shared scene-wide velocity field (`curl` + `vortex` + `gust`) affecting all layers + emojis coherently, wispy wind-ribbon trails, secondary leaf/dust debris reacting to gust fronts. |
| **Space** | Basic approximation (`shape.orb.blackHole` = 2 stroked circles) | Stylized (`pass.lens` + `motion.orbit` infall + `pass.bloom`) | Gravitational lensing shader (`pass.lens`) warping background & stars, multi-layer accretion swirl with Doppler color shift, depth-sorted starfield with parallax, HDR photon ring + relativistic collapse/flash. |
| **Organic** | Basic approximation (`shape.butterfly` / `confetti.petal` + `sway`) | Stylized (`motion.glide` + `ShapeGrowthModule.morph`) | Smooth organic curve/ribbon growth, velocity-aligned deformation/squash, natural wind-field drift, soft subsurface/translucency glow. |
| **Material** | Basic approximation (`paper`/`foil` flip shade on confetti only) | Basic approximation | Per-particle/per-layer shader materials: metallic specular + env-band reflection, translucent glass/ice with Fresnel rim, emissive HDR plasma, matte-lit smoke/debris. |

---

## 3. Recipe System Evaluation

Evaluated against `spec/recipe/v5/recipe.schema.json`, `EffectRecipeV5.swift`, `EffectRecipeV5+JSON.swift`, `EffectRecipeReader.swift`, and `tools/mcp-server/src/tools.mjs`.

- **Schema expressiveness:** Schema 5 is cleanly designed (pure JSON, strict `additionalProperties: false`, semantic rules S1–S20, 256 KB runtime / 32 KB wire limit). However, the **implemented v5 compiler covers only ~45% of Schema 5's own visual/timeline grammar** (`timeline`, `stage`, `visual.fields`, `visual.shapes`, `visual.environment`, `visual.passes`, `variation`, `interaction`, `modifiers.depth`, `fx[].params`, `fx[].layer`, `actions[].params` are all silently dropped).
- **Nested structures & reusable modules:** Absent. Authors cannot define a parameterized sub-sequence (e.g., one firecracker pop) and instantiate it at multiple `(t, x, y)`. Result: `firecracker_burst.v5.json` is 3,324 lines (59.9 KB, unshareable over the 32 KB wire limit W1).
- **Timeline & parameterization:** `EffectCurve` (`param` with 6 eases) and `EffectTimeline` (`acts`, `beats`, `remap`) exist in `EffectChoreography.swift` but are unused in v5. Particle `visual.layers` have no emission-rate curve, no size-over-life curve, and no color-over-life gradient.
- **Randomness & arbitrary-timestamp playback:** Excellent. Independent named `SplitMix` streams (`EffectStage.Stream`), fixed draw-order contracts, and pure `frame = f(plan, t)` evaluation guarantee identical cross-device replay and random-access scrubbing.
- **Validation & AI authoring ergonomics:** `tools/mcp-server/` provides an exemplary closed-loop authoring workflow (`list_capabilities`, `validate_recipe`, `inspect_plan`, `render_recipe`, `publish_recipe`). However, because `EffectRecipeV5` silently ignores schema-valid v4 blocks, an AI agent can write a **valid** Schema 5 recipe with `visual.passes` and `visual.fields` that passes `validate_recipe` yet renders **none** of them!

### Direct Answers to Section 3 Questions

1. **Can an AI agent author a genuinely cinematic effect using only the current Recipe system?**
   **No.** Even with `tools/mcp-server/` and full access to Schema 5, an AI agent is restricted to 12 unparameterized `FXLibrary` presets and raw `visual.layers` without flow fields, procedural branching/fragmentation, distortion/color shaders, bloom, dynamic lighting, or sub-emitters. It can produce clean, recognizable *stylized* emoji animations, not cinematic VFX.
2. **Which visual behaviors require native Swift/Metal implementation?**
   Unified Metal offscreen render graph (HDR `rgba16Float` target, mip-chain Kawase bloom, tone mapping), 2D dynamic lighting & normal-lit smoke/debris, per-pixel distortion/refraction/fire/water/ice fragment shaders, velocity-stretched GPU particle instancing, and compile-time deterministic simulation solvers (flow fields, Voronoi glyph fragmentation, sub-emitter baking).
3. **Which capabilities should be exposed as reusable Recipe primitives?**
   (a) All existing v4 modules (`fields`, `shapes`, `environment`, `passes`, `timeline`, `stage.backdrop`, `modifiers.depth`) wired into v5; (b) parameterized `fx.*` presets honoring `params` and `layer`; (c) reusable recipe-local `templates`/`macros` (instantiated with `(t, at, scale, seed)`); (d) emitter emission-rate / size / color-over-life curves and deterministic sub-emitters (`onDeath` / `onImpact`); (e) declarative 2D `lights` (point/spot attached to characters, events, or timed curves) and `camera` rig curves (zoom, pan, roll, shake); (f) physical/elemental actions (`ignite`, `shatter`, `dissolve`, `vortex`, `shockwave`).
4. **Which capabilities should remain internal renderer functionality?**
   Metal buffer/texture pooling, sprite/atlas caching, mip-chain bloom pyramid passes, tone mapping / color-space conversion, GPU/Canvas fallback selection, frame-time metering, and `EffectQualityGovernor` rung adaptation.
5. **Does the Recipe architecture impose an expressive ceiling?**
   **Not fundamentally**—a pure-data declarative recipe format *can* author film-quality 2D/2.5D VFX (analogous to After Effects / Houdini HDA / Niagara data assets) **provided** the engine exposes composable shaders, curves, lights, sub-emitters, and templates, and the compiler honors the full schema. The ceiling today is the *v5 compiler gap* and *missing engine primitives*, not the data-only philosophy.

---

## 4. Realistic Cinematic Scenario Benchmarks

Each benchmark maps every required stage to actual source code and classifies what the current system achieves: **Basic Approximation**, **Stylized**, or **Cinematic**.

### Benchmark A: Firecracker
*Target sequence: Fuse ignition → progressive burning → increasing sparks → explosion flash → shockwave expansion → particle fragmentation → smoke generation → secondary sparks → gravity-driven debris → gradual dissipation.*

| Stage | Existing Mapping | Missing / Gap | Achievable Today |
|---|---|---|---|
| 1–3. Fuse ignition, progressive burn, increasing sparks | `shape.stroke` trim-path + manual `visual.layers` sparks (`firecracker_burst.v5.json`) or unused `PyroFXModules.FuseSpark`. | No animated emitter following a path's active head (`stroke` tip); no emission-rate ramp curve; no localized ember light. | **Stylized** (only via 3,324-line hand-unrolled JSON) |
| 4. Explosion flash | `wash.flash` + `shape.flash` + `fx.light.glow` | SDR only (no HDR bloom/overexposure); `wash.flash` cannot reference events in v5. | **Stylized** |
| 5. Shockwave expansion | `fx.impact.shockwave` (`shape.ring` stroked circle); `pass.shockwave` Metal shader exists in v4 only. | `pass.shockwave` dropped in v5; no radial refractive air-wave distortion over the scene. | **Basic approximation** |
| 6–9. Fragmentation, smoke, secondary sparks, gravity debris | `shape.confetti.rectangle` (`material.paper`), `shape.smoke` (`material.billow`), `shape.spark` (`material.ember`). | No sub-emitter (sparks cannot crackle/split mid-air); smoke is not lit by detonation flash; no shared wind/blast field in v5. | **Stylized** |
| 10. Gradual dissipation | Linear/power alpha fade + buoyancy. | No turbulent curl-noise dissipation in v5. | **Stylized** |
- **Overall Firecracker Verdict:** **Stylized** (only by hand-authoring 59.9 KB of raw layers; **Basic Approximation** via `FXLibrary` alone). Requires v5 parity (`fields`, `passes`, `timeline`), path-head emitters, sub-emitters, dynamic flash lighting on smoke, and HDR bloom to reach **Cinematic**.

### Benchmark B: Fire Explosion
*Target sequence: Ignition → expanding flame → turbulent motion → glowing embers → smoke → gradual fading.*

| Stage | Existing Mapping | Missing / Gap | Achievable Today |
|---|---|---|---|
| 1–2. Ignition & expanding flame | `fx.impact.explosion` + `fx.fire.flames` (`inferno_burst.v5.json`, `bomb_explosion.v5.json`). | `fx.impact.explosion` draws a comic black-outlined `.burst` star; `EffectFlameSprites` is a low-res 64×128 8-frame loop with no volumetric fireball expansion. | **Basic approximation** |
| 3. Turbulent motion | `FlowFieldModule` curl noise (v4 only) + `pass.shimmer` heat distortion (v4 only). | Both **dropped in v5**; `FXLibrary` flames move on simple straight ballistic vectors. | **Basic approximation** |
| 4–6. Glowing embers, smoke, fading | `material.ember` black-body cooling + `material.billow` smoke. | Smoke is never internally illuminated by the fireball (no fire-to-smoke temperature/light transition); no HDR bloom on incandescent core. | **Stylized** |
- **Overall Fire Explosion Verdict:** **Basic Approximation** (in v5) / **Stylized** (in v4). Reaching **Cinematic** requires a procedural fire/fireball shader (or higher-res lit noise shader), curl-noise advection in v5, localized heat-shimmer distortion, internal fireball illumination on smoke, and HDR bloom.

### Benchmark C: Lightning Strike
*Target sequence: Energy accumulation → branching electrical discharge → impact flash → secondary arcs → fading glow.*

| Stage | Existing Mapping | Missing / Gap | Achievable Today |
|---|---|---|---|
| 1. Energy accumulation | `fx.light.glow` + `fx.impact.sparks` (`lightning_strike.v5.json`). | No inward-attracted corona arcs or charge-up field in v5. | **Basic approximation** |
| 2. Branching electrical discharge | `fx.energy.lightning` (`FXLibrary.swift:363-398`) draws 5–6 **unbranched** 7-segment polylines. `ShapeGrowthModule.branch` (v4) supports 4-generation branching. | `ShapeGrowthModule.branch` is **dropped in v5**; neither supports progressive leader propagation (tip-to-ground growth followed by intense return-stroke flash). | **Basic approximation** (v5) / **Stylized** (v4) |
| 3. Impact flash | `fx.impact.flash` + `wash.shake`. | No HDR bloom, no chromatic/overexposure punch, no dynamic blue illumination on target emoji or environment. | **Stylized** |
| 4–5. Secondary arcs & fading glow | Additional `fx.energy.lightning` cues + `shape.glow`. | Static bolt geometry flickers in place instead of re-seeding/crawling along ionized plasma channels; no ionized afterglow smoke/ozone shimmer. | **Basic approximation** |
- **Overall Lightning Strike Verdict:** **Basic Approximation** in v5. Reaching **Cinematic** requires exposing `ShapeGrowthModule.branch` in v5 with leader/return-stroke timing, HDR bloom, dynamic point-light flash on characters, and secondary crawling micro-arcs.

### Benchmark D: Black Hole
*Target sequence: Gravitational attraction → orbital motion → accretion flow → lensing-like distortion → collapse or dissipation.*

| Stage | Existing Mapping | Missing / Gap | Achievable Today |
|---|---|---|---|
| 1–2. Gravitational attraction & orbital motion | `motion.orbit` inward spiral (`visual.layers`), `FlowFieldModule` vortices+attractors (v4 only), `interaction.move.orbit` (flat ellipse). | `FlowFieldModule` dropped in v5; no inverse-square pull affecting both particles and characters coherently. | **Basic approximation** (v5) / **Stylized** (v4) |
| 3. Accretion flow | `shape.orb.blackHole` (`EffectRenderer+Figures.swift:481-490`: black disc + 2 stroked rings). | No glowing turbulent accretion-disk shader, no Doppler-shifted bright/dim sides, no front/back depth split around the event horizon. | **Basic approximation** |
| 4. Lensing-like distortion | `pass.lens` + `pass.swirl` (`EffectPasses.metal:46-57`, Einstein-ring formula implemented in Metal!). | **Dropped in v5**; even in v4, using `pass.lens` disables `EffectMetalRenderer` and forces Canvas fallback! | **Not achievable in v5** / **Stylized in v4** |
| 5. Collapse / dissipation | Manual scale keyframes + `wash.flash`. | No implosion action, no relativistic jet/flash bloom. | **Basic approximation** |
- **Overall Black Hole Verdict:** **Basic Approximation** in v5 (cannot even invoke the existing `pass.lens` shader!). Reaching **Cinematic** requires v5 `passes` + `fields` parity, unified Metal compositor (so `pass.lens` + `pass.swirl` + HDR bloom run together), an accretion-disk shader, and front/back character-layer interleaving.

### Benchmark E: Magical Energy Burst
*Target sequence: Energy accumulation → compression → explosive expansion → layered light → particles → residual energy.*

| Stage | Existing Mapping | Missing / Gap | Achievable Today |
|---|---|---|---|
| 1–2. Energy accumulation & compression | `fx.magic.sparkles` + `fx.light.glow` (`energy_shield.v5.json`). | `fx.magic.sparkles` only drifts *outward/upward* (`FXLibrary.swift:437`), never inward; no compression distortion (`pass.lens`/`swirl` dropped in v5). | **Basic approximation** |
| 3–4. Explosive expansion & layered light | `fx.impact.shockwave` (`shape.ring`) + `fx.impact.flash`. | `pass.ring` (plasma SDF ring), `pass.shockwave`, and `pass.bloom` are all **dropped in v5**; no volumetric light shafts (`shape.ray` is flat unoccluded triangles). | **Basic approximation** |
| 5–6. Particles & residual energy | `shape.star` + `shape.spark` + `shape.bokeh`. | No curl-noise lingering trails, no HDR glow, no color grading/tint wash (`pass.grade` dropped in v5). | **Stylized** |
- **Overall Magical Energy Burst Verdict:** **Basic Approximation** in v5 / **Stylized** in v4. Reaching **Cinematic** requires v5 parity (`pass.ring`, `pass.shockwave`, `pass.bloom`, `pass.grade`, `fields`), inward-charge emitters, unified Metal HDR bloom, and layered light-shaft shaders.

---

## 5. Performance & Determinism Audit (Target: iPhone 16)

### Empirical Device Evidence (`release_sweep.json` & `HALO_EMOJI_V1_ACCEPTANCE_REPORT.md`)
Measured on physical **iPhone 16 (`iPhone17,3`, Apple A18)**, Release build of `tools/device-harness -halo-emoji-sweep` (2026-12-17, muted, 30 Schema 5 recipes):
- **Frame rate:** 60.0–61.3 fps sustained across all 30 recipes.
- **Frame-time stability:** Max rolling p95 = **5.42 ms** (budget 8.0 ms at 60 FPS L0); max worst single frame = **5.53 ms**; **0 hitches** (>16.7 ms) after `EffectRenderer.prewarm` moved `EffectFlameSprites` generation off the main thread (previously 44.6 ms cold first-play hitch on `rocket_launch`).
- **Memory usage:** 92.7–170.0 MB across 30-effect sweep; repeated 10× playback flat (`firecracker_burst` 125–132 MB, `rocket_launch` 103–121 MB, no leak trend).
- **Governor:** 30/30 stayed at rung `L0`, 0 step-downs, thermal nominal.

### Critical Performance & Validation Gaps (Explicitly Marked Unverified Where Needed)
1. **Unmeasured Overhead:** `EffectFrameMeter` (`HaloFXQualityGovernor.swift:49-76`) measures only Canvas recording CPU time + Metal GPU time; it **does not** measure SwiftUI layout, Core Animation render-server compositing, or SwiftUI `.distortionEffect`/`.colorEffect` pass cost (**Unverified** on device for v5).
2. **Metal Gate Currently Failing:** `npm run check` reports `Metal device timing (record only): all effects pass on [], not on [ios-9, macos-8]`. On Apple M2 (`metal_timing.json`), 11 of 20 tested effects failed the hybrid Metal-vs-Canvas parity/speed threshold because small/simple effects pay `CAMetalLayer` + Canvas dual-layer overhead.
3. **Unverified Stress Scenarios (Require Device Validation):**
   - **High particle counts (1,000–3,000)** and **multi-pass HDR bloom + distortion** on iPhone 16 at 60/120 FPS.
   - **Concurrent effects** (e.g., 2–3 reactions playing simultaneously in a chat timeline).
   - **Sustained thermal behavior** (5–10 minutes of continuous cinematic playback + audio + haptics).
   - **On-device audio + visual playback** together (the sweep runs muted; `HALO_EMOJI_V1_ACCEPTANCE_REPORT.md §7`).
4. **Overdraw Bottleneck:** `EffectBudget.swift:3-4` confirms iPhone 16 frame time tracks **soft-fill screen area**, not particle count. Stacking 15–30 large smoke/glow/bloom layers on Canvas will breach 8 ms quickly; moving soft fills + bloom + distortion into a single Metal pass with half-res bloom pyramids solves this cleanly.

### Determinism vs. Cinematic Simulation Trade-Offs
Halo Emoji's determinism guarantees (`ADR-0003`, `ADR-0006`, `EffectScript.swift`) are **non-negotiable**:
- Same `(recipe, seed, intensity, stageSize)` → identical frames across devices.
- Arbitrary-timestamp scrubbing (`frame = f(plan, t)`) with no runtime AI calls.

**Where cinematic simulation conflicts with `f(plan, t)`:**
- Live stateful GPU fluid/physics simulations (`simulation.gpu-live`) accumulate frame-to-frame state `S(t) = step(S(t-dt))` and **cannot** jump to arbitrary `t` or reproduce identically across different refresh rates (30/60/120 FPS) or GPU drivers.

**Recommended Deterministic Solutions (Zero Weakening of `f(plan, t)`):**
1. **Compile-time Fixed-Step Baking (already proven by `FlowFieldModule` and `InteractionSolver`):** Bake curl-noise advection, vortex/attractor physics, sub-emitter births, and simple collisions at a fixed 30–60 Hz step into compact `Float` tracks/spawn tables during off-main-thread `EffectScript` build (~2–8 ms for ≤5 s shows).
2. **Pure Analytical / Noise-Evaluated GPU Shaders:** Fire plumes, plasma rings, water ripples, refraction, frost growth, and volumetric light shafts evaluate `f(uv, t, seed)` directly in the fragment shader—stateless, infinite resolution, and 100% scrubbable.
3. **Deterministic Derived Sub-Streams:** Every macro, sub-emitter, and shader pass derives its seed via `EffectNoise.derive(seed, salt)` so editing one layer never shifts another.

---

## 6. Reference: Automated Gate Baseline (2026-12-17)

Verified directly in this audit session:
- `npm run check`: **PASS** (Registry rev 15: 286 capabilities; 47 required docs; 46 Markdown files / 107 links; 30/30 v5 recipes valid on iOS, 0 on Web; Metal timing gate not passed on `[ios-9, macos-8]`).
- `npm test --workspace tools/spec-check`: **96/96 PASS**.
- `npm run test:mcp`: **8/8 PASS**.
- `npm run test:web`: Blocked in default shell (`node` v20 lacks `--experimental-strip-types`; requires Node ≥ 22 per `package.json`).
- `swift test`: Known pre-existing failures at `HEAD` documented in [HALO_EMOJI_V1_ACCEPTANCE_REPORT.md §4](../quality/HALO_EMOJI_V1_ACCEPTANCE_REPORT.md) (`V1CatalogueTests` and `GoldenPlanTests` drift from `15a5ab9`).
