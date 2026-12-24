// Every field path of the Schema 5 recipe, as `visual.layers[].motion[orbit].radius`, for coverage checks and the catalog.

export const resolveRef = (schema, ref) => ref.slice(2).split('/').reduce((node, key) => node[key], schema);
const TERMINAL = new Set(['unit', 'number', 'span', 'point', 'vector', 'color', 'palette', 'label', 'eventLabel', 'timeRef', 'ease', 'param', 'anchorPoint']);
const typeName = (ref) => ref?.split('/').pop();

/** Human-readable type and range of a schema node: `span`, `number 0…1`, `enum`, … */
export function describeNode(schema, node) {
  const out = {};
  const ref = node.$ref;
  const target = ref ? resolveRef(schema, ref) : node;
  if (ref && TERMINAL.has(typeName(ref))) out.type = typeName(ref);
  else if (target.enum) out.type = 'enum';
  else if (Array.isArray(target.type)) out.type = target.type.join('|');
  else out.type = target.type ?? (target.oneOf ? 'object' : 'any');
  if (target.enum) out.values = target.enum;
  if (target.minimum !== undefined) out.min = target.minimum;
  if (target.exclusiveMinimum !== undefined) out.above = target.exclusiveMinimum;
  if (target.maximum !== undefined) out.max = target.maximum;
  if (target.maxItems !== undefined && out.type === 'array') out.maxItems = target.maxItems;
  const description = node.description ?? (TERMINAL.has(typeName(ref)) ? undefined : target.description);
  if (description) out.description = description;
  return out;
}

/** `[{ path, node }]` for every leaf field. A nested `layer` is listed one level deep, as its keys are the layer's own. */
export function fieldPaths(schema) {
  const out = [];
  const visit = (node, path, depth) => {
    const name = typeName(node.$ref);
    // A block that holds its own kind (a sub-emitter's sub-emitters) is listed once: its keys are the parent's.
    if (/subEmitters\[\]\.(subEmitters|curves)$/.test(path)) { out.push({ path, node }); return; }
    if (TERMINAL.has(name)) { out.push({ path, node }); return; }
    const target = node.$ref ? resolveRef(schema, node.$ref) : node;
    const nestedLayer = name === 'layer' && path !== 'visual.layers[]';
    if (path.startsWith('templates.*.') || (nestedLayer && depth)) { out.push({ path, node }); return; }
    if (target.oneOf?.some((b) => b.properties?.type?.const)) {
      for (const branch of target.oneOf) {
        const kind = branch.properties.type.const;
        const keys = Object.entries(branch.properties).filter(([k]) => k !== 'type');
        if (!keys.length) out.push({ path: `${path}[${kind}]`, node: branch });
        for (const [key, child] of keys) visit(child, `${path}[${kind}].${key}`, 0);
      }
    } else if (target.oneOf?.length === 2 && target.oneOf[0].enum && target.oneOf[1].properties) {
      // A word, or a block that says more.
      out.push({ path, node });
      for (const [key, child] of Object.entries(target.oneOf[1].properties)) visit(child, `${path}.${key}`, 0);
    } else if (target.properties) {
      for (const [key, child] of Object.entries(target.properties)) {
        if (nestedLayer) { if (key !== 'id') out.push({ path: `${path}.${key}`, node: child }); } else visit(child, path ? `${path}.${key}` : key, 0);
      }
    } else if (target.type === 'array' && target.items && (target.items.$ref ? !TERMINAL.has(typeName(target.items.$ref)) : target.items.properties)) {
      visit(target.items, `${path}[]`, 0);
    } else if (target.additionalProperties && typeof target.additionalProperties === 'object' && target.additionalProperties.$ref) {
      visit(target.additionalProperties, `${path}.*`, 0);
    } else out.push({ path, node });
  };
  for (const [key, node] of Object.entries(schema.properties)) visit(node, key, 0);
  return out;
}
