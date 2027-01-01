# Web player (development)

Plays the 34 catalogue recipes, or a recipe you load, with the Swift engine compiled to WebAssembly and drawn with
WebGPU ([ADR-0040](../../../docs/decisions/ADR-0040-web-shares-the-swift-core-and-drawing-rules.md),
[the plan](../../../docs/plans/web-renderer.md)). It follows Reduce Motion (the system's or the page's), has a detail
level, and makes sound only after you turn it on. Nothing starts by itself. It is not ready to publish: no person has
reviewed motion or sound, and no phone has been measured.

## Run

Once, create the build container (Docker):

```bash
docker run -d --name halo-wasm swift:6.2-noble sleep infinity
```

```bash
docker exec halo-wasm swift sdk install https://download.swift.org/swift-6.2.4-release/wasm-sdk/swift-6.2.4-RELEASE/swift-6.2.4-RELEASE_wasm.artifactbundle.tar.gz --checksum 32fdb8772d73bb174f77b5c59bc88a0d55003d75712832129394d3465158fb43
```

The image tag must resolve to Swift 6.2.4, the version of the SDK (`docker exec halo-wasm swift --version`).

Then, from the repository root:

```bash
npm run build --workspace packages/web/player
```

```bash
npm start --workspace packages/web/player
```

Open <http://localhost:4173/>. `?t=1.2` holds a moment, `?seed=` picks a performance, `?scale=` sets the pixel ratio, and `?backend=webgl2` forces the WebGL 2 fallback (default `auto` prefers WebGPU and falls back to WebGL 2 when unavailable).

## How it fits together

| Part | Path | Does |
|---|---|---|
| Frame list | `packages/ios/Sources/HaloFXDraw` | Everything one frame draws, shared with the Metal compositor |
| Wasm interface | `wasm/Exports.swift` | Reads and compiles a recipe; writes a frame as one buffer; renders sound |
| Host | `src/engine.ts`, `src/wasi.ts`, `src/emoji.ts`, `src/preferences.ts`, `src/sound.ts`, `src/sdk.ts`, `src/index.ts` | Loads the engine; rasterises emoji; keeps preferences; plays sound; embeddable `HaloEmojiPlayer` SDK |
| GPU layer | `src/renderer.ts`, `src/renderer-webgl2.ts`, `src/renderer-types.ts`, `shaders/*.wgsl`, `shaders/webgl2/*.glsl` | WebGPU-first port of the Metal compositor with automatic WebGL 2 fallback |

A recipe the engine refuses plays its `requires.fallback` if it has one, else nothing. The player also refuses a whole
show that needs something it does not draw:

- passes that move a host app's own content (there is none behind the player);
- clip-art emblems and lettering glyphs (Schema 5 accepts neither).

Per-send variation (`?variation=2` by default, `?variation=0` for neutral), pointer gestures (`tap`, `longPress`, `drag`),
and optional message-formed text (`?message=...`) are wired into the player.

## What it can do

`compare/capabilities.mjs` draws and sounds the probe of each recipe capability here and on iOS, and once without the capability, as a control. It writes
`compare/capabilities.json` and the Web column of the registry (`spec/capabilities/platforms/web.json`); `npm run check` fails when the two disagree. Run it
after adding a capability (about 1.5 minutes), then regenerate the registry:

```bash
node packages/web/player/compare/capabilities.mjs
```

305 of the 340 that an iOS recipe can use are proven (including per-send variation, all eight variation profiles, live gestures, and message-formed text). Not measured: touch (no browser haptics), the drawn emblems that Schema 5 refuses, and the quality tiers.

## Pack for a host app

The built engine is neither in git nor published, so an app that plays it carries a copy:

```bash
npm run pack:host --workspace packages/web/player -- <code folder> <assets folder>
```

It writes the SDK's JavaScript and types to the first folder, and the engine (gzipped), recipes and shaders to a folder named by
their digest in the second. `manifest.json` records the version, commit and digest. It refuses a `dist` older than its sources;
`--allow-outdated` packs anyway and lists what is old in `manifest.json`. Pack at the version the host's iOS app pins.

## Compare with iOS

No workflow runs this: do it before merging a change to drawing. On a Mac with Chrome, after a build:

```bash
node packages/web/player/compare/compare.mjs
```

It renders moments of each catalogue recipe with the iOS compositor (`HaloFXRender`), draws the same moments in headless
Chrome, and fails when a mean difference passes 0.25 of 255 or more than 0.3% of pixels are over 24 levels off. Recipe
ids or `.json` paths narrow it, `MOMENTS=24` samples more densely, and `BACKEND=webgl2` checks the WebGL 2 fallback. `THEME=light` and `INTENSITY=subtle|epic` compare a light page and the other sizes of show, and `SEED=` another performance. Pictures are left in `dist/compare`.

Results on 2026-12-23, on one Mac (WebGPU): all 34 catalogue recipes within the limits at 24 moments each, and the 67 recipes in
`recipes/` and `spec/conformance` that iOS reads, at 8. Of the 26 concept probes, 24 are within them. `flyin` averages
0.28 (grain across large emoji; no pixel over 24). `angler` averages 0.30 at 1.59 s: a simulated chain holds its fish
at an angle 0.025 rad apart, because the two maths libraries round differently and the simulation is sensitive there.

Results on 2026-12-25, on one Mac (`BACKEND=webgl2`, 8 moments each): all 34 catalogue recipes pass with 0 GPU errors (worst mean `0.033` on `gratitude_burst`, worst `over24` `0.002%` on `heartbreak`). WebGL 2 requires `EXT_color_buffer_float` and `OES_texture_float_linear`; browsers lacking both refuse playback rather than drawing half a recipe.
