// Expressive conformance probes (ADR-0033): for every Schema 5 field that a runtime should play and every
// recipe-addressable capability, the smallest recipe that uses it. `spec/conformance/expressive/probes.json` is written from
// this module; `ExpressiveConformanceTests.swift` runs it through the real compiler and records what each one changes in
// the plan. Nothing here decides a result: a field the compiler ignores is found by running it.
import { resolveRef } from './schema-paths.mjs';

const RED = '#ff3020', BLUE = '#2050ff';
const LAYER = {
  shape: 'spark', layer: 'light', count: 10, colors: ['#ffd040'], emitter: { type: 'point', at: [0.5, 0.5] },
  timing: { delay: [0.2, 0.4], life: [1, 1.4] }, size: [6, 9], velocity: { speed: [60, 120], angle: [0, 6.2] },
};
const HERO = { id: 'hero', emoji: '💥', at: [0.4, 0.5], scale: 2, start: 0, duration: 2.4 };
const FRIEND = { id: 'friend', emoji: '🐻', at: [0.75, 0.5], scale: 2, start: 0, duration: 2.4 };
const BASE = {
  format: 'halo-emoji.recipe', schema: 5, id: 'probe.base', meta: { name: 'Probe', origin: 'ai' }, characters: [HERO],
};
const TIMES = { acts: [{ id: 'mid', start: 0.5, end: 1.5 }], beats: [{ id: 'drop', t: 1 }] };
const BOOM = { id: 'hit', kind: 'interaction.action.celebrate', actor: 'hero', start: 0.75, duration: 0.5, emits: 'boom' };
const layerOf = (extra) => ({ ...BASE, visual: { layers: [{ ...LAYER, ...extra }] } });
const SQUARE = [[0.3, 0.4], [0.5, 0.3], [0.7, 0.4], [0.5, 0.6]], LINE = [[0.2, 0.5], [0.8, 0.5]];
const KEYS = [{ t: 0 }, { t: 1, at: [0.6, 0.4], ease: 'linear' }, { t: 2, at: [0.4, 0.6], ease: 'linear' }];
const FORCE = { id: 'swirl', anchor: [0.5, 0.5], strength: 1, vortices: [{ at: [0.5, 0.5], strength: 300, radius: 120 }] };
const FLASHES = { t: 0.3, color: RED, strength: 0.3, life: 0.3 };
/** Born on the moving hero, and slow enough that being carried along shows. */
const ANCHORED = { ...LAYER, emitter: { type: 'point', at: { character: 'hero' } }, velocity: { speed: [10, 30], angle: [0, 6.2] }, modifiers: { trail: [0, 0] } };
const curve = [[0.2, 0.4], [1.2, 1]];

export const CONTEXTS = {
  base: BASE,
  timeline: { ...BASE, timeline: TIMES, actions: [BOOM], visual: { layers: [LAYER] } },
  stage: { ...BASE, stage: { backdrop: { opacity: 0.5, color: '#101030' }, camera: { zoom: 1.1 } }, visual: { layers: [LAYER] }, audio: { tracks: [{ events: [{ t: 0.2, sound: 'boom' }] }] } },
  text: { ...BASE, visual: { text: { shape: 'spark', spawn: 'burst', hold: 'gentleBob', disperse: 'gravity' } } },
  layer: layerOf({}),
  area: layerOf({ emitter: { type: 'area', x: [0.2, 0.8], y: [0.3, 0.6] }, velocity: { x: [0, 10] } }),
  touch: { ...BASE, interaction: [{ on: 'tap', limit: 4, layer: { ...LAYER, emitter: { type: 'touch' } }, sound: 'pop', haptic: 0.5 }] },
  wave: layerOf({ motion: { type: 'wave', amplitude: [20, 10], frequency: [2, 3] } }),
  orbit: layerOf({ motion: { type: 'orbit', radius: [40, 80], spinRate: [2, 3] } }),
  spring: layerOf({ motion: { type: 'spring', to: [0.5, 0.3], stiffness: 60, damping: 6 } }),
  homing: layerOf({ motion: { type: 'homing', to: [0.5, 0.2], arcHeight: 60 } }),
  bounce: layerOf({ motion: { type: 'bounce', floor: 0.8, restitution: 0.5 }, forces: { gravity: 600 } }),
  figureEight: layerOf({ motion: { type: 'figureEight', radiusX: 60, radiusY: 30, rate: 3 } }),
  bezier: layerOf({ motion: { type: 'bezier', control1: [0.2, 0.3], control2: [0.8, 0.3], to: [0.7, 0.7] } }),
  gust: layerOf({ motion: { type: 'gust', strength: 200, rate: 2 } }),
  confetti: layerOf({ shape: 'confetti', layer: 'front', size: [12, 16] }),
  heart: layerOf({ shape: 'heart', count: 4, size: [60, 80] }),
  drift: layerOf({ emitter: { type: 'area', x: [0.2, 0.8], y: [0.3, 0.6] }, velocity: { x: [-30, 30], y: [-60, -20] } }),
  beam: layerOf({ shape: 'beam', count: 3, beam: { reach: 0.5 } }),
  strokeLayer: layerOf({ shape: 'stroke', count: 1, stroke: { points: LINE } }),
  sub: layerOf({ subEmitters: [{ trigger: 'onDeath', count: 5, shape: 'star' }] }),
  subInterval: layerOf({ subEmitters: [{ trigger: 'onInterval', interval: 0.2, count: 3, shape: 'star' }] }),
  force: { ...BASE, visual: { forceFields: [FORCE], layers: [{ ...LAYER, forceField: 'swirl' }] } },
  field: { ...BASE, visual: { fields: [{ layer: LAYER, wind: [40, 0] }], forceFields: [FORCE] } },
  accumulate: { ...BASE, visual: { environment: [{ kind: 'accumulate', layer: { ...LAYER, shape: 'flake', layer: 'front', forces: { gravity: 500 } } }], forceFields: [FORCE] } },
  frost: { ...BASE, visual: { environment: [{ kind: 'frost', edges: ['top'], reach: 80, density: 5 }] } },
  skyEnv: { ...BASE, visual: { environment: [{ kind: 'sky', strength: 0.6 }] } },
  branch: { ...BASE, visual: { shapes: [{ shape: 'branch', from: [0.5, 0.2], to: [0.5, 0.8], generations: 2 }] } },
  fragments: { ...BASE, visual: { shapes: [{ shape: 'fragments', at: [0.5, 0.5], radius: 80, cells: 8, release: 0.4 }] } },
  morph: { ...BASE, visual: { shapes: [{ shape: 'morph', points: LINE, target: SQUARE }] } },
  helix: { ...BASE, visual: { shapes: [{ shape: 'helix', from: [0.5, 0.2], to: [0.5, 0.8], turns: 3, amplitude: 40 }] } },
  bloomShape: { ...BASE, visual: { shapes: [{ shape: 'bloom', at: [0.5, 0.5], radius: 110, colors: ['#d81e62', '#ffb3cf'], life: 2 }] } },
  unfoldShape: { ...BASE, visual: { shapes: [{ shape: 'unfold', at: [0.5, 0.5], radius: 120, colors: ['#9db8e8', '#ffffff'], life: 2 }] } },
  ringShape: { ...BASE, visual: { shapes: [{ shape: 'ring', at: [0.5, 0.5], size: 100 }] } },
  pass: { ...BASE, stage: { backdrop: { opacity: 0.9, color: '#804020' } }, characters: [{ ...HERO, at: [0.3, 0.35], emoji: '🧩' }, FRIEND], visual: { layers: [LAYER], passes: [{ kind: 'ripple', at: [0.5, 0.5], radius: 100, strength: 1, start: 0.2, end: 1.8 }] } },
  washes: { ...BASE, visual: { washes: { vignettes: [FLASHES], flashes: [FLASHES], shakes: [{ t: 0.3, amplitude: 8, life: 0.4 }] } } },
  light: { ...BASE, characters: [{ ...HERO, emoji: '🗿' }, FRIEND], visual: { layers: [LAYER], lights: [{ id: 'key', at: [0.5, 0.5], color: '#ffffff', intensity: 1, radius: 160, start: 0.2, end: 1.6 }] } },
  keyed: { ...BASE, characters: [{ ...HERO, keyframes: KEYS }] },
  ghost: { ...BASE, characters: [{ ...HERO, keyframes: KEYS, ghost: {}, shadow: {} }] },
  pair: { ...BASE, characters: [HERO, FRIEND] },
  act: { ...BASE, characters: [HERO, FRIEND], actions: [{ id: 'go', kind: 'interaction.move.approach', actor: 'hero', target: 'friend', start: 0.4, duration: 0.8 }] },
  express: { ...BASE, expressions: [{ character: 'hero', expression: 'expression.happy.joy', start: 0.3, duration: 1 }] },
  fx: { ...BASE, characters: [HERO, FRIEND], fx: [{ fx: 'fx.impact.sparks', at: [0.5, 0.5], start: 0.3, duration: 1 }] },
  audioTrack: { ...BASE, audio: { tracks: [{ role: 'impact', events: [{ t: 0.4, sound: 'boom', gain: 0.6 }] }] } },
  audioCue: { ...BASE, audio: { cues: [{ t: 0.4, sound: 'boom', intensity: 0.6 }] } },
  haptic: { ...BASE, haptics: { tracks: [{ events: [{ t: 0.4, kind: 'impact', intensity: 0.6, duration: 0.5 }] }] } },
  hapticBeat: { ...BASE, haptics: { beats: [{ t: 0.4, kind: 'swell', intensity: 0.6, duration: 0.5 }] } },
  vary: { ...layerOf({ shape: 'star', count: 24, emitter: { type: 'area', x: [0.2, 0.8], y: [0.3, 0.6] }, velocity: { x: [-20, 20], y: [-60, -20] }, modifiers: { spin: [1, 2], sway: [10, 20], swayRate: [1, 2] } }), audio: { tracks: [{ events: [{ t: 0.4, sound: 'boom', gain: 0.6 }] }] } },
  solid: { ...BASE, visual: { colliders: [{ id: 'roof', kind: 'circle', at: [0.5, 0.65], radius: 60 }], layers: [{ ...LAYER, shape: 'drop', layer: 'front', count: 24, size: [10, 14], emitter: { type: 'area', x: [0.36, 0.64], y: [0.3, 0.35] }, velocity: { y: [80, 120] }, forces: { gravity: 600 }, collides: ['roof'] }] } },
  solidCapsule: { ...BASE, visual: { colliders: [{ id: 'roof', kind: 'capsule', at: [0.3, 0.6], to: [0.7, 0.7], radius: 20 }], layers: [{ ...LAYER, shape: 'drop', layer: 'front', count: 24, size: [10, 14], emitter: { type: 'area', x: [0.36, 0.64], y: [0.3, 0.35] }, velocity: { y: [80, 120] }, forces: { gravity: 600 }, collides: ['roof'] }] } },
  solidSlope: { ...BASE, visual: { colliders: [{ id: 'roof', kind: 'slope', at: [0.5, 0.65], angle: 0.3 }], layers: [{ ...LAYER, shape: 'drop', layer: 'front', count: 24, size: [10, 14], emitter: { type: 'area', x: [0.36, 0.64], y: [0.3, 0.35] }, velocity: { y: [80, 120] }, forces: { gravity: 600 }, collides: ['roof'] }] } },
  masked: { ...BASE, stage: { backdrop: { opacity: 0.8, color: '#101030' } }, visual: { masks: [{ id: 'hole', kind: 'circle', at: [0.5, 0.5], radius: 70 }], layers: [{ ...LAYER, shape: 'star', layer: 'front', count: 60, size: [16, 22], mask: 'hole' }] } },
  maskedPath: { ...BASE, stage: { backdrop: { opacity: 0.8, color: '#101030' } }, visual: { masks: [{ id: 'hole', kind: 'path', at: [0.5, 0.5], radius: 90, angle: 0.2, points: [[0, -1], [0.9, 0.7], [-0.9, 0.7]] }], layers: [{ ...LAYER, shape: 'star', layer: 'front', count: 60, size: [16, 22], mask: 'hole' }] } },
  maskedRing: { ...BASE, stage: { backdrop: { opacity: 0.8, color: '#101030' } }, visual: { masks: [{ id: 'hole', kind: 'ring', at: [0.5, 0.5], radius: 70, width: 40 }], layers: [{ ...LAYER, shape: 'star', layer: 'front', count: 60, size: [16, 22], mask: 'hole' }] } },
  pool: { ...BASE, visual: { liquids: [{ colors: ['#1060d0', '#a0e8ff'], surface: { level: 0.7 }, blobs: { count: 12, at: [0.5, 0.3], size: [10, 16], speed: [40, 120], angle: [0, 6.2], start: 0.2, life: 1.6 } }] } },
  rope: { ...BASE, visual: { chains: [{ look: 'rope', at: [0.5, 0.15], length: 260, angle: 0.5, width: 22, colors: [RED, BLUE] }] } },
  swung: { ...BASE, visual: { chains: [{ look: 'rope', at: [0.5, 0.15], length: 260, width: 22, pushes: [{ t: 0.5, angle: 0, speed: 600 }] }] } },
  bridge: { ...BASE, visual: { chains: [{ look: 'ribbon', at: [0.2, 0.3], to: [0.8, 0.3], length: 300, width: 22 }] } },
  tail: { ...BASE, visual: { chains: [{ look: 'tail', at: { character: 'hero', offset: [0.1, 0] }, length: 160, angle: -0.4, stiffness: 0.6, width: 24 }] } },
  hanging: { ...BASE, characters: [HERO, FRIEND], visual: { chains: [{ look: 'rope', at: [0.5, 0.15], carries: { character: 'friend' }, length: 200, angle: 0.5, width: 12 }] } },
  casting: { ...BASE, stage: { backdrop: { opacity: 1, color: '#c8c0b0' } }, characters: [{ ...HERO, emoji: '🗿' }, FRIEND], visual: { lights: [{ at: [0.2, 0.2], color: '#ffffff', intensity: 1.4, radius: 600, start: 0, end: 2.4, casts: true }] } },
  deep: { ...BASE, stage: { camera: { zoom: 1.5, panX: 0.08, depth: 0.8 } }, characters: [{ ...HERO, depth: 0.9 }, FRIEND], visual: { layers: [{ ...LAYER, modifiers: { depth: [0.1, 0.9] } }] } },
  focused: { ...BASE, stage: { camera: { focus: 0.9, aperture: 0.8 } }, characters: [{ ...HERO, depth: 0.9 }, FRIEND], visual: { layers: [{ ...LAYER, modifiers: { depth: [0.1, 0.9] } }] } },
  looped: { ...BASE, stage: { loop: { from: 0.4, to: 1.2, times: 3 } }, visual: { layers: [LAYER] } },
  ducked: { ...BASE, audio: { duck: {}, tracks: [{ role: 'ambient', events: [{ t: 0.1, sound: 'fire', gain: 0.8, loop: { until: 2 } }] }, { role: 'impact', events: [{ t: 0.8, sound: 'boom' }] }] } },
  hum: { ...BASE, audio: { tracks: [{ events: [{ t: 0.2, sound: 'fire', gain: 0.8, loop: { until: 1.8 }, curves: { gain: { curve: [[0.2, 0.2], [1.5, 1]] } } }] }] } },
  felt: { ...BASE, haptics: { tracks: [{ events: [{ t: 0.3, kind: 'rumble', intensity: 0.8, duration: 1, curves: { intensity: { curve: [[0.3, 0.2], [1.2, 1]] } } }] }] } },
  template: { ...BASE, templates: { burst: { fx: [{ fx: 'fx.impact.sparks', at: [0.5, 0.5], start: 0, duration: 0.8 }] } }, instances: [{ template: 'burst', start: 0.3 }] },
};

const L = '/visual/layers/0', C = '/characters/0', K = '/characters/0/keyframes/1', A = '/actions/0', X = '/fx/0', E = '/expressions/0';
/** `[recipe path, context, JSON pointer, value A, value B, optional extra sets]`: A and B must play differently. */
const ON_CONTACT = { '/audio': { tracks: [{ events: [{ t: { on: 'contact' }, sound: 'pop' }] }] } };
const WAG = { '/visual/chains/0/wag': { amplitude: 1, rate: 1 } }, PUSH = { '/visual/chains/0/pushes': [{ t: 0.5, angle: 3, speed: 700 }] };
const FIELD_ROWS = [
  // stage, timeline, quality, variation
  ['stage.space', 'stage', '/stage/space', 'intimate', 'cathedral'],
  ['stage.loop', 'stage', '/stage/loop', 'once', { from: 0.4, to: 1.2, times: 3 }],
  ['stage.loop.from', 'looped', '/stage/loop/from', 0.4, 0.6],
  ['stage.loop.to', 'looped', '/stage/loop/to', 1, 1.4],
  ['stage.loop.times', 'looped', '/stage/loop/times', 2, 4],
  ['stage.backdrop.opacity', 'stage', '/stage/backdrop/opacity', 0.2, 0.8],
  ['stage.backdrop.color', 'stage', '/stage/backdrop/color', RED, BLUE],
  ['stage.backdrop.holdEnd', 'stage', '/stage/backdrop/holdEnd', 0.5, 2],
  ...['zoom', 'panX', 'panY', 'roll', 'chromaticAberration'].map((k) => [`stage.camera.${k}`, 'stage', `/stage/camera/${k}`, 0.9, 1.3]),
  ['stage.camera.depth', 'deep', '/stage/camera/depth', 0, 1],
  ['stage.camera.focus', 'focused', '/stage/camera/focus', 0.1, 0.9],
  ['stage.camera.aperture', 'focused', '/stage/camera/aperture', 0, 1],
  ['timeline.acts[].start', 'timeline', '/timeline/acts/0/start', 0.2, 0.9, { [`${L}/timing/start`]: { act: 'mid', u: 0 } }],
  ['timeline.acts[].end', 'timeline', '/timeline/acts/0/end', 1.2, 1.9, { [`${L}/timing/start`]: { act: 'mid', u: 1 } }],
  ['timeline.beats[].t', 'timeline', '/timeline/beats/0/t', 0.3, 1.1, { [`${L}/timing/start`]: { at: 'drop' } }],
  ['timeline.tempo.bpm', 'timeline', '/timeline/tempo/bpm', 120, 60, { '/timeline/tempo': { bpm: 120 }, [`${L}/timing/start`]: { beat: 2 } }],
  ['timeline.tempo.offset', 'timeline', '/timeline/tempo/offset', 0, 0.5, { '/timeline/tempo': { bpm: 120 }, [`${L}/timing/start`]: { beat: 2 } }],
  ['timeline.remap', 'timeline', '/timeline/remap', null, [[0, 0], [1, 0.5], [2, 2]]],
  ['quality.poster', 'base', '/quality/poster', 0.4, 1.4, { '/quality': {} }],
  ['quality.minimumTier', 'layer', '/quality/minimumTier', 'mobile', 'experimental', { '/quality': {} }],
  ...[['profile', 'fire', 'celebration'], ['energy', [0.8, 0.82], [1.2, 1.22]], ['eventJitter', 0, 0.2], ['hue', 0, 15], ['warmth', 0, 0.15],
    ['wind', 0, 60], ['flicker', 0, 0.3], ['invariant', [], ['color', 'energy', 'wind', 'performance']], ['pitch', 0, 0.12], ['timing', 0, 0.03], ['gain', 0, 0.2]]
    .map(([k, a, b]) => [`variation.${k}`, 'vary', `/variation/${k}`, a, b, { '/variation': {} }]),
  ['variation.flickerRate', 'vary', '/variation/flickerRate', 0.5, 4, { '/variation': { flicker: 0.3 } }],
  ...[['turn', 0, 8], ['spin', false, true], ['spinJitter', 0, 0.25], ['tempo', 0, 0.15], ['thin', 0, 0.12], ['rock', 0, 0.3], ['scale', 0, 0.05], ['mirror', false, true]]
    .map(([k, a, b]) => [`variation.performance.${k}`, 'vary', `/variation/performance/${k}`, a, b, { '/variation': { performance: {} }, '/characters/0/rotation': 30 }]),
  // message
  ...[['profile', 'fireworks', 'snowfall'], ['shape', 'spark', 'heart'], ['spawn', 'burst', 'fountain'], ['hold', 'gentleBob', 'heatRise'], ['disperse', 'gravity', 'floatUp'],
    ['colors', [RED], [BLUE]], ['additive', true, false], ['minBackdrop', 0, 0.8], ['position', 'top', 'bottom'], ['anchorY', 0.3, 0.7], ['delay', 0, 1]]
    .map(([k, a, b]) => [`visual.text.${k}`, 'text', `/visual/text/${k}`, a, b, { '@message': 'HELLO' }]),
  ['visual.text.backdropColor', 'text', '/visual/text/backdropColor', RED, BLUE, { '/visual/text/minBackdrop': 0.6, '@message': 'HELLO' }],
  // colliders, masks and liquids
  ['visual.colliders[].kind', 'solid', '/visual/colliders/0', { id: 'roof', kind: 'circle', at: [0.5, 0.65], radius: 60 }, { id: 'roof', kind: 'capsule', at: [0.5, 0.65], to: [0.7, 0.65], radius: 60 }],
  ...[['at', 'solid', [0.4, 0.6], [0.6, 0.6]], ['to', 'solidCapsule', [0.7, 0.5], [0.7, 0.9]], ['radius', 'solid', 30, 120], ['angle', 'solidSlope', -0.5, 0.5], ['bounce', 'solid', 0, 1], ['friction', 'solidSlope', 0, 1],
    ['absorb', 'solid', false, true], ['start', 'solid', 0, 1.2], ['end', 'solid', 0.5, 2]]
    .map(([k, ctx, a, b, set]) => [`visual.colliders[].${k}`, ctx, `/visual/colliders/0/${k}`, a, b, set]),
  ...[['kind', 'masked', 'circle', 'edge'], ['at', 'masked', [0.4, 0.5], [0.6, 0.5]], ['radius', 'masked', 30, 120], ['width', 'maskedRing', 10, 80], ['angle', 'maskedPath', 0, 1], ['points', 'maskedPath', [[0, -1], [0.9, 0.7], [-0.9, 0.7]], [[0, -0.5], [0.9, 0.2], [-0.2, 1]]],
    ['soft', 'masked', 0, 60], ['keep', 'masked', 'inside', 'outside'], ['start', 'masked', 0, 1], ['end', 'masked', 0.4, 2]].map(([k, ctx, a, b]) => [`visual.masks[].${k}`, ctx, `/visual/masks/0/${k}`, a, b]),
  ['visual.layers[].mask', 'masked', `${L}/mask`, null, 'hole'],
  ['visual.layers[].collides', 'solid', `${L}/collides`, null, ['roof']],
  ['visual.layers[].subEmitters[].collides', 'solid', `${L}/subEmitters/0/collides`, null, ['roof'], { [`${L}/collides`]: null, [`${L}/subEmitters`]: [{ trigger: 'onInterval', interval: 0.15, count: 4, shape: 'star', size: [10, 14], life: [0.8, 1], gravity: 600 }] }],
  ['visual.shapes[].mask', 'bloomShape', '/visual/shapes/0/mask', null, 'hole', { '/visual/masks': [{ id: 'hole', kind: 'circle', at: [0.55, 0.5], radius: 60 }] }],
  ['fx[].mask', 'fx', `${X}/mask`, null, 'hole', { '/visual': { masks: [{ id: 'hole', kind: 'circle', at: [0.55, 0.5], radius: 40 }] } }],
  ['characters[].mask', 'base', `${C}/mask`, null, 'hole', { '/visual': { masks: [{ id: 'hole', kind: 'circle', at: [0.45, 0.5], radius: 50 }] } }],
  ['characters[].depth', 'deep', `${C}/depth`, 0.2, 0.9],
  ['visual.lights[].casts', 'casting', '/visual/lights/0/casts', false, true],
  ...[['colors', ['#1060d0'], ['#d04010']], ['opacity', 0.3, 1], ['refraction', 0, 1], ['thickness', 0, 1], ['surface.level', 0.5, 0.8], ['surface.x', [0, 1], [0.3, 0.7]], ['surface.amplitude', 0, 30], ['surface.wavelength', 60, 400],
    ['blobs.count', 4, 20], ['blobs.at', [0.3, 0.3], [0.7, 0.3]], ['blobs.spread', 0, 60], ['blobs.speed', [0, 5], [200, 300]], ['blobs.angle', [0, 0.2], [3, 3.2]], ['blobs.size', [4, 6], [20, 24]], ['blobs.gravity', 100, 1200], ['blobs.drag', 0, 5],
    ['blobs.start', 0.1, 1], ['blobs.over', 0, 1.5], ['blobs.life', 0.3, 2, { '/visual/liquids/0/surface': null }], ['impacts[].t', 0.3, 1.2], ['impacts[].at', [0.2, 0.7], [0.8, 0.7]], ['impacts[].strength', 2, 60], ['layer', 'back', 'front', { '/visual/liquids/0/surface/level': 0.45 }],
    ['collides', null, ['rock'], { '/visual/colliders': [{ id: 'rock', kind: 'circle', at: [0.5, 0.5], radius: 50 }] }], ['mask', null, 'hole', { '/visual/masks': [{ id: 'hole', kind: 'circle', at: [0.5, 0.6], radius: 90 }] }], ['start', 0, 1], ['end', 1, 2.2]]
    .map(([k, a, b, set]) => [`visual.liquids[].${k}`, 'pool', `/visual/liquids/0/${k.replace('impacts[]', 'impacts/0').replaceAll('.', '/')}`, a, b, k.startsWith('impacts') ? { '/visual/liquids/0/impacts': [{ t: 0.4, at: [0.5, 0.7], strength: 30 }] } : set]),
  // jointed bodies
  ...[['look', 'rope', 'ribbon', 'links'], ['at', 'rope', [0.3, 0.2], [0.7, 0.2]], ['to', 'bridge', [0.6, 0.3], [0.8, 0.5]], ['carries.character', 'hanging', 'hero', 'friend'],
    ['carries.offset', 'hanging', [0, 0], [0.08, -0.02]], ['length', 'rope', 100, 300], ['links', 'rope', 2, 24], ['angle', 'rope', 0.2, 2.6], ['gravity', 'rope', -600, 900], ['drag', 'rope', 0, 8], ['stiffness', 'tail', 0.1, 1],
    ['wag.amplitude', 'tail', 0.1, 1.2, WAG], ['wag.rate', 'tail', 0.4, 3, WAG],  ['pushes[].t', 'rope', 0.2, 1.2, PUSH], ['pushes[].angle', 'rope', 0, 3, PUSH], ['pushes[].speed', 'rope', 50, 900, PUSH], ['release', 'rope', null, 0.6], ['forceField', 'rope', null, 'gale', { '/visual/forceFields': [{ id: 'gale', wind: [300, 0], coupling: 4 }] }],
    ['collides', 'rope', null, ['rock'], { '/visual/colliders': [{ id: 'rock', kind: 'circle', at: [0.5, 0.35], radius: 60 }] }], ['colors', 'rope', [RED], [BLUE]], ['width', 'rope', 4, 40], ['taper', 'rope', 0, 1],
    ['layer', 'tail', 'back', 'front', { '/visual/chains/0/at/offset': [0, 0] }], ['mask', 'rope', null, 'hole', { '/visual/masks': [{ id: 'hole', kind: 'circle', at: [0.6, 0.25], radius: 50 }] }], ['start', 'rope', 0, 1], ['end', 'rope', 0.8, 2.2]]
    .map(([k, ctx, a, b, set]) => [`visual.chains[].${k}`, ctx, `/visual/chains/0/${k.replace('[]', '/0').replaceAll('.', '/')}`, a, b, set]),
  // layers
  ['visual.glyphs', 'layer', '/visual/glyphs', ['🌸'], ['🍀'], { [`${L}/shape`]: 'glyph', [`${L}/layer`]: 'front', [`${L}/modifiers`]: { trail: [0, 0] } }],
  ['visual.layers[].shape', 'layer', `${L}/shape`, 'spark', 'star'],
  ['visual.layers[].layer', 'layer', `${L}/layer`, 'light', 'front', { [`${L}/shape`]: 'star' }],
  ['visual.layers[].count', 'layer', `${L}/count`, 6, 30],
  ['visual.layers[].fixedCount', 'layer', `${L}/fixedCount`, false, true, { '@intensity': 'epic' }],
  ['visual.layers[].colors', 'layer', `${L}/colors`, [RED], [BLUE]],
  ['visual.layers[].size', 'layer', `${L}/size`, [2, 3], [20, 30]],
  ['visual.layers[].material', 'layer', `${L}/material`, null, 'ember'],
  ['visual.layers[].stretch', 'layer', `${L}/stretch`, 0, 4],
  ['visual.layers[].forceField', 'force', `${L}/forceField`, null, 'swirl'],
  ['visual.layers[].glyphs', 'layer', `${L}/glyphs`, ['🌸'], ['🍀'], { [`${L}/shape`]: 'glyph', [`${L}/layer`]: 'front' }],
  ['visual.layers[].timing.start', 'layer', `${L}/timing/start`, 0.1, 1],
  ['visual.layers[].timing.delay', 'layer', `${L}/timing/delay`, [0, 0.1], [1, 1.2]],
  ['visual.layers[].timing.life', 'layer', `${L}/timing/life`, [0.4, 0.5], [1.8, 2]],
  ['visual.layers[].emitter[area].x', 'area', `${L}/emitter/x`, [0, 0.1], [0.8, 0.9]],
  ['visual.layers[].emitter[area].y', 'area', `${L}/emitter/y`, [0, 0.1], [0.8, 0.9]],
  ['visual.layers[].emitter[point].at', 'layer', `${L}/emitter/at`, [0.2, 0.2], [0.8, 0.8]],
  ['visual.layers[].emitter[point].follow', 'keyed', `${L}/emitter/follow`, false, true, { '/visual': { layers: [ANCHORED] } }],
  ['visual.layers[].emitter[point].offsetX', 'layer', `${L}/emitter/offsetX`, [0, 0], [50, 80]],
  ['visual.layers[].emitter[point].offsetY', 'layer', `${L}/emitter/offsetY`, [0, 0], [50, 80]],
  ['visual.layers[].emitter[touch].offsetX', 'touch', '/interaction/0/layer/emitter/offsetX', [0, 0], [50, 80]],
  ['visual.layers[].emitter[touch].offsetY', 'touch', '/interaction/0/layer/emitter/offsetY', [0, 0], [50, 80]],
  ['visual.layers[].velocity.x', 'area', `${L}/velocity`, { x: [-20, 0] }, { x: [100, 200] }],
  ['visual.layers[].velocity.y', 'area', `${L}/velocity`, { y: [-20, 0] }, { y: [100, 200] }],
  ['visual.layers[].velocity.speed', 'layer', `${L}/velocity/speed`, [0, 10], [200, 300]],
  ['visual.layers[].velocity.angle', 'layer', `${L}/velocity/angle`, [0, 0.1], [3, 3.2]],
  ['visual.layers[].forces.gravity', 'layer', `${L}/forces`, { gravity: -200 }, { gravity: 600 }],
  ['visual.layers[].forces.drag', 'layer', `${L}/forces`, { drag: 0 }, { drag: 4 }],
  ...[['wave', 'amplitude', [5, 5], [60, 40]], ['wave', 'frequency', [1, 1], [6, 7]], ['wave', 'glide.plate', 'leaf', 'petal', { glide: { plate: 'leaf', every: 2 } }],
    ['wave', 'glide.every', 1, 3, { glide: { plate: 'leaf', every: 2 } }], ['orbit', 'radius', [10, 20], [90, 120]], ['orbit', 'spinRate', [1, 1], [6, 7]],
    ['spring', 'to', [0.2, 0.2], [0.8, 0.8]], ['spring', 'stiffness', 10, 150], ['spring', 'damping', 1, 20],
    ['homing', 'to', [0.2, 0.2], [0.8, 0.8]], ['homing', 'arcHeight', -200, 200], ['bounce', 'floor', 0.6, 0.9], ['bounce', 'restitution', 0.1, 0.9],
    ['figureEight', 'center', [0.2, 0.2], [0.8, 0.8]], ['figureEight', 'radiusX', 20, 150], ['figureEight', 'radiusY', 20, 150], ['figureEight', 'rate', 1, 8],
    ['bezier', 'control1', [0.1, 0.1], [0.9, 0.9]], ['bezier', 'control2', [0.1, 0.1], [0.9, 0.9]], ['bezier', 'to', [0.1, 0.1], [0.9, 0.9]],
    ['gust', 'strength', 50, 900], ['gust', 'rate', 1, 8], ['gust', 'lag', 0, 1]]
    .map(([m, k, a, b, extra]) => [`visual.layers[].motion[${m}].${k}`, m, `${L}/motion/${k.replace('.', '/')}`, a, b,
      extra ? { [`${L}/motion/glide`]: extra.glide, [`${L}/shape`]: 'confetti', [`${L}/layer`]: 'front' } : undefined]),
  ...[['trail', [0.02, 0.03], [0.3, 0.4], 'layer'], ['spin', [0, 0], [4, 6], 'confetti'], ['flip', [0, 0], [4, 6], 'confetti'], ['sway', [0, 0], [30, 50], 'layer'], ['phase', [0, 0], [2, 3], 'confetti'],
    ['bob', 0, 20, 'layer'], ['twinkle', false, true, 'layer'], ['beats', [0.2], [0.2, 0.6, 1], 'heart'], ['orient', false, true, 'confetti'], ['depth', 0, 1, 'layer']]
    .map(([k, a, b, ctx]) => [`visual.layers[].modifiers.${k}`, ctx, `${L}/modifiers/${k}`, a, b, { [`${L}/modifiers`]: {} }]),
  ['visual.layers[].modifiers.facing', 'drift', `${L}/modifiers/facing`, false, true, { [`${L}/shape`]: 'glyph', [`${L}/layer`]: 'front', [`${L}/glyphs`]: ['🐟'], [`${L}/modifiers`]: {} }],
  ['visual.layers[].modifiers.swayRate', 'layer', `${L}/modifiers/swayRate`, [1, 1], [6, 6], { [`${L}/modifiers`]: { sway: [30, 30] } }],
  ['visual.layers[].beam.reach', 'beam', `${L}/beam/reach`, 0.15, 0.8],
  ['visual.layers[].beam.lit', 'beam', `${L}/beam/lit`, false, true, { '/visual/layers/1': { ...LAYER, shape: 'spark', material: 'dust', count: 60, size: [8, 12] } }],
  ['visual.layers[].stroke.points', 'strokeLayer', `${L}/stroke/points`, LINE, SQUARE],
  ['visual.layers[].stroke.segment', 'strokeLayer', `${L}/stroke/segment`, 0, 0.3],
  ['visual.layers[].stroke.solid', 'strokeLayer', `${L}/stroke/solid`, false, true],
  ['visual.layers[].curves.sizeOverLife', 'layer', `${L}/curves`, {}, { sizeOverLife: [[0, 0.2], [1, 3]] }],
  ['visual.layers[].curves.opacityOverLife', 'layer', `${L}/curves`, {}, { opacityOverLife: [[0, 0], [1, 1]] }],
  ['visual.layers[].curves.colorOverLife', 'layer', `${L}/curves`, {}, { colorOverLife: [[0, RED], [1, BLUE]] }],
  ['visual.layers[].curves.emissionRate', 'layer', `${L}/curves`, {}, { emissionRate: [[0, 1], [1, 0]] }],
  ...[['trigger', 'onDeath', 'onInterval'], ['count', 2, 12], ['shape', 'star', 'heart'], ['layer', 'light', 'front'], ['colors', [RED], [BLUE]], ['speed', [10, 20], [300, 400]],
    ['angle', [0, 0.1], [3, 3.1]], ['life', [0.2, 0.3], [0.8, 0.9]], ['size', [2, 3], [12, 16]], ['gravity', 0, 900], ['drag', 0, 6], ['trail', [0.01, 0.02], [0.3, 0.4]], ['material', null, 'ember'], ['stretch', 0, 6]]
    .map(([k, a, b]) => [`visual.layers[].subEmitters[].${k}`, 'sub', `${L}/subEmitters/0/${k}`, a, b, k === 'trail' || k === 'material' || k === 'stretch' ? { [`${L}/subEmitters/0/shape`]: 'spark' } : undefined]),
  ['visual.layers[].subEmitters[].curves', 'sub', `${L}/subEmitters/0/curves`, null, { sizeOverLife: [[0, 0.2], [1, 3]] }],
  ['visual.layers[].subEmitters[].glyphs', 'sub', `${L}/subEmitters/0/glyphs`, ['🌸'], ['🍀'], { [`${L}/subEmitters/0/shape`]: 'glyph', [`${L}/subEmitters/0/layer`]: 'front' }],
  ['visual.layers[].subEmitters[].forceField', 'sub', `${L}/subEmitters/0/forceField`, null, 'swirl', { '/visual/forceFields': [FORCE] }],
  ['visual.layers[].subEmitters[].subEmitters', 'sub', `${L}/subEmitters/0/subEmitters`, null, [{ trigger: 'onDeath', count: 3, shape: 'star' }]],
  ['visual.layers[].subEmitters[].interval', 'subInterval', `${L}/subEmitters/0/interval`, 0.1, 0.5],
  // force fields, flow fields
  ...[['forceFields[]', 'force', '/visual/forceFields/0'], ['fields[]', 'field', '/visual/fields/0'], ['environment[].then', 'accumulate', '/visual/environment/0/then'],
    ['shapes[].then', 'fragments', '/visual/shapes/0/then']].flatMap(([id, ctx, at]) => {
    const extra = id.endsWith('then') ? { [at]: {} } : {};
    return [
      ['curl.scale', { scale: 30, strength: 200 }, { scale: 200, strength: 200 }, 'curl'], ['curl.strength', { scale: 90, strength: 50 }, { scale: 90, strength: 600 }, 'curl'],
      ['curl.evolve', { scale: 90, strength: 300, evolve: 0 }, { scale: 90, strength: 300, evolve: 3 }, 'curl'],
      ['vortices[].at', [{ at: [0.2, 0.2], strength: 300, radius: 120 }], [{ at: [0.8, 0.8], strength: 300, radius: 120 }], 'vortices'],
      ['vortices[].strength', [{ at: [0.5, 0.5], strength: 100, radius: 120 }], [{ at: [0.5, 0.5], strength: 600, radius: 120 }], 'vortices'],
      ['vortices[].radius', [{ at: [0.5, 0.5], strength: 300, radius: 20 }], [{ at: [0.5, 0.5], strength: 300, radius: 240 }], 'vortices'],
      ['vortices[].inflow', [{ at: [0.5, 0.5], strength: 300, radius: 120, inflow: 0 }], [{ at: [0.5, 0.5], strength: 300, radius: 120, inflow: 1 }], 'vortices'],
      ['attractors[].at', [{ at: [0.2, 0.2], strength: 900, radius: 120 }], [{ at: [0.8, 0.8], strength: 900, radius: 120 }], 'attractors'],
      ['attractors[].strength', [{ at: [0.5, 0.3], strength: -900, radius: 0.5 }], [{ at: [0.5, 0.3], strength: 900, radius: 120 }], 'attractors'],
      ['attractors[].radius', [{ at: [0.5, 0.3], strength: 900, radius: 20 }], [{ at: [0.5, 0.3], strength: 900, radius: 240 }], 'attractors'],
      ['attractors[].capture', [{ at: [0.5, 0.5], strength: 3000, radius: 120 }], [{ at: [0.5, 0.5], strength: 3000, radius: 120, capture: 30 }], 'attractors'],
      ['wind', [0, 0], [400, 0], 'wind'], ['coupling', 0.2, 8, 'coupling'],
    ].map(([k, a, b, key]) => [`visual.${id}.${k}`, ctx, `${at}/${key}`, a, b,
      { ...extra, ...(id === 'forceFields[]' && /^(vortices|attractors)/.test(k) ? { [`${at}/anchor`]: null } : {}), ...(k === 'coupling' ? { [`${at}/wind`]: [300, 0] } : {}) }]);
  }),
  ['visual.forceFields[].anchor', 'force', '/visual/forceFields/0/anchor', [0.2, 0.2], [0.8, 0.8]],
  ['visual.forceFields[].strength', 'force', '/visual/forceFields/0/strength', 0.2, 3],
  ['visual.fields[].step', 'field', '/visual/fields/0/step', 0.01, 0.1],
  // environment
  ['visual.environment[].kind', 'frost', '/visual/environment/0/kind', 'frost', 'sky'],
  ['visual.environment[].ground', 'accumulate', '/visual/environment/0/ground', 0.6, 0.95],
  ['visual.environment[].edges', 'frost', '/visual/environment/0/edges', ['top'], ['left', 'right']],
  ['visual.environment[].reach', 'frost', '/visual/environment/0/reach', 30, 200],
  ['visual.environment[].density', 'frost', '/visual/environment/0/density', 2, 12],
  ['visual.environment[].colors', 'frost', '/visual/environment/0/colors', [RED], [BLUE]],
  ['visual.environment[].delay', 'frost', '/visual/environment/0/delay', 0.1, 1],
  ['visual.environment[].life', 'frost', '/visual/environment/0/life', 0.6, 2.4],
  ['visual.environment[].strength', 'skyEnv', '/visual/environment/0/strength', 0.2, 1],
  // grown shapes
  ['visual.shapes[].shape', 'helix', '/visual/shapes/0/shape', 'helix', 'branch'],
  ...[['colors', 'helix', [RED], [BLUE]], ['layer', 'helix', 'back', 'front'], ['delay', 'helix', 0.1, 1], ['life', 'helix', 0.5, 2], ['width', 'helix', 2, 12], ['from', 'helix', [0.2, 0.2], [0.8, 0.2]],
    ['to', 'helix', [0.2, 0.8], [0.8, 0.8]], ['turns', 'helix', 1, 6], ['amplitude', 'helix', 10, 100], ['generations', 'branch', 0, 4], ['kinks', 'branch', 3, 16], ['jitter', 'branch', 2, 60],
    ['spread', 'branch', 0.1, 1.2], ['draw', 'branch', 'bolt', 'stroke'], ['at', 'fragments', [0.2, 0.2], [0.8, 0.8]], ['radius', 'fragments', 30, 150], ['cells', 'fragments', 4, 24],
    ['sweep', 'fragments', [1, 0], [0, 1]], ['release', 'fragments', 0.2, 1.2], ['releaseSpan', 'fragments', 0, 0.8], ['points', 'morph', LINE, SQUARE], ['target', 'morph', SQUARE, LINE.slice().reverse()],
    ['size', 'ringShape', 40, 200], ['strength', 'ringShape', 0.2, 1]]
    .map(([k, ctx, a, b]) => [`visual.shapes[].${k}`, ctx, `/visual/shapes/0/${k}`, a, b, k === 'sweep' ? { '/visual/shapes/0/releaseSpan': 0.6 } : undefined]),
  ...[['blade', 'unfoldShape', 'feather', 'panel'], ['count', 'bloomShape', 5, 40], ['whorls', 'bloomShape', 1, 4], ['open', 'bloomShape', 0.1, 1], ['stagger', 'bloomShape', 0, 1.5], ['tilt', 'bloomShape', 0, 1.3],
    ['angle', 'unfoldShape', -1.5, 0.5], ['mirror', 'unfoldShape', false, true], ['flap', 'unfoldShape', 0, 0.6], ['flapRate', 'unfoldShape', 1, 5]]
    .map(([k, ctx, a, b]) => [`visual.shapes[].${k}`, ctx, `/visual/shapes/0/${k}`, a, b, k === 'flapRate' ? { '/visual/shapes/0/flap': 0.5 } : undefined]),
  ['visual.shapes[].identity', 'ringShape', '/visual/shapes/0/identity', false, true, { '@tier': 'mobile', '/visual/passes': [{ kind: 'lens', at: [0.5, 0.5], radius: 80, end: 1.5 }] }],
  // passes
  ...[['kind', 'ripple', 'swirl'], ['at', [0.2, 0.2], [0.8, 0.8]], ['radius', 40, 300], ['strength', 0.1, 1], ['width', 10, 120], ['start', 0.1, 1], ['end', 0.8, 2.2]]
    .map(([k, a, b]) => [`visual.passes[].${k}`, 'pass', `/visual/passes/0/${k}`, a, b]),
  ['visual.passes[].colors', 'pass', '/visual/passes/0/colors', [RED], [BLUE], { '/visual/passes/0/kind': 'tint' }],
  ['visual.passes[].target', 'pass', '/visual/passes/0/target', 'effect', 'timeline'],
  ['visual.passes[].identity', 'pass', '/visual/passes/1/identity', false, true, { '@tier': 'mobile', '/visual/passes/1': { kind: 'lens', at: [0.5, 0.5], radius: 80, end: 1.5 } }],
  ['visual.passes[].substitute', 'pass', '/visual/passes/0/substitute', null, 'rings', { '@shaders': false }],
  // washes and lights
  ...['vignettes', 'flashes'].flatMap((w) => [['t', 0.1, 1], ['color', RED, BLUE], ['strength', 0.1, 0.8], ['life', 0.1, 1]]
    .map(([k, a, b]) => [`visual.washes.${w}[].${k}`, 'washes', `/visual/washes/${w}/0/${k}`, a, b])),
  ...[['t', 0.1, 1], ['amplitude', 2, 20], ['life', 0.1, 1]].map(([k, a, b]) => [`visual.washes.shakes[].${k}`, 'washes', `/visual/washes/shakes/0/${k}`, a, b]),
  ...[['at', [0.3, 0.45], [0.8, 0.55]], ['color', RED, BLUE], ['intensity', 0.2, 2], ['radius', 60, 300], ['start', 0.1, 1], ['end', 0.8, 2], ['falloff', 0.5, 5], ['rim', 0, 2]]
    .map(([k, a, b]) => [`visual.lights[].${k}`, 'light', `/visual/lights/0/${k}`, a, b]),
  // characters
  ...[['emoji', '💥', '🌙'], ['at', [0.2, 0.2], [0.8, 0.8]], ['scale', 1, 3], ['rotation', 0, 60], ['opacity', 0.3, 1], ['facing', 'left', 'right'], ['start', 0, 0.8],
    ['duration', 1, 2.4], ['enter.style', 'none', 'bounce'], ['enter.duration', 0.1, 1], ['exit.style', 'none', 'pop'], ['exit.duration', 0.1, 1]]
    .map(([k, a, b]) => [`characters[].${k}`, 'base', `${C}/${k.replace('.', '/')}`, a, b, k.includes('.') ? { [`${C}/${k.split('.')[0]}`]: { style: k.startsWith('enter') ? 'pop' : 'fade' } } : undefined]),
  ['characters[].role', 'pair', `${C}/role`, 'lead', 'support'],
  ['characters[].zIndex', 'pair', `${C}/zIndex`, -4, 4, { '/characters/1/at': [0.5, 0.52] }],
  ['characters[].anchor', 'keyed', `${C}/anchor`, [0.5, 0.5], [0.5, 1], { [`${K}/rotation`]: 80 }],
  ['characters[].path', 'keyed', `${C}/path`, 'linear', 'smooth'],
  ...[['count', 1, 6], ['spacing', 0.02, 0.2], ['opacity', 0.1, 0.9], ['tint', RED, BLUE]].map(([k, a, b]) => [`characters[].ghost.${k}`, 'ghost', `${C}/ghost/${k}`, a, b]),
  ...[['ground', 0.6, 0.95], ['opacity', 0.1, 0.9]].map(([k, a, b]) => [`characters[].shadow.${k}`, 'ghost', `${C}/shadow/${k}`, a, b, { '/stage': { backdrop: { opacity: 1, color: '#e0e0e0' } } }]),
  ...[['t', 0.6, 1.4], ['at', [0.2, 0.2], [0.8, 0.8]], ['scale', 0.5, 2], ['scaleX', 0.5, 2], ['scaleY', 0.5, 2], ['rotation', 0, 80], ['opacity', 0.1, 1], ['flipX', false, true], ['emoji', '💥', '🌙'],
    ['skewX', 0, 1], ['skewY', 0, 1], ['glow', 0, 1], ['blur', 0, 1], ['wave', 0, 1], ['melt', 0, 1], ['bend', -1, 1], ['bulge', -1, 1], ['squash', -1, 1], ['wobble', 0, 1]]
    .map(([k, a, b]) => [`characters[].keyframes[].${k}`, 'keyed', `${K}/${k}`, a, b]),
  ['characters[].keyframes[].ease', 'keyed', `${K}/ease`, 'linear', 'easeInOut'],
  ['characters[].keyframes[].tint', 'keyed', `${K}/tint`, RED, BLUE, { [`${K}/tintAmount`]: 0.8 }],
  ['characters[].keyframes[].tintAmount', 'keyed', `${K}/tintAmount`, 0.1, 1, { [`${K}/tint`]: RED }],
  ['characters[].keyframes[].glowColor', 'keyed', `${K}/glowColor`, RED, BLUE, { [`${K}/glow`]: 1 }],
  ['characters[].keyframes[].squashAngle', 'keyed', `${K}/squashAngle`, 0, 0.8, { [`${K}/squash`]: 0.8 }],
  ['characters[].jiggle', 'keyed', `${C}/jiggle`, 0, 1],
  ['characters[].contact', 'pair', `${C}/contact`, 0, 1, { '/characters/1': { ...FRIEND, at: [0.6, 0.5], contact: 0 } }],
  ['characters[].keyframes[].swap', 'keyed', `${K}/swap`, 'cut', 'blend', { [`${K}/emoji`]: '🌙' }],
  // expressions
  ['expressions[].id', 'express', `${E}/id`, 'one', 'two'],
  ['expressions[].character', 'express', `${E}/character`, 'hero', 'friend', { '/characters/1': FRIEND }],
  ...[['expression', 'expression.happy.joy', 'expression.sad.crying'], ['start', 0.2, 1], ['duration', 0.5, 1.5], ['intensity', 0.2, 1], ['blendIn', 0, 0.6], ['blendOut', 0, 0.6], ['glyphSwap', null, '😀'], ['overlayEmoji', null, '💧'], ['acting', null, 1]]
    .map(([k, a, b]) => [`expressions[].${k}`, 'express', `${E}/${k}`, a, b]),
  // actions
  ['actions[].id', 'act', `${A}/id`, 'go', 'other'],
  ['actions[].kind', 'act', `${A}/kind`, 'interaction.move.approach', 'interaction.move.retreat'],
  ['actions[].actor', 'act', `${A}/actor`, 'hero', 'friend', { [`${A}/target`]: null, [`${A}/to`]: [0.5, 0.2] }],
  ['actions[].actors', 'act', `${A}/actors`, ['hero', 'friend'], ['hero', 'third'], { '/characters/2': { ...FRIEND, id: 'third', at: [0.6, 0.2] }, [A]: { kind: 'interaction.action.hug', actors: ['hero', 'friend'], start: 0.3, duration: 1 } }],
  ['actions[].target', 'act', `${A}/target`, null, 'friend'],
  ['actions[].from', 'act', `${A}/from`, null, 'friend', { [`${A}/kind`]: 'interaction.action.recoil', [`${A}/target`]: null, [`${C}/at`]: [0.6, 0.5] }],
  ['actions[].to', 'act', `${A}/to`, [0.2, 0.2], [0.8, 0.8], { [`${A}/target`]: null }],
  ...[['start', 0.2, 1], ['duration', 0.4, 1.2], ['intensity', 0.2, 1], ['distance', 0.05, 0.6], ['ease', 'linear', 'outBack'], ['persist', true, false], ['emitsAt', 0.1, 0.9]]
    .map(([k, a, b]) => [`actions[].${k}`, 'act', `${A}/${k}`, a, b, k === 'emitsAt' ? { [`${A}/emits`]: 'contact', ...ON_CONTACT } : k === 'distance' ? { [A]: { kind: 'interaction.move.retreat', actor: 'hero', target: 'friend', start: 0.3, duration: 1 } } : k === 'intensity' ? { [A]: { kind: 'interaction.action.attack', actor: 'hero', target: 'friend', start: 0.3, duration: 1 } } : undefined]),
  // fx
  ['fx[].id', 'fx', `${X}/id`, 'one', 'two'],
  ...[['fx', 'fx.impact.sparks', 'fx.fire.smoke'], ['at', [0.2, 0.2], [0.8, 0.8]], ['start', 0.2, 1], ['duration', 0.4, 1.6], ['intensity', 0.2, 1], ['scale', 0.5, 3], ['direction', 0, 3]]
    .map(([k, a, b]) => [`fx[].${k}`, 'fx', `${X}/${k}`, a, b]),
  ['fx[].colors', 'fx', `${X}/colors`, [RED], [BLUE], { [`${X}/fx`]: 'fx.celebration.confetti' }],
  ['fx[].layer', 'fx', `${X}/layer`, 'back', 'front', { [`${X}/fx`]: 'fx.fire.smoke' }],
  ['fx[].target', 'fx', `${X}/target`, [0.2, 0.2], [0.8, 0.8], { [`${X}/fx`]: 'fx.energy.lightning' }],
  // audio
  ['audio.gain', 'audioTrack', '/audio/gain', 0.2, 1],
  ['audio.motifs[].sound', 'audioTrack', '/audio/motifs', null, [{ sound: 'bell', notes: [[0.2, 1, 0.8], [0.4, 1.5, 0.8]] }]],
  ['audio.motifs[].x', 'audioTrack', '/audio/motifs', [{ sound: 'bell', x: 0.1, notes: [[0.2, 1, 0.8]] }], [{ sound: 'bell', x: 0.9, notes: [[0.2, 1, 0.8]] }]],
  ['audio.motifs[].notes', 'audioTrack', '/audio/motifs', [{ sound: 'bell', notes: [[0.2, 1, 0.8]] }], [{ sound: 'bell', notes: [[0.8, 2, 0.8]] }]],
  ...[['t', 0.1, 1], ['sound', 'boom', 'bell'], ['intensity', 0.2, 1], ['x', 0.1, 0.9], ['pitch', 0.5, 2]].map(([k, a, b]) => [`audio.cues[].${k}`, 'audioCue', `/audio/cues/0/${k}`, a, b]),
  ['audio.tracks[].role', 'ducked', '/audio/tracks/1/role', 'ambient', 'impact'],
  ['audio.tracks[].id', 'audioTrack', '/audio/tracks/0/id', 'one', 'two'],
  ...[['t', 0.1, 1], ['sound', 'boom', 'bell'], ['gain', 0.2, 1], ['gainJitter', 0, 0.25], ['pitch', 0.5, 2], ['timingJitter', 0, 0.03], ['x', 0.1, 0.9], ['variants[].sound', [{ sound: 'bell' }], [{ sound: 'gong' }], 'variants'],
    ['variants[].weight', [{ sound: 'bell', weight: 1 }, { sound: 'gong', weight: 0 }], [{ sound: 'bell', weight: 0 }, { sound: 'gong', weight: 1 }], 'variants'],
    ['envelope.attack', { attack: 0 }, { attack: 0.5 }, 'envelope'], ['envelope.release', { release: 0 }, { release: 0.5 }, 'envelope'], ['loop.until', { until: 0.8 }, { until: 1.8 }, 'loop'],
    ['loop.crossfade', { until: 1.8, crossfade: 0 }, { until: 1.8, crossfade: 0.2 }, 'loop']]
    .map(([k, a, b, key]) => [`audio.tracks[].events[].${k}`, 'audioTrack', `/audio/tracks/0/events/0/${key ?? k}`, a, b]),
  ['audio.tracks[].events[].at', 'hum', '/audio/tracks/0/events/0/at', [0.1, 0.5], [0.9, 0.5]],
  ...[['gain', 0.2, 1], ['pan', 0, 1], ['pitch', 0.5, 2], ['cutoff', 300, 6000]].map(([k, a, b]) => [`audio.tracks[].events[].curves.${k}`, 'hum', `/audio/tracks/0/events/0/curves/${k}`, a, b]),
  ...[['amount', 0.1, 1], ['attack', 0, 0.4], ['release', 0.05, 1.5]].map(([k, a, b]) => [`audio.duck.${k}`, 'ducked', `/audio/duck/${k}`, a, b]),
  // haptics
  ...[['intensity', 0.2, 1], ['sharpness', 0, 1]].map(([k, a, b]) => [`haptics.tracks[].events[].curves.${k}`, 'felt', `/haptics/tracks/0/events/0/curves/${k}`, a, b]),
  ['haptics.gain', 'haptic', '/haptics/gain', 0.2, 1],
  ...[['t', 0.1, 1], ['kind', 'tap', 'swell'], ['intensity', 0.2, 1], ['sharpness', 0.1, 1], ['duration', 0.1, 1]].map(([k, a, b]) => [`haptics.beats[].${k}`, 'hapticBeat', `/haptics/beats/0/${k}`, a, b]),
  ...[['t', 0.1, 1], ['kind', 'tap', 'swell'], ['style', 'soft', 'heavy'], ['intensity', 0.2, 1], ['sharpness', 0.1, 1], ['duration', 0.1, 1], ['timingJitter', 0, 0.03]]
    .map(([k, a, b]) => [`haptics.tracks[].events[].${k}`, 'haptic', `/haptics/tracks/0/events/0/${k}`, a, b]),
  // Required touch plays first; optional touch only while the comfort budget lasts, in order.
  ['haptics.tracks[].events[].optional', 'haptic', '/haptics/tracks/0/events/2/optional', false, true, { '/haptics/tracks/0/events': [
    { t: 0.2, kind: 'swell', intensity: 0.9, duration: 1 }, { t: 1.3, kind: 'pulse', intensity: 0.5, duration: 0.5, optional: true }, { t: 1.9, kind: 'rumble', intensity: 0.5, duration: 0.5 }] }],
  ['haptics.tracks[].events[].every', 'haptic', '/haptics/tracks/0/events/0/every', 0.1, 0.3, { '/haptics/tracks/0/events/0/kind': 'pattern', '/haptics/tracks/0/events/0/count': 4 }],
  ['haptics.tracks[].events[].count', 'haptic', '/haptics/tracks/0/events/0/count', 2, 6, { '/haptics/tracks/0/events/0/kind': 'pattern', '/haptics/tracks/0/events/0/every': 0.15 }],
  // gestures
  ...[['on', 'tap', 'drag'], ['sound', 'pop', 'bell'], ['soundIntensity', 0.2, 1], ['haptic', 0.1, 1], ['sharpness', 0.1, 1], ['limit', 2, 20]].map(([k, a, b]) => [`interaction[].${k}`, 'touch', `/interaction/0/${k}`, a, b]),
  // events
  ['fx[].emitsAt', 'fx', `${X}/emitsAt`, 0, 1, { [`${X}/emits`]: 'contact', ...ON_CONTACT }],
  // templates
  ['templates.*.fx', 'template', '/templates/burst/fx/0/fx', 'fx.impact.sparks', 'fx.fire.smoke'],
  ['templates.*.layers', 'template', '/templates/burst/layers', null, [LAYER]],
  ['templates.*.lights', 'template', '/templates/burst/lights', null, [{ at: [0.5, 0.5], color: RED, intensity: 1, radius: 90, start: 0, end: 0.4 }]],
  ['templates.*.washes', 'template', '/templates/burst/washes', null, { flashes: [FLASHES] }],
  ['templates.*.audio', 'template', '/templates/burst/audio', null, [{ t: 0, sound: 'boom' }]],
  ['templates.*.haptics', 'template', '/templates/burst/haptics', null, [{ t: 0, kind: 'tap' }]],
  ['templates.*.characters', 'template', '/templates/burst/characters', null, [FRIEND]],
  ['templates.*.expressions', 'template', '/templates/burst/expressions', null, [{ character: 'hero', expression: 'expression.happy.joy', start: 0.3, duration: 1 }]],
  ['templates.*.actions', 'template', '/templates/burst/actions', null, [{ kind: 'interaction.action.celebrate', actor: 'hero', start: 0.3, duration: 1 }]],
  ['templates.*.shapes', 'template', '/templates/burst/shapes', null, [{ shape: 'helix', from: [0.5, 0.2], to: [0.5, 0.8], turns: 3, amplitude: 40 }]],
  ['templates.*.passes', 'template', '/templates/burst/passes', null, [{ kind: 'ring', radius: 90, strength: 1, width: 8, start: 0.1, end: 1 }]],
  ['templates.*.camera', 'template', '/templates/burst/camera', null, { zoom: { curve: [[0, 1], [0.4, 1.3]] } }],
  ['instances[].repeat.count', 'template', '/instances/0/repeat/count', 2, 4, { '/instances/0/repeat': { count: 2, every: 0.3 } }],
  ['instances[].repeat.every', 'template', '/instances/0/repeat/every', 0.3, 0.6, { '/instances/0/repeat': { count: 3, every: 0.3 } }],
  ['instances[].repeat.gapScale', 'template', '/instances/0/repeat/gapScale', 1, 0.5, { '/instances/0/repeat': { count: 3, every: 0.3 } }],
  ['instances[].repeat.stagger', 'template', '/instances/0/repeat/stagger', [0, 0], [0.1, -0.05], { '/instances/0/repeat': { count: 3, every: 0.3 } }],
  ...[['template', 'burst', 'other', { '/templates/other': { fx: [{ fx: 'fx.fire.smoke', at: [0.5, 0.5], start: 0, duration: 0.8 }] } }], ['start', 0.1, 1], ['at', [0.2, 0.2], [0.8, 0.8]], ['scale', 0.5, 3], ['intensity', 0.2, 1], ['colors', [RED], [BLUE], { '/templates/burst/fx/0/fx': 'fx.celebration.confetti' }]]
    .map(([k, a, b, extra]) => [`instances[].${k}`, 'template', `/instances/0/${k}`, a, b, extra]),
];

// A layer nested in another block accepts every `layer` key; each key is probed once per host.
const NESTED_REFUSALS = new Set(['visual.fields[].layer.motion', 'visual.fields[].layer.forceField', 'visual.environment[].layer.motion', 'visual.environment[].layer.forceField',
  'visual.fields[].layer.beam', 'visual.fields[].layer.stroke', 'interaction[].layer.forceField', 'interaction[].layer.subEmitters',
  'interaction[].layer.mask', ...['visual.fields[]', 'visual.environment[]', 'interaction[]'].map((h) => `${h}.layer.collides`)]);
const EPIC = { '@intensity': 'epic' };
const NESTED = [
  ['visual.fields[].layer', 'field', '/visual/fields/0/layer'], ['visual.environment[].layer', 'accumulate', '/visual/environment/0/layer'], ['interaction[].layer', 'touch', '/interaction/0/layer'],
];
const FRONT = { layer: 'front' }, STAR = { shape: 'star' };
const NESTED_KEYS = [
  ['shape', 'star', 'heart', FRONT], ['layer', 'light', 'front', STAR], ['count', 4, 20], ['fixedCount', false, true, EPIC], ['colors', [RED], [BLUE]], ['emitter', { type: 'point', at: [0.2, 0.2] }, { type: 'point', at: [0.8, 0.7] }],
  ['velocity', { speed: [0, 5] }, { speed: [200, 300] }], ['timing', { delay: [0, 0.1], life: [0.4, 0.5] }, { delay: [0.6, 0.7], life: [1, 1.2] }], ['size', [3, 4], [20, 24]], ['forces', { gravity: 100 }, { gravity: 700 }],
  ['motion', null, { type: 'wave', amplitude: [40, 20], frequency: [2, 3] }], ['modifiers', {}, { twinkle: true, sway: [40, 60], trail: [0.4, 0.5] }, STAR], ['material', null, 'plasmaRing', { shape: 'ring', size: [40, 60] }], ['beam', null, { reach: 0.2 }, 'beam'], ['stroke', { points: LINE }, { points: SQUARE }, 'stroke'],
  ['curves', null, { sizeOverLife: [[0, 0.2], [1, 3]] }], ['stretch', 0, 5, { shape: 'shard', layer: 'front' }], ['forceField', null, 'swirl'], ['subEmitters', null, [{ trigger: 'onDeath', count: 5, shape: 'star' }]], ['glyphs', ['🌸'], ['🍀'], 'glyph'], ['mask', null, 'hole'], ['collides', null, ['roof']],
];
for (const [id, ctx, at] of NESTED) {
  for (const [k, a, b, how] of NESTED_KEYS) {
    if (k === 'mask' && !NESTED_REFUSALS.has(`${id}.${k}`)) { FIELD_ROWS.push([`${id}.${k}`, ctx, `${at}/${k}`, a, b, { '/visual/masks': [{ id: 'hole', kind: 'circle', at: [0.5, 0.5], radius: 30 }] }]); continue; }
    if (NESTED_REFUSALS.has(`${id}.${k}`)) continue;
    const extra = typeof how === 'string' ? { [`${at}/shape`]: how, [`${at}/layer`]: how === 'glyph' ? 'front' : 'light', ...(how === 'stroke' ? { [`${at}/count`]: 1 } : {}) }
      : how === EPIC || !how ? how : Object.fromEntries(Object.entries(how).map(([key, v]) => [`${at}/${key}`, v]));
    FIELD_ROWS.push([`${id}.${k}`, ctx, `${at}/${k}`, a, b, extra]);
  }
}

/** Uses the validator must refuse (`b`), with the rule that does: labels nothing defines, and layer keys a host cannot carry. */
const REFUSALS = [
  ['timeline.acts[].id', 'S3', 'timeline', '/timeline/acts/0/id', 'mid', 'other', { [`${L}/timing/start`]: { act: 'mid', u: 1 } }],
  ['timeline.beats[].id', 'S3', 'timeline', '/timeline/beats/0/id', 'drop', 'other', { [`${L}/timing/start`]: { at: 'drop' } }],
  ['visual.forceFields[].id', 'S3', 'force', '/visual/forceFields/0/id', 'swirl', 'other'],
  ['visual.colliders[].id', 'S3', 'solid', '/visual/colliders/0/id', 'roof', 'other'],
  ['visual.masks[].id', 'S3', 'masked', '/visual/masks/0/id', 'hole', 'other'],
  ['visual.colliders[].emits', 'S20', 'solid', '/visual/colliders/0/emits', 'contact', 'other', ON_CONTACT],
  ['interaction[].layer.mask', 'S5', 'touch', '/interaction/0/layer/mask', null, 'hole', { '/visual': { masks: [{ id: 'hole', kind: 'circle', at: [0.5, 0.5], radius: 60 }] } }],
  ...[['visual.fields[].layer', 'field', '/visual/fields/0/layer'], ['visual.environment[].layer', 'accumulate', '/visual/environment/0/layer'], ['interaction[].layer', 'touch', '/interaction/0/layer']]
    .map(([id, ctx, at]) => [`${id}.collides`, 'S5', ctx, `${at}/collides`, null, ['roof'], { '/visual/colliders': [{ id: 'roof', kind: 'circle', at: [0.5, 0.65], radius: 60 }] }]),
  ['visual.shapes[].name', 'S3', 'ringShape', '/visual/shapes/0/name', 'halo', 'other', { '/visual/passes': [{ kind: 'lens', radius: { ref: 'halo' }, end: 1.5 }] }],
  ['visual.passes[].name', 'S3', 'pass', '/visual/passes/0/name', 'front', 'other', { '/visual/passes/1': { kind: 'lens', radius: { ref: 'front' }, end: 1.5 } }],
  ['characters[].id', 'S19', 'fx', `${C}/id`, 'hero', 'other', { [`${X}/at`]: { character: 'hero' } }],
  ['actions[].emits', 'S20', 'act', `${A}/emits`, 'contact', 'other', ON_CONTACT],
  ['characters[].keyframes[].emits', 'S20', 'keyed', `${K}/emits`, 'contact', 'other', ON_CONTACT],
  ['fx[].emits', 'S20', 'fx', `${X}/emits`, 'contact', 'other', ON_CONTACT],
  ['visual.layers[].motion[bounce].emits', 'S20', 'bounce', `${L}/motion/emits`, 'contact', 'other', ON_CONTACT],
  ['visual.passes[].emits', 'S20', 'pass', '/visual/passes/0/emits', 'wave', 'other', { '/audio': { tracks: [{ events: [{ t: { on: 'wave.hero' }, sound: 'pop' }] }] } }],
  ...[['visual.forceFields[]', 'force', '/visual/forceFields/0'], ['visual.fields[]', 'field', '/visual/fields/0'], ['visual.shapes[].then', 'fragments', '/visual/shapes/0/then'], ['visual.environment[].then', 'accumulate', '/visual/environment/0/then']]
    .map(([id, ctx, at]) => [`${id}.attractors[].emits`, 'S20', ctx, `${at}/attractors/0/emits`, 'contact', 'other', { [`${at}/attractors`]: [{ at: [0.5, 0.5], strength: 900, radius: 90, capture: 20 }], ...ON_CONTACT }]),
  ['visual.layers[].entrance', 'S5', 'layer', `${L}/entrance`, null, 'pop'],
  ['visual.fields[].layer.entrance', 'S5', 'field', '/visual/fields/0/layer/entrance', null, 'pop'],
  ['visual.environment[].layer.entrance', 'S5', 'accumulate', '/visual/environment/0/layer/entrance', null, 'pop'],
  ['interaction[].layer.entrance', 'S5', 'touch', '/interaction/0/layer/entrance', null, 'pop'],
  ['visual.fields[].layer.beam', 'S5', 'field', '/visual/fields/0/layer/beam', null, { reach: 300 }],
  ['visual.fields[].layer.stroke', 'S5', 'field', '/visual/fields/0/layer/stroke', null, { points: LINE }],
  ...[['visual.fields[].layer', 'field', '/visual/fields/0/layer'], ['visual.environment[].layer', 'accumulate', '/visual/environment/0/layer']].flatMap(([id, ctx, at]) => [
    [`${id}.motion`, 'S5', ctx, `${at}/motion`, null, { type: 'wave', amplitude: [40, 20], frequency: [2, 3] }], [`${id}.forceField`, 'S5', ctx, `${at}/forceField`, null, 'swirl']]),
  ['interaction[].layer.forceField', 'S5', 'touch', '/interaction/0/layer/forceField', null, 'swirl', { '/visual': { forceFields: [FORCE] } }],
  ['interaction[].layer.subEmitters', 'S5', 'touch', '/interaction/0/layer/subEmitters', null, [{ trigger: 'onDeath', count: 5, shape: 'star' }]],
];
export const refusalProbes = () => REFUSALS.map(([id, rule, context, path, a, b, set]) => ({ id, rule, context, ...(set ? { set } : {}), path, a, b }));

/** Schema fields that no runtime is meant to play, and why. Every other field needs a probe. */
export const NON_RUNTIME = {
  '$schema': 'editor hint', format: 'document identity', schema: 'document identity', id: 'document identity', meta: 'attribution and discovery (ADR-0007, ADR-0032)', requires: 'negotiation before playback (S1, S14)',
  assets: 'reserved, always empty', signature: 'integrity (ADR-0006)', extensions: 'reserved', 'fx[].params': 'probed per declared parameter', 'actions[].params': 'probed per declared parameter',
  'visual.layers[].id': 'author label', 'visual.liquids[].id': 'author label', 'visual.lights[].id': 'author label', 'visual.layers[].motion[ballistic]': 'the default motion',
};
/** Labels and groupings: they name things, so changing one alone is expected to change nothing. */
export const LABEL_ONLY = new Set(['characters[].role', 'expressions[].id', 'actions[].id', 'fx[].id', 'audio.tracks[].id']);

export const fieldProbes = () => FIELD_ROWS.map(([id, context, path, a, b, set]) => ({ id, context, ...(set ? { set } : {}), path, a, b }));

/** Time references: `{at}`, `{act}` and `{on}` must play exactly like the seconds they name (all three are 1.0 here). */
const TIME_FIELDS = [
  ['characters[].start', 'base', `${C}/start`], ['characters[].keyframes[].t', 'keyed', `${K}/t`], ['expressions[].start', 'express', `${E}/start`],
  ['actions[].start', 'act', `${A}/start`], ['fx[].start', 'fx', `${X}/start`], ['visual.layers[].timing.start', 'layer', `${L}/timing/start`],
  ['visual.fields[].layer.timing.start', 'field', '/visual/fields/0/layer/timing/start'], ['visual.environment[].layer.timing.start', 'accumulate', '/visual/environment/0/layer/timing/start'],
  ['visual.environment[].delay', 'frost', '/visual/environment/0/delay'], ['visual.shapes[].delay', 'helix', '/visual/shapes/0/delay'], ['visual.shapes[].release', 'fragments', '/visual/shapes/0/release'],
  ['visual.passes[].start', 'pass', '/visual/passes/0/start'], ['visual.passes[].end', 'pass', '/visual/passes/0/end'],
  ['visual.washes.vignettes[].t', 'washes', '/visual/washes/vignettes/0/t'], ['visual.washes.flashes[].t', 'washes', '/visual/washes/flashes/0/t'], ['visual.washes.shakes[].t', 'washes', '/visual/washes/shakes/0/t'],
  ['visual.lights[].start', 'light', '/visual/lights/0/start'], ['visual.lights[].end', 'light', '/visual/lights/0/end'],
  ['audio.cues[].t', 'audioCue', '/audio/cues/0/t'], ['audio.tracks[].events[].t', 'audioTrack', '/audio/tracks/0/events/0/t'], ['audio.tracks[].events[].loop.until', 'audioTrack', '/audio/tracks/0/events/0/loop/until'],
  ['haptics.beats[].t', 'hapticBeat', '/haptics/beats/0/t'], ['haptics.tracks[].events[].t', 'haptic', '/haptics/tracks/0/events/0/t'],
  ['visual.colliders[].start', 'solid', '/visual/colliders/0/start'], ['visual.colliders[].end', 'solid', '/visual/colliders/0/end'], ['visual.masks[].start', 'masked', '/visual/masks/0/start'], ['visual.masks[].end', 'masked', '/visual/masks/0/end'],
  ['visual.liquids[].start', 'pool', '/visual/liquids/0/start'], ['visual.liquids[].end', 'pool', '/visual/liquids/0/end'], ['visual.liquids[].blobs.start', 'pool', '/visual/liquids/0/blobs/start'],
  ['visual.chains[].start', 'rope', '/visual/chains/0/start'], ['visual.chains[].end', 'rope', '/visual/chains/0/end'], ['visual.chains[].release', 'rope', '/visual/chains/0/release'],
  ['visual.chains[].pushes[].t', 'swung', '/visual/chains/0/pushes/0/t'], ['visual.chains[].length (curve time)', 'rope', '/visual/chains/0/length/curve/1/0'],
  ['audio.tracks[].events[].curves (curve time)', 'hum', '/audio/tracks/0/events/0/curves/gain/curve/1/0'], ['haptics.tracks[].events[].curves (curve time)', 'felt', '/haptics/tracks/0/events/0/curves/intensity/curve/1/0'],
  ['quality.poster', 'base', '/quality/poster'], ['instances[].start', 'template', '/instances/0/start'],
  ['stage.camera.zoom (curve time)', 'stage', '/stage/camera/zoom/curve/1/0'], ['visual.passes[].strength (curve time)', 'pass', '/visual/passes/0/strength/curve/1/0'], ['visual.lights[].intensity (curve time)', 'light', '/visual/lights/0/intensity/curve/1/0'],
];
const REFS = { beat: { at: 'drop' }, act: { act: 'mid', u: 0.5 }, event: { on: 'boom' } };
export const timeProbes = () => TIME_FIELDS.flatMap(([id, context, path]) => {
  const at = path.replace(/\/curve\/1\/0$/, '');
  const set = {
    '/timeline': TIMES, ...(context === 'act' ? { '/actions/1': { ...BOOM, actor: 'friend' } } : { '/actions': [BOOM] }), ...(id.endsWith('(curve time)') ? { [at]: { curve: [[0, 0.2], [0.5, 1], [2, 0.4]] } } : {}),
    ...(path === '/quality/poster' ? { '/quality': {} } : {}), ...(id.startsWith('audio.') && !id.includes('curves') ? { [`${path.replace(/\/(t|loop\/until)$/, '')}/x`]: 0.5 } : {}), ...(path.includes('/loop/') ? { '/audio/tracks/0/events/0/loop': {} } : {}),
  };
  return Object.entries(REFS).map(([form, ref]) => ({ id: `${id} {${form}}`, field: id, form, context, set, path, a: 1, b: ref, equal: true }));
});

const EASES = ['linear', 'easeIn', 'easeOut', 'easeInOut', 'outBack', 'anticipate', 'bounce', 'elastic', 'spring', 'steps', 'hold'];
/** Every `ease` the schema accepts, wherever it accepts one: all must differ from `linear`. */
export const easeProbes = (schema) => {
  const eases = resolveRef(schema, '#/$defs/ease').enum ?? EASES;
  const hosts = [
    ['characters[].keyframes[].ease', 'keyed', `${K}/ease`], ['actions[].ease', 'act', `${A}/ease`],
    ['stage.camera (curve ease)', 'stage', '/stage/camera/zoom/curve/1/2', { '/stage/camera/panX': 0.05, '/stage/camera/zoom': { curve: [[0, 1], [1, 2, 'linear']] } }],
    ['visual.lights[] (curve ease)', 'light', '/visual/lights/0/intensity/curve/1/2', { '/visual/lights/0/intensity': { curve: [[0, 0], [1, 2, 'linear']] } }],
    ['visual.passes[] (curve ease)', 'pass', '/visual/passes/0/strength/curve/1/2', { '/visual/passes/0/strength': { curve: [[0, 0], [1, 1, 'linear']] } }],
    ['visual.forceFields[] (curve ease)', 'force', '/visual/forceFields/0/strength/curve/1/2', { '/visual/forceFields/0/strength': { curve: [[0, 0], [1, 2, 'linear']] } }],
  ];
  return hosts.flatMap(([host, context, path, set]) => eases.filter((e) => e !== 'linear')
    .map((ease) => ({ id: `${host} ${ease}`, host, ease, context, ...(set ? { set } : {}), path, a: 'linear', b: ease,
      // The block the curve belongs to: when the plan with this ease equals the plan without the block, it was dropped.
      ...(path.includes('/curve/') ? { without: path.replace(/\/curve.*$/, '') } : {}) })));
};

/** The smallest use of each recipe-addressable capability: `b` uses it, `a` does not. `group` members must all differ. */
export function capabilityProbes(registry) {
  const out = [];
  const add = (id, context, path, a, b, set, group) => out.push({ id, context, ...(set ? { set } : {}), path, a, b, ...(group ? { group } : {}) });
  const tail = (id) => id.split('.').pop();
  const plain = { [`${L}/size`]: [24, 32], [`${L}/count`]: 6 };
  const materialHost = { combustion: 'flame', ember: 'spark', billow: 'smoke', paper: 'confetti', foil: 'confetti', dust: 'spark', defocus: 'flake', volumetricFire: 'flame', plasmaRing: 'ring', causticWater: 'drop', iceCrystal: 'shard', lightShaft: 'ray' };
  const actionExtras = { 'interaction.force.impulse': { params: { strength: 0.3 } } };
  const spaces = { '/audio': { tracks: [{ events: [{ t: 0.2, sound: 'boom' }] }] } };
  const motion = Object.fromEntries(['wave', 'orbit', 'spring', 'homing', 'bounce', 'figureEight', 'bezier', 'gust'].map((m) => [m, CONTEXTS[m].visual.layers[0].motion]));
  const modifier = Object.fromEntries(FIELD_ROWS.filter(([id]) => id.startsWith('visual.layers[].modifiers.')).map(([id, , , , b]) => [tail(id), b]));
  for (const c of registry.capabilities) {
    if (c.platforms.ios !== 'recipe' || c.deprecated || c.id.startsWith('shape.emblem')) continue; // emblems: schema 4 only (S18)
    const t = tail(c.id);
    switch (c.kind) {
      case 'shape': {
        const extra = t === 'stroke' ? { [`${L}/count`]: 1, [`${L}/stroke`]: { points: LINE } } : t === 'beam' ? { [`${L}/beam`]: { reach: 0.5 } } : t === 'glyph' ? { [`${L}/glyphs`]: ['🌸'] } : {};
        add(c.id, 'layer', `${L}`, null, { ...LAYER, shape: t === 'emblem' ? 'emblem.trophy' : t, layer: c.layers?.includes('light') ? 'light' : c.layers?.[0] ?? 'front' }, undefined, 'shape');
        out.at(-1).b = Object.entries({ ...plain, ...extra }).reduce((l, [p, v]) => ({ ...l, [p.slice(L.length + 1)]: v }), out.at(-1).b);
        break;
      }
      case 'shape-variant': {
        const [, kind] = c.id.split('.');
        const layer = registry.capabilities.find((s) => s.id === `shape.${kind}`).layers;
        add(c.id, 'layer', L, null, { ...LAYER, size: [24, 32], count: 6, shape: `${kind}.${t}`, layer: layer.includes('front') ? 'front' : layer[0] }, undefined, `shape.${kind}`);
        break;
      }
      case 'material': {
        const shape = materialHost[t] ?? 'smoke', layers = registry.capabilities.find((s) => s.id === `shape.${shape}`).layers;
        add(c.id, 'layer', `${L}/material`, null, t, { ...plain, [`${L}/shape`]: shape, [`${L}/layer`]: layers.includes('light') ? 'light' : layers[0], ...(t === 'dust' ? { [`${L}/count`]: 60, '/visual/layers/1': { ...LAYER, shape: 'beam', count: 3, beam: { reach: 0.5, lit: true } } } : {}) }, 'material');
        break;
      }
      case 'motion': {
        if (t === 'ballistic') add(c.id, 'layer', `${L}/velocity`, { speed: [0, 0] }, { speed: [200, 300], angle: [0, 6.2] }, undefined, 'motion');
        else add(c.id, 'layer', `${L}/motion`, null, motion[t], t === 'bounce' ? { [`${L}/forces`]: { gravity: 600 } } : undefined, 'motion');
        break;
      }
      case 'modifier':
        if (t === 'facing') { const row = FIELD_ROWS.find(([id]) => id === 'visual.layers[].modifiers.facing'); add(c.id, row[1], row[2], false, true, row[5], 'modifier'); break; }
        add(c.id, t === 'trail' || t === 'depth' ? 'layer' : t === 'beats' ? 'heart' : 'confetti', `${L}/modifiers/${t}`, null, modifier[t], { [`${L}/modifiers`]: t === 'swayRate' ? { sway: [30, 30] } : {}, ...(t === 'twinkle' ? { [`${L}/shape`]: 'star' } : {}) }, 'modifier'); break;
      case 'wash': {
        if (t === 'backdrop') add(c.id, 'layer', '/stage/backdrop', null, { opacity: 0.6, color: '#301040' }, { '/stage': {} });
        else add(c.id, 'layer', `/visual/washes`, null, { [t === 'vignette' ? 'vignettes' : t === 'flash' ? 'flashes' : 'shakes']: [t === 'shake' ? { t: 0.3, amplitude: 14, life: 0.6 } : { ...FLASHES, strength: 0.6, life: 1 }] });
        break;
      }
      case 'module': {
        if (t === 'field') add(c.id, 'base', '/visual/fields', null, [{ layer: { ...LAYER, size: [12, 16] }, vortices: [{ at: [0.5, 0.5], strength: 300, radius: 120 }] }], { '/visual': {} });
        else {
          const ctx = { branch: 'branch', fragments: 'fragments', morph: 'morph', helix: 'helix', ring: 'ringShape', bloom: 'bloomShape', unfold: 'unfoldShape', accumulate: 'accumulate', frost: 'frost', sky: 'skyEnv' }[t];
          const key = c.id.includes('.shapes.') ? 'shapes' : 'environment';
          add(c.id, 'base', `/visual/${key}`, null, CONTEXTS[ctx].visual[key], { '/visual': {} }, 'module');
        }
        break;
      }
      case 'pass': add(c.id, 'layer', '/visual/passes', null, [{ kind: t, at: [0.5, 0.5], radius: 160, strength: 0.8, width: 60, colors: ['#4060ff'], start: 0.1, end: 2.2 }], plain, 'pass'); break;
      case 'timeline': {
        const start = { acts: { act: 'mid', u: 1 }, beats: { at: 'drop' } }[t];
        if (start) add(c.id, 'timeline', `${L}/timing/start`, 0, start);
        else if (t === 'events') add(c.id, 'keyed', '/audio/tracks/0/events/0/t', 0, { on: 'contact' }, { [`${K}/emits`]: 'contact', ...ON_CONTACT });
        else if (t === 'tempo') add(c.id, 'timeline', '/timeline/tempo/bpm', 120, 60, { '/timeline/tempo': { bpm: 120 }, [`${L}/timing/start`]: { beat: 2 } });
        else if (t === 'remap') add(c.id, 'timeline', '/timeline/remap', null, [[0, 0], [1, 0.5], [2, 2]]);
        else add(c.id, 'light', '/visual/lights/0/intensity', 1, { curve: [[0, 0], [1, 2, 'easeOut']] });
        break;
      }
      case 'sound': add(c.id, 'audioTrack', '/audio/tracks/0/events/0', null, { t: 0.4, sound: t, gain: 0.6 }, undefined, 'sound'); break;
      case 'audio':
        if (t === 'motion') { add(c.id, 'hum', '/audio/tracks/0/events/0/curves', null, { gain: { curve: [[0.2, 0.2], [1.8, 1]] }, pan: { curve: [[0.2, 0], [1.8, 1]] } }); break; }
        if (t === 'ducking') { add(c.id, 'ducked', '/audio/duck', null, {}); break; }
        add(c.id, 'base', '/audio', null, CONTEXTS.audioTrack.audio); break;
      case 'acoustic-space': add(c.id, 'base', '/stage/space', t === 'outdoor' ? 'studio' : null, t, { '/stage': {}, ...spaces }, 'acoustic-space'); break;
      case 'haptic':
        if (c.id === 'haptics.curves') { add(c.id, 'felt', '/haptics/tracks/0/events/0/curves', null, { intensity: { curve: [[0.3, 0.1], [1.2, 1]] } }); break; }
        add(c.id, 'base', '/haptics', null, { tracks: [{ events: [{ t: 0.4, kind: t, intensity: 0.6, duration: 0.5, ...(t === 'pattern' ? { every: 0.12, count: 4 } : {}) }] }] }, undefined, 'haptic'); break;
      // An impact without a style is `medium`, so each style is measured against another one.
      case 'haptic-style': add(c.id, 'haptic', '/haptics/tracks/0/events/0/style', t === 'medium' ? 'light' : 'medium', t, undefined, 'haptic-style'); break;
      case 'interaction': add(c.id, 'base', '/interaction', null, [{ on: t, layer: { ...LAYER, emitter: { type: 'touch' } } }], undefined, 'interaction'); break;
      case 'variation-profile': add(c.id, 'vary', '/variation', { profile: t === 'neutral' ? 'standard' : 'neutral' }, { profile: t }, undefined, 'variation-profile'); break;
      case 'variation': add(c.id, 'vary', '/variation', { invariant: ['performance'] }, { performance: { turn: 8, spin: true, spinJitter: 0.25, tempo: 0.15, thin: 0.12, rock: 0.3, scale: 0.05 } }); break;
      case 'text': add(c.id, 'base', '@message', null, 'HELLO', { '/visual': { text: { shape: 'spark', spawn: 'burst', hold: 'gentleBob', disperse: 'gravity' } } }); break;
      case 'emoji': {
        const rows = {
          'emoji.character': ['pair', '/characters/1', null, FRIEND], 'emoji.keyframes': ['base', `${C}/keyframes`, null, KEYS], 'emoji.glyph-swap': ['keyed', `${K}/emoji`, null, '🌙'],
          'emoji.overlay': ['express', `${E}/overlayEmoji`, null, '💧'], 'emoji.acting': ['express', `${E}/acting`, null, 1], 'emoji.look': ['keyed', K, KEYS[1], { ...KEYS[1], glow: 1, tint: BLUE, tintAmount: 0.8, melt: 0.5 }], 'emoji.flex': ['keyed', K, KEYS[1], { ...KEYS[1], bend: 0.8, bulge: 0.6 }], 'emoji.jiggle': ['keyed', `${C}/jiggle`, null, 1],
          'emoji.contact': ['pair', `${C}/contact`, null, 1, { '/characters/1': { ...FRIEND, at: [0.6, 0.5], contact: 1 } }],
          'emoji.parts': ['keyed', `${L}/emitter/at`, { character: 'hero' }, { character: 'hero', part: 'mouth' }, { '/visual': { layers: [ANCHORED] } }], 'emoji.wobble': ['keyed', `${K}/wobble`, null, 1],
          'emoji.glyph-blend': ['keyed', `${K}/swap`, 'cut', 'blend', { [`${K}/emoji`]: '🌙' }], 'emoji.smooth-path': ['keyed', `${C}/path`, 'linear', 'smooth'], 'emoji.ghost': ['keyed', `${C}/ghost`, null, { count: 4 }],
          'emoji.shadow': ['keyed', `${C}/shadow`, null, { opacity: 0.8 }], 'emoji.extended-ease': ['keyed', `${K}/ease`, 'linear', 'elastic'],
          'emoji.particle-glyphs': ['layer', `${L}/glyphs`, null, ['🌸', '🍀'], { ...plain, [`${L}/shape`]: 'glyph', [`${L}/layer`]: 'front', '/visual/glyphs': ['⭐️'] }],
        }[c.id];
        if (rows) add(c.id, ...rows);
        break;
      }
      case 'expression': add(c.id, 'base', '/expressions', null, [{ character: 'hero', expression: c.id, start: 0.3, duration: 1.2 }], undefined, 'expression'); break;
      case 'fx': add(c.id, 'base', '/fx', null, [{ fx: c.id, at: [0.5, 0.3], start: 0.2, duration: 1.2, ...(t === 'lightning' ? { target: { character: 'hero' } } : {}) }], undefined, 'fx'); break;
      case 'interaction-action': {
        const both = /\.(group|hug|attract|repel|face-each-other)$/.test(c.id);
        const handover = HANDOVERS[t];
        if (handover) {
          const cue = { kind: c.id, start: 0.3, duration: 1.4, ...handover };
          add(c.id, 'pair', '/actions', [{ ...cue, intensity: 0 }], [cue], { '/characters/2': THIRD }, 'interaction-action');
          break;
        }
        const cue = { kind: c.id, start: 0.3, duration: 1, ...(both ? { actors: ['hero', 'friend'] } : { actor: 'hero', target: 'friend' }), ...actionExtras[c.id] };
        if (t === 'receive') { delete cue.target; cue.from = 'friend'; }
        // Against the same cue at zero intensity, so recording the tracks is not mistaken for movement. Facing has no intensity.
        add(c.id, 'pair', '/actions', ['face-each-other', 'give'].includes(t) ? null : [{ ...cue, intensity: 0 }], [cue], undefined, 'interaction-action');
        break;
      }
      case 'cinematic': {
        const rows = {
          'visual.lights': ['light', '/visual/lights/0', null, CONTEXTS.light.visual.lights[0]], 'visual.forceFields': ['force', `${L}/forceField`, null, 'swirl'],
          'visual.subEmitters': ['layer', `${L}/subEmitters`, null, [{ trigger: 'onDeath', count: 5, shape: 'star', size: [12, 16] }]], 'visual.colliders': ['solid', `${L}/collides`, null, ['roof']], 'visual.masks': ['masked', `${L}/mask`, null, 'hole'], 'visual.liquid': ['base', '/visual/liquids', null, CONTEXTS.pool.visual.liquids, { '/visual': {} }], 'visual.chains': ['base', '/visual/chains', null, CONTEXTS.rope.visual.chains, { '/visual': {} }],
          'visual.light-shadows': ['casting', '/visual/lights/0/casts', null, true], 'stage.camera-depth': ['deep', '/stage/camera/depth', null, 0.9], 'stage.focus': ['focused', '/stage/camera/focus', null, 0.1, { '/stage/camera/aperture': null, '/stage/camera/zoom': 1.01 }],
          'stage.loop': ['layer', '/stage/loop', null, { from: 0.4, to: 1.2, times: 3 }, { '/stage': {} }],
          'stage.camera': ['layer', '/stage/camera', null, { zoom: 1.4, roll: 0.2 }, { '/stage': {} }],
          'visual.layerAnchors': ['keyed', `${L}/emitter/at`, [0.5, 0.5], { character: 'hero' }, { '/visual': { layers: [ANCHORED] } }],
          'visual.generations': ['sub', `${L}/subEmitters/0/subEmitters`, null, [{ trigger: 'onDeath', count: 4, shape: 'star', size: [14, 18] }], { [`${L}/subEmitters/0/life`]: [0.2, 0.3] }],
          'visual.capture': ['field', '/visual/fields/0/attractors', [{ at: [0.5, 0.35], strength: 3000, radius: 160 }], [{ at: [0.5, 0.35], strength: 3000, radius: 160, capture: 40 }]],
          'visual.sceneAnchors': ['keyed', '/visual/passes/0/at', [0.4, 0.5], { character: 'hero' }, { '/visual': { layers: [LAYER], passes: [{ kind: 'ring', at: [0.4, 0.5], radius: 90, strength: 1, width: 8, start: 0.4, end: 2.2 }] } }],
          'recipe.scenes': ['template', '/templates/burst/characters', null, [{ ...FRIEND, start: 0 }]],
          'recipe.repeat': ['template', '/instances/0/repeat', null, { count: 3, every: 0.4, gapScale: 0.8, stagger: [0.1, 0] }],
          'recipe.templates': ['template', '/instances/1', null, { template: 'burst', start: 0.8, at: [0.2, 0.2] }],
        }[c.id];
        if (rows) add(c.id, ...rows);
        break;
      }
      default:
    }
  }
  return out;
}

const THIRD = { ...FRIEND, id: 'third', at: [0.2, 0.8] };
/** The cast each hand-over needs. */
const HANDOVERS = {
  absorb: { actor: 'hero', target: 'friend' }, shield: { actor: 'hero', target: 'friend' }, merge: { actors: ['hero', 'friend'], target: 'third' }, split: { actor: 'hero', actors: ['friend', 'third'] },
  carry: { actor: 'hero', target: 'friend', to: [0.5, 0.2] }, throw: { actor: 'hero', target: 'friend', to: [0.5, 0.2] },
};

/** Which casting fields each action honours: `actors` moves a third character, `target` and `from` a place across the stage. */
export function castingProbes(registry) {
  const third = THIRD;
  return registry.capabilities.filter((c) => c.kind === 'interaction-action' && c.platforms.ios === 'recipe').flatMap((c) => {
    const pair = /\.(group|face-each-other)$/.test(c.id) ? { actor: undefined, actors: ['hero', 'friend'] } : {};
    const both = pair.actors ? pair : { target: 'friend' };
    const cue = { kind: c.id, actor: 'hero', start: 0.3, duration: 1 }, cast = { '/characters/2': third };
    const handover = HANDOVERS[c.id.split('.').pop()];
    if (handover) {
      const base = { kind: c.id, start: 0.3, duration: 1.4, ...handover }, fourth = { ...FRIEND, id: 'fourth', at: [0.8, 0.2] };
      const actors = handover.actors ?? ['hero', 'friend'], other = handover.actors ? [actors[0], 'fourth'] : ['hero', 'third'];
      return [['actors', actors, other], ['target', handover.target ?? 'friend', 'fourth'], ['from', 'third', 'fourth'], ['to', [0.9, 0.2], [0.1, 0.8]], ['distance', 0.05, 0.5], ['intensity', 0.2, 1]]
        .map(([k, a, b]) => ({ id: `${c.id} ${k}`, context: 'pair', set: { ...cast, '/characters/3': fourth }, path: '/actions', a: [{ ...base, [k]: a }], b: [{ ...base, [k]: b }] }));
    }
    return [
      { id: `${c.id} actors`, context: 'pair', set: cast, path: '/actions', a: [{ ...cue, actors: ['hero', 'friend'] }], b: [{ ...cue, actors: ['hero', 'third'] }] },
      { id: `${c.id} target`, context: 'pair', set: cast, path: '/actions', a: [{ ...cue, ...pair, target: 'friend' }], b: [{ ...cue, ...pair, target: 'third' }] },
      { id: `${c.id} from`, context: 'pair', set: cast, path: '/actions', a: [{ ...cue, ...pair, from: 'friend' }], b: [{ ...cue, ...pair, from: 'third' }] },
      { id: `${c.id} to`, context: 'pair', set: cast, path: '/actions', a: [{ ...cue, ...pair, to: [0.9, 0.2] }], b: [{ ...cue, ...pair, to: [0.1, 0.8] }] },
      { id: `${c.id} distance`, context: 'pair', set: cast, path: '/actions', a: [{ ...cue, ...both, distance: 0.05 }], b: [{ ...cue, ...both, distance: 0.5 }] },
      { id: `${c.id} intensity`, context: 'pair', set: cast, path: '/actions', a: [{ ...cue, ...both, intensity: 0.2 }], b: [{ ...cue, ...both, intensity: 1 }] },
    ];
  });
}

const PARAM_VALUES = { number: (d) => [d.probe?.[0] ?? d.default * 0.5, d.probe?.[1] ?? d.default * 2], integer: (d) => d.probe ?? [d.min ?? 1, d.max ?? Math.max(8, d.default * 2)], boolean: () => [false, true] };
/** One probe per declared FX or action parameter (`spec/capabilities/taxonomy.json`, `params`). */
export const paramProbes = (taxonomy) => [...Object.keys(taxonomy.params).filter((id) => id.startsWith('fx.')).map((fx) => ({ id: `${fx} colors`, owner: fx, param: 'colors', context: 'base', set: { '/fx': [{ fx, at: [0.5, 0.35], start: 0.2, duration: 1.4 }] }, path: `${X}/colors`, a: [RED], b: [BLUE] })), ... Object.entries(taxonomy.params).flatMap(([owner, params]) => Object.entries(params).map(([name, d]) => {
  const [a, b] = PARAM_VALUES[d.type](d);
  const isFX = owner.startsWith('fx.');
  const cue = isFX ? { fx: owner, at: d.target ? [0.2, 0.3] : [0.5, 0.4], start: 0.2, duration: 1.4, ...(d.with?.target ? { target: d.with.target } : {}), ...(d.with?.direction !== undefined ? { direction: d.with.direction } : {}), params: { ...(d.with?.params ?? {}) } }
    : { kind: owner, actor: 'hero', start: 0.3, duration: 1, ...(d.with ?? {}), params: {} };
  return { id: `${owner} ${name}`, owner, param: name, context: 'pair', set: { [isFX ? '/fx' : '/actions']: [cue] }, path: `${isFX ? X : A}/params/${name}`, a, b };
}))];

export const buildProbes = ({ schema, registry, taxonomy }) => ({
  $comment: 'Generated by `node tools/spec-check/bin/build-catalog.mjs` from tools/spec-check/src/probes.mjs; do not edit.',
  contexts: CONTEXTS, fields: fieldProbes(), refusals: refusalProbes(), times: timeProbes(), eases: easeProbes(schema), params: paramProbes(taxonomy), casting: castingProbes(registry), capabilities: capabilityProbes(registry),
});

/** The recipe a probe side plays: context, then `set` (JSON pointers; null deletes), then the value. `@` keys configure the build. */
export function probeRecipe(probes, probe, side) {
  const recipe = structuredClone(probes.contexts[probe.context]);
  const options = {};
  const put = (path, value) => {
    if (path.startsWith('@')) { options[path.slice(1)] = value; return; }
    const keys = path.slice(1).split('/');
    let node = recipe;
    for (const key of keys.slice(0, -1)) node = node[key] ??= {};
    const last = keys.at(-1);
    if (value === null) { if (Array.isArray(node)) node.splice(Number(last), 1); else delete node[last]; } else node[last] = structuredClone(value);
  };
  for (const [path, value] of Object.entries(probe.set ?? {})) put(path, value);
  put(probe.path, probe[side]);
  return { recipe, options };
}
