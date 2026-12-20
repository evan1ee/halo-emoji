// The generated catalog files and their inputs, shared by the writer and the repository gate.
import { readJSON } from './load.mjs';
import { buildCatalog, matrixMarkdown, taxonomyProblems } from './capability-catalog.mjs';
import { buildProbes } from './probes.mjs';

const DIR = 'spec/conformance/expressive';
const inputs = () => ({
  schema: readJSON('spec/recipe/v5/recipe.schema.json'), registry: readJSON('spec/capabilities/registry.json'), taxonomy: readJSON('spec/capabilities/taxonomy.json'),
  evidence: readJSON(`${DIR}/evidence.json`), unseen: { fields: readJSON(`${DIR}/unseen-fields.json`), capabilities: readJSON(`${DIR}/unseen-capabilities.json`) },
});
export const taxonomyProblemsNow = () => taxonomyProblems(inputs());

/** `{ path: text }` of every generated file. */
export function generated() {
  const all = inputs();
  const catalog = buildCatalog(all);
  return { [`${DIR}/probes.json`]: `${JSON.stringify(buildProbes(all))}\n`, 'spec/capabilities/catalog.json': `${JSON.stringify(catalog, null, 1)}\n`, 'docs/audit/EXPRESSIVE_CAPABILITY_MATRIX.md': matrixMarkdown(catalog) };
}

/** Evidence recorded for other probes than the current ones: it must be recorded again. */
export function staleEvidence() {
  const { schema, registry, taxonomy, evidence } = inputs();
  const probes = buildProbes({ schema, registry, taxonomy });
  return ['fields', 'times', 'eases', 'params', 'casting', 'capabilities'].flatMap((section) => {
    const want = new Set(probes[section].map((p) => p.id)), have = new Set(Object.keys(evidence.changes[section] ?? {}));
    return [...[...want].filter((id) => !have.has(id)), ...[...have].filter((id) => !want.has(id))].map((id) => `${section}/${id}`);
  });
}
