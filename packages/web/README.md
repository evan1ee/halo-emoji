# packages/web — npm packages `@halo-fx/*`

**Status: started (M3).** `core/` (`@halo-fx/core`) holds SplitMix and the Experience Core, seeded from Halo's
`web/src/features/effects` and conformance-tested against the iOS vectors (`npm run test:web`). The recipe compiler is
next; the other packages are planned.

Planned layout (npm workspaces):

```text
packages/web/
  spec/          @halo-fx/spec        schema, registry, conformance vectors (data only; generated from /spec)
  core/          @halo-fx/core        parser, migrator, validator, compiler, optimiser, compose (no DOM; ADR-0015)
  library/       @halo-fx/library     native web presets (the 119 ports) and recipe presets (ADR-0014)
  runtime-web/   @halo-fx/runtime-web canvas2d / webgl2 / webgpu backends, Web Audio, haptics, HaloFX API
  react/         @halo-fx/react       <HaloFXPlayer>, useHaloFX()
```

`@halo-fx/core` is shared with tools (such as the [Halo FX MCP server](../../docs/ai/MCP_SERVER.md)) and must stay free of
DOM APIs. See [WEB_INTEGRATION](../../docs/integration/WEB_INTEGRATION.md).
