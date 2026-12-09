// Recipe integrity: canonical serialisation, content hashes, the signed manifest and the hash blocklist.
// See docs/security/RECIPE_INTEGRITY.md. These detect changed bytes and support moderation. They do not prove who
// made a recipe, and they cannot stop a modified client from stripping attribution.
import { createHash } from 'node:crypto';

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

/** Blocklist entries that match a recipe: its own hash, or (lineage scope) any hash in its ancestry. */
export function blockedBy(recipe, blocklist) {
  const own = contentHash(recipe);
  const ancestry = new Set([recipe.meta?.parentHash, recipe.meta?.rootHash, ...(recipe.meta?.lineage ?? []).flatMap((e) => [e.hash, e.parentHash, e.rootHash])].filter(Boolean));
  return blocklist.entries.filter((e) => e.hash === own || (e.scope === 'lineage' && ancestry.has(e.hash)));
}
