// The official effect catalogue (ADR-0027): identity (id, emoji, name, category, meaning) for each release effect,
// checked against the recipes that carry its behaviour. Pure functions; the CLI and tests pass the data in.

/** Engines a catalogue entry may name: the ones that exist (docs/catalogue/HALO_FX_V1_EFFECTS.md §3). Fluid, mesh and
 * 3D simulation do not exist, so naming them is an error, not a claim. */
export const ENGINES = Object.freeze([
  'particle', 'physics', 'shader', 'distortion', 'lighting', 'volumetric', 'flow', 'shapes', 'emblem', 'audio', 'haptic',
]);

export const STATUSES = Object.freeze(['specified', 'implemented']);

/**
 * @param {object} catalogue  spec/catalogue/v1.json
 * @param {object[]} recipes  the recipes of packages/ios/Sources/HaloFXLibrary/Resources/EffectRecipes.json
 * @returns {string[]} problems, empty when the catalogue is consistent
 */
export function checkCatalogue(catalogue, recipes) {
  const problems = [];
  if (catalogue.format !== 'halo-fx-catalogue') problems.push('format must be "halo-fx-catalogue"');
  if (!Number.isInteger(catalogue.version) || catalogue.version < 1) problems.push('version must be a positive integer');
  const categories = new Set((catalogue.categories ?? []).map((c) => c.id));
  if (categories.size === 0) problems.push('categories are missing');
  const byId = new Map(recipes.map((r) => [r.id, r]));
  const seen = new Set();
  const emoji = new Set();
  for (const [index, e] of (catalogue.effects ?? []).entries()) {
    const where = `effects[${index}] ${e.id ?? '?'}`;
    if (!/^[a-z][a-z0-9_]{1,47}$/.test(e.id ?? '')) problems.push(`${where}: id must be snake_case`);
    if (seen.has(e.id)) problems.push(`${where}: duplicate id`);
    seen.add(e.id);
    if (!e.emoji || [...e.emoji].length > 4) problems.push(`${where}: emoji is required (one emoji)`);
    else if (emoji.has(e.emoji)) problems.push(`${where}: emoji ${e.emoji} is already used`);
    emoji.add(e.emoji);
    for (const key of ['name', 'meaning']) if (typeof e[key] !== 'string' || !e[key].trim()) problems.push(`${where}: ${key} is required`);
    if (!categories.has(e.category)) problems.push(`${where}: unknown category ${e.category}`);
    if (!STATUSES.includes(e.status)) problems.push(`${where}: status must be one of ${STATUSES.join(', ')}`);
    const engines = e.engines ?? [];
    if (engines.length === 0) problems.push(`${where}: engines are required`);
    for (const engine of engines) if (!ENGINES.includes(engine)) problems.push(`${where}: engine ${engine} does not exist`);
    if (e.status !== 'implemented') continue;
    const recipe = byId.get(e.id);
    if (!recipe) { problems.push(`${where}: implemented, but no recipe has this id`); continue; }
    const rName = recipe.schema === 5 ? recipe.meta?.name : recipe.name;
    const rCat = recipe.schema === 5 ? recipe.meta?.category : recipe.category;
    const rVer = recipe.schema === 5 ? (recipe.meta?.revision ?? 1) : recipe.version;
    if (rName !== e.name) problems.push(`${where}: recipe name "${rName}" differs from "${e.name}"`);
    if (rCat !== e.category) problems.push(`${where}: recipe category "${rCat}" differs from "${e.category}"`);
    if (!Number.isInteger(rVer) || rVer !== e.recipeVersion) {
      problems.push(`${where}: recipe version ${rVer} differs from recipeVersion ${e.recipeVersion}`);
    }
    const hasAudio = (recipe.audio?.tracks ?? []).some((t) => (t.events ?? []).length) || (recipe.cues ?? []).length > 0;
    const hasHaptic = (recipe.haptics?.tracks ?? recipe.haptic?.tracks ?? []).some((t) => (t.events ?? []).length) || (recipe.haptics ?? []).length > 0;
    if (engines.includes('audio') !== hasAudio) problems.push(`${where}: engines say audio ${engines.includes('audio')}, recipe has audio ${hasAudio}`);
    if (engines.includes('haptic') !== hasHaptic) problems.push(`${where}: engines say haptic ${engines.includes('haptic')}, recipe has haptics ${hasHaptic}`);
  }
  return problems;
}
