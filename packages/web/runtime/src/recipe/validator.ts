/**
 * Schema 5 recipe validator for @halo-fx/web.
 * Enforces structural rules, size limits (256 KB), explicit capability checks,
 * and flags unsupported values instead of silently ignoring them.
 */
import { checkRecipeCapabilities, WEB_REGISTRY_REVISION, WEB_SUPPORTED_CAPABILITIES } from './capabilities.ts';
import type { RecipeValidationResult, ValidationProblem } from './types.ts';

export const MAX_RECIPE_BYTES = 256 * 1024;

const KNOWN_EASES = new Set([
  'linear', 'easeIn', 'easeOut', 'easeInOut', 'outBack', 'hold',
  'elastic', 'bounce', 'anticipate', 'outExpo', 'inOutBack',
]);

const KNOWN_PASSES = new Set([
  'bloom', 'shockwave', 'ripple', 'swirl', 'lens', 'shimmer',
  'fog', 'ring', 'sky', 'tint', 'dissolve', 'grade',
]);

const KNOWN_MOTIONS = new Set([
  'ballistic', 'wave', 'orbit', 'orbital', 'spring', 'homing',
  'bounce', 'figureEight', 'bezier', 'glide', 'gust',
]);

const KNOWN_MATERIALS = new Set([
  'combustion', 'ember', 'billow', 'paper', 'foil', 'dust', 'defocus',
  'volumetricFire', 'plasmaRing', 'causticWater', 'iceCrystal', 'lightShaft',
]);

export function validateRecipeV5Text(text: string): RecipeValidationResult {
  const bytes = new TextEncoder().encode(text).byteLength;
  if (bytes > MAX_RECIPE_BYTES) {
    return {
      ok: false,
      problems: [{ rule: 'V0', path: '/', message: `Recipe is ${bytes} bytes; maximum is ${MAX_RECIPE_BYTES}`, severity: 'error' }],
      capabilities: { playable: false, supported: [], unsupportedRequired: [], unsupportedOptional: [], fallback: null },
      recipeId: null,
      schema: null,
    };
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(text);
  } catch (err) {
    return {
      ok: false,
      problems: [{ rule: 'V0', path: '/', message: `Invalid JSON: ${(err as Error).message}`, severity: 'error' }],
      capabilities: { playable: false, supported: [], unsupportedRequired: [], unsupportedOptional: [], fallback: null },
      recipeId: null,
      schema: null,
    };
  }
  return validateRecipeV5(parsed);
}

export function validateRecipeV5(input: unknown): RecipeValidationResult {
  const problems: ValidationProblem[] = [];
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    return {
      ok: false,
      problems: [{ rule: 'V0', path: '/', message: 'Recipe must be a JSON object', severity: 'error' }],
      capabilities: { playable: false, supported: [], unsupportedRequired: [], unsupportedOptional: [], fallback: null },
      recipeId: null,
      schema: null,
    };
  }

  const r = input as Record<string, unknown>;
  const recipeId = typeof r.id === 'string' ? r.id : null;
  const schema = typeof r.schema === 'number' ? r.schema : null;

  if (r.format !== 'halo-emoji.recipe') {
    problems.push({ rule: 'V1', path: '/format', message: `Expected format "halo-emoji.recipe", got ${JSON.stringify(r.format)}`, severity: 'error' });
  }
  if (r.schema !== 5) {
    problems.push({ rule: 'V1', path: '/schema', message: `Expected schema 5, got ${JSON.stringify(r.schema)}`, severity: 'error' });
  }
  if (!recipeId || !/^[a-z0-9][a-z0-9_.-]{0,95}$/.test(recipeId)) {
    problems.push({ rule: 'V2', path: '/id', message: 'Invalid or missing recipe id', severity: 'error' });
  }
  if (!r.meta || typeof r.meta !== 'object' || typeof (r.meta as Record<string, unknown>).name !== 'string') {
    problems.push({ rule: 'V2', path: '/meta/name', message: 'Missing required meta.name', severity: 'error' });
  }
  if (Array.isArray(r.assets) && r.assets.length > 0) {
    problems.push({ rule: 'P2', path: '/assets', message: 'Recipes must be data-only and cannot carry external assets', severity: 'error' });
  }

  // Check registry revision & capability parity
  const req = r.requires as Record<string, unknown> | undefined;
  if (req && typeof req.registry === 'number' && req.registry > WEB_REGISTRY_REVISION) {
    problems.push({
      rule: 'CAP',
      path: '/requires/registry',
      message: `Recipe requires registry revision ${req.registry}; web runtime supports up to ${WEB_REGISTRY_REVISION}`,
      severity: 'error',
    });
  }

  const capabilities = checkRecipeCapabilities(r);
  for (const cap of capabilities.unsupportedRequired) {
    problems.push({
      rule: 'CAP',
      path: '/requires/capabilities',
      message: `Unsupported required capability "${cap}" (fallback: ${capabilities.fallback ?? 'none'})`,
      severity: 'error',
    });
  }
  for (const cap of capabilities.unsupportedOptional) {
    problems.push({
      rule: 'CAP',
      path: '/requires/capabilities',
      message: `Optional modality capability "${cap}" is not supported on Web and will be skipped`,
      severity: 'warning',
    });
  }

  // Validate characters
  if (Array.isArray(r.characters)) {
    const charIds = new Set<string>();
    (r.characters as Record<string, unknown>[]).forEach((ch, idx) => {
      if (typeof ch.id !== 'string' || !ch.id) {
        problems.push({ rule: 'V2', path: `/characters/${idx}/id`, message: 'Character missing id', severity: 'error' });
      } else {
        charIds.add(ch.id);
      }
      if (typeof ch.emoji !== 'string' || !ch.emoji) {
        problems.push({ rule: 'V2', path: `/characters/${idx}/emoji`, message: 'Character missing native emoji', severity: 'error' });
      }
      if (!Array.isArray(ch.at) || ch.at.length !== 2) {
        problems.push({ rule: 'V2', path: `/characters/${idx}/at`, message: 'Character missing [x, y] position', severity: 'error' });
      }
      if (Array.isArray(ch.keyframes)) {
        (ch.keyframes as Record<string, unknown>[]).forEach((kf, kIdx) => {
          if (typeof kf.ease === 'string' && !KNOWN_EASES.has(kf.ease)) {
            problems.push({ rule: 'VAL', path: `/characters/${idx}/keyframes/${kIdx}/ease`, message: `Unsupported ease "${kf.ease}"`, severity: 'error' });
          }
        });
      }
    });

    if (Array.isArray(r.expressions)) {
      (r.expressions as Record<string, unknown>[]).forEach((ex, idx) => {
        if (typeof ex.character === 'string' && !charIds.has(ex.character)) {
          problems.push({ rule: 'SEM', path: `/expressions/${idx}/character`, message: `Unknown character "${ex.character}"`, severity: 'error' });
        }
        if (typeof ex.expression === 'string' && !WEB_SUPPORTED_CAPABILITIES.has(ex.expression)) {
          problems.push({ rule: 'VAL', path: `/expressions/${idx}/expression`, message: `Unsupported expression "${ex.expression}"`, severity: 'error' });
        }
      });
    }
  }

  // Validate visual layers, materials, motions, and passes (never silently ignore unknown values)
  const visual = r.visual as Record<string, unknown> | undefined;
  if (visual && typeof visual === 'object') {
    if (Array.isArray(visual.layers)) {
      (visual.layers as Record<string, unknown>[]).forEach((layer, idx) => {
        const shape = typeof layer.shape === 'string' ? layer.shape : '';
        if (!shape) {
          problems.push({ rule: 'V2', path: `/visual/layers/${idx}/shape`, message: 'Layer missing shape', severity: 'error' });
        } else if (!WEB_SUPPORTED_CAPABILITIES.has(`shape.${shape}`)) {
          problems.push({ rule: 'VAL', path: `/visual/layers/${idx}/shape`, message: `Unsupported particle shape "${shape}"`, severity: 'error' });
        }
        if (typeof layer.material === 'string' && !KNOWN_MATERIALS.has(layer.material)) {
          problems.push({ rule: 'VAL', path: `/visual/layers/${idx}/material`, message: `Unsupported material "${layer.material}"`, severity: 'error' });
        }
        const motion = layer.motion as Record<string, unknown> | undefined;
        if (motion && typeof motion.type === 'string' && !KNOWN_MOTIONS.has(motion.type)) {
          problems.push({ rule: 'VAL', path: `/visual/layers/${idx}/motion/type`, message: `Unsupported motion "${motion.type}"`, severity: 'error' });
        }
      });
    }
    if (Array.isArray(visual.passes)) {
      (visual.passes as Record<string, unknown>[]).forEach((pass, idx) => {
        const kind = typeof pass.kind === 'string' ? pass.kind : '';
        if (!KNOWN_PASSES.has(kind)) {
          problems.push({ rule: 'VAL', path: `/visual/passes/${idx}/kind`, message: `Unsupported shader pass "${kind}"`, severity: 'error' });
        }
      });
    }
  }

  const hasErrors = problems.some((p) => p.severity === 'error');
  return {
    ok: !hasErrors && capabilities.playable,
    problems,
    capabilities,
    recipeId,
    schema,
  };
}
