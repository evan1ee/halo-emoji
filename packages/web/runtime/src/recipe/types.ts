/**
 * Schema 5 (halo-emoji.recipe) and CompiledScript types for @halo-fx/web.
 * Mirrors packages/ios/Sources/HaloFXCore/EffectRecipeV5.swift and EffectScript.swift.
 */

export interface RGBA {
  r: number;
  g: number;
  b: number;
  a: number;
}

export type ColorInput = string | readonly [number, number, number] | readonly [number, number, number, number];
export type SpanInput = number | readonly [number, number];
export type Point2 = readonly [number, number];

export type TimeRef =
  | number
  | { at: string; offset?: number }
  | { act: string; u?: number }
  | { on: string; offset?: number }
  | { beat: number; offset?: number };

export type CharacterEase =
  | 'linear'
  | 'easeIn'
  | 'easeOut'
  | 'easeInOut'
  | 'outBack'
  | 'hold'
  | 'elastic'
  | 'bounce'
  | 'anticipate'
  | 'outExpo'
  | 'inOutBack';

export type ParamInput =
  | number
  | { curve: readonly (readonly [TimeRef, number, CharacterEase?])[] }
  | { ref: string; scale?: number };

export interface CurveKeyframe {
  t: number;
  value: number;
  ease: CharacterEase;
}

export interface ScalarCurveKey {
  t: number;
  value: number;
}

export interface ColorCurveKey {
  t: number;
  color: RGBA;
}

export interface CharacterLook {
  skewX: number;
  skewY: number;
  tint: RGBA;
  tintAmount: number;
  glow: number;
  glowColor: RGBA;
  blur: number;
  wave: number;
  melt: number;
}

export interface CharacterLookKey {
  time: number;
  look: CharacterLook;
  ease: CharacterEase;
}

export interface CharacterWobble {
  time: number;
  amount: number;
}

export interface CharacterGlyphBlend {
  start: number;
  end: number;
  from: string;
  to: string;
}

export interface CharacterGhost {
  count: number;
  spacing: number;
  opacity: number;
  tint: RGBA | null;
}

export interface CharacterShadow {
  ground: number | null;
  opacity: number;
}

export interface CharacterOverlayPose {
  emoji: string;
  offsetX: number;
  offsetY: number;
  scale: number;
  rotation: number;
  opacity: number;
}

export interface CharacterKeyframe {
  time: number;
  x: number;
  y: number;
  scaleX: number;
  scaleY: number;
  rotation: number;
  opacity: number;
  flipX: boolean;
  emoji: string;
  ease: CharacterEase;
}

export interface ExpressionLayer {
  id?: string;
  kind: string;
  start: number;
  duration: number;
  intensity: number;
  blendIn: number;
  blendOut: number;
  glyphSwap?: string;
  overlayEmoji?: string;
  seed: bigint;
}

export type TransitionStyle = 'none' | 'pop' | 'fade' | 'bounce';

export interface CharacterTrack {
  id: string;
  role?: string;
  zIndex: number;
  anchorX: number;
  anchorY: number;
  start: number;
  end: number;
  enterStyle: TransitionStyle;
  enterDuration: number;
  exitStyle: TransitionStyle;
  exitDuration: number;
  keyframes: CharacterKeyframe[];
  expressions: ExpressionLayer[];
  looks: CharacterLookKey[];
  wobbles: CharacterWobble[];
  glyphBlends: CharacterGlyphBlend[];
  smoothPath: boolean;
  ghost: CharacterGhost | null;
  shadow: CharacterShadow | null;
  planeDepth: number | null;
}

export interface CharacterPose {
  id: string;
  emoji: string;
  x: number;
  y: number;
  scaleX: number;
  scaleY: number;
  rotation: number;
  opacity: number;
  flipX: boolean;
  zIndex: number;
  anchorX: number;
  anchorY: number;
  overlays: CharacterOverlayPose[];
  look: CharacterLook;
  blendFrom: string | null;
  blend: number;
}

export type ParticleKind =
  | 'spark' | 'comet' | 'flash'
  | 'confetti' | 'glyph' | 'balloon' | 'flake' | 'star'
  | 'smoke' | 'glow'
  | 'heart' | 'bubble' | 'butterfly' | 'drop' | 'ring' | 'burst' | 'shard' | 'flame' | 'note'
  | 'stroke' | 'orb' | 'bokeh' | 'pixel' | 'hex'
  | 'bolt'
  | 'ray' | 'ribbon' | 'beam' | 'arc';

export type ParticleMaterial =
  | 'combustion' | 'ember' | 'billow' | 'paper' | 'foil' | 'dust' | 'defocus'
  | 'volumetricFire' | 'plasmaRing' | 'causticWater' | 'iceCrystal' | 'lightShaft';

export type ParticleMotion =
  | { type: 'ballistic' }
  | { type: 'wave'; amplitude: number; frequency: number }
  | { type: 'orbital'; centerX: number; centerY: number; startRadius: number; radialVelocity: number; angularVelocity: number }
  | { type: 'homing'; targetX: number; targetY: number; arcHeight: number }
  | { type: 'bounce'; floorY: number; restitution: number }
  | { type: 'spring'; targetX: number; targetY: number; stiffness: number; damping: number }
  | { type: 'figureEight'; centerX: number; centerY: number; radiusX: number; radiusY: number; rate: number }
  | { type: 'bezier'; c1x: number; c1y: number; c2x: number; c2y: number; tx: number; ty: number }
  | { type: 'glide'; amplitude: number; rate: number; lift: number }
  | { type: 'gust'; strength: number; rate: number; lag: number }
  | { type: 'track'; dt: number; points: Float32Array };

export interface CompiledParticle {
  kind: ParticleKind;
  variant: string; // e.g., 'rectangle', 'sunCore', 'dendrite', 'phoenix', etc.
  color: RGBA;
  originX: number;
  originY: number;
  vx: number;
  vy: number;
  gravity: number;
  drag: number;
  delay: number;
  life: number;
  size: number;
  trail: number;
  twinkle: boolean;
  spin: number;
  flip: number;
  sway: number;
  swayRate: number;
  phase: number;
  bob: number;
  beats: number[];
  glyph: string;
  points: { x: number; y: number }[];
  orientToPath: boolean;
  motion: ParticleMotion;
  material: ParticleMaterial | null;
  stretch: number;
  sizeCurve: ScalarCurveKey[];
  opacityCurve: ScalarCurveKey[];
  colorCurve: ColorCurveKey[];
  depth: number | null;
}

export interface CompiledLight {
  id: string;
  x: number;
  y: number;
  color: RGBA;
  intensity: CurveKeyframe[];
  radius: CurveKeyframe[];
  start: number;
  end: number;
  falloff: number;
  rim: number;
}

export type PassKind =
  | 'bloom' | 'shockwave' | 'ripple' | 'swirl' | 'lens' | 'shimmer'
  | 'fog' | 'ring' | 'sky' | 'tint' | 'dissolve' | 'grade';

export interface CompiledPass {
  kind: PassKind;
  target: 'effect' | 'timeline';
  x: number;
  y: number;
  radius: CurveKeyframe[];
  strength: CurveKeyframe[];
  width: number;
  start: number;
  end: number;
  colorA: RGBA;
  colorB: RGBA;
  seed: number;
}

export interface CompiledWash {
  time: number;
  color: RGBA;
  strength: number;
  life: number;
}

export interface CompiledBackdrop {
  color: RGBA;
  opacity: number;
  fadeIn: number;
  fadeOut: number;
  start: number;
  end: number;
}

export interface CompiledShake {
  time: number;
  amplitude: number;
  life: number;
  frequency: number;
  phase: number;
}

export interface CompiledCamera {
  zoom: CurveKeyframe[];
  panX: CurveKeyframe[];
  panY: CurveKeyframe[];
  roll: CurveKeyframe[];
  chromaticAberration: CurveKeyframe[];
  depth: CurveKeyframe[];
}

export interface CompiledTextSpec {
  position: 'top' | 'center' | 'bottom';
  anchorY: number;
  delay: number;
  shape: string;
  spawn: string;
  hold: string;
  disperse: string;
  colors: RGBA[];
  additive: boolean;
  minBackdrop: number;
}

export type AcousticSpace = 'intimate' | 'studio' | 'outdoor' | 'cathedral';

export interface CompiledAudioCue {
  time: number;
  sound: string;
  intensity: number;
  pitch: number;
  pan: number;
  variation: bigint;
  loopUntil: number | null;
  crossfade: number;
  attack: number;
  release: number;
}

export interface CompiledHapticEvent {
  time: number;
  kind: string;
  intensity: number;
  style?: string;
  duration?: number;
}

export interface InteractionEvent {
  id: string;
  time: number;
  x: number;
  y: number;
  actors: string[];
}

export interface CompiledScript {
  id: string;
  name: string;
  summary: string;
  seed: bigint;
  width: number;
  height: number;
  duration: number;
  posterTime: number;
  space: AcousticSpace;
  backdrop: CompiledBackdrop | null;
  camera: CompiledCamera | null;
  characters: CharacterTrack[];
  back: CompiledParticle[];
  light: CompiledParticle[];
  front: CompiledParticle[];
  lights: CompiledLight[];
  passes: CompiledPass[];
  flashes: CompiledWash[];
  vignettes: CompiledWash[];
  shakes: CompiledShake[];
  text: CompiledTextSpec | null;
  audioCues: CompiledAudioCue[];
  haptics: CompiledHapticEvent[];
  events: Record<string, InteractionEvent>;
  diagnostics: string[];
}

export interface ValidationProblem {
  rule: string;
  path: string;
  message: string;
  severity: 'error' | 'warning';
}

export interface CapabilityCheckResult {
  playable: boolean;
  supported: string[];
  unsupportedRequired: string[];
  unsupportedOptional: string[];
  fallback: string | null;
}

export interface RecipeValidationResult {
  ok: boolean;
  problems: ValidationProblem[];
  capabilities: CapabilityCheckResult;
  recipeId: string | null;
  schema: number | null;
}
