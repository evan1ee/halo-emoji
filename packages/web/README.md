# Halo Emoji — Web Packages

`@halo-fx/core` (`packages/web/core/`) provides the portable, DOM-free experience core (`SplitMix64`, noise, variation, named stream salts) verified against `spec/conformance/experience_core_v1.json` and `tools/spec-check/src/web-core.mjs`.

`@halo-fx/player` (`packages/web/player/`) is the [development web player](player/README.md): the Swift engine in
WebAssembly, drawn with WebGPU.

```bash
npm run test:web
```
