# Security & Integrity Model

*Status: normative threat model & non-guarantees. Enforceable limits live in `spec/recipe/*/recipe.schema.json`, `tools/spec-check/src/load.mjs`, `semantic.mjs`, `integrity.mjs`, and `EffectRecipeReader.swift`.*

## Trust Boundaries
- **Validate everywhere:** Studio, the local MCP server (`tools/mcp-server`), and every runtime validate recipes independently (`V0–V5`, `S1–S22`, `W1–W2`). Never trust upstream diagnostics.
- **Data only:** Recipes carry no executable code, shaders, scripts, URLs, file paths, or custom assets (`assets: []`).
- **Offline MCP:** `tools/mcp-server` makes zero network or model calls (enforced by `check-all.mjs`).
- **Pseudonymous identity:** Creators appear only as pseudonymous `cr_<26 base32>` IDs (`ADR-0021`), never emails, Matrix IDs, phone numbers, or display names.

## Explicit Non-Guarantees (ADR-0022, ADR-0023)
- Attribution (`meta.lineage`) and sharing permissions are enforced by compliant apps and validators, **not cryptographically**. A modified client can strip or forge metadata.
- Canonical RFC 8785 SHA-256 content hashes identify content; they **do not prove authorship, originality, or rights**.
- Ed25519 manifest signing and Creator Directory verification (including key rotation, `revokedAt`, `compromisedSince`, and multi-hop lineage checks) are implemented in both `tools/spec-check/src/integrity.mjs` (Node) and `packages/ios/Sources/HaloFXRuntime/RecipeAttribution.swift` (Swift / CryptoKit) (`ADR-0023`). Offline Creator Directory caching (`CreatorDirectoryCache`), signed Trust & Safety blocklist persistence with rollback protection (`RecipeBlocklistStore`), and the public app-facing import hook (`HaloFXAttribution.verifyImport`) live in `packages/ios/Sources/HaloFXRuntime/CreatorDirectoryCache.swift`; ETag/6-hour HTTP refresh clients (`CreatorDirectorySyncClient`, `BlocklistSyncClient`) live in `packages/ios/Sources/HaloFXRuntime/IntegritySyncClient.swift` (`ADR-0024`). Optional engine enforcement (`HaloFXIntegrityPolicy`, `HaloFXEngine.registerVerified`, `HaloFXEngine.playVerifiedRecipe`) lives in `packages/ios/Sources/HaloFXRuntime/HaloFXConfiguration.swift` and `packages/ios/Sources/HaloFXUI/HaloFXEngine.swift`, refusing invalid signatures and blocklist hits without playing fallbacks. A valid signature binds a Creator ID to a manifest; **it does not prove originality or copyright ownership**. When a signature was made is not signed: revocation and compromise dates are checked only against dates the caller supplies from a trusted source, never one inside the recipe. Node and Swift are held to the same answers by `spec/conformance/integrity_v1.json`.
- Prompt and evaluation retention follows Halo's Privacy Policy (`ADR-0019`); no raw prompts are committed at rest by default.
