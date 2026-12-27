// Recipe integrity: canonical serialisation, content hashes, the signed manifest and the hash blocklist.
// See docs/security/RECIPE_INTEGRITY.md. These detect changed bytes and support moderation. They do not prove who
// made a recipe, and they cannot stop a modified client from stripping attribution.
import { createHash, createPublicKey, sign, verify } from 'node:crypto';

/** Canonical JSON (RFC 8785 for the values recipes use): sorted keys, no whitespace, ECMAScript number form. */
export function canonicalJSON(value) {
  if (Array.isArray(value)) return `[${value.map(canonicalJSON).join(',')}]`;
  if (value && typeof value === 'object') {
    return `{${Object.keys(value).sort().map((k) => `${JSON.stringify(k)}:${canonicalJSON(value[k])}`).join(',')}}`;
  }
  return JSON.stringify(value);
}

const sha256 = (text) => `sha256:${createHash('sha256').update(text, 'utf8').digest('hex')}`;

/** Content hash: SHA-256 of the canonical JSON without `$schema` and without the top-level `signature`. */
export function contentHash(recipe) {
  const { $schema, signature, ...content } = recipe;
  return sha256(canonicalJSON(content));
}

/**
 * The manifest an Ed25519 signature covers (signing and verification are M5). Its canonical JSON, as UTF-8 bytes, is
 * the signed message. Null fields are explicit so the message shape never varies.
 */
export function signedManifest(recipe) {
  return {
    format: 'halo-fx.recipe-manifest',
    version: 1,
    recipeId: recipe.id,
    creatorId: recipe.meta?.author?.kind === 'creator' ? recipe.meta.author.id : null,
    revision: recipe.meta?.revision ?? 1,
    contentHash: contentHash(recipe),
    parentHash: recipe.meta?.parentHash ?? null,
    rootHash: recipe.meta?.rootHash ?? null,
  };
}

/** The manifest of a lineage ancestor, rebuilt from its entry, so its copied signature can be verified. */
export function ancestorManifest(entry) {
  return {
    format: 'halo-fx.recipe-manifest',
    version: 1,
    recipeId: entry.id,
    creatorId: entry.author?.kind === 'creator' ? entry.author.id : null,
    revision: entry.revision,
    contentHash: entry.hash,
    parentHash: entry.parentHash ?? null,
    rootHash: entry.rootHash ?? null,
  };
}

/** Canonical UTF-8 bytes a creator's Ed25519 signature covers (ADR-0023). */
export function manifestSigningBytes(manifest) {
  return Buffer.from(canonicalJSON(manifest), 'utf8');
}

/** Sign a recipe's attribution manifest with an Ed25519 private key. */
export function signRecipeManifest(recipe, privateKey, keyId) {
  const message = manifestSigningBytes(signedManifest(recipe));
  return {
    alg: 'Ed25519',
    keyId,
    value: sign(null, message, privateKey).toString('base64url'),
  };
}

/**
 * Verify an Ed25519 signature over a recipe or lineage ancestor manifest against a Creator Directory map
 * (`keyId -> { creatorId, publicKey, status?, revokedAt?, compromisedSince? }`).
 * A valid signature confirms signing by the registered key only; it never proves originality or rights (ADR-0023).
 */
export function verifyManifestSignature(manifest, signature, keyDirectory = {}, options = {}) {
  if (!signature) return { status: 'unsigned', creatorId: manifest.creatorId ?? null };
  if (signature.alg !== 'Ed25519' || typeof signature.keyId !== 'string' || !signature.keyId || typeof signature.value !== 'string' || !signature.value) {
    return { status: 'invalid', reason: 'malformed signature' };
  }
  const entry = keyDirectory[signature.keyId];
  if (!entry) {
    return { status: 'unverified', reason: 'unknown key', keyId: signature.keyId, creatorId: manifest.creatorId ?? null };
  }
  if (entry.creatorId && manifest.creatorId && entry.creatorId !== manifest.creatorId) {
    return { status: 'invalid', reason: 'creator mismatch', keyId: signature.keyId };
  }
  const signedMs = options.signedAt ? Date.parse(options.signedAt) : NaN;
  if (entry.compromisedSince) {
    const compMs = Date.parse(entry.compromisedSince);
    if (!Number.isFinite(signedMs) || signedMs >= compMs) {
      return { status: 'invalid', reason: 'key compromised', keyId: signature.keyId };
    }
  }
  if (entry.revokedAt && Number.isFinite(signedMs) && signedMs >= Date.parse(entry.revokedAt)) {
    return { status: 'invalid', reason: 'key revoked', keyId: signature.keyId };
  }
  try {
    const key = createPublicKey({ key: { kty: 'OKP', crv: 'Ed25519', x: entry.publicKey }, format: 'jwk' });
    const sigBytes = Buffer.from(signature.value, 'base64url');
    if (!verify(null, manifestSigningBytes(manifest), key, sigBytes)) {
      return { status: 'invalid', reason: 'bad signature', keyId: signature.keyId };
    }
  } catch {
    return { status: 'invalid', reason: 'bad signature', keyId: signature.keyId };
  }
  return {
    status: 'verified',
    creatorId: entry.creatorId ?? manifest.creatorId ?? null,
    keyId: signature.keyId,
    claim: 'signed by registered creator key',
  };
}

/**
 * Verify a recipe's top-level signature and every copied ancestor signature in `meta.lineage`. `options.signedAt` and
 * `options.ancestorSignedAt` (by ancestor id) must come from a source the caller trusts. A date inside the recipe is never
 * used: no ancestor's signature covers it, so whoever holds a stolen key could backdate it.
 */
export function verifyRecipeAttribution(recipe, keyDirectory = {}, options = {}) {
  const top = verifyManifestSignature(signedManifest(recipe), recipe.signature, keyDirectory, options);
  const lineage = (recipe.meta?.lineage ?? []).map((entry) =>
    verifyManifestSignature(ancestorManifest(entry), entry.signature, keyDirectory, {
      signedAt: options.ancestorSignedAt?.[entry.id],
    }),
  );
  return {
    ok: top.status !== 'invalid' && lineage.every((result) => result.status !== 'invalid'),
    top,
    lineage,
  };
}

/** Blocklist entries that match a recipe: its own hash, or (lineage scope) any hash in its ancestry. */
export function blockedBy(recipe, blocklist) {
  const own = contentHash(recipe);
  const ancestry = new Set([recipe.meta?.parentHash, recipe.meta?.rootHash, ...(recipe.meta?.lineage ?? []).flatMap((e) => [e.hash, e.parentHash, e.rootHash])].filter(Boolean));
  return blocklist.entries.filter((e) => e.hash === own || (e.scope === 'lineage' && ancestry.has(e.hash)));
}

/** The bytes a blocklist signature covers: canonical JSON without `$schema` and `signature`. */
export function blocklistSigningBytes(blocklist) {
  const { $schema, signature, ...signed } = blocklist;
  return Buffer.from(canonicalJSON(signed), 'utf8');
}

/**
 * Accept a blocklist update only if it is signed by a pinned Trust & Safety key and is newer than the one held.
 * `trustedKeys` maps keyId to a raw 32-byte Ed25519 public key in base64url. Returns { ok, reason }.
 */
export function verifyBlocklist(blocklist, trustedKeys, currentRevision = 0) {
  const sig = blocklist.signature;
  if (!sig || sig.alg !== 'Ed25519') return { ok: false, reason: 'unsigned' };
  const x = trustedKeys[sig.keyId];
  if (!x) return { ok: false, reason: 'untrusted key' };
  const key = createPublicKey({ key: { kty: 'OKP', crv: 'Ed25519', x }, format: 'jwk' });
  if (!verify(null, blocklistSigningBytes(blocklist), key, Buffer.from(sig.value, 'base64url'))) return { ok: false, reason: 'bad signature' };
  if (!(blocklist.revision > currentRevision)) return { ok: false, reason: 'rollback' };
  return { ok: true };
}
