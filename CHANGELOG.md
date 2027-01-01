# Changelog

All notable changes to Halo FX. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Packages follow
[Semantic Versioning](https://semver.org/). The recipe format and the Capability Registry are versioned separately
(see `RECIPE_VERSIONING`).

## [Unreleased]

### Added

- Web player: light pages (`lightMode`, `setLightMode`), `intensity` (subtle, normal, epic), 64-bit seeds and `setStage` in the SDK (`packages/web/player/src/sdk.ts`, `wasm/Exports.swift`), so a host can play the show an iPhone plays. They need a rebuilt `halo.wasm`; an older one plays dark, Normal and 32-bit seeds, and the SDK warns. `compare/compare.mjs` takes `THEME`, `INTENSITY` and `SEED`. Compared with the iOS compositor on 2027-01-01 on one Mac (WebGPU, 3 moments of all 34 shows each): dark, Subtle, Epic and a 64-bit seed stay within a mean of 0.17 of 255, a light page within 0.35; no pixel is over 24 levels off.
- `npm run pack:host --workspace packages/web/player` (`pack.mjs`) writes a built copy of the player for a host app to carry, and refuses one older than its sources.
- Web player sound that the browser held back joins the show where it is once the page may play sound (`src/sound.ts`).
- Device harness `-acceptance v070` suite (`tools/device-harness/Sources/Acceptance.swift`) and `@_spi(Profiling) HaloFXProfiler.gpuCompare` (`packages/ios/Sources/HaloFXUI/HaloFXProfiler+Device.swift`) to measure P4–P6 features on a physical iPhone (ADR-0043 earned 3× sequence, 2× full vs 2× simplified vs 3× full Metal GPU compare, live Canvas fallback sweep, ADR-0050 focus pull comparisons, and 120 s ADR-0051 loop endurance).
- Recorded 2026-12-29 iPhone 16 (`iPhone17,3`, iOS `27.2.1`) v0.7.0 device acceptance evidence in `docs/quality/evidence/device/iphone16_2026-12-29.json` (with `beforeFix` summary) and refreshed `docs/quality/HALO_EMOJI_DEVICE_ACCEPTANCE.md`, `docs/quality/HALO_EMOJI_RELEASE_ACCEPTANCE.md`, `docs/audit/EXPRESSIVE_CAPABILITY_AUDIT.md`, `spec/capabilities/taxonomy.json` (and generated catalog/matrix), and ADRs `0043`–`0053` (excluding `0047`). Passes: 34/34 frame determinism, `60.09 fps` median, 34/34 digital audio output (`0` gaps, `|lagMs| ≤ 0.042 ms`, correlation `0.959–1.000`), mid-show sensory toggle isolation, Canvas fallback (`0` hitches), focus pull (`0` hitches, `0` late on focus), and 120 s loop endurance (`2.90 ms` median p95, thermal nominal, flat `149.4 MB`). Remaining open items: **14/34 recipes over 8 ms** (down from 17 pre-fix, up from 9 on 2026-12-19), **7 dropping to `l1`** (down from 8), transient memory spikes to **323.7 MB** (sweep) / **455.8 MB** (endurance), earned 3× (`sharp`) never triggering on any catalogue recipe, and human review/listening.

### Changed

- Pixel-faithful Metal compositor and cache optimizations (`EffectCompositor.metal`, `EffectMetalCompositor.swift`, `EffectMetalCompositor+Passes.swift`, `EffectCompositorSurface.swift`, `EffectGPU.swift`, `EmojiGlyphCache.swift`, `EffectRenderer+Emoji.swift`, `EffectPlayer.swift`) addressing D9/D10 on iPhone 16: bounded `EmojiTextureCache` (`limit = 12`, purged on resize), `EmojiGlyphCache` (`limit = 24`), and `EffectGPU` idle pools (`8` buffers / `3` textures per key), memory-warning purge, `autoreleasepool` per frame, removed redundant CPU `prewarmCharacters`, invisible-shape vertex culling, foot-lapping quad clamping, `haloPuffs` early-out + `half` math, sprite zero-alpha lighting guard, FP16 texture sampling (`texture2d<half>` / `texture2d_array<half>`), and dedicated lightweight `haloCompDiscFragment` (Kinds 1–3), `haloCompRampFragment` (Kind 9), and `haloCompFireFragment` (Kind 10) pipelines (keeping `EffectFrameGate.limit = 3` for triple-buffered 60 fps pacing). On iPhone 16: **27/34 recipes faster**, median p95 `8.21/8.26 → 6.76/6.61 ms`, over-8 ms `17 → 14`, `l1` drops `8 → 7` (`disco_dancer` stays `l0`), sweep late frames `20/18 → 10/14`, hitches `6/5 → 3/5`, sweep peak memory `449.3 → 323.7 MB`, 304 s endurance hitches `17 → 13` / peak `505.1 → 455.8 MB`, and 120 s loop endurance `3.68 ms / 322.3 MB → 2.90 ms / 149.4 MB`.

## [0.7.0] - 2026-12-28

### Added

- ETag/6-hour HTTP refresh clients (`CreatorDirectorySyncClient`, `BlocklistSyncClient`) in `packages/ios/Sources/HaloFXRuntime/IntegritySyncClient.swift` and optional `HaloFXIntegrityPolicy` enforcement on `HaloFXEngine` (`verifyIntegrity`, `registerVerified`, `playVerifiedRecipe`, `validate(_:directory:blocklist:)`) refusing invalid signatures and blocklist hits without playing fallbacks ([ADR-0024](docs/decisions/ADR-0024-identity-and-safety-operations.md)).
- Programmatic embeddable `HaloEmojiPlayer` SDK (`packages/web/player/src/sdk.ts`, `src/index.ts`), `package.json` `"exports"`, explicit GPU resource teardown (`dispose()`), and WebGPU `device.lost` / WebGL 2 `webglcontextlost` handling across both web backends.
- Canvas fallback motion-blur streaks for fast characters, `.glyph` particles, and `EmojiFragment` pieces (`EffectRenderer+Emoji.swift`, `EffectRenderer+Cinematic.swift`, `EffectRenderer.swift`), gated by `optionalPasses` and matching `CharacterShutter` rules ([ADR-0045](docs/decisions/ADR-0045-fast-characters-leave-a-streak.md)). Not yet run on a phone.
- All 34 catalogue shows are scored in layers: a tell, a body under the hit, details that follow the characters, and an ending,
  with `audio.motion` and `audio.ducking` where they help. Silence falls from 26% to 6.5% of the running time and the shows keep
  their length and pictures. No new voice or capability. Measured, and approved by ear by the maintainer; not yet heard on a phone.
- `references/acting.md` and `references/sound.md` in the authoring Skill, and three drafts made with them (`ai.second_heartbeat`,
  `ai.waiting_at_the_door`, `ai.breath_of_wishes`).
- Drafted [ADR-0054](docs/decisions/ADR-0054-linear-light-exposure-and-hdr.md) (`Proposed`) for `gap.highlights`: linear-light `rgba16float` accumulation, optional `stage.camera.exposure` curve, and wide-colour/HDR output with SDR fallback. No shader or shipped recipe is altered while status remains `Proposed`.
- Faithful WebGL 2 fallback backend in `packages/web/player` (`src/renderer-webgl2.ts`, `src/renderer-types.ts`, `shaders/webgl2/*.glsl`) with automatic WebGPU → WebGL 2 selection (`?backend=auto|webgpu|webgl2`, `BACKEND=webgl2`). Requires `EXT_color_buffer_float` and `OES_texture_float_linear`; all 34 catalogue recipes pass headless Chrome comparison against iOS (`worst mean 0.033`, `worst over24 0.002%`, 0 GPU errors).
- Offline Creator Directory cache (`CreatorDirectoryCache`), signed Trust & Safety blocklist store with rollback protection (`RecipeBlocklistStore`), and public app-facing import verification facade (`HaloFXAttribution.verifyImport`) in `packages/ios/Sources/HaloFXRuntime/CreatorDirectoryCache.swift`, with `RecipeIntegrity` and `RecipeAttribution` promoted to `public` (`ADR-0023`, `ADR-0024`).
- Showcase example recipe `recipes/examples/lantern-focus-loop.v5.json` (`showcase.lantern_focus_loop`) demonstrating `stage.loop` (ADR-0051) and `stage.focus` (ADR-0050) across near and far depth planes (`ios:true web:true`).
- Swift-side Ed25519 manifest attribution signing, Creator Directory verification, multi-hop `meta.lineage` verification, and blocklist verification in `packages/ios/Sources/HaloFXRuntime/RecipeAttribution.swift` (`CryptoKit`, matching `tools/spec-check/src/integrity.mjs`, [ADR-0023](docs/decisions/ADR-0023-ed25519-attribution-signatures.md)).
- `HaloFXRender` now accepts `--message`, `--gpu-text`, `--dump-text-bitmap`, and `--interact`, and `FrameList.append(_:)` shares gesture-response merging across Metal and WebGPU.
- Ed25519 manifest attribution signing and Creator Directory verification in `tools/spec-check/src/integrity.mjs` ([ADR-0023](docs/decisions/ADR-0023-ed25519-attribution-signatures.md)): signing, verification with retired/revoked/compromised keys, and multi-hop `meta.lineage` verification. Valid signatures bind a Creator ID to a manifest only and do not prove originality or rights.
- Web player parity updates: per-send performance variation (`?variation=2` default, all 9 `variation.*` capabilities now measured as 301/301 passing against iOS), pointer gestures (`tap`, `longPress`, `drag` with sound cues), and optional message-formed text (`?message=...` via portable `ShapeBuilder+Text.swift`).
- Characters that touch ([ADR-0053](docs/decisions/ADR-0053-characters-that-touch.md), registry 35): two that have `contact` press on each other and flatten
  where their outlines meet, instead of passing through, and a blow between them lands there. Without it nothing changes. Not yet run on a phone.
- Expressions act with the whole body ([ADR-0052](docs/decisions/ADR-0052-expressions-act-with-the-whole-body.md), registry 34): `acting` on an expression gives each
  of the 26 its own bends, puffs and rhythm, and tears, sweat, hearts and stars come from the face. Without it nothing changes. Not yet run on a phone.
- A part of a show can repeat ([ADR-0051](docs/decisions/ADR-0051-a-part-that-repeats.md), registry 32): `stage.loop` with `from`, `to` and `times`, up to
  10 s longer, on iOS and in the web player. No shipped recipe uses it yet. Not yet run on a phone.
- Depth of field ([ADR-0050](docs/decisions/ADR-0050-depth-of-field.md), registry 31): `focus` and `aperture` on `stage.camera` blur layers and
  characters by their depth, on iOS and in the web player (`stage.focus`). Blades, chains, liquids, text and noise-drawn elements stay sharp. No
  shipped recipe uses it yet. Not yet run on a phone.
- Emoji that bend ([ADR-0046](docs/decisions/ADR-0046-emoji-bend-and-follow-through.md), registry 28), on iOS and in the web player: `bend`, `bulge`,
  `squash` with `squashAngle` on a character's keys (`emoji.flex`), and `jiggle` on a character (`emoji.jiggle`), a body that lags,
  swings past and settles. Not yet run on a phone.
- Places on an emoji ([ADR-0047](docs/decisions/ADR-0047-places-on-an-emoji.md), registry 29): `part` on a character anchor names its eyes, mouth,
  top, feet or sides, and the place moves, turns and bends with the artwork.
- Image quality advice in `evaluate_recipe`, `compare_recipes` and `npm run check`: sharpness, clipping and strobing, measured on
  rendered frames. It never blocks and enters no score. Eight gaps in picture quality,
  acting and sound are recorded in the capability catalogue (P4 to P6, proposed).

### Changed

- `emoji_fight` (revision 5), `laugh_explosion` and `heart_explosion` (revision 4) are acted again: fighters wind up, throw their weight and fold when hit, laughter
  shakes the whole face with tears from the eyes, and the heart swells with every beat.
- Fifteen more shows are acted again: `bomb_explosion`, `celebration_burst`, `crying_rain`, `disco_dancer`, `firework_burst`, `frost_explosion`, `kiss_burst`,
  `mind_blown`, `money_rain`, `rage_burst`, `rose_gift`, `royal_crown`, `surprise_party`, `tornado_chaos` and `warm_hug`. The crown sits on the head, the bomb's
  sparks come from its fuse, the sleeper wakes when the light comes on, and the rose no longer covers an eye.
- The last sixteen shows are acted again, so all 34 now are: `diamond_glory`, `energy_shield`, `fire_and_ice_fight`, `firecracker_burst`, `gratitude_burst`,
  `hat_trick`, `heartbreak`, `inferno_burst`, `lightning_strike`, `love_support`, `meteor_impact`, `red_envelope_rain`, `rocket_launch`, `tidal_wave`,
  `victory_burst` and `wilting_rose`. The surfer lands on the wave, the rocket's flame stays at its tail, the wand taps with its star, the rose drops petals from
  its head, and fire and ice press on each other before they burst. Hard things get weight, not bends.
- A character with `jiggle` no longer bends while it only grows or shrinks.
- Motion streaks now cover fast `.glyph` emoji particles and shattered `EmojiFragment` pieces as well as characters (`HaloFXDraw`). Not yet run on a phone.
- Depth of field (`stage.focus`) now also blurs elemental materials (kinds 10–14), blades, chains, liquids, and Canvas text particles on iOS and the web player. Sharp frames (`aperture: 0`) remain unchanged. Not yet run on a phone.
- Rolling smoke skips the finer noise read and lapping copies when `optionalPasses` is false (reduced motion or low-quality/hot devices). Full-quality smoke is unchanged. Not yet run on a phone.
- The registry's Web column is measured, not planned (registry 37): 305 capabilities play in the web player as on iOS, each against a control (including per-send variation, `interaction.tap`, `interaction.longPress`, `interaction.drag`, and `text.formation`). The player is still a
  development build. Validators now report such recipes as playable on the web; missing touch does not count against them.
- Sparkles fade out at the ends of their rays instead of stopping in a square, and blurred emoji show no stripes.
- Rooms have a dense tail that rings out after the picture, and shows are about equally loud: 4 dB apart, from 15
  ([ADR-0049](docs/decisions/ADR-0049-rooms-and-even-loudness.md)). Every show sounds different; no plan changes. Nobody has listened to all of them yet.
  `HaloFXRender sound` writes a show's sound as a WAV file.
- Smoke rolls, breaks up into wisps and laps around a character's feet, on iOS and the web ([ADR-0048](docs/decisions/ADR-0048-smoke-rolls-and-wears-away.md)).
  21 catalogue recipes look different; no plan changes. Not yet run on a phone.
- Shadows start at each emoji's own feet. The contact shadow of 12 catalogue recipes moves up to touch the emoji.
- Fast emoji leave a streak, on iOS and the web ([ADR-0045](docs/decisions/ADR-0045-fast-characters-leave-a-streak.md)), so throws, falls
  and spins read as speed. Slow ones stay crisp, reduced motion has none, and no plan changes. Not yet run on a phone.
- Bright light keeps its colour, on iOS and the web ([ADR-0044](docs/decisions/ADR-0044-highlights-keep-their-colour.md)): fire goes to
  gold and ice to pale cyan where both burned to flat white, and dark gradients no longer show bands. Frames change; no plan does.
  Not yet run on a phone.
- Emoji are drawn with crisp edges, on iOS and the web ([ADR-0043](docs/decisions/ADR-0043-emoji-edges-rebuilt-once.md)): each one is
  enlarged once from its own artwork, and a phone with room to spare draws the next show at its full 3x resolution
  (`EffectQualitySettings.renderScale` can now be 1.5). Every frame with an emoji changes; no plan does. Not yet run on a phone.

### Fixed

- Blocklist on iOS: a recipe is now blocked when an ancestor's own `parentHash` or `rootHash` is listed, as the Node reference always did.
- Content hashes on iOS equal Node's for every number: long decimals lost their last digit (`energy_shield` had another hash), and numbers
  under 0.0001 or integers past 2^53 were written differently. A signed recipe holding one was refused as "bad signature".
- Attribution, on iOS and in Node, no longer reads an ancestor's `signedAt` from the recipe, where the holder of a stolen key could backdate
  it. Dates come only from the caller. Both are tested against `spec/conformance/integrity_v1.json`, recorded from the Node reference.
- Sounds meant for the right of the screen came from left of centre in `emoji_fight`, `fire_and_ice_fight` and `firework_burst` (and the
  drafts `ai.loud_finale`, `ai.contagious_laugh`, `ai.pressure_barrel` and `ai.quiet_wish`, the last three also redrawn to fill the screen): their `x` was written from -1 to 1, but it runs from 0 to 1. A test now refuses it in the catalogue.
- The Swift tests build for iOS again: the comparison with Node in `RecipeAttributionTests` runs on macOS only.
- `EffectTextFormation.swift` used `Double(1 << 53)` instead of `Double(UInt64(1) << 53)`, overflowing 32-bit `Int` to `0` on `wasm32` and clamping formed text delays to `4.15 s`.
- `EffectInteraction.respond(...)` now sets `stage.script.duration` from its generated particle end times (previously left at `0`, causing gesture responses to be skipped when checked against `duration`).

## [0.6.0] - 2026-12-24

### Added

- Authoring to the finish of the catalogue ([ADR-0042](docs/decisions/ADR-0042-screen-presence-and-comparison-in-authoring.md)): a
  blocking `screen_presence` score, strips of the whole show beside a polished catalogue recipe in `evaluate_recipe`,
  `HaloFXRender render --strip`, and a craft guide in the `halo-emoji-author` skill. Three drafts made with it: 🌋, ⚽ and 🌙.
- A development web player (`packages/web/player`, the web renderer plan): the Swift engine in WebAssembly, drawn with
  WebGPU. It plays the 34 catalogue recipes and loaded ones, with sound once turned on. No web capability changes status.
- Reduce Motion (a still, no flashes or shakes) and a detail level in that player, decided by the engine's own
  preference rules.
- An image comparison of the web player with iOS (`packages/web/player/compare`), run locally on a Mac, and a workflow that builds the web engine.

### Changed

- All 34 catalogue recipes are directed again: staging, camera, acting, light, timing, sound and haptics. Emoji stay inside
  the frame, flashes stay at or under 0.2, and every haptic hit sits on its sound. Reviewed in rendered frames by the
  author tooling only: no human blind review and no device measurement yet.
- The renderer's look, on iOS and the web alike ([ADR-0041](docs/decisions/ADR-0041-cinematic-look-of-the-shared-renderer.md)):
  a five-level bloom chain, soft emoji auras, lit smoke, motion-streaked sparks, softer light cones, and rays drawn as
  triangles.
- A recipe's backdrop also dims a light page, so fireworks and other light effects can be seen in light mode.
- The bundled catalogue reads and validates each recipe the first time it is played, not all 34 on first use.
- What a frame draws (lights, camera shake, emoji quads, cast shadows, screen passes, bloom, generated textures, masks,
  depth, liquids, the still picture) moved
  into `HaloFXDraw`, shared by the Metal compositor and the web. The move itself left iOS keyframes byte-identical.

### Fixed

- The web player and the render tool obey `timeline.remap` (slow motion, freeze, reverse), as the iOS player did.
- The runtime refuses what the reference validator refuses (`EffectRecipeV5+Rules.swift`). Recipes with unknown shapes,
  sounds, beats or events, incomplete strokes and morphs, or haptics over the comfort budget used to play with parts
  missing; now the fallback plays. Content past the 5 s cap (S12), undeclared capabilities (S13) and mistakes in unplayed
  templates are still only reported while authoring. `scene-rules.json` holds both validators to the same rules and paths.
- The reference validator refuses a `ref` to a named shape that is not a ring, which has no curve to share (S3), and a time
  remap with fixed cues, motifs or haptic beats (S10), as the runtime already did.
- Lettering and text symbols (`A`, `★`, `❤` without VS16) are refused in every `glyphs` list, including `visual.glyphs`
  (S18). iOS used to draw them from `visual.glyphs` and silently drop them from a layer's own `glyphs`.

### Removed

- The Metal soft-fill backend ([ADR-0039](docs/decisions/ADR-0039-remove-metal-soft-fill.md), superseding ADR-0028): a show
  draws on the Metal compositor or on Canvas. No shipped show used soft fill; the runtime GPU-budget fallback stays.
  `render.metal.softfill` is deprecated (registry 27). Also gone: `HaloFXProfiler.metalTiming` and the static device-timing
  record.
- Schema 1–4 support and `HaloFXArchive`: the runtime reads Schema 5 only. With them go the Schema 3 plan vectors
  (`plan_vectors_v1.json`, `plan_samples_v1.json`); `plan_vectors_halo_emoji_v1.json` covers the shipped catalogue.

## [0.5.0] - 2026-12-21

### Added — release acceptance

- The device harness reviews everything a person must judge: looks, animation, sound, touch and emotion of each recipe, the six
  interactions without names, the P2 and P3 scenes, and proposals side by side. Earlier answers are kept.
- [Release acceptance](docs/quality/HALO_EMOJI_RELEASE_ACCEPTANCE.md). ADR-0033 to ADR-0038 are accepted.

### Fixed

- `validate_recipe` warns when a recipe asks for more touches than a show plays (28, or 8 with `curves`). The rest were dropped
  without a word. No shipped recipe or draft reaches either limit.

### Added — the last open items of the expressive roadmap (ADR-0033)

- `explore_capabilities` suggests partners that are valid and that no recipe has tried (`untried`), and `combine` returns one valid
  recipe that uses two capabilities.
- `evaluate_recipe` lowers the score of the part a value was meant for when the engine will not play it. Recipes that lose nothing
  score as before.
- Evidence for touch and gestures: `-acceptance touches` in the device harness, `spec/conformance/expressive/felt.json`, and drawn
  answers to a tap, a long press and a drag. The catalog now verifies 315 capabilities instead of 300; the styles `light`, `medium`
  and `rigid` stay insufficiently tested.
- The colours of passes are pinned in `spec/conformance/golden_pass_colors_v1.json`. No recorded V1 hash, recipe or frame changed.

### Added — jointed bodies (P3, registry 25, ADR-0038)

- `visual.chains[]`: strings, ropes, ribbons, metal chains and tails that hang, swing, trail, wag, lie on colliders and blow in
  the wind (`visual.chains`). One can carry a character, be pushed by an event, or be let go.
- iOS only. No shipped recipe uses it, and all 34 draw the same frames on iPhone 16.

### Added — scenes that cut, collide, flow and change (P2, registry 24, ADR-0037)

- `visual.liquids[]`: a body of water with waves, drops that join and part, and refraction (`visual.liquid`).
- `visual.colliders[]`: circles, capsules and slopes that stop particles and liquid, and may move with a character (`visual.colliders`).
- `visual.masks[]`: circles, rings, edges and paths that cut characters, layers, shapes, FX and liquid (`visual.masks`).
- `interaction.fx.assemble`: pieces come together as a character, or turn `from` one into another.
- `stage.camera.depth` and `characters[].depth`: near things move more (`stage.camera-depth`). `lights[].casts` throws shadows
  (`visual.light-shadows`).
- `audio…events[].curves` and `at`, and `audio.duck` (`audio.motion`, `audio.ducking`); `haptics…events[].curves` (`haptics.curves`).
- iOS only. No shipped recipe uses any of it, and all 34 draw the same frames on iPhone 16.

### Added — filled growth (P2, registry 23, ADR-0036)

- `visual.shapes[]` `bloom` and `unfold`: filled, shaded petals, leaves, feathers, fan panels and ice arms that open and close
  (`module.shapes.bloom`, `module.shapes.unfold`). Wings can beat and stay on a moving character.
- iOS only. No shipped recipe uses it.

### Added — scenes that attach, repeat and react (P1.2–P1.7, registry 22, ADR-0035)

- `visual.passes[].at` and `visual.shapes[].at/from/to` take a character or an event (`visual.sceneAnchors`).
- `attractors[].capture` swallows particles, with the trigger `onCapture` (`visual.capture`).
- Sub-emitters up to three generations deep, with curves, glyphs and force fields (`visual.generations`). Rule S22 refuses a
  family of more than 500 live particles.
- Templates of whole scenes, `instances[].repeat`, and times counted in beats of `timeline.tempo` (`recipe.scenes`,
  `recipe.repeat`, `timeline.tempo`).
- `emits` on keyframes, FX, bounces, attractors and passes (`timeline.events`). Loops are refused (S20).
- Actions `absorb`, `merge`, `split`, `shield`, `carry` and `throw`.
- iOS only. No shipped recipe uses any of it, and all 34 keep their plan vectors.

### Added — layers attached to characters and events (P1.1, registry 21, ADR-0034)

- `visual.layers[].emitter.at` takes a character or an event; `emitter.follow: true` carries the particles along. `motion.to` of
  `spring`, `homing` and `bezier` tracks a moving character. Capability `visual.layerAnchors`, iOS.
- No shipped recipe uses it, and all 34 draw the same frames as before.

### Added — expressive capability catalog (ADR-0033)

- `spec/capabilities/catalog.json`: every capability with parameters, ranges, contracts, caveats, an example and a status
  computed from executed evidence. Generated by `npm run catalog`; curated parts in `spec/capabilities/taxonomy.json`.
- Conformance probes for every Schema 5 field and capability (`ExpressiveConformanceTests`, `ExpressivePixelTests`,
  `spec/conformance/expressive`), and check 15 in `npm run check`.
- MCP: `explore_capabilities` (14 tools). `validate_recipe` warns about values the runtime will not play.
- Audit, completeness matrix and roadmap in `docs/audit/EXPRESSIVE_CAPABILITY_*.md`. No runtime behaviour changes.

### Fixed — touches after a swell (iPhone 16 acceptance)

- A haptic swell no longer silences every later touch of its effect. 11 library recipes regain touches, including the main impact of
  `bomb_explosion`, `meteor_impact` and `rocket_launch`. Evidence: `docs/quality/HALO_EMOJI_DEVICE_ACCEPTANCE.md`.

### Fixed — sound that started late (iPhone 16 acceptance)

- Shows give the sound hardware 120 ms of notice instead of 50 (`ExperienceSession.lead`). Sound used to leave the engine 20–50 ms
  late, differently each time; now all 34 recipes are on schedule (measured digitally, before the speaker). Shows begin 70 ms later.

### Fixed — frame cost and ring specks (iPhone 16 acceptance)

- Slanted beams, rays and shards no longer shade the whole box around them, smoke has its own shader, and an emoji's aura is not
  computed where it cannot show. `victory_burst` needs 7.3 ms instead of 15.9 ms per frame on iPhone 16; recipes over 8 ms went from
  11 to 8 in one sweep each (`EffectMetalCompositor.swift`). Plans and pictures are unchanged except for the next point.
- Rings no longer show a column of bright or dark specks where their ends meet (`mind_blown`, `firework_burst`, `energy_shield`).

### Fixed — every Schema 5 parameter plays (audit P0, ADR-0033)

- Haptics: kinds, styles, `every`, `count`, intensity ranges, `timingJitter` and `optional` play as they do in Schemas 3 and 4.
  **29 library recipes feel different**; their plan vectors are pinned again.
- Time: `characters[].start`, keyframe `t`, carried layers and camera curves follow beats, acts and events. Every ease works in
  every curve.
- Layers inside `fields`, `environment` and `interaction` keep their `curves`, `stretch`, `glyphs` and sub-emitters.
- `audio.gain`, `audio.motifs`, `haptics.gain`, `variation.pitch/timing/gain` and `quality.minimumTier` (with `requires.fallback`) work.
- Drawing: light `rim`, colours of `fx.impact.sparks`, `bolt` layers and `combustion` flames appear; flat rings no longer end in a
  square and tilted rings no longer show beads.
- `interaction.relation.repel` moves every listed actor. A Schema 5 effect registered under another id still plays.
- The schema states the units of radii, strengths and reach. `tornado_chaos` and two drafts had vortices under a point wide.
- The validator refuses an action without the cast it needs (S19), a second motion on a carried layer (S5) and default jitter
  above the bounds (S8).

### Added — AI authoring: creative direction, diversity and evaluated drafts (ADR-0032)

- Recipe fingerprints (`tools/spec-check/src/fingerprint.mjs`): eight performance facets, plus a rendered energy
  signature and archetype detectors for the retired looks. Composition similarity ≥ 0.80 is a duplicate and ≥ 0.70 is
  similar, calibrated on the library and the pre-audit catalogue.
- Quality evaluation (`tools/spec-check/src/creative-quality.mjs`): blocking technical gates T1–T11 and seven
  creative dimensions scored from plan and render evidence. Each finding names its recipe paths and a refinement
  strategy. Blind recognisability stays a human check.
- MCP server: 13 tools. New: `get_recipe_schema`, `get_reference_recipe`, `patch_recipe` (RFC 6902),
  `fingerprint_recipe`, `evaluate_recipe` and `compare_recipes`. MCP 2025-11-25 error semantics and
  `structuredContent`. Render-host freshness check; `HaloFXRender inspect` reports flashes and shakes.
- `publish_recipe` writes evaluated AI output to `recipes/drafts` (recipe plus generation report). `npm run check`
  validates drafts, their reports and their diversity.
- `halo-emoji-author` Skill rewritten as a creative-director pipeline, with creative-direction and refinement
  references.
- 26 AI recipes from the end-to-end prompt suite (`tools/mcp-server/test/e2e-prompts.test.mjs`): 22 drafts, and four
  promoted to the library.
- Four new catalogue effects, promoted from those drafts with human approval: `surprise_party` 🎊, `wilting_rose` 🥀,
  `hat_trick` 🪄 and `disco_dancer` 🕺. `EffectLibrary.haloEmoji` now has 34 effects. The recipes keep
  `meta.origin: "ai"`.
- Schema errors are summarised: a type-discriminated `oneOf` reports only the chosen branch, and messages name the
  extra property or the allowed values.

### Fixed

- `publish_recipe` no longer defaults to `recipes/library`, where a published recipe failed `npm run check`.
- The MCP render host no longer silently uses a stale or debug `HaloFXRender` build when a fresh release build exists.

## [0.4.0] - 2026-12-18

### Added — per-send seed variation (registry revision 20, ADR-0031)

- One send = one seed = one performance. `HaloFXEngine.newSend` (iOS) and `newSend(effect, entropy)` (`@halo-fx/core`)
  draw a fresh seed for each message. `HaloEmojiMessageEffect` and `readMessageEffect` / `writeMessageEffect` define the
  `data` of Halo's `express.effect` envelope (version 1): a 32-bit `seed` and the new `variation` version, which older
  clients ignore. A message with no usable seed derives one from its Matrix event id (FNV-1a 64, as Halo does). Messages
  with no `variation` play as version 1.
- Variation version 2 adds a bounded per-send performance on its own stream: drift heading, spin direction and rate,
  flutter tempo, fine-particle count, and each character's rock, size and (lone characters only) mirror. Identity is
  untouched: emoji, paths, events, and sound and haptic timing. Recipes control it with Schema 5 `variation.performance`
  and `invariant: ["performance"]`; capability `variation.performance`.
- `HaloFXEngine.play(_ message:)`, `PlayOptions.variation`, `EffectPlayer(variation:)` and `HaloFXRender --variation <n>`
  replay or rebuild a message exactly. Version 1 plans and every committed vector are unchanged.
- `EffectLibrary.haloEmojiWithArchive` (`HaloFXArchive`): the Schema 5 catalogue first, then every archived effect, for
  apps that play every message ever sent.
- `applyPerformance` (`@halo-fx/core`) applies the performance to a plan exactly as iOS does, ready for the Web planner.
- `spec/conformance/send_seed_v1.json` (including plan-level vectors), checked by `PerSendSeedTests` (iOS) and `messageEffect.test.ts` (Web).

## [0.3.0] - 2026-12-18

### Added — freed shapes and emoji look controls (registry revision 19)

- The Metal compositor now draws every particle kind except clip-art emblems and lettering glyphs: rays, beams, arcs and
  ribbons as gradient polygons (shape kind 9, `EffectSoftShape+Light.swift`), orbs, butterflies, balloons, notes,
  tilted rings and defocus flakes as figure outlines (`EffectSoftShape+Figures.swift`), and emoji glyph particles as
  lit textured quads (`GlyphSprite`, `EffectMetalCompositor.swift`). Canvas draws the same geometry, so a show using
  them stays on the compositor (`EffectBackend.isComposited`).
- Eight capabilities, Schema 5 fields, validator rules and runtime support (`EmojiLook.swift`, `EffectRecipeV5.swift`,
  `EffectRenderer+EmojiLook.swift`, the compositor sprite shader):
  - `emoji.look`: keyframe `skewX`/`skewY`, `tint` + `tintAmount`, `glow` + `glowColor`, `blur`, `wave`, `melt`;
  - `emoji.wobble`: a keyed jelly impulse that keeps the glyph's area;
  - `emoji.glyph-blend`: `swap: "blend"` dissolves an emoji change across its segment;
  - `emoji.smooth-path`: `path: "smooth"`, a Catmull-Rom curve through the keyed positions;
  - `emoji.ghost`: afterimages; `emoji.shadow`: a contact shadow;
  - `emoji.extended-ease`: `elastic`, `bounce`, `anticipate`, `outExpo`, `inOutBack`;
  - `emoji.particle-glyphs`: a `glyph` layer's own `glyphs`, each particle picking one, seeded.
  A key that sets only the look or a wobble leaves the character's motion unchanged. Web marks all eight `planned`.
  Where `wave` and `melt` are keyed together, Canvas draws only the melt; the compositor draws both.

### Changed — Halo Emoji WOW pass

- All 30 recipes use the freed shapes and look controls (revision +1 over the last commit, `recipeVersion` synced),
  including firework_burst and firecracker_burst; firecracker's pinned structure is kept. Every recipe still plays on
  the compositor and passes the visual gates, the 5 s cap, the flash and haptic limits and the 32 KB wire limit. The
  plan vectors and frame-metrics evidence are regenerated. **Planned:** re-measure the iPhone 16 sweep.

### Changed — Halo Emoji catalogue identity pass

- 28 of the 30 recipes in `recipes/library/` are rewritten (`meta.revision` and `spec/catalogue/v1.json` `recipeVersion` +1) so that each one tells its own short story with its own
  motion, palette, acoustic space and sound set. firework_burst and firecracker_burst are unchanged. The audit,
  comparison matrix and creative direction for each recipe are in `docs/audit/HALO_EMOJI_RECIPE_IDENTITY_AUDIT.md`.
  The plan vectors and frame-metrics evidence are regenerated. The iPhone 16 device sweep predates this change.

### Added — cinematic architecture (registry revision 18)

- `EffectMetalCompositor`: the whole frame on the GPU, with HDR bloom, dynamic lights and a 2D camera. `EffectBackend`
  chooses it only when it has a shape for every particle; otherwise the show plays on Canvas, which draws the same
  features (ADR-0028, amendment). Optimized with a 64×64 tileable noise texture for 3D fBM, batched distortion passes
  (up to 8-in-1), chunked open polylines, a split elemental fragment pipeline, quarter-res 3-pass Kawase bloom, and a 2×
  base HDR scale cap. Measured on physical iPhone 16 (`iPhone17,3`, audio + haptics on): 30/30 Halo Emoji catalogue
  effects on `compositor`, 30/30 at `l0`, 0 hitches, 29/30 ≤ 8.0 ms p95 (`fire_and_ice_fight` 9.54 ms), memory
  86.1–133.6 MB; 3/3 2× concurrent heavy pairs 0 hitches at `l0`; 5-minute thermal endurance (93 shows, 302.5 s) 0
  hitches, thermal nominal, 97.9–108.2 MB flat (`docs/performance/evidence/release_sweep.json`).
- Schema 5: `visual.lights`, `visual.forceFields`, layer `forceField`, `curves`, `stretch` and `subEmitters`,
  `stage.camera`, `templates` and `instances`. Force field `strength` scales the field at each moment, and an anchored
  field follows its character.
- Validation rule S21 (templates) and S1–S20 over template contents, washes, lights, force fields, sub-emitters and the
  camera, in `tools/spec-check` and the iOS reader. The iOS reader refuses a recipe with any visual entry it cannot read.
- `tools/spec-check/bin/record-frame-metrics.mjs` records the visual evidence with the player's backend; `npm run check`
  refuses evidence older than its recipe.

### Fixed

- The iOS schema validator accepted anything behind a nested `$ref` (such as the `curl` of `visual.fields`).
- 14 release recipes used `timeline.curves` without declaring it.

### Changed — AI authoring: Claude Code, a Skill and MCP replace the planned AI service

- ADR-0029: no AI service, model API integration or AI Studio frontend. Claude Code is the author, the
  `halo-emoji-author` Skill the knowledge, a local Halo FX MCP server the execution and inspection interface, the engine
  the renderer, `recipes/library/` the output. Supersedes ADR-0017 and the service parts of ADR-0008 and ADR-0011.
- New (specified, not implemented): `docs/ai/AUTHORING_MIGRATION_PLAN.md`, `docs/ai/MCP_SERVER.md` (nine tools on
  the real validator and renderer), `docs/ai/AUTHORING_SKILL.md` (content and the ten-criterion quality standard),
  `docs/ai/SKY_LANTERNS_BENCHMARK.md` (native vs recipe; source analysis proposes attached companion particles and
  stage-relative units).
- `docs/ai/AI_ARCHITECTURE.md` rewritten; the service documents are marked superseded and kept as records; roadmap M4,
  Studio (M5), security, system and module architecture, testing and release docs updated. `services/ai-authoring/`
  is withdrawn (README only).

### Added — effect quality

- `docs/quality/EFFECT_QUALITY_PROCESS.md` (proposed): brief, build with a review loop, automated frame gates, blind
  human review, device run, and an enforced acceptance record. Records the 30 release effects' visual faults.
- Automated visual gates Q1 (stage use), Q2 (dead air) and Q4 (clip-art hero) from rendered frames
  (`EffectFrameMetricsTests`, `tools/spec-check/src/visual-gates.mjs`), calibrated on the audit's exceptional effects;
  `npm run check` §12 reports them (5 of 30 release effects pass).
- Blind review kit: `EffectReviewVideoTests` (60 FPS videos under anonymous codes) and `tools/spec-check/bin/review.mjs`
  (score sheets and the acceptance rule).
- ADR-0027 amendment: the 30 v1.0 effects are redesigned under their ids until accepted. `docs/catalogue/V1_REDESIGN_BRIEFS.md`.
- `pass.bloom` (registry revision 8): the light layer spreads into a halo, drawn by the renderer at every tier.
- Lit emblems (C1): emblems are drawn with a shadow, a cast glow, a volume gradient, edge occlusion, a rim light and a
  specular highlight. Renderer only: plans are unchanged; the 15 recipes that use emblems look different.
- Tapered strokes (C3, part): trim-path strokes and bolts taper along their length instead of keeping one width.
- Textured smoke (C4, smoke): smoke puffs are drawn from seeded noise sprites (ragged edge, inner structure, lit top) by
  both renderers instead of soft discs. Renderer only: plans are unchanged.
- Sprite fire (C4, fire): combustion flames are drawn from a seeded loop of turbulent flame sprites instead of nested
  vector tongues. Renderer only: plans are unchanged.
- Depth (C6, registry revision 9): `modifiers.depth` gives each particle a depth from its own seeded stream; near
  particles are larger, faster and brighter, far ones smaller, slower and dimmer, drawn far to near. Every existing plan
  is unchanged. Example: `recipes/examples/snow-in-depth.v4.json`.
- Colour grade (C7, registry revision 10): `pass.grade` keeps each pixel's luminance and moves its hue toward the tint by
  `strength`, so a scene can drain to grey or turn cold over time. Pass summaries in the registry now come from the
  capability table instead of a generic line.
- M3 plan vectors: `spec/conformance/plan_vectors_v1.json` (quantised canonical plans, SHA-256; pass on macOS and Linux).
- Halo Emoji plan vectors: `spec/conformance/plan_vectors_halo_emoji_v1.json` gates the 30 shipped Schema 5 recipes
  (`EffectLibrary.haloEmoji`) in the same canonical form and configurations as `plan_vectors_v1.json`, which is unchanged
  (`HaloEmojiPlanVectorTests`; record with `HALO_WRITE_HALO_EMOJI_PLAN_VECTORS=1`).

### Added — M3 started: `@halo-fx/core`

- `packages/web/core`: SplitMix and the Experience Core from Halo's web effects, tested against the committed iOS
  vectors (`spec/conformance/experience_core_v1.json`) on Node's test runner, with no added dependencies. Halo's
  id-guessed `profileFamily` is not carried over (audit D6).
- Web tests in CI (`npm run test:web`, audit D8 for the core); `npm run check` §11 keeps the Web core free of DOM,
  Web Audio, WebGPU and Node APIs (`tools/spec-check/src/web-core.mjs`, tested).

## [0.2.1] - 2026-12-16

### Fixed

- `HaloFXVisual` declares `Shaders` as a resource, so the Metal library bundle exists on Swift 6.3 toolchains (Xcode 26.6). No behaviour change.

## [0.2.0] - 2026-12-10

### Added — Milestone 2

- Schema 4 on iOS: `EffectRecipeReader` reads schema 1–4 recipes (size, JSON, version, structure, `requires`, semantics)
  and refuses a recipe whole with every reason and its `requires.fallback`. Schemas 1–3 migrate through
  `EffectRecipeMigration.migrate`; schema 4 lowers to the compiler through `lower` (`#RRGGBB` colours, named variants,
  the `touch` emitter, `timing.start` resolved against the timeline). `RecipeSchemaValidator` checks the embedded copy of
  `spec/recipe/v4/recipe.schema.json` (`packages/ios/Sources/HaloFXCore/`).
- Migration goldens: all 83 bundled recipes compile to identical plans before and after migration (seeds 0, 1, 42, 2^63;
  3 intensities; 3 stage sizes), on macOS, Linux and the iOS Simulator. The migrated recipes are pinned in
  `spec/conformance/migration_v4.json`; `npm run check` validates them with the reference validator (§9) and checks the
  embedded schema is unchanged.
- Public API: `HaloFXEngine` (`play`, `playRecipe`, `register`, `preview`, `stop`, `validate`), `HaloFXSurface`,
  `HaloFXSurfaceView`, `EffectHandle`, `PlayOptions`, `PreviewOptions`, `RecipeProblems`, `ValidationReport`
  (`packages/ios/Sources/HaloFXUI/HaloFXEngine.swift`).
- D3: named shape variants for orbs, winged shapes and pixels (`HaloFXCore/EffectShapeVariants.swift`); Capability
  Registry revision 4.
- `HaloFXVersion.current` (0.2.0, for `requires.runtime`) and `EffectCapabilities.registryRevision`, checked against
  the generated registry.

### Added — release sweep on device

- Device harness `-release-sweep` and `HaloFXProfiler.drawsOnMetal` / `duration` (`@_spi(Profiling)`). iPhone 16: all 30
  release effects through the player stay at L0 at about 60 FPS, highest p95 5.95 ms
  (`docs/performance/evidence/release_sweep.json`).

### Fixed — Metal soft layers were never drawn by the player (ADR-0028 correction)

- The Metal surface, a platform view, sat inside `EffectPassLayer`'s SwiftUI shader modifiers, where SwiftUI never lays
  it out: it stayed at size zero and drew nothing. The modifiers now apply only to scripts with colour or distortion
  passes, and those shows draw on Canvas (5 release effects); the other 10 covered release effects now draw on Metal.
  A surface that is never laid out declines to Canvas after `EffectMetalHealth.stallLimit` frames.
- Quality governor telemetry: `framesRecorded`, `peakP95`. Device harness: `-governor-effect`, `-governor-canvas`.

### Changed — one owner for sound and touch

- `ExperienceOutputs` (HaloFXRuntime) holds the Audio and Haptics engines behind one lifecycle (prepare, play, pause,
  resume, update, respond, finish), through the `ExperienceSoundOutput` and `ExperienceTouchOutput` protocols. Engines are
  injected (`ExperienceSession(engines:)`), so the orchestration is tested with fakes on any platform. `ExperienceSession` and `EffectCuePlayer` no longer have platform conditionals for
  them; behaviour is unchanged, except that `EffectCuePlayer.play` now plays nothing when its task is cancelled during
  preparation.

### Changed — core files split by concern

- `EffectTextFormation` is three files: the formation builder, `+Sampler` (glyph sampling) and `+Profiles` (the
  per-effect element table). Its header no longer claims the core rasterises with CoreText: rasterising is the injected
  `GlyphRasterizer`'s (ADR-0015).
- `EffectScript.Particle` (with its closed-form motion) and `EffectScript.TextParticle` moved to `EffectScript+Particle`
  and `EffectScript+TextParticle`. All moves are verbatim; registry evidence paths follow (revision 7).

### Changed — audio synthesis is portable

- The synthesiser moved verbatim from `EffectAudioEngine` (iOS only) to `HaloFXAudio/EffectSynth.swift`, which uses no
  audio framework: the sound tests (52 voices, every effect's mix, envelopes) run on macOS, the iOS simulator and
  Linux: `HaloFXAudio` is a portable target (its playback engine compiles on iOS only) and the tests live in
  `HaloFXCoreTests/EffectSynthTests.swift`. Two expressions are split for Linux's type checker; the samples are
  bit-identical (hashed over every voice and every effect's mix).
  `EffectAudioEngine` keeps playback and session policy. Registry evidence paths follow; no capability changed.

### Added — quality governor (ADR-0020, iOS and macOS)

- `EffectQualityGovernor`: the ADR-0020 ladder (120 when opted in → 60 → L1 30 FPS, optional passes off, Metal ×0.75 →
  L2 thinning ×0.7 → L3 Metal ×0.5, thinning ×0.5), 2 s sustained-overload steps, `serious` thermal to L2 at once, 10 s
  recovery at show start only, relapse doubling to 60 s. A pure state machine with unit tests.
- `HaloFXQualityGovernor` (the engine's, spanning shows; `HaloFXQualityGovernor.shared` for players without an engine) and
  `EffectFrameMeter`; `EffectPlayer` feeds it and draws with its settings. `HaloFXConfiguration.highFrameRate` opts in to
  120 FPS (off: at most 60).
- Render-time thinning (`EffectScript.keeps`, the Low Power hash) in the Canvas renderer and the Metal frame plan; the
  Metal surface's `renderScale`. At full quality the picture is unchanged (`RenderDigestTests`).
- Not built, by decision (ADR-0020 amendment): Canvas resolution and L2's simpler simulation. Thresholds are not yet
  tuned on devices.

### Changed — engine debt (2026-12-10)

- `EffectRenderer` (1,535 lines, one 455-line function) is split by layer into `EffectRenderer.swift` (frame and layer
  dispatch), `+Paper` (confetti, balloons, snowflakes), `+Figures` (express shapes), `+Light` (rays, aurora, beams, arcs,
  lightning) and `+Text` (element-formed text). Output is pixel-identical: every effect, Dark and Light, matches the
  digests recorded before the split (`RenderDigestTests`).
- D6: an effect's variation family is declared, never guessed from its id. Release recipes each name theirs; archived
  effects keep their old guesses in a frozen table (`EffectArchive.families`); a recipe registered at run time that names
  none varies as `standard`. Golden plans unchanged.
- Shape variants are typed enums (`EffectShapeVariants.Confetti`, `.Orb`, `.Butterfly`, `.Pixel`, `.Flake`); the renderer
  switches on them instead of bare `trail` numbers. The registry (revision 5) names the 10 confetti variants and 3 snowflake
  crystals it drew without names (`shape.confetti.clover` … `hibiscus`, `shape.flake.dendrite`, `stellarPlate`, `fern`).

### Added — Milestone 6 (iOS and macOS)

- **Metal soft-fill on by default** ([ADR-0028](docs/decisions/ADR-0028-metal-soft-fill-on-by-default.md)):
  `HaloFXConfiguration.renderer` `.automatic` (the default) and `.metal` use the Metal layer wherever Metal exists and
  covers the show, on iOS and macOS.
- Clean fallback: `EffectMetalHealth` hands the rest of a show to Canvas after repeated GPU errors or a stall, and under
  `.automatic` after 20 frames in a row over the 8 ms GPU budget; never half a frame on each backend
  (`HaloFXVisual/EffectMetalSurface.swift`).
- The Metal surface on macOS (AppKit), sharing `EffectMetalPresenter` with iOS.
- `HaloFXProfiler` (`@_spi(Profiling)`), `EffectMetalTimingTests`, the device harness app (`tools/device-harness`) and
  `tools/spec-check/bin/metal-gate.mjs` (a record, not a selection gate). Runs recorded: Apple M2 Mac, gate failed (9 of 20 effects);
  iPhone 16 (family 9), gate failed (12 of 20; `tornado_chaos` needs 14.6 ms of GPU time).
- `HaloFXMetalFallbackProbe` (`@_spi(Profiling)`) and the harness's `-probe-only` mode: on an iPhone 16 under the default,
  `tornado_chaos` and `waterfall` fall back to Canvas mid-show and three heavy effects keep Metal
  (`docs/performance/evidence/metal_fallback.json`).

### Changed — R1

- The release/archive split: `HaloFXLibrary` is the 30 v1.0 recipes in catalogue order (`EffectLibrary.standard`,
  `EffectRegistry`). The 128 hand-written choreographies and the 53 archived recipes moved to the new `HaloFXArchive`
  module and product (`EffectLibrary.complete`, `EffectLibrary.archive`; `Resources/ArchivedRecipes.json`), which the
  `HaloFX` product does not include. Every golden plan is unchanged; release effects play identically from either
  library. **Breaking** for apps that play archived ids: add `HaloFXArchive` and pass `EffectLibrary.complete`.
- `tools/catalogue/author_v1.py` writes the whole release file; `npm run check` checks the split (§6b) and that
  `HaloFXArchive` stays portable.

### Added — R1

- Plan-feature evidence for the 30 release effects and the 8 showcase recipes (`docs/audit/effects/evidence/r1_features.json`,
  pinned by `R1EvidenceTests`) and rendered-similarity evidence (`r1_similarity.json`, `R1CensusEvidenceTests`); findings
  in the audit §6.1.

### Fixed — Milestone 2

- Schema 4: a pass's `substitute` was `{ "type": "object" }`, which no runtime could act on; it is now `"rings"`, the one
  substitute every runtime draws (`spec/recipe/v4/recipe.schema.json`).
- `heartbreak` declared `variation.warmth: -0.08`; warmth is a magnitude and the runtime clamped it to 0, so the key is
  removed (plans unchanged) here and in `tools/catalogue/author_v1.py`.

### Known — Milestone 2

- The reference validator finds 35 authoring defects in shipped legacy recipes that the schema 3 checks never ran: 20
  beats sharing a label with an act (S4; three of them, `red_envelope_rain`, `laugh_explosion`, `gratitude_burst`, at a
  different time, where iOS takes the beat) and 15 recipes whose content runs past 5 s (S12). Fixing them changes
  release plans, so it needs new ids (AGENTS.md rule 11). They are pinned in `RecipeMigrationTests.knownFindings`.

### Changed — Milestone 1

- D2: the registry is an instance `EffectLibrary` (`packages/ios/Sources/HaloFXCore/EffectLibrary.swift`): presets as
  `EffectLibrary.standard`, `register(_:as:)` refuses a recipe with problems or a taken id whole. `EffectScript(effect:…,
  in:)`, text-formation and variation profiles take the library; overloads without it use `.standard`. `EffectRegistry`
  remains as a façade over `.standard`. Golden plans unchanged (137 tests on the iOS Simulator).
- D5: `HaloFXConfiguration.renderer` (`.automatic`, `.canvas`, `.metal`) replaces the `-HaloEffectsMetal` launch argument;
  `EffectPlayer` takes a `library` and a `configuration`. `.automatic` drew with Canvas until M6 (now Metal by default, ADR-0028).
- The Swift package is split into `HaloFXCore`, `HaloFXLibrary`, `HaloFXVisual`, `HaloFXAudio`, `HaloFXHaptics`,
  `HaloFXRuntime` and `HaloFXUI`. The `HaloFX` product re-exports what an app needs (`import HaloFX` is unchanged), and
  the `HaloFXCore` product carries the plan and the presets. Modules share internals with `package` access.
- HaloFXCore and HaloFXLibrary import no platform framework (ADR-0015). They build and their tests pass on Linux
  (`swift:6.2-noble`, new `core-linux` workflow, where the manifest declares only them), and `npm run check` enforces
  their imports.
- New test targets: `HaloFXCoreTests` (portable golden plans, determinism, shipped recipes) and `HaloFXTestSupport`
  (`PlanHash`, golden configurations).
- Golden plans are unchanged. All 140 tests (137 iOS + 3 portable) pass on the iOS Simulator, and the portable suite
  passes on macOS.
- On Linux, 115 of 183 effects hash differently because glibc's libm differs in the last bits. The golden comparison is
  skipped there, and the finding is recorded in the ADR-0015 amendment.
- `swift test` on macOS builds again: the audio-shaping test is iOS-only, like its engine, and `EffectFrameGate` is
  outside the UIKit guard.
- The Capability Registry is generated (ADR-0005) and is now at revision 3, with the same 195 capabilities. Three
  sources feed it:
  - the iOS side, from the runtime's export (`packages/ios/Sources/HaloFXCore/EffectCapabilities.swift`), which reads
    the recipe vocabulary, drawable layers, soft-fill and Low Power sets, the cue, pass, emblem and tier enums, and the
    limits;
  - the Web column, from the curated `spec/capabilities/platforms/web.json` until M3;
  - two specification-only limits, from `spec/capabilities/spec-limits.json`.
- `CapabilityRegistryTests` fails when the committed file differs or when the runtime accepts a name it does not
  export. It passes on Linux, macOS and the iOS Simulator.
- Revision 3 matches the curated revision 2 except in four places: source paths, the status text, the Metal renderer
  summary (`HaloFXConfiguration` replaced the launch argument), and the order of `pass.sky` and `pass.ring`.
- `tools/spec-check/registry-bootstrap.py` is deleted.
- To feed the export, values that were inline are now named, with identical numbers and golden plans unchanged:
  `EffectScript.thinnedInLowPower`, `EffectTier.budgetScale`, `EffectLimits.designWidth`, `EffectRecipe.pitchRange`,
  and the interaction response limits.

## [0.1.0] - 2026-12-09

The first tag: the Swift package `HaloFX` that Halo pins (migration step 8). The library holds every effect extracted
from Halo plus the 30 recipes of the v1.0 catalogue; the release split into `HaloFXLibrary` and the other products
(R1, M1 item 2) has not happened yet, so the API is the extracted engine plus `EffectCuePlayer`. Before 1.0 a minor
version may break it. No web packages yet, so no `web-v0.1.0`.

### Added — Milestone 1

- `EffectCuePlayer` and `EffectCue` (`packages/ios/Sources/HaloFX/Engine/EffectCuePlayer.swift`): public, plays a timed
  list of the engine's voices, named as in recipes, through its audio and haptics without a show. Halo's Lucky Wheel
  used the internal engines directly while the engine lived in its module; this is the public surface it needs now.
- Halo consumes `HaloFX` by local path (migration step 7), on Halo branch `feat/halo-fx-link`; its picker offers the
  v1.0 catalogue only, and every earlier effect still plays when received. Run on an iPhone 16.

- Fixed (v1.0 catalogue on iOS): the seven emblem springs were authored as physical stiffness and damping but the engine
  reads `stiffness` as angular frequency and `damping` as decay rate, so they rang at up to 70 rad/s; `author_v1.py`
  now converts (√(k − c²/4), c/2), giving the same motion the numbers describe. `plot_twist` borrowed its text profile
  from `mind_blown`, which is now a recipe; it names `boom`, which has the same profile (its plan is unchanged). The
  renderer layer-safety test lists `emblem`, which the renderer draws on the light and front layers.

- Halo FX v1.0 catalogue: the 30 communication effects of `spec/catalogue/v1.json` as schema 3 recipes, authored in
  `tools/catalogue/author_v1.py`, with audio and haptic tracks, interaction, variation profiles and Reduce Motion posters.
  `mind_blown`, `rocket_launch`, `tidal_wave` and `energy_shield` are redefined once (ADR-0027); the two native ones
  keep their registry slots and play their recipes.
- Emblem capability `shape.emblem` (16 variants): portable vector symbols generated from `tools/emblems`, with pop-in,
  `entrance: none`, beat pulses, sway, tumble and foil glint; registry, schema 4 `entrance`, semantic rules and a gate
  that the registry, geometry and recipes agree.
- Tests: `V1CatalogueTests` (portable), `EffectEmblemTests`; CI renders category contact sheets and an emblem gallery
  into the log; a reviewed golden merge, recorded on the iOS Simulator into `spec/conformance/golden_plans_v2.json`.

- The iOS effects engine, extracted from `evan1ee/halo@feat/effect-modules` (`7404580`) with its history by
  `git filter-repo` (28 commits): `packages/ios/Sources/HaloFX` (engine, experience, GPU, 128 native choreographies,
  modules, Metal passes, `EffectRecipes.json` with 55 recipes) and `packages/ios/Tests/HaloFXTests` (13 files).
  Sources are byte-identical; the tests import `HaloFX` and find the conformance vectors at their new path.
- `Package.swift` at the repository root: Swift package `HaloFX`, one library target, iOS 26 and macOS 26.
- `spec/conformance/experience_core_v1.json`, moved from Halo.
- CI workflow `ios`: macOS build and the moved tests on the iOS Simulator.
- ADR-0025 quality first: a curated first-release catalogue of about 30 effects; the rest archived with identical plans;
  redesigns ship under new ids. AGENTS rule 11 extended and rule 16 added.
- Effect Quality Audit: evidence from Halo's diversity audit (`docs/audit/effects/evidence`), a visual review of all 175
  measured effects, and a deterministic scorer and selector (`tools/spec-check/src/effect-audit.mjs`,
  `bin/effect-audit.mjs`, checked by `npm run check`). 30 release candidates, 145 archived, 8 not yet measured.
- EFFECT_ACCEPTANCE: visual, performance and functional acceptance tests for release effects.
- ADR-0026: archived effects carry no playback or compatibility guarantee (supersedes ADR-0025 point 3); a new id for
  any change of visual behaviour or playback experience, the original id only for implementation-level changes.
- Golden plans (M1 gate): `PlanHash` hashes the whole plan by reflection; `GoldenPlanTests` checks 183 effects × 15
  configurations against `spec/conformance/golden_plans_v1.json`, recorded by CI from the unrefactored engine.
- CI: `ios` runs on pushes that touch the package; `spec` runs on every push.
- Core boundary (M1, MIGRATION_PLAN §4.1): `EffectIntensity` and `EffectVector` replace the SwiftUI intensity and
  `CGVector` in the plan; glyph rasterising is an injected `GlyphRasterizer`; shader availability is a plan input;
  reading the device moved to the runtime. Golden plans unchanged.
- D1: `EffectColor`, a portable plan colour (sRGB as written; system colours keep their name). The core file set now
  typechecks and runs on Linux. Plan decisions read colours as written instead of Apple's Float32 resolution, so the
  golden plans were recorded once more as `golden_plans_v2.json` (colour values moved by about 1e-7; material
  thresholds made inclusive so no particle changes material; MIGRATION_PLAN §4.1).

### Added — Milestone 0 (foundation)

- Architecture audit of the Halo effects engine (`evan1ee/halo@feat/effect-modules`, commit `7404580`).
- Architecture, recipe, AI, Studio, integration, quality and migration documentation, and ADR-0001 to ADR-0013.
- Recipe JSON Schema, schema 4 (`spec/recipe/v4/recipe.schema.json`).
- Capability Registry, revision 1 (`spec/capabilities/registry.json`) and its schema.
- `tools/spec-check`: the reference recipe validator (V0 envelope, JSON Schema, semantic rules), rule tests, and the
  repository gate (registry, recipes, required documents, links and anchors, Mermaid diagrams).
- Example recipes in schema 4 (`recipes/examples`).
- CI workflow for the spec gate; pull-request and issue templates; `.editorconfig`.
- Approved product decisions: ADR-0013 accepted (32 KB shared recipes); ADR-0014 hybrid native and recipe effects;
  ADR-0015 platform-independent core; ADR-0016 iOS/macOS 26, iPhone 13 reference, 60/30/120 FPS; ADR-0017 AI service
  hosting, user-scoped tokens and no retention by default.
- Recipe ownership in schema 4: `meta.author`, `meta.lineage`, `meta.sharing` (replacing `meta.parent`); rules S15–S17
  and wire rules W1–W2 with tests; `validate.mjs --share`; a remix example; RECIPE_SHARING.
- ADR-0018 ownership, attribution and sharing permissions; ADR-0019 evaluation data consent and retention;
  ADR-0020 adaptive frame rate and quality.
- Pseudonymous Creator IDs replace Matrix ids in recipes (`meta.author` kinds `creator`, `builtin`, `anonymous`; no
  display names); `meta.parentHash`, `meta.rootHash`, lineage hashes and copied signatures; top-level Ed25519
  `signature` field; blocklist schema. Content hashes, signed manifests and the blocklist matcher in
  `tools/spec-check` (`hash.mjs`), with tests. ADR-0021 to ADR-0023, RECIPE_INTEGRITY, CREATOR_IDENTITY.
- ADR-0024: Identity Service owns the Creator Directory, Trust & Safety owns the blocklist; refresh on launch, every
  6 h and on critical notifications; blocklist updates Ed25519-signed with pinned keys and rollback protection
  (`verifyBlocklist`, tested); anonymous attribution preferred on account deletion (pending policy).
