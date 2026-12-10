# Multi-Engine Architecture

- **Audited:** 2026-12-10, against the code at `3396d43` plus uncommitted work in progress noted below. Statuses come
  from source and tests, not from other documents.
- **Status labels:** **BUILT** (implemented and tested, with a source path) · **PARTIALLY BUILT** · **PLANNED** (on
  the roadmap or in an accepted ADR) · **PROPOSED** (recommended here, needs approval) · **NOT NEEDED**.
- **Out of scope:** AR. The AI authoring service is replaced by Claude Code with a Skill and an MCP server
  ([ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)); it is a client of this architecture,
  not part of it.

## 1. Purpose

"Multi-engine" means two things in Halo FX:

1. **Modality engines** play the plan. Visual, audio and haptic engines are separate and share one clock
   ([ADR-0007](../decisions/ADR-0007-independent-modality-engines-one-clock.md)).
2. **Composition modules** build the plan. Independent composers (particles, fields, shapes, environment, passes)
   write into one deterministic execution plan ([ADR-0003](../decisions/ADR-0003-precomposed-deterministic-execution-plan.md)).

The **JSON recipe** and the **compiled plan** are the only contracts between them and across platforms. Composition is
portable and deterministic; rendering and playback are native per platform.

```mermaid
flowchart TB
  Recipe[Validated recipe] --> Compiler
  subgraph Compiler["Composition (portable, deterministic): HaloFXCore · @halo-fx/core"]
    direction TB
    Stage["Stage<br/>visual stream · scale · intensity · tier"]
    L["Particle layers (T0)"] --> Stage
    F["Field & Flow (T1)"] --> Stage
    S["Shape & Growth (T1)"] --> Stage
    E["Environment (T1)"] --> Stage
    P["Light & Surface (pass data)"] --> Stage
    W["Washes"] --> Stage
    X["Experience: audio and haptic tracks,<br/>interaction, poster, variation"] --> Stage
  end
  Stage --> Plan[(Execution Plan)]
  Plan --> V["Visual engine<br/>Canvas · Metal soft fill · passes"]
  Plan --> A["Audio engine<br/>synthesizer · playback"]
  Plan --> H["Haptic engine"]
  Clock["Experience session: one clock"] --> V & A & H
  Gov["Quality governor"] -.-> V
```

## 2. Inventory and verified status

iOS is the Swift package in `packages/ios`. Web is Halo FX's own `packages/web` (Halo's separate older web port is not
counted).

### A. Modality engines: play the plan

| Component | iOS | Web | Evidence and notes |
|---|---|---|---|
| Visual: Canvas renderer | BUILT | PLANNED (M3) | `HaloFXVisual/EffectRenderer*.swift`; golden plans, render digests (`RenderDigestTests`) |
| Visual: Metal soft fill | BUILT | PLANNED (M6) | `EffectMetalRenderer.swift`, `EffectMetalSurface.swift`, `EffectSoftShape.swift`; on by default with a runtime fallback (ADR-0028); Canvas/Metal parity tests. Draws glows, light layer, tapered strokes, textured smoke puffs |
| Visual: Light & Surface passes | BUILT | PLANNED (M6) | `EffectPassLayer.swift`, `Shaders/EffectPasses.metal`: swirl, lens, shockwave, ripple, shimmer, fog, ring, sky, tint, dissolve. A show whose passes wrap the content plays on Canvas |
| Visual: bloom | PARTIALLY BUILT | PLANNED | `pass.bloom` drawn by `EffectRenderer` (blurred additive copy of the light layer); the Metal layer does not draw it, so bloom shows stay on Canvas (`EffectBloomTests`) |
| Audio: synthesizer | BUILT | PLANNED | `HaloFXAudio/EffectSynth.swift`, portable, sample-hash tests on macOS and Linux (`EffectSynthTests`) |
| Audio: playback | BUILT | PLANNED | `HaloFXAudio/EffectAudioEngine.swift` (AVAudioEngine) |
| Haptics | BUILT | PLANNED (best effort) | `HaloFXHaptics/EffectHapticsEngine.swift` (Core Haptics); the web has only the Vibration API |

### B. Orchestration

| Component | iOS | Web | Evidence and notes |
|---|---|---|---|
| Experience session (one clock) | BUILT | PLANNED | `HaloFXRuntime/ExperienceSession.swift`, `ExperienceClock.swift`; `ExperienceEngineTests` |
| Engine protocols | PARTIALLY BUILT | PLANNED | Sound and touch: `ExperienceSoundOutput`, `ExperienceTouchOutput` (`ExperienceOutputs.swift`), faked in tests. **Visual has no protocol**: `EffectPlayer` calls the renderer directly. The full contract (§3) is specified only |
| Cue player | BUILT | PLANNED | `EffectCuePlayer.swift`; `EffectCuePlayerTests` |
| Quality governor | BUILT | PLANNED | `EffectQualityGovernor.swift` (pure, tested), `HaloFXQualityGovernor.swift`; verified on an iPhone 16 (ADR-0020) |
| Player | BUILT | PLANNED | `HaloFXUI/EffectPlayer.swift`: picks Metal or Canvas, applies the governor |
| HaloFXEngine | BUILT | PLANNED | `HaloFXUI/HaloFXEngine.swift`; `HaloFXEngineTests` |

### C. Composition modules: build the plan

| Module | iOS | Web | Evidence and notes |
|---|---|---|---|
| Recipe reader, validator, migrator | BUILT | PARTIALLY BUILT | `EffectRecipeReader.swift`, `RecipeSchemaValidator.swift`, `EffectRecipeMigration.swift`; the JS reference validator (`tools/spec-check`) validates but does not compile |
| Stage and compiler | BUILT | PLANNED (M3) | `EffectStage.swift`, `EffectScript*.swift`; golden plans; plan vectors (`PlanVectorTests`) are the target the TypeScript compiler must reproduce |
| Particle layers (T0) | BUILT | PLANNED | `EffectScript+Particle.swift`: closed-form ballistic, orbital, homing, bounce, spring, figure, bezier, wave, glide, gust, plus baked `track` motion from T1 modules; 30 kinds; 7 materials |
| Field & Flow (T1) | BUILT | PLANNED | `Modules/FlowFieldModule.swift`: curl, vortices, attractors |
| Shape & Growth (T1) | BUILT | PLANNED | `Modules/ShapeGrowthModule.swift`: branch, fragments, morph, helix, ring; emblems (`EffectEmblem*.swift`) |
| Environment (T1) | BUILT | PLANNED | `Modules/EnvironmentModule.swift`: accumulate, frost, sky |
| Light & Surface (pass data) | BUILT | PLANNED | `Modules/LightSurfaceModule.swift`: pass data, tier fitting, substitutes |
| Timeline / choreography | BUILT | PLANNED | `Modules/EffectChoreography.swift`: acts, beats, curves, remap |
| Text formation | BUILT | PLANNED | `EffectTextFormation*.swift`; glyphs from an injected rasterizer (CoreText on Apple platforms) |
| Variation (Experience Core) | BUILT | BUILT | `EffectVariation.swift`; `packages/web/core` passes the same vectors |
| Budget and tiers | BUILT | PLANNED | `Modules/EffectBudget.swift`, `EffectQuality.swift` |
| Interaction | BUILT | PLANNED | `EffectInteraction.swift` |
| Depth (C6) | PARTIALLY BUILT | PLANNED | In progress, uncommitted: a per-layer `depth` span drawn from a `depth` stream (`EffectRecipe.swift`, `EffectStage.swift`) |

### D. Libraries

| Library | Status | Notes |
|---|---|---|
| `HaloFXLibrary` | BUILT | The 30 v1.0 release recipes; under redesign ([briefs](../catalogue/V1_REDESIGN_BRIEFS.md)) |
| `HaloFXArchive` | BUILT | Archived native choreographies and recipes; `EffectLibrary.complete` |
| `@halo-fx/library` | PLANNED (M3) | |

### E. Planned capabilities (before this audit)

| Capability | Status | Where it belongs (§4) |
|---|---|---|
| 2D rigid bodies | PLANNED (ROADMAP E1, moved from M7; ADR-0012 T1) | New composition module: Physics |
| Grid fluid | PLANNED (ADR-0012 T1, high resolution T2) | Extension of Field & Flow; T2 for high resolution |
| 3D | PLANNED (M7, [3D_ARCHITECTURE](../rendering/3D_ARCHITECTURE.md)) | §7 |
| Live GPU modules (T2) | PLANNED (ADR-0012) | Needs GPU compute infrastructure (§5) |
| `@halo-fx/runtime-web` | PLANNED (M3, M6) | §6 |

### F. Supporting infrastructure that already exists

| Component | Status | Evidence |
|---|---|---|
| Shared GPU context and pools | BUILT (render only) | `HaloFXVisual/EffectGPU.swift`: one device, queue, buffer and texture pools; no compute pipelines |
| Capability Registry | BUILT | `spec/capabilities/registry.json`, generated from the Swift runtime |
| Cross-platform plan contract | BUILT (Swift side) | `spec/conformance/plan_vectors_v1.json`, `CanonicalPlan.swift` |
| Offline frame capture | PARTIALLY BUILT (test-only) | Contact sheets, frame metrics, review videos (`EffectRenderEvidenceTests`, `EffectFrameMetricsTests`, `EffectReviewVideoTests`); Canvas only, no Metal passes, no sound |
| Deterministic replay | BUILT (by design) | A frame is a pure function of plan and time; posters and scrubbing use it |

## 3. Contracts

### The capability module contract (BUILT)

From `HaloFXCore/Modules/EffectCapabilityModule.swift`:

```swift
protocol EffectCapabilityModule {
    associatedtype Block: Sendable, Decodable   // the recipe block
    static var name: String { get }             // recipe-addressable
    static var schemaVersion: Int { get }       // bumps when Block's meaning changes
    static func cost(_ block: Block, on stage: EffectStage) -> EffectCost
    static func compose(_ block: Block, on stage: inout EffectStage)
}
```

- **Composition order is fixed.** Layers, then fields, shapes, environment, passes, shakes, legacy cues, motifs and
  haptics, then the experience layer. A new module is appended to the end of the visual modules, so existing recipes
  keep their random draws.
- **Budget before composition.** `cost` is an upper bound. The stage refuses a block over the tier budget.
- **Only the stage's streams.** A module never uses its own RNG or the clock. Per-block sub-streams come from
  `derive(seed, salt)`.
- **The output is plan data.** Particles (possibly with `track` motion), passes, curves or cues. No per-frame callbacks,
  except for T2 live modules ([ADR-0012](../decisions/ADR-0012-simulation-tiers.md)).

### The modality engine contract (PARTIALLY BUILT)

| Operation | Visual | Audio | Haptic |
|---|---|---|---|
| `prepare(plan, resolved)` | build GPU resources and the frame plan | render the cue buffer offline | build the pattern |
| `start(atHost:)` | begin drawing on the next frame ≥ t0 | schedule the player at host time | start the pattern at host time |
| `pause/resume(atHost:)` | stop or resume the clock | pause or resume the node | pause or resume the player |
| `respond(response)` | draw the response plan | play the live voice | play a transient |
| `stop()` / release | release resources | stop and detach | stop the engine |
| failure signal | Metal stall or decline → Canvas | `onStopped` (interruption) | `onStopped` (server reset) |

Audio and haptics implement it through `ExperienceSoundOutput` and `ExperienceTouchOutput`. The visual side does the
same work inside `EffectPlayer` (Metal declines to Canvas after a stall) but behind no protocol.

## 4. Candidate capabilities: evaluation

Each candidate is placed where it belongs, so that nothing is built twice. Ownership rules applied: Timeline builds the
timeline and the session runs the clock; Light & Surface composition makes pass data and the visual pipeline runs it;
Variation belongs to the Experience Core; post-processing belongs to the visual pipeline.

| # | Candidate | Verdict | Placement | Exists today |
|---|---|---|---|---|
| 1 | Physics: rigid bodies, collision, forces, constraints | PROPOSED (rigid bodies PLANNED) | **New composition module, T1 baked** | T0 bounce on a floor, spring, gravity and drag; ground accumulation |
| 2 | Fluid: smoke, fire, energy flow | PARTIALLY BUILT; grid fluid PLANNED | **Extension of Field & Flow** (T1 coarse grid); T2 for high resolution | Curl and vortex fields; sprite smoke and fire (C4) |
| 3 | Procedural geometry | PARTIALLY BUILT | **Extension of Shape & Growth** | Branch, fragments, helix, morph, ring, emblems |
| 4 | Deformation | PARTIALLY BUILT | Distortion: **visual passes** (built); morph and elastic: **Shape & Growth and particle motion**; mesh: **3D, later** | Swirl, lens, ripple, shockwave, shimmer passes; stroke morph; spring motion |
| 5 | Lighting and materials | PARTIALLY BUILT | **Plan-level scene light** (composition) + **renderer materials** | Light cones with dust illumination; 7 materials; lit emblems (C1) with a fixed light |
| 6 | Post-processing | PARTIALLY BUILT | **Visual pipeline, Light & Surface pass stages** | Bloom (Canvas), tint, dissolve; spark trails |
| 7 | GPU compute infrastructure | PROPOSED | **Supporting infrastructure** in each platform's visual engine | Shared GPU context and pools, render only |
| 8 | Spatial audio | PARTIALLY BUILT | **Extension of the audio engine** | Stereo pan from screen position; acoustic spaces (reverb) |
| 9 | Recording and export | PARTIALLY BUILT | **Supporting infrastructure: one offline renderer** | Test-only capture; deterministic replay by design |

### 4.1 Physics (new composition module) — PROPOSED, P2

- **Why:** impacts, debris, falling objects and stacking need contact and collision that closed-form motion can't give
  (`bomb_explosion` fragments, coins landing in `money_rain`, `meteor_impact` debris).
- **Provides:** 2D rigid bodies (circles, boxes, convex shapes from emblem outlines), contacts against static colliders
  (ground, walls, shapes), particle–collider collision, impulses, joints (distance, spring). Simulated at compile time
  with a fixed step and an exactly specified integrator, replayed as tracks (T1), so plans stay deterministic and the
  web can reproduce them.
- **Partly exists:** T0 `bounce` (one floor, restitution), `spring`, environment `accumulate`. These stay; the module is
  for what they can't do. Particle collision is part of this module, not a change to Particle Layers, so T0 stays
  closed-form.
- **Depends on it:** effects with debris and stacking; later, 3D physics reuses its plan format (tracks).
- **Platforms:** both (portable core). **Needs an ADR** on the solver and its determinism (fixed step, operation order,
  no platform maths in the loop).

### 4.2 Fluid (extension of Field & Flow) — PLANNED, P3

- **Why:** smoke that curls around obstacles, fire that rises in plumes, energy flowing along paths.
- **Provides:** a coarse T1 velocity grid (stable-fluids style, about 32×64, a fixed number of steps) baked at compile
  time, advecting particles exactly as today's curl fields do. High-resolution density fluids are T2 (per frame on the
  GPU, behavioural match across platforms only).
- **Partly exists:** curl and vortex fields advect particles; C4 sprite smoke and fire give the look without
  simulation. Most briefs are served by C4; fluid adds motion, not texture.
- **Depends on:** GPU compute (§4.7) for T2 only.
- **Platforms:** T1 both; T2 each platform natively.

### 4.3 Procedural geometry (extension of Shape & Growth) — PROPOSED, P2

- **Why:** briefs C10 (water body), C11 (crystal growth), C12 (tile fields), and rings, spirals and fractal
  patterns, without new emblems for every form.
- **Provides:** new Shape & Growth variants: parametric paths (polar, Lissajous, spirals), L-system and recursive
  growth (generalising `branch`), tiled fields on a shape, filled bodies with an animated edge (water, foam).
- **Partly exists:** branch, helix, morph, ring, fragments.
- **Platforms:** both. Each variant is a registry capability (`shape.*`).

### 4.4 Deformation — PARTIALLY BUILT; no new module

- **Distortion and warping:** BUILT as passes (swirl, lens, ripple, shockwave, shimmer). Gap: the Metal soft-fill path
  can't run under them (§2A), which costs performance, not capability.
- **Morphing:** BUILT for strokes (`morphTarget`). Shape-to-shape morphing of filled forms: PROPOSED as a Shape & Growth
  variant (P3).
- **Elastic deformation:** squash and stretch (brief C8) as a particle modifier drawn by the renderer: PLANNED, P2.
- **Mesh deformation:** NOT NEEDED in 2D (there are no meshes); belongs to 3D (§7).

### 4.5 Lighting and materials — PROPOSED scene light, P1

- **Why:** C1 lit emblems use a fixed upper-left light; smoke puffs have a fixed lit top; light cones light only
  `dust`. Without one scene light, a scene's objects are lit from different directions and its flashes light nothing.
- **Provides:** a plan-level **scene light**: key-light direction, colour and intensity curves, an ambient level, and
  flash-driven fill (a flash lights nearby smoke and emblems). Composed as a recipe block by the Light & Surface
  composition module; every renderer reads it. Materials stay a renderer concern, but each is registered (`material.*`)
  with its parameters documented.
- **Shadows and depth:** soft contact shadows exist for emblems and paper. Cast shadows: NOT NEEDED in 2D. Depth
  ordering and depth cues: C6, in progress.
- **Partly exists:** light cones, 7 materials, C1 shading, C5 sky.
- **Depends on it:** C1, C4, C5 and every redesign brief that names a light direction.
- **Platforms:** both.

### 4.6 Post-processing (visual pipeline) — PARTIALLY BUILT

All post-processing is a Light & Surface pass stage executed by the visual engine. Composition only emits pass data. No
separate post engine.

| Effect | Status | Decision |
|---|---|---|
| Bloom | PARTIALLY BUILT | Done on Canvas (`pass.bloom`). Next: the Metal layer draws it (P1), so bloom shows aren't forced onto Canvas |
| Glow | BUILT | Glow particles, cast glow on lit emblems. Not a pass |
| Motion blur | PARTIALLY BUILT | Spark and drop trails exist. Full-frame motion blur: NOT NEEDED (cost on mobile; trails carry the motion) |
| Tone mapping | PROPOSED, P3 | Needed only with extended-range (EDR/HDR) rendering, which would let bloom and flashes exceed white. Decide with the EDR question |
| Depth of field | PARTIALLY BUILT | `defocus` material, bokeh. With C6 depth, near and far blur follow depth: an extension, not a pass |
| Colour grading | PARTIALLY BUILT | Tint and dissolve passes. C7 colour grade (drain, temperature, contrast over time) as a colour-stage pass: PLANNED, P2 |

**Pass order (to document in the registry):** generate behind → content → generate front → light (bloom) → colour
(grade, later tone map) → distort.

### 4.7 GPU compute infrastructure — PROPOSED, P2 (before any T2 module)

- **Why:** T2 modules (high-resolution fluid, large particle counts) and Metal bloom need compute pipelines, per-show
  buffers and synchronisation, which nothing provides today.
- **Provides:** in `EffectGPU`: a compute pipeline cache, per-show buffer lifetimes from the existing pools, and
  fencing between compute and the soft-fill render. The WebGPU runtime gets the same shape.
- **Abstraction boundary:** **no shared GPU API layer.** Metal and WebGPU differ enough that a common wrapper would be
  its own engine. What is shared is the plan (what to simulate, its parameters) and the behavioural tests. Shaders are
  written per platform (MSL and WGSL). Whether to generate one from the other is a decision for later (§10).
- **Platforms:** both, natively.

### 4.8 Spatial audio (audio engine extension) — PARTIALLY BUILT; full 3D NOT NEEDED now

- **BUILT:** stereo pan from where a cue happens on screen (`EffectStage.pan`); acoustic spaces (reverb); sync through
  the session clock.
- **PROPOSED (P3):** distance attenuation from particle depth once C6 lands (far events quieter and duller), using the
  same depth value as the renderer. Small, and in the audio engine.
- **NOT NEEDED until 3D:** positional (HRTF) audio. AVAudioEnvironmentNode and Web Audio PannerNode are the platform
  backends when 3D arrives ([3D_ARCHITECTURE](../rendering/3D_ARCHITECTURE.md), extension points).

### 4.9 Recording and export — PROPOSED, P1 (one offline renderer)

- **Why:** three consumers need the same thing: the review kit (videos and contact sheets, which today miss the Metal
  passes and sound), the MCP server's render tool (ADR-0029's "thin macOS command-line host for the existing
  renderer"), and a future "share as video" in Halo.
- **Provides:** one **offline renderer** in the visual engine: render a plan at a fixed frame rate with Canvas, Metal
  soft fill and passes, mix the synthesized audio offline (`EffectSynth.renderOffMain` already exists), and write
  frames, an image sequence or a video. Deterministic replay needs nothing new: a frame is a pure function of plan and
  time.
- **Partly exists:** the test-only capture in §2F. They become clients of this renderer.
- **Platforms:** iOS and macOS first; the web later (WebCodecs).

## 5. Recommended additions, by kind

| Kind | Addition | Status | Priority |
|---|---|---|---|
| New composition module | Physics (2D rigid bodies, collision, constraints), T1 | PROPOSED | P2 |
| Composition extension | Scene light (Light & Surface composition) | PROPOSED | P1 |
| Composition extension | Procedural geometry variants (Shape & Growth) | PROPOSED | P2 |
| Composition extension | Coarse grid fluid (Field & Flow), T1 | PLANNED | P3 |
| Composition extension | Depth C6 (Particle Layers) | PARTIALLY BUILT | P1 |
| Modality extension | Visual engine protocol (complete the contract) | PROPOSED | P1 |
| Modality extension | Metal draws bloom | PROPOSED | P1 |
| Modality extension | Colour grade C7, tone mapping | PLANNED / PROPOSED | P2 / P3 |
| Modality extension | Squash and stretch C8 (renderer) | PLANNED | P2 |
| Modality extension | Distance attenuation (audio) | PROPOSED | P3 |
| Infrastructure | Offline renderer (review kit, MCP render tool, export) | PROPOSED | P1 |
| Infrastructure | GPU compute layer | PROPOSED | P2 |
| Infrastructure | T2 live module stage | PLANNED | P3 |
| Not needed now | Full-frame motion blur, cast shadows, mesh deformation, HRTF audio, a shared Metal/WebGPU wrapper | NOT NEEDED | — |

No new modality engine is recommended. Every candidate fits an existing engine or module.

## 6. Cross-platform architecture

| Layer | iOS | Web | Shared contract |
|---|---|---|---|
| Recipe, validation | Swift reader and validator | TS reference validator (built), runtime validator (planned) | JSON schema v4, Capability Registry |
| Composition | `HaloFXCore` (Swift, portable, builds on Linux) | `@halo-fx/core` (TS, no DOM or Node APIs) | The plan; **plan vectors** (level 2) |
| Variation, streams | Swift | TS (BUILT) | `experience_core_v1.json` (level 1) |
| Visual | Canvas (SwiftUI), Metal | Canvas 2D, WebGPU | Pass stages and their order; render digests per platform; pixels compared perceptually (level 3) |
| Audio | `EffectSynth` + AVAudioEngine | Port of the synth + Web Audio | Synth sample hashes; event times in the plan (level 4) |
| Haptics | Core Haptics | Vibration API or none, reported | Plan haptic events |
| Simulation T1 | Portable core | Portable core | Plan equality: the integrator is specified exactly |
| Simulation T2 | Metal compute | WebGPU compute | Behavioural only (per ADR-0012) |

Rules for every addition: composition logic lives in the portable core and emits plan data. Platform facts enter as
values or injected protocols (ADR-0015). A capability that a platform can't play makes that platform play the
recipe's fallback, never half of it (AGENTS.md rule 4). A new plan field must not change existing recipes' random draws
(rule 3).

**Web readiness:** everything in §2 except variation is PLANNED on the web. The plan vectors are the acceptance test
for the TypeScript compiler, so iOS additions that change plans must re-record them in the same change.

## 7. 3D readiness

3D is PLANNED (M7) and specified in [3D_ARCHITECTURE](../rendering/3D_ARCHITECTURE.md). It is not to be implemented
now. What the 2D architecture already provides, and what 3D still needs:

| Concern | Today | Needed for 3D | Dependency |
|---|---|---|---|
| Coordinates and transforms | 2D stage points, scaled per stage | A `scene3d` block with world units and transforms; 2D stays the default | Schema minor version, `requires.runtime` |
| Geometry and particles | 2D kinds; pseudo-3D orbs and helix depth | Meshes (procedural first, no assets until a signed pipeline exists) and 3D particles | Procedural geometry (§4.3); asset pipeline (security model) |
| Camera and projection | None (shake only) | A camera with keyframed curves, perspective projection | Timeline curves (built) |
| Lighting and materials | Light cones, materials, C1 | A physically motivated light and material model | Scene light (§4.5) |
| Depth and compositing | Layer order; C6 depth in progress | A depth buffer; 3D composited between 2D layers | C6; visual engine protocol |
| GPU compute | Render only | Compute for 3D particles and simulation | GPU compute layer (§4.7) |
| Physics | — | 3D rigid bodies reuse the T1 track format | Physics module (§4.1) |

**Extension points kept open now:** the plan stays additive (a 3D layer is new plan data); the visual engine protocol
(§3) is where a 3D renderer plugs in; the scene light and depth values are defined so that 3D can extend them rather
than replace them.

## 8. Dependencies

```mermaid
flowchart LR
  VP["Visual engine protocol"] --> OR["Offline renderer"]
  OR --> MCP["MCP render tool (ADR-0029)"]
  OR --> RK["Review kit with passes and sound"]
  MB["Metal bloom"] --> VP
  SL["Scene light"] --> C1["C1 lit emblems (built)"]
  SL --> C4["C4 smoke and fire (built)"]
  C6["C6 depth"] --> DOF["Depth of field"]
  C6 --> DA["Distance attenuation"]
  GC["GPU compute layer"] --> T2["T2 live modules"]
  T2 --> HF["High-resolution fluid"]
  PH["Physics T1"] --> P3["3D physics"]
  PG["Procedural geometry"] --> M3D["3D meshes"]
  SL --> L3D["3D lighting"]
  GC --> C3D["3D compute"]
  PV["Plan vectors"] --> TSC["TS compiler (web)"]
  TSC --> RW["@halo-fx/runtime-web"]
```

## 9. Prioritised roadmap

P1 and P2 are milestone E1 in the [roadmap](../../ROADMAP.md); P3 and the later items are in M7.

| Priority | Work | Why first |
|---|---|---|
| **P1** | Visual engine protocol; Metal draws bloom; offline renderer (with passes and sound); scene light; finish C6 depth | They complete the contract, remove the Canvas fallbacks the redesigns would hit, and unblock the review kit and the MCP render tool that the quality process and ADR-0029 depend on |
| **P2** | Physics module (T1, after its ADR); procedural geometry variants (C10–C12); colour grade C7; squash and stretch C8; GPU compute layer | The remaining capabilities the redesign briefs name, and the base for T2 |
| **P3** | Coarse grid fluid (T1); tone mapping with the EDR decision; distance attenuation; filled-shape morph | Motion and polish beyond the briefs |
| **Web (M3)** | TS compiler against the plan vectors, then `@halo-fx/runtime-web` | Follows the iOS contract; it does not block iOS work |
| **Later (M7)** | T2 live modules, high-resolution fluid, 3D | Depend on the GPU compute layer and P1–P2 |

## 10. Decisions needing approval

1. **Physics solver and determinism** (ADR): the integrator, fixed step and collision method, specified exactly
   enough for the web to reproduce plans.
2. **Scene light as a recipe block**: a new schema block and registry capability (`light.scene`), composed by Light &
   Surface; changes no existing plan.
3. **Extended range (EDR/HDR) rendering**: whether flashes and bloom may exceed white on capable displays. It decides
   whether tone mapping is needed.
4. **Shader sources per platform**: hand-written MSL and WGSL, or one generated from the other.
5. **Offline renderer scope**: macOS/iOS only first, and whether Halo gets "share as video" (product).

## 11. Extension points

New T1 modules (physics, grid fluid); T2 live modules with a GPU stage; new pass stages (colour grade, tone map); new
Shape & Growth variants; new modality engines registered with the orchestrator behind the engine contract (for example
a connected-lights engine). AR is out of scope.
