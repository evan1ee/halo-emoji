# AGENTS.md — Halo Emoji

Code, schemas (`spec/`), and automated gates are the source of truth. Run before every change:

```bash
npm run check
npm test --workspace tools/spec-check
npm run test:mcp
npm run test:web
```

## Irreducible Principles
1. **Specification leads.** Add capabilities to `spec/capabilities/registry.json` (bumping `registry` revision and `EffectCapabilities.registryRevision`) and schemas before runtimes. Capability IDs are permanent: deprecate, never rename or reuse.
2. **Emoji-first, data-only.** Native emoji glyphs provide character artwork; procedural FX provide surrounding visual impact. Recipes are pure data—never executable code, shaders, URLs, file paths, or custom image assets.
3. **Never play half a recipe.** If a runtime cannot play every required capability, play `requires.fallback` (or nothing). Sound and haptics are always optional/preferred and defer to reader/system preferences.
4. **Clean room, privacy & attribution.** Never copy copyleft code, assets, or strings. Never put direct identifiers or raw prompts in recipes. Never strip `meta.lineage` attribution; state honestly that hashes/signatures do not prove authorship or rights.
5. **Quality & honesty.** An effect must remain recognizable when its name and description are hidden. Mark documentation statements as implemented (with path), specified, or planned.
