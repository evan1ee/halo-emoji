/**
 * Web Capability Registry & Parity Gate (AGENTS.md Principle #3: "Never play half a recipe").
 *
 * Every capability listed in `WEB_SUPPORTED_CAPABILITIES` has a real implementation in @halo-fx/web.
 * Audio and haptics are optional/preferred modalities per spec: unsupported haptic capabilities
 * never block visual playback, and audio gracefully degrades when muted or unavailable.
 */
import type { CapabilityCheckResult } from './types.ts';

export const WEB_REGISTRY_REVISION = 25;

/** Capabilities genuinely implemented in @halo-fx/web (visual, emoji, expression, interaction, fx, audio). */
export const WEB_SUPPORTED_CAPABILITIES: ReadonlySet<string> = new Set([
  // Emoji system
  'emoji.character',
  'emoji.keyframes',
  'emoji.look',
  'emoji.wobble',
  'emoji.shadow',
  'emoji.ghost',
  'emoji.glyph-swap',
  'emoji.glyph-blend',
  'emoji.smooth-path',
  'emoji.overlay',
  'emoji.particle-glyphs',

  // Expression library (all 26 presets)
  'expression.happy.joy',
  'expression.happy.excited',
  'expression.happy.laughing',
  'expression.angry.angry',
  'expression.angry.furious',
  'expression.angry.frustrated',
  'expression.sad.sad',
  'expression.sad.crying',
  'expression.sad.disappointed',
  'expression.surprise.surprised',
  'expression.surprise.shocked',
  'expression.surprise.amazed',
  'expression.fear.scared',
  'expression.fear.nervous',
  'expression.love.loving',
  'expression.love.shy',
  'expression.love.affectionate',
  'expression.confusion.confused',
  'expression.confusion.dizzy',
  'expression.confidence.proud',
  'expression.confidence.cool',
  'expression.confidence.determined',
  'expression.pain.hurt',
  'expression.pain.stunned',
  'expression.mischief.playful',
  'expression.mischief.teasing',

  // Interaction library
  'interaction.move.approach',
  'interaction.move.retreat',
  'interaction.move.orbit',
  'interaction.move.jump',
  'interaction.move.dodge',
  'interaction.move.fly',
  'interaction.move.launch',
  'interaction.relation.face-each-other',
  'interaction.relation.attract',
  'interaction.relation.repel',
  'interaction.relation.group',
  'interaction.action.attack',
  'interaction.action.dodge',
  'interaction.action.block',
  'interaction.action.hit',
  'interaction.action.recoil',
  'interaction.action.celebrate',
  'interaction.action.hug',
  'interaction.action.kiss',
  'interaction.action.give',
  'interaction.action.receive',
  'interaction.fx.shatter',
  'interaction.fx.dissolve',
  'interaction.fx.ignite',
  'interaction.fx.freeze',
  'interaction.force.impulse',

  // Reusable FX library (all 12 presets)
  'fx.impact.explosion',
  'fx.impact.shockwave',
  'fx.impact.sparks',
  'fx.impact.flash',
  'fx.impact.debris',
  'fx.fire.flames',
  'fx.fire.smoke',
  'fx.celebration.confetti',
  'fx.energy.lightning',
  'fx.light.glow',
  'fx.motion.trail',
  'fx.magic.sparkles',

  // Shapes & variants
  'shape.spark',
  'shape.comet',
  'shape.flash',
  'shape.confetti',
  'shape.confetti.rectangle',
  'shape.confetti.circle',
  'shape.confetti.streamer',
  'shape.confetti.petal',
  'shape.confetti.leaf',
  'shape.confetti.clover',
  'shape.confetti.coin',
  'shape.confetti.banknote',
  'shape.confetti.candy',
  'shape.confetti.miniHeart',
  'shape.confetti.diamond',
  'shape.confetti.sakura',
  'shape.confetti.popcorn',
  'shape.confetti.goldStar',
  'shape.confetti.hibiscus',
  'shape.glyph',
  'shape.balloon',
  'shape.flake',
  'shape.flake.dendrite',
  'shape.star',
  'shape.smoke',
  'shape.glow',
  'shape.heart',
  'shape.bubble',
  'shape.butterfly',
  'shape.butterfly.phoenix',
  'shape.drop',
  'shape.ring',
  'shape.burst',
  'shape.shard',
  'shape.flame',
  'shape.note',
  'shape.stroke',
  'shape.orb',
  'shape.orb.sunCore',
  'shape.orb.skyLantern',
  'shape.orb.blackHole',
  'shape.orb.moon',
  'shape.bokeh',
  'shape.pixel',
  'shape.hex',
  'shape.bolt',
  'shape.ray',
  'shape.ribbon',
  'shape.beam',
  'shape.arc',

  // Materials
  'material.combustion',
  'material.ember',
  'material.billow',
  'material.paper',
  'material.foil',
  'material.dust',
  'material.defocus',
  'material.volumetricFire',
  'material.plasmaRing',
  'material.causticWater',
  'material.iceCrystal',
  'material.lightShaft',

  // Motion models
  'motion.ballistic',
  'motion.wave',
  'motion.orbit',
  'motion.spring',
  'motion.homing',
  'motion.bounce',
  'motion.figureEight',
  'motion.bezier',
  'motion.glide',
  'motion.gust',

  // Modifiers
  'modifier.trail',
  'modifier.spin',
  'modifier.flip',
  'modifier.sway',
  'modifier.swayRate',
  'modifier.phase',
  'modifier.bob',
  'modifier.twinkle',
  'modifier.beats',
  'modifier.orient',
  'modifier.facing',
  'modifier.depth',

  // Washes & Stage & Timeline & Visual features
  'wash.backdrop',
  'wash.vignette',
  'wash.flash',
  'wash.shake',
  'stage.camera',
  'visual.lights',
  'visual.subEmitters',
  'visual.forceFields',
  'text.formation',
  'timeline.acts',
  'timeline.beats',
  'timeline.curves',
  'recipe.templates',
  'module.field',
  'module.shapes.branch',
  'module.environment.frost',

  // GPU Shader Passes (WebGPU WGSL + WebGL2 GLSL)
  'pass.bloom',
  'pass.shockwave',
  'pass.ripple',
  'pass.swirl',
  'pass.lens',
  'pass.shimmer',
  'pass.fog',
  'pass.ring',
  'pass.sky',
  'pass.tint',
  'pass.dissolve',
  'pass.grade',

  // Audio (Web Audio API + deterministic EffectSynth)
  'audio.tracks',
  'audio.space.intimate',
  'audio.space.studio',
  'audio.space.outdoor',
  'audio.space.cathedral',
  'audio.sound.launch',
  'audio.sound.whistle',
  'audio.sound.boom',
  'audio.sound.crackle',
  'audio.sound.pop',
  'audio.sound.bang',
  'audio.sound.cannon',
  'audio.sound.chime',
  'audio.sound.heartbeat',
  'audio.sound.shimmer',
  'audio.sound.swoosh',
  'audio.sound.breeze',
  'audio.sound.squeeze',
  'audio.sound.thunder',
  'audio.sound.zap',
  'audio.sound.fizz',
  'audio.sound.clap',
  'audio.sound.boing',
  'audio.sound.fanfare',
  'audio.sound.rain',
  'audio.sound.lullaby',
  'audio.sound.clink',
  'audio.sound.siren',
  'audio.sound.drumroll',
  'audio.sound.arcade',
  'audio.sound.bell',
  'audio.sound.harp',
  'audio.sound.splash',
  'audio.sound.fire',
  'audio.sound.ice',
  'audio.sound.vortex',
  'audio.sound.applause',
  'audio.sound.bubblePop',
  'audio.sound.sparklePing',
  'audio.sound.honk',
  'audio.sound.glitch',
  'audio.sound.gong',
  'audio.sound.bassDrop',
  'audio.sound.windChime',
  'audio.sound.notePluck',
  'audio.sound.padSwell',
  'audio.sound.kissPop',
  'audio.sound.snip',
  'audio.sound.lockClick',
  'audio.sound.steamHiss',
  'audio.sound.corkPop',
  'audio.sound.laughChime',
  'audio.sound.roar',
  'audio.sound.flutter',
  'audio.sound.discoBeat',
  'audio.sound.cameraSnap',
  'audio.sound.crystalChoir',
]);

/** Capabilities that are explicitly optional/preferred modalities (never block visual playback). */
export function isOptionalModalityCapability(id: string): boolean {
  return id.startsWith('haptic.') || id.startsWith('haptics.');
}

/**
 * Evaluates a recipe's `requires` block against the Web runtime's actual supported capabilities.
 * Enforces AGENTS.md Principle #3: never play half a recipe.
 */
export function checkRecipeCapabilities(recipe: Record<string, unknown>): CapabilityCheckResult {
  const req = (recipe.requires ?? {}) as Record<string, unknown>;
  const caps = Array.isArray(req.capabilities) ? (req.capabilities as string[]) : [];
  const fallback = typeof req.fallback === 'string' ? req.fallback : null;
  const audioMode = typeof req.audio === 'string' ? req.audio : 'preferred';

  const supported: string[] = [];
  const unsupportedRequired: string[] = [];
  const unsupportedOptional: string[] = [];

  for (const id of caps) {
    if (WEB_SUPPORTED_CAPABILITIES.has(id)) {
      supported.push(id);
    } else if (isOptionalModalityCapability(id) || (id.startsWith('audio.') && audioMode !== 'required')) {
      unsupportedOptional.push(id);
    } else {
      unsupportedRequired.push(id);
    }
  }

  return {
    playable: unsupportedRequired.length === 0,
    supported,
    unsupportedRequired,
    unsupportedOptional,
    fallback,
  };
}
