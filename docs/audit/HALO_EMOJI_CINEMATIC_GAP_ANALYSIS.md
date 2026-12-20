# Halo Emoji — Cinematic FX Gap Analysis & Minimum Sufficient Architecture

> Superseded on 2026-12-19 by [EXPRESSIVE_CAPABILITY_AUDIT.md](EXPRESSIVE_CAPABILITY_AUDIT.md). Kept as a record of registry revision 15.

*Date: 2026-12-17 · Companion to [HALO_EMOJI_CINEMATIC_CAPABILITY_AUDIT.md](./HALO_EMOJI_CINEMATIC_CAPABILITY_AUDIT.md) and [HALO_EMOJI_CINEMATIC_ROADMAP.md](./HALO_EMOJI_CINEMATIC_ROADMAP.md).*

*Priority definitions: **P0** Fundamental architectural limitation · **P1** Major visual-quality limitation · **P2** Important capability improvement · **P3** Optional enhancement.*

---

## 1. Master Architectural Gap Analysis

| Area | Current Capability (Verified) | Required Capability (Cinematic Target) | Gap | Priority |
|---|---|---|---|---|
| **Recipe Compiler (v5)** | `EffectRecipeV5+JSON.swift` parses only `characters`, `expressions`, `actions`, `fx`, `visual.layers`, `visual.washes`, `visual.text`, `audio`, `haptics`, `quality.poster`. | Full Schema 5 parity with v4 modules (`fields`, `shapes`, `environment`, `passes`, `timeline`, `stage`, `variation`, `modifiers.depth`) plus `fx[].params`/`layer`, `actions[].params`, and event-synced washes. | **G1: Schema 5 Compiler Disconnect.** Silently discards the engine's entire cinematic module stack (`FlowFieldModule`, `ShapeGrowthModule`, `EnvironmentModule`, `LightSurfaceModule`, `EffectChoreography`). | **P0** |
| **Renderer** | Split SwiftUI `Canvas` + partial `EffectMetalRenderer` (4 back, 6 light kinds) + SwiftUI stitchable `.distortionEffect`/`.colorEffect`; Metal disabled whenever bloom, distortion, color pass, or `.burst`/`.bolt`/`.flame` on `light` is used. | Unified Metal offscreen render graph (`rgba16Float` HDR target → all particles/sprites/emojis → mip-chain Kawase bloom → localized distortion & color grading → tone-mapped drawable), with clean Canvas fallback. | **G2: Split Renderer & No RTT/HDR Pipeline.** Cannot combine Metal acceleration with distortion passes or bloom; SDR clipping kills fire/lightning/explosion punch; Canvas overdraw caps soft-fill density. | **P0** |
| **FX Engine** | 12 hardcoded `FXLibrary` presets + 29 Canvas particle kinds; 1 motion per particle; no sub-emitters; 8-frame 64×128 flame sprite; comic `.burst` explosion; unbranched 7-segment `fx.energy.lightning`. | Parameterized FX presets; deterministic compile-time sub-emitters (`onDeath`, `onInterval`, path-head); procedural shader-driven fire/fireball/water/ice/plasma; per-life size/color/emission-rate curves. | **G3: Rigid Particle & Shader Primitives.** Missing sub-emitters, life curves, and procedural elemental shaders keep fire, explosions, water, ice, and lightning in "basic/stylized" territory. | **P1** |
| **Lighting & Compositing** | `normal` + `plusLighter` blend modes; fixed 4-band layer order; `LightCone` scalar lookup for `material.dust` only; baked top-down light in `EffectPuffSprites`. | 2D dynamic point/spot lights (up to 4–8 per frame) illuminating normal-mapped smoke, debris, and emojis; `screen`/`multiply`/mask blend modes; flexible character Z-interleaving. | **G4: No Dynamic 2D Lighting or Flexible Compositing.** Explosions, fire, and lightning do not light up surrounding smoke, debris, or emoji characters—making FX look pasted on top rather than integrated in one scene. | **P1** |
| **Action Library** | 20 character-only kinematic macros (`InteractionLibrary.swift`) with hardcoded easing, 50% midpoint `emits`, and snap-back when an action ends. | Physical & elemental actions (`ignite`, `burn-along`, `shatter`, `dissolve`, `vortex-pull`, `shockwave-push`, `launch`, `implode`) that operate on characters, particles, and fields with persistent state and configurable phase events. | **G5: Character-Only Non-Persistent Action Macros.** Cannot express physical forces, state transitions, emoji shattering/dissolving, or multi-stage causal chains cleanly. | **P1** |
| **Composition** | Flat arrays (`characters`, `actions`, `fx`, `visual.layers`); only `actions` emit events; no reusable sub-compositions; no shared scene-wide force fields; `FXAnchor` samples once at emit time. | Reusable parameterized `templates`/`macros` (instantiated at `(t, at, scale)`), shared scene-level force fields, continuous parent-child attachment (FX/lights/characters tracking a moving anchor), and FX/timeline event triggers. | **G6: No Reusable Sub-Compositions or Shared Scene Forces.** Multi-stage effects like `firecracker_burst.v5.json` explode to 3,324 lines (59.9 KB, failing 32 KB wire sharing) and cannot coordinate coherent wind/blast forces. | **P1** |
| **Camera & Motion** | `wash.shake` (2D translation), `wash.vignette`, `wash.flash`. | Deterministic 2D camera rig (`zoom`, `pan`, `roll`, `shake` curves), velocity-stretched particle motion blur, subtle chromatic aberration on heavy impacts. | **G7: Flat Static Camera & No Motion Blur.** High-energy impacts (explosions, lightning, meteor) lack cinematic weight, framing punch, and speed cues. | **P2** |
| **Performance & Cross-Platform** | iPhone 16 passes at ≤5.42 ms p95 for current 30-effect catalogue (muted); Metal timing gate fails on `[ios-9, macos-8]`; Web has `@halo-fx/core` RNG/noise only (0 Web renderer/interpreter); Swift conformance tests red at `HEAD`. | Unified Metal path passing M6 timing gate on iPhone 16 at 60/120 FPS under cinematic load (1,000–2,000 particles + HDR bloom + distortion); green Swift conformance; WebGPU/Canvas2D parity path. | **G8: Metal Gate Failure, Unverified Cinematic Load & Missing Web Runtime.** Must verify unified Metal + audio + thermal stability on physical iPhone 16 and keep WebGPU compatibility in the data model. | **P2** |
| **Material Shaders** | 7 Canvas materials (`combustion`, `ember`, `billow`, `paper`, `foil`, `dust`, `defocus`). | Procedural GPU materials for refractive glass/ice, metallic specular, iridescent magic, caustic water, and emissive rim-lit plasma. | **G9: Limited Material Expressiveness.** Prevents convincing Ice, Water, and Material showcase effects. | **P2** |
| **Audio/Haptic Sync** | 52 synthesized voices + Core Haptics; 2 catalogue recipes (`emoji_fight`, `firecracker_burst`) have automated A/V sync failures >60 ms; audio not profiled on device. | Event-driven audio/haptic triggers bound to unified timeline & FX events; on-device audio+visual hitch telemetry. | **G10: Unverified On-Device Audio/Hitch Telemetry.** Needs harness instrumentation and recipe sync cleanup. | **P3** |

---

## 2. Architectural Problems vs. Missing Individual Effects

A critical discipline of this audit is separating **structural engine/architecture problems** from **missing individual effects**:

### Architectural Problems (Must Be Solved Once in the Engine)
1. **Schema 5 ↔ v4 compilation split (`G1`):** Fixing this once unlocks curl-noise flow fields, vortices, attractors, branching geometry, Voronoi fragments, frost, sky, distortion passes, color grading, bloom, named timelines, and depth sorting for *every* recipe.
2. **Split Canvas / Metal / SwiftUI-pass renderer (`G2`):** Moving to a single Metal offscreen compositor with HDR bloom and localized distortion solves overdraw, lighting punch, and shader compositing for *all* 30 effects at once.
3. **Lack of dynamic 2D lighting & flexible blend/depth compositing (`G4`):** Implementing a 4–8 point-light uniform array + normal-mapped puff/debris/emoji shading makes fire, explosions, lightning, magic, and space immediately feel grounded in one lit space.
4. **Lack of sub-emitters, emission/life curves, and reusable recipe templates (`G3`, `G6`):** Eliminates 3,300-line JSON unrolling and enables multi-stage causal chains (fuse → crackle → burst → embers; splash → droplets → ripples) as compact, shareable (<32 KB) data.
5. **Character-only, non-persistent `InteractionSolver` (`G5`):** Extending actions to preserve post-action state, emit at configurable phases, and drive physical/elemental effects (shatter, dissolve, blast impulse) replaces fragile hand-keyframing.

### Missing Individual Effects / Visual Recipes (Do NOT Build One-Off Swift Engines)
- Firecracker, Fire Explosion, Lightning Strike, Black Hole, Magical Burst, Tidal Wave, Frost Explosion, Meteor Impact, Tornado Chaos: **none** of these should be hand-coded as bespoke Swift effect classes. Once `G1–G6` are solved at the engine level, all ~30 hero effects can be authored cleanly as compact, deterministic Schema 5/6 recipes.

---

## 3. Minimum Sufficient Architecture

Halo Emoji should **not** become a general-purpose game engine, a 3D scene graph, or a live stateful GPU fluid simulator. Below is the **smallest set of foundational upgrades** required to reach film-quality 2D/2.5D cinematic VFX while preserving `frame = f(plan, t)`, iPhone 16 performance, recipe clarity, and future WebGPU/3D extensibility.

### 1. Motion & Physics (Engine-Level, Compile-Time Baked)
- Keep all 10 closed-form `EffectScript.Particle.Motion` models (O(1) evaluation).
- Wire `FlowFieldModule` into Schema 5 and elevate it to **named scene-level force fields** (`visual.forceFields`) that any particle layer, sub-emitter, or fragment group can reference.
- Add **time-varying force strength curves** (`EffectCurve`) and **anchor-following vortices/attractors** (e.g., an attractor following a black-hole character or a radial blast impulse at `t = detonation`).
- Add optional **character bounding-circle repulsion/deflection** during compile-time 30 Hz baking so sparks/debris bounce off or part around emoji characters deterministically.

### 2. Particle Simulation (Engine-Level, Deterministic Baking)
- Add **emission-rate curves**, **size-over-life**, **opacity-over-life**, and **color-over-life** gradients (evaluated analytically at `progress = age / life`, zero extra memory).
- Add **deterministic sub-emitters** compiled at build time: a parent particle can spawn child particles `onDeath`, `onBounce`, or `onInterval` (e.g., fuse-tip sparks, crackling secondary stars, water splash droplets), with each child baked into the same flat `EffectScript` particle arrays using derived seeds (`EffectNoise.derive`).
- Add **velocity-aligned stretch** (`stretch: Double`) so fast sparks, embers, rain, and debris automatically elongate along their instantaneous velocity vector (cheap, convincing motion blur).

### 3. Fluid & Volumetric-Looking Effects (Engine-Level Shaders + Baked Advection)
- **Do not** build a live Navier-Stokes grid simulation (breaks arbitrary-timestamp scrubbing and cross-device determinism).
- Instead, combine **curl-noise baked advection** (`FlowFieldModule`) with **procedural GPU fragment shaders** for:
  - **Volumetric Fire/Fireball** (multi-octave scrolling fBm domain-warped flame with black-body temperature ramp, replacing the low-res 64×128 8-frame CPU sprite).
  - **Normal-Mapped Billowing Smoke** (precomputed 128×128/256×256 puff albedo + tangent-space normal/thickness texture array lit dynamically by scene point lights).
  - **Caustic/Refractive Water & Crystalline Ice** (analytical fBm normal perturbation + Fresnel specular + background UV refraction).

### 4. Lighting & Compositing (Engine-Level Metal Pipeline)
- Introduce a compact declarative **`lights`** array (max 8 active 2D point/spot lights per frame, each with `at: anchorPoint`, `color`, `intensity: EffectCurve`, `radius: EffectCurve`).
- Evaluate lighting in the unified Metal fragment shader for smoke puffs, debris shards, and emoji characters (rim + diffuse bounce from nearby explosions, fire, or lightning).
- Add **`screen`**, **`multiply`**, and **alpha-mask** blend modes alongside `normal` and `plusLighter`.
- Support **per-layer Z-order** (not just 3 hardcoded buckets) so characters can sit *inside* an orbiting ring, behind foreground smoke/embers, and in front of background distortion.

### 5. Shader & Material Systems (Engine-Level, Data-Only)
- Keep recipes **100% data-only** (`AGENTS.md` Principle 2: never shader code in recipes).
- Expand the registered material enum (`material.*` in `spec/capabilities/registry.json`) with GPU-evaluated materials: `emissive` (HDR > 1.0), `litSmoke`, `refractiveGlass`, `iceCrystal`, `liquidSplash`, `metallic`, `plasma`.
- Move `EffectPasses.metal` passes (`swirl`, `lens`, `shockwave`, `ripple`, `shimmer`, `fog`, `ring`, `sky`, `tint`, `dissolve`, `grade`) into the unified Metal compositor so they can target **specific layer ranges** (e.g., distort background + emojis, leave HUD/text crisp) and compose with HDR bloom.

### 6. Timeline & Orchestration (Engine-Level Parity + Extensions)
- Wire `EffectChoreography` (`timeline.acts`, `timeline.beats`, `EffectCurve`, `namedCurves`) into Schema 5.
- Allow **all** timed blocks (`visual.washes`, `visual.layers`, `visual.fields`, `visual.shapes`, `visual.passes`, `fx`, `lights`, `camera`) to accept `RecipeTimeRef` (`seconds`, `{at, offset}`, `{act, u}`, `{on, offset}`).
- Allow `fx` cues and `timeline.beats` to emit named events, and allow `actions[].emits` to specify `at: 0..1` phase (instead of hardcoded `0.5`).
- Add a lightweight 2D **`camera`** block (`zoom`, `pan`, `roll`, `shake` curves) applied as a single 3×3 transform matrix in the Metal compositor.

### 7. Action Library (Focused Physical Extensions)
- Fix `InteractionSolver` so movement actions (`approach`, `retreat`, `fly`, `recoil`) **persist** their final transform instead of snapping back when `t > end`.
- Add `ease` and `params` support to `ActionSpec`.
- Add a small, high-leverage set of **physical/elemental actions** (6–8, not dozens):
  - `interaction.fx.shatter` (splits a character's rasterized emoji texture into deterministic Voronoi pieces carried by velocity/gravity/flow field)
  - `interaction.fx.dissolve` (per-character noise-threshold dissolve with glowing ember/frost rim)
  - `interaction.fx.ignite` / `interaction.fx.freeze` (progressive elemental state envelope + attached shader/emitter)
  - `interaction.force.impulse` (radial blast/implosion affecting characters + referenced particle layers)
  - `interaction.move.launch` (accelerating ballistic/thrust launch with squash-stretch and velocity-aligned rotation)

### 8. Recipe Composition (Ergonomics Without Bloat)
- Add optional recipe-local **`templates`** (named sub-compositions of `fx`, `layers`, `lights`, `washes`, `audio`, `haptics` parameterized by `at`, `start`, `scale`, `intensity`, `colors`) and **`instances`** to instantiate them cleanly. A 10-cracker chain drops from **3,324 lines (59.9 KB)** to **~120 lines (<4 KB)**—well within the 32 KB wire limit.
- Honor `fx[].params` and `fx[].layer` in `EffectRecipeV5`, and expose `PyroFXModules` concepts as parameterized `fx.*` presets rather than Swift-only helpers.

### 9. Renderer Architecture (Unified Single-Pass-Graph Metal Backend)
- Replace the fractured `EffectMetalSurface` + `Canvas` + SwiftUI `EffectPassLayer` stack with **one `CAMetalLayer`-backed `EffectMetalCompositor`**:
  1. Render all sorted layers (back FX, emojis as cached `MTLTexture`s, front FX, procedural shaders, lit smoke/debris) into an offscreen **`rgba16Float` HDR** render target.
  2. Apply localized **distortion passes** (`shockwave`, `lens`, `swirl`, `shimmer`, `ripple`) via ping-pong textures where active (zero cost when inactive).
  3. Run a **half/quarter-res separable Kawase HDR bloom** pass on pixels > threshold (1.0), composited back additively.
  4. Apply **color grade / tint / vignette / subtle ACES-like tone map** directly into the `CAMetalLayer` drawable.
- Keep `EffectRenderer` (`Canvas`) as the deterministic software/fallback renderer and Linux/macOS headless test oracle; keep the render-plan data (`EffectScript` + `EffectFramePlan`) completely platform-independent so a future **WebGPU** backend (`render.webgpu`) and **3D** camera/layer depth (`render.3d`) map onto the exact same compiled plan.

### What NOT to Build
- **No** full 3D scene graph, skeletal rigging, or ARKit integration yet.
- **No** live stateful GPU fluid/cloth/rigid-body physics (`simulation.gpu-live`) that breaks `frame = f(plan, t)` scrubbing.
- **No** arbitrary user/AI shader code or external image/video assets in recipes (violates `AGENTS.md` Principle 2).
- **No** third-party rendering frameworks (SpriteKit, SceneKit, Unity, Lottie) — native Metal + Foundation keeps binary size tiny, deterministic, and portable.

---

## 4. Resolving Determinism vs. Cinematic Simulation

| Cinematic Need | Naive Stateful Approach (Breaks `f(plan, t)`) | Halo Emoji Deterministic Solution |
|---|---|---|
| Swirling fire, smoke, & wind | Frame-by-frame GPU advection texture | Compile-time 30 Hz `FlowFieldModule` baking into `ParticleTrack` + stateless analytical fBm domain-warped fragment shaders |
| Firecracker crackles / water splashes | Runtime particle spawning on death/impact | Compile-time sub-emitter expansion into flat `EffectScript` arrays with `EffectNoise.derive(seed, parentIdx)` |
| Emoji shattering into pieces | Runtime physics engine + dynamic mesh slicing | Compile-time deterministic Voronoi cell UV-clipping of the cached emoji glyph + baked ballistic/flow tracks |
| HDR Bloom & distortion | Temporal accumulation / TAA / feedback buffers | Pure single-frame HDR offscreen pass (`rgba16Float` → Kawase mip bloom → distortion → tone map); zero cross-frame history |
| Audio/visual/haptic lock | Runtime collision callbacks triggering sound | 60 Hz compile-time `InteractionSolver` + event DAG resolves all timestamps into `EffectScript` before clock starts |
