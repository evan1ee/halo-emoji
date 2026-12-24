// MCP tool JSON schemas, input validators, shared spec cache, and ToolInputError.
import { compileSchema, loadSpec } from "../../spec-check/src/load.mjs";

let cachedSpec;
export const getSpec = () => (cachedSpec ??= loadSpec());

/** A tool input or usage error: reported to the client as a tool result with isError, so the model can self-correct. */
export class ToolInputError extends Error {
  constructor(message, details = []) {
    super(message);
    this.details = details;
  }
}

const recipeArg = (description = 'The full recipe JSON object.') => ({ type: 'object', description });
const RENDER_OPTIONS = {
  seed: { type: 'integer', minimum: 0, default: 42 },
  variation: { type: 'integer', minimum: 0, maximum: 2, default: 0, description: 'Variation version to build with, as a real send does (ADR-0031): 0 bare plan, 1 energy/colour/wind, 2 adds the per-send performance. Compare seeds with 2 to see how sends differ.' },
  width: { type: 'number', minimum: 64, default: 390 },
  height: { type: 'number', minimum: 64, default: 844 },
  intensity: { type: 'string', enum: ['subtle', 'normal', 'epic'], default: 'normal' },
};

export const TOOL_DEFINITIONS = [
  // Discovery
  {
    name: 'list_capabilities',
    description: 'Discover what the engine can do: registered capabilities from spec/capabilities/registry.json. Filter by kind (shape, shape-variant, material, motion, modifier, wash, pass, emoji, sound, haptic, haptic-style, cinematic, fx, interaction-action, expression, text, ...), platform, or exact ids. With detail: true each entry adds notes, source evidence and the catalogue recipes that use it (worked references to read with get_reference_recipe). Call with no filter to get the kind counts first.',
    inputSchema: {
      type: 'object',
      properties: {
        kind: { type: 'string', description: 'Capability kind filter. Omit to list all; the result always includes kind counts.' },
        platform: { type: 'string', enum: ['ios', 'web'], description: 'Only capabilities playable (recipe or degraded) on this platform.' },
        ids: { type: 'array', items: { type: 'string' }, maxItems: 64, description: 'Exact capability ids to describe.' },
        detail: { type: 'boolean', default: false, description: 'Add notes, evidence paths and the catalogue recipes that use each capability.' },
        includeDeprecated: { type: 'boolean', default: false, description: 'Include deprecated capabilities.' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'explore_capabilities',
    description: 'Understand what the engine can express, from executed evidence (ADR-0033). No arguments: the seven domains and their families with coverage, so you can see strengths and gaps. `domain` (optionally `family`): what it is built from, what is missing. `query`: search ids, names, descriptions and families. `ids`: the full contract of up to 12 capabilities: status, caveats, every parameter with type, range, unit notes and whether it really plays, compatibility, determinism, cost, capabilities it is used with, valid partners no recipe has tried yet (`untried`), and a complete valid example recipe. `combine`: two ids, for one valid recipe that uses both. `gaps: true`: what the engine cannot do yet, so you choose another idea instead of faking it.',
    inputSchema: {
      type: 'object',
      properties: {
        domain: { type: 'string', enum: ['actions', 'fx', 'motion', 'composition', 'sensory', 'character', 'advanced'] },
        family: { type: 'string', description: 'A family of `domain`, e.g. "combustion" or "anticipation".' },
        query: { type: 'string', minLength: 2, description: 'Words to find, e.g. "swirl" or "recoil".' },
        ids: { type: 'array', items: { type: 'string' }, minItems: 1, maxItems: 12 },
        combine: { type: 'array', items: { type: 'string' }, minItems: 2, maxItems: 2, description: 'Two capability ids to see together in one valid starting recipe, e.g. an `untried` partner.' },
        status: { type: 'string', enum: ['verified', 'undertested', 'partial', 'planned', 'unsupported'], description: 'Only capabilities with this status.' },
        gaps: { type: 'boolean', default: false },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'get_recipe_schema',
    description: 'Return the Schema 5 recipe JSON Schema. Pass `def` to get one definition (e.g. layer, character, characterKeyframe, visual, audioEvent, hapticEvent, pass, cameraRig, recipeTemplate) with the names of the definitions it references, or `listDefs: true` for the definition names. The schema is the source of truth for parameters, enums and ranges.',
    inputSchema: {
      type: 'object',
      properties: {
        version: { type: 'integer', enum: [5], default: 5 },
        def: { type: 'string', description: 'Name of one $defs entry to return.' },
        listDefs: { type: 'boolean', default: false, description: 'Return only top-level properties and $defs names.' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'list_showcase_examples',
    description: 'List reference recipes: the 34 catalogue recipes (recipes/library), the showcase examples (recipes/examples) and saved drafts (recipes/drafts), each with its concept summary, cast, and composition archetypes. Use it to see what already exists before designing, then read one with get_reference_recipe.',
    inputSchema: {
      type: 'object',
      properties: {
        source: { type: 'string', enum: ['all', 'library', 'examples', 'drafts'], default: 'all' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'get_reference_recipe',
    description: 'Return one reference recipe in full (by id or by file path under recipes/) with its fingerprint, so a worked implementation of a technique can be studied. References show how capabilities combine; copy techniques, never compositions.',
    inputSchema: {
      type: 'object',
      properties: {
        id: { type: 'string', description: 'Recipe id, e.g. meteor_impact.' },
        file: { type: 'string', description: 'Path under recipes/, e.g. recipes/library/meteor_impact.v5.json.' },
      },
      additionalProperties: false,
    },
  },
  // Authoring
  {
    name: 'patch_recipe',
    description: 'Create or edit a recipe with RFC 6902 JSON Patch operations (add, remove, replace, move, copy, test), then validate. Omit `recipe` to start from a valid Schema 5 skeleton. With syncRequires (default) `requires.capabilities` is recomputed from what the recipe uses and `requires.registry` is set to the current registry, so S13 bookkeeping never needs hand edits. Use small targeted patches during refinement to keep the components that already work.',
    inputSchema: {
      type: 'object',
      required: ['operations'],
      properties: {
        recipe: recipeArg('The recipe to edit. Omit to start from a skeleton.'),
        operations: {
          type: 'array',
          maxItems: 256,
          items: {
            type: 'object',
            required: ['op', 'path'],
            properties: {
              op: { type: 'string', enum: ['add', 'remove', 'replace', 'move', 'copy', 'test'] },
              path: { type: 'string', description: 'JSON Pointer, e.g. /visual/layers/2/count or /characters/- to append.' },
              from: { type: 'string' },
              value: {},
            },
            additionalProperties: false,
          },
        },
        syncRequires: { type: 'boolean', default: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'validate_recipe',
    description: 'Validate a recipe against Schema 5, the Capability Registry and semantic rules S1–S22 (emoji graphemes, emblem ban, event DAG, duration, declared capabilities), plus wire rules W1/W2 with share: true. Returns problems with JSON paths, advisory warnings, used capabilities and playability.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: recipeArg(),
        share: { type: 'boolean', description: 'Also enforce the 32 KB wire size and attribution rules (W1/W2).' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'hash_recipe',
    description: 'Compute the RFC 8785 canonical content hash and signed manifest for a valid recipe.',
    inputSchema: { type: 'object', required: ['recipe'], properties: { recipe: recipeArg() }, additionalProperties: false },
  },
  // Execution and evaluation
  {
    name: 'inspect_plan',
    description: 'Compile a recipe with the Swift EffectRecipeReader and EffectScript (the real runtime) and return the deterministic plan: character tracks, audio cues, haptics, flashes, shakes, particle counts and EffectBudget.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: { recipe: recipeArg(), ...RENDER_OPTIONS },
      additionalProperties: false,
    },
  },
  {
    name: 'render_recipe',
    description: 'Render a recipe through the real HaloFXRender engine host: keyframe PNGs (attached as images), per-frame metrics, EffectBudget and the automated visual gates (Q1 energy, Q2 dead air, Q4a no clip-art/assets, Q4b emoji legibility and framing). Records a render receipt. evaluate_recipe runs this for you; use render_recipe for extra timestamps or themes while inspecting.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: recipeArg(),
        ...RENDER_OPTIONS,
        scale: { type: 'number', minimum: 0.5, maximum: 3, default: 1 },
        theme: { type: 'string', enum: ['dark', 'light'], default: 'dark' },
        keyframes: { type: 'integer', minimum: 1, maximum: 12, default: 4 },
        times: { type: 'array', items: { type: 'number', minimum: 0 }, description: 'Optional explicit timestamps (seconds) for keyframe PNGs.' },
        outDir: { type: 'string', description: 'Optional output directory for rendered PNGs and report.json.' },
        includeImages: { type: 'boolean', default: true, description: 'Attach rendered keyframe PNGs as MCP image content blocks.' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'fingerprint_recipe',
    description: 'Creative diversity check: abstract the recipe into what a viewer perceives (hero motion language, particle vocabulary, spatial layout, pacing, sound and haptic identity, palette, text treatment; emoji glyphs excluded) and compare it with every library, example and draft recipe plus any `against` recipes. Returns the nearest neighbours with per-facet similarity, the shared facets, composition anti-patterns with their recipe paths, and a verdict (distinct / similar / duplicate). Use it on the concept draft before polishing, and on sibling variants to make sure they are not interchangeable.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: recipeArg(),
        against: { type: 'array', items: { type: 'object' }, maxItems: 16, description: 'Extra recipes to compare with (e.g. other drafts from this session).' },
        corpus: { type: 'boolean', default: true, description: 'Compare with recipes/library, recipes/examples and recipes/drafts.' },
        top: { type: 'integer', minimum: 1, maximum: 10, default: 3 },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'evaluate_recipe',
    description: 'The acceptance pipeline in one call: validate, compile, check determinism (same seed twice) and per-send variation stability, render dark and light through HaloFXRender, apply the visual gates, flash comfort and A/V sync, fingerprint against the corpus, and score eight creative dimensions (screen_presence, emoji_identity, motion, temporal_arc, visual_impact, composition, sensory, originality) from plan and rendered evidence. Returns accepted (true only when every technical gate passes, no creative dimension is below the floor, screen_presence passes, the mean reaches the bar and the recipe is not a duplicate), the blocking reasons, and the weakest dimensions with the recipe paths and refinement strategy for each finding. Also reports imageQuality (sharpness, clipping, strobing), which is advisory: it never blocks, and a finding with cause `engine` is not for the recipe to fix. Attaches a strip of the whole show on a dark and on a light page, then the same strip of the nearest polished catalogue recipe: compare the finish, never copy the idea. Records an evaluation receipt that publish_recipe requires.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: recipeArg(),
        seed: { type: 'integer', minimum: 0, default: 42 },
        themes: { type: 'array', items: { type: 'string', enum: ['dark', 'light'] }, minItems: 1, maxItems: 2, default: ['dark', 'light'] },
        keyframes: { type: 'integer', minimum: 1, maximum: 12, default: 4 },
        determinism: { type: 'string', enum: ['plan', 'render'], default: 'render', description: 'plan: compare two compiled plans; render: also re-render and compare every frame metric.' },
        against: { type: 'array', items: { type: 'object' }, maxItems: 16, description: 'Extra recipes for the diversity check.' },
        staging: { type: 'string', enum: ['full', 'quiet'], default: 'full', description: "quiet: only when the wish itself is small and still (a sigh, a goodbye). The emoji must then carry the frame alone. Never use it to get past a finding; it is recorded in the report." },
        strip: { type: 'integer', minimum: 6, maximum: 24, default: 12, description: 'Moments on each strip.' },
        reference: { type: 'string', default: 'auto', description: "The recipe id to show beside this one: 'auto' takes the nearest polished catalogue recipe, 'none' shows none." },
        outDir: { type: 'string', description: 'Optional output directory for frames, reports and evaluation.json.' },
        includeImages: { type: 'boolean', default: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'compare_recipes',
    description: 'Compare two versions of a recipe: the JSON paths added, removed and changed, the composition similarity and per-facet similarity between them, and, when both were evaluated in this session, the creative score deltas and which blocking reasons were fixed or introduced. Use after each refinement to confirm the change helped and kept what worked.',
    inputSchema: {
      type: 'object',
      required: ['before', 'after'],
      properties: {
        before: recipeArg('The earlier version.'),
        after: recipeArg('The later version.'),
        maxPaths: { type: 'integer', minimum: 1, maximum: 500, default: 80 },
      },
      additionalProperties: false,
    },
  },
  // Delivery
  {
    name: 'publish_recipe',
    description: 'Save an accepted recipe. destination "drafts" (default) writes recipes/drafts/<id>.v5.json plus <id>.report.json (the generation report: gates, scores, nearest neighbours, review status) and needs a passing evaluate_recipe receipt for the exact content hash; it does not touch the release catalogue. "library" and "examples" additionally need humanApproved: true after a person watched the frames (ADR-0029 §7), meta.author and meta.sharing; a library recipe also needs the catalogue entry, iOS mirror and frame evidence updated in the same change, which the result lists.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: recipeArg('The full recipe JSON object to save.'),
        destination: { type: 'string', enum: ['drafts', 'library', 'examples'], default: 'drafts' },
        humanApproved: { type: 'boolean', default: false, description: 'Required true for library and examples: a person approved the rendered frames.' },
        prompt: { type: 'string', maxLength: 500, description: 'The user brief, summarised without personal data, recorded in the draft report (never in the recipe).' },
        filename: { type: 'string', description: 'Optional basename ending in .v5.json (defaults to <id>.v5.json).' },
        receiptPath: { type: 'string', description: 'Optional path to an evaluation.json or render-receipt.json from a prior session.' },
      },
      additionalProperties: false,
    },
  },
];

export const VALIDATORS = new Map(TOOL_DEFINITIONS.map((t) => [t.name, compileSchema(t.inputSchema)]));
