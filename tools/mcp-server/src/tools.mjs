// Public facade & dispatch for the Halo Emoji local MCP server (ADR-0029, ADR-0030, ADR-0032).
// Delegates to focused modules: definitions, render-host, discovery, authoring, and evaluation.
import { existsSync, readFileSync } from "node:fs";
import { DIVERSITY } from "../../spec-check/src/fingerprint.mjs";
import { TOOL_DEFINITIONS, ToolInputError, VALIDATORS } from "./definitions.mjs";
import { clearRenderReceiptsForTest, resolveRenderBinary } from "./render-host.mjs";
import {
  exploreCapabilities,
  getRecipeSchema,
  getReferenceRecipe,
  listCapabilities,
  listShowcaseExamples,
} from "./discovery.mjs";
import {
  applyJsonPatch,
  compareRecipesTool,
  diffPaths,
  hashRecipeTool,
  patchRecipeTool,
  recipeSkeleton,
  syncRequires,
  validateRecipeTool,
} from "./authoring.mjs";
import {
  evaluateRecipeTool,
  fingerprintRecipeTool,
  inspectPlanTool,
  publishRecipeTool,
  renderRecipeTool,
} from "./evaluation.mjs";

// ---------------------------------------------------------------------------------------------------------------
// Dispatch

const HANDLERS = {
  list_capabilities: listCapabilities,
  explore_capabilities: exploreCapabilities,
  get_recipe_schema: getRecipeSchema,
  list_showcase_examples: listShowcaseExamples,
  get_reference_recipe: getReferenceRecipe,
  patch_recipe: patchRecipeTool,
  validate_recipe: validateRecipeTool,
  hash_recipe: hashRecipeTool,
  inspect_plan: inspectPlanTool,
  render_recipe: renderRecipeTool,
  fingerprint_recipe: fingerprintRecipeTool,
  evaluate_recipe: evaluateRecipeTool,
  compare_recipes: compareRecipesTool,
  publish_recipe: publishRecipeTool,
};

/** Validate arguments against the tool's inputSchema, then run it. Throws ToolInputError on bad input. */
export function callTool(name, args = {}) {
  const handler = HANDLERS[name];
  if (!handler) throw new ToolInputError(`unknown tool: ${name}`);
  const validate = VALIDATORS.get(name);
  if (!validate(args ?? {})) {
    const details = validate.errors.map((e) => `${e.instancePath || '(arguments)'} ${e.message}${e.params?.additionalProperty ? ` (\`${e.params.additionalProperty}\`)` : ''}${e.params?.allowedValues ? `: ${e.params.allowedValues.join(', ')}` : ''}`);
    throw new ToolInputError(`invalid arguments for ${name}: ${details.join('; ')}`, details);
  }
  return handler(args ?? {});
}

export const isKnownTool = (name) => Object.prototype.hasOwnProperty.call(HANDLERS, name);

/** Formats a tool result into MCP content blocks, attaching PNG image blocks for render_recipe and evaluate_recipe. */
export function formatMcpContent(name, output) {
  const blocks = [{ type: 'text', text: JSON.stringify(output, null, 2) }];
  if ((name !== 'render_recipe' && name !== 'evaluate_recipe') || !output?.ok || output.includeImages === false) return blocks;
  const attach = (path) => {
    if (path && existsSync(path)) blocks.push({ type: 'image', data: readFileSync(path).toString('base64'), mimeType: 'image/png' });
  };
  // A strip shows the whole show, so it replaces the single frames; those stay on disk at `keyframes[].path`.
  if (output.strips?.length) {
    for (const s of output.strips) {
      blocks.push({ type: 'text', text: s.label });
      attach(s.path);
    }
  } else for (const kf of output.keyframes ?? []) attach(kf?.path);
  return blocks;
}

export { DIVERSITY };

export {
  TOOL_DEFINITIONS,
  ToolInputError,
  resolveRenderBinary,
  clearRenderReceiptsForTest,
  exploreCapabilities,
  listCapabilities,
  getRecipeSchema,
  listShowcaseExamples,
  getReferenceRecipe,
  validateRecipeTool,
  applyJsonPatch,
  recipeSkeleton,
  syncRequires,
  patchRecipeTool,
  hashRecipeTool,
  diffPaths,
  compareRecipesTool,
  inspectPlanTool,
  renderRecipeTool,
  fingerprintRecipeTool,
  evaluateRecipeTool,
  publishRecipeTool,
};
