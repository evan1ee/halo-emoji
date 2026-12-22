# Web player (development)

Plays one recipe, `lightning_strike`, with the Swift engine compiled to WebAssembly and drawn with WebGPU
([ADR-0040](../../../docs/decisions/ADR-0040-web-shares-the-swift-core-and-drawing-rules.md), step 3 of
[the plan](../../../docs/plans/web-renderer.md)). It is not ready to publish: Reduce Motion, flash safety, the density
preference and sound are not built, so nothing starts by itself.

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

Open <http://localhost:4173/>. `?t=1.2` holds a moment, `?seed=` picks a performance, `?scale=` sets the pixel ratio.

## How it fits together

| Part | Path | Does |
|---|---|---|
| Frame list | `packages/ios/Sources/HaloFXDraw/FrameList.swift` | Everything one frame draws, shared with the Metal compositor |
| Wasm interface | `wasm/Exports.swift` | Compiles a recipe; writes a frame as one buffer |
| Host | `src/engine.ts`, `src/wasi.ts`, `src/emoji.ts` | Loads the engine; rasterises emoji |
| GPU layer | `src/renderer.ts`, `shaders/*.wgsl` | Port of the Metal compositor and its shaders |

Not ported, because `lightning_strike` needs none of them: masks, depth, liquids, blades, chains, elemental materials,
lettering and timeline passes. A show that needs one is refused whole.
