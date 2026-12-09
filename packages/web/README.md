# packages/web — npm packages `@halo-fx/*`

**Status: planned (M3).** Seeded from Halo's `web/src/features/effects` (conformance-tested SplitMix and
`experienceCore` first), then the recipe compiler.

Planned layout (npm workspaces):

```text
packages/web/
  spec/          @halo-fx/spec        schema, registry, conformance vectors (data only; generated from /spec)
  core/          @halo-fx/core        parser, migrator, validator, compiler, optimiser, compose (no DOM; ADR-0015)
  library/       @halo-fx/library     native web presets (the 119 ports) and recipe presets (ADR-0014)
  runtime-web/   @halo-fx/runtime-web canvas2d / webgl2 / webgpu backends, Web Audio, haptics, HaloFX API
  react/         @halo-fx/react       <HaloFXPlayer>, useHaloFX()
```

`@halo-fx/core` is shared with the [AI Authoring Service](../../services/ai-authoring/README.md) and must stay free of
DOM APIs. See [WEB_INTEGRATION](../../docs/integration/WEB_INTEGRATION.md).
