# Halo Emoji

**Halo Emoji** is a programmable emoji experience and interaction system evolved from Halo FX (iOS first, Web-ready). Native emoji glyphs provide character identity; procedural FX provide surrounding visual impact; declarative Schema 5 recipes compose Emoji, Expression, FX, Interaction, Audio, and Haptics deterministically (`frame = f(plan, t)`).

## Sources of Truth
- **Schemas & Registry:** `spec/recipe/v5/recipe.schema.json`, `spec/recipe/v4/recipe.schema.json`, `spec/capabilities/registry.json`, `spec/catalogue/v1.json`
- **iOS Runtime (SwiftPM):** `Package.swift` and `packages/ios/Sources/` (`HaloFXCore`, `HaloFXLibrary`, `HaloFXDraw`, `HaloFXVisual`, `HaloFXAudio`, `HaloFXHaptics`, `HaloFXRuntime`, `HaloFXUI`)
- **Web Portable Core:** `packages/web/core/` (`@halo-fx/core`)
- **Validators & Gates:** `tools/spec-check/`
- **Local AI Authoring MCP Server:** `tools/mcp-server/` + `.claude/skills/halo-emoji-author/SKILL.md`
- **Showcase Recipes:** `recipes/examples/*.v5.json`
- **Architectural Decisions (WHY):** [docs/decisions/README.md](docs/decisions/README.md)
- **Quality & Security:** [HALO_EMOJI_ACCEPTANCE.md](docs/quality/HALO_EMOJI_ACCEPTANCE.md), [SECURITY_MODEL.md](docs/security/SECURITY_MODEL.md)

## Commands

```bash
npm run check                        # Full spec, registry, determinism, boundary & link gate
npm test --workspace tools/spec-check # Reference validator & architecture enforcement tests
npm run test:mcp                     # Local Halo Emoji MCP server tests
npm run test:web                     # Portable Web core conformance tests
swift test                           # SwiftPM core & runtime tests (macOS/Linux)
```

Proprietary license — see [LICENSE](LICENSE).
