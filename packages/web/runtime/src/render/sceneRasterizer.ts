/**
 * High-DPI Scene & Additive Light Layer Rasterizer.
 * Renders native emoji characters (cached offscreen), procedural particles, materials,
 * dynamic 2D point lights, camera transforms, and washes into separate Scene and Light canvases
 * for GPU bloom & shader post-processing.
 */
import { evaluateCharacterPose, evaluateShadowPlacement, isPlainLook } from '../engine/emoji.ts';
import { evaluateParticleHeading, evaluateParticlePosition, evaluateShakeOffset } from '../engine/particles.ts';
import {
  clamp,
  evaluateColorCurve,
  evaluateCurve,
  evaluateScalarCurve,
  rgbaToCss,
} from '../recipe/curves.ts';
import type {
  CharacterPose,
  CompiledParticle,
  CompiledScript,
  RGBA,
} from '../recipe/types.ts';

const DESIGN_WIDTH = 390;
const EMOJI_BASE_DESIGN_SIZE = 96;
const EMOJI_FONT = '"Apple Color Emoji", "Segoe UI Emoji", "Noto Color Emoji", sans-serif';

class EmojiGlyphCache {
  private cache = new Map<string, HTMLCanvasElement>();
  private readonly size = 192;

  get(emoji: string): HTMLCanvasElement | null {
    if (typeof document === 'undefined') return null;
    const hit = this.cache.get(emoji);
    if (hit) return hit;
    const canvas = document.createElement('canvas');
    canvas.width = this.size;
    canvas.height = this.size;
    const ctx = canvas.getContext('2d');
    if (!ctx) return null;
    ctx.clearRect(0, 0, this.size, this.size);
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.font = `${Math.round(this.size * 0.78)}px ${EMOJI_FONT}`;
    ctx.fillText(emoji, this.size * 0.5, this.size * 0.53);
    if (this.cache.size > 160) this.cache.clear();
    this.cache.set(emoji, canvas);
    return canvas;
  }

  prewarm(script: CompiledScript): void {
    for (const ch of script.characters) {
      for (const kf of ch.keyframes) this.get(kf.emoji);
      for (const ex of ch.expressions) {
        if (ex.glyphSwap) this.get(ex.glyphSwap);
        if (ex.overlayEmoji) this.get(ex.overlayEmoji);
      }
    }
    for (const p of script.front) {
      if (p.kind === 'glyph' && p.glyph) this.get(p.glyph);
    }
  }
}

export interface RasterizeStats {
  activeParticles: number;
  activeCharacters: number;
  activeLights: number;
}

export class SceneRasterizer {
  private glyphCache = new EmojiGlyphCache();
  readonly sceneCanvas: HTMLCanvasElement;
  readonly lightCanvas: HTMLCanvasElement;
  private sceneCtx: CanvasRenderingContext2D;
  private lightCtx: CanvasRenderingContext2D;
  private workCanvas: HTMLCanvasElement;
  private workCtx: CanvasRenderingContext2D;
  private dpr = 1;
  private cssWidth = 420;
  private cssHeight = 560;

  constructor(width = 420, height = 560, dpr = 1) {
    this.sceneCanvas = document.createElement('canvas');
    this.lightCanvas = document.createElement('canvas');
    this.workCanvas = document.createElement('canvas');
    this.workCanvas.width = 256;
    this.workCanvas.height = 256;
    const sCtx = this.sceneCanvas.getContext('2d');
    const lCtx = this.lightCanvas.getContext('2d');
    const wCtx = this.workCanvas.getContext('2d');
    if (!sCtx || !lCtx || !wCtx) throw new Error('Canvas 2D context unavailable');
    this.sceneCtx = sCtx;
    this.lightCtx = lCtx;
    this.workCtx = wCtx;
    this.resize(width, height, dpr);
  }

  resize(width: number, height: number, dpr: number): void {
    this.cssWidth = Math.max(1, Math.round(width));
    this.cssHeight = Math.max(1, Math.round(height));
    this.dpr = clamp(dpr, 1, 3);
    const pw = Math.round(this.cssWidth * this.dpr);
    const ph = Math.round(this.cssHeight * this.dpr);
    if (this.sceneCanvas.width !== pw || this.sceneCanvas.height !== ph) {
      this.sceneCanvas.width = pw;
      this.sceneCanvas.height = ph;
      this.lightCanvas.width = pw;
      this.lightCanvas.height = ph;
    }
  }

  prewarm(script: CompiledScript): void {
    this.glyphCache.prewarm(script);
  }

  renderFrame(script: CompiledScript, time: number, theme: 'dark' | 'light' = 'dark'): RasterizeStats {
    const sCtx = this.sceneCtx;
    const lCtx = this.lightCtx;
    const w = this.cssWidth;
    const h = this.cssHeight;
    const scaleX = w / Math.max(script.width, 1);
    const scaleY = h / Math.max(script.height, 1);

    sCtx.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    lCtx.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);

    // Clear light layer (transparent black for additive bloom)
    lCtx.clearRect(0, 0, w, h);

    // Base stage background
    const bgGrad = sCtx.createRadialGradient(w * 0.5, h * 0.45, 10, w * 0.5, h * 0.5, Math.hypot(w, h) * 0.65);
    if (theme === 'dark') {
      bgGrad.addColorStop(0, '#141724');
      bgGrad.addColorStop(1, '#090b12');
    } else {
      bgGrad.addColorStop(0, '#f7f8fc');
      bgGrad.addColorStop(1, '#e6eaf4');
    }
    sCtx.fillStyle = bgGrad;
    sCtx.fillRect(0, 0, w, h);

    // Backdrop wash (unshaken)
    if (script.backdrop && time >= script.backdrop.start && time <= script.backdrop.end) {
      const bd = script.backdrop;
      const inA = bd.fadeIn > 0 ? clamp((time - bd.start) / bd.fadeIn, 0, 1) : 1;
      const outA = bd.fadeOut > 0 ? clamp((bd.end - time) / bd.fadeOut, 0, 1) : 1;
      const alpha = bd.opacity * Math.min(inA, outA);
      if (alpha > 0.003) {
        sCtx.fillStyle = rgbaToCss(bd.color, alpha);
        sCtx.fillRect(0, 0, w, h);
      }
    }

    // Screen flashes (below)
    for (const fl of script.flashes) {
      const age = time - fl.time;
      if (age < 0 || age >= fl.life) continue;
      const u = age / fl.life;
      const alpha = fl.strength * Math.pow(1 - u, 1.8);
      if (alpha > 0.003) {
        sCtx.fillStyle = rgbaToCss(fl.color, alpha);
        sCtx.fillRect(0, 0, w, h);
      }
    }

    // Camera + Shake transform
    const shake = evaluateShakeOffset(script.shakes, time);
    let camZoom = 1;
    let camPanX = 0;
    let camPanY = 0;
    let camRoll = 0;
    if (script.camera) {
      camZoom = clamp(evaluateCurve(script.camera.zoom, time, 1), 0.35, 3.0);
      camPanX = evaluateCurve(script.camera.panX, time, 0) * w;
      camPanY = evaluateCurve(script.camera.panY, time, 0) * h;
      camRoll = evaluateCurve(script.camera.roll, time, 0);
    }

    const applyStageTransform = (ctx: CanvasRenderingContext2D) => {
      ctx.save();
      ctx.translate(w * 0.5 + shake.dx * scaleX + camPanX, h * 0.5 + shake.dy * scaleY + camPanY);
      if (camRoll !== 0) ctx.rotate(camRoll);
      if (camZoom !== 1) ctx.scale(camZoom, camZoom);
      ctx.translate(-w * 0.5, -h * 0.5);
      ctx.scale(scaleX, scaleY);
    };

    applyStageTransform(sCtx);
    applyStageTransform(lCtx);

    // Active dynamic point lights (ambient glow behind characters, matching iOS scene lighting)
    let activeLights = 0;
    sCtx.save();
    sCtx.globalCompositeOperation = theme === 'dark' ? 'lighter' : 'source-over';
    for (const light of script.lights) {
      if (time < light.start || time > light.end) continue;
      const intensity = evaluateCurve(light.intensity, time, 0);
      const radius = Math.max(10, evaluateCurve(light.radius, time, 180));
      if (intensity <= 0.01) continue;
      activeLights++;
      const grad = sCtx.createRadialGradient(light.x, light.y, 0, light.x, light.y, radius);
      const a0 = clamp(intensity * (theme === 'dark' ? 0.16 : 0.12), 0, 0.38);
      grad.addColorStop(0, rgbaToCss(light.color, a0));
      grad.addColorStop(0.5, rgbaToCss(light.color, a0 * 0.35));
      grad.addColorStop(1, rgbaToCss(light.color, 0));
      sCtx.fillStyle = grad;
      sCtx.beginPath();
      sCtx.arc(light.x, light.y, radius, 0, Math.PI * 2);
      sCtx.fill();
    }
    sCtx.restore();
    lCtx.globalCompositeOperation = 'lighter';

    let activeParticles = 0;

    // 1. Back layer
    for (const p of script.back) {
      if (this.drawParticle(sCtx, p, time, false, theme)) activeParticles++;
    }

    // 2. Light layer (additive)
    for (const p of script.light) {
      if (this.drawParticle(lCtx, p, time, true, theme)) activeParticles++;
    }

    // 3. Native Emoji Characters
    const stageScale = Math.min(script.width, script.height) / DESIGN_WIDTH;
    const baseSide = EMOJI_BASE_DESIGN_SIZE * stageScale;
    let activeCharacters = 0;

    // Contact shadows first
    for (const track of script.characters) {
      if (!track.shadow) continue;
      const pose = evaluateCharacterPose(track, time);
      if (!pose || pose.opacity <= 0.002) continue;
      const feet = pose.y + (baseSide * pose.scaleY * (1 - pose.anchorY)) / script.height;
      const sh = evaluateShadowPlacement(track.shadow, feet);
      const alpha = sh.alpha * pose.opacity;
      if (alpha <= 0.003) continue;
      const rx = baseSide * Math.abs(pose.scaleX) * 0.44 * sh.width;
      const ry = rx * 0.24;
      const cx = pose.x * script.width;
      const cy = sh.y * script.height;
      const grad = sCtx.createRadialGradient(cx, cy, 0, cx, cy, Math.max(rx, 1));
      grad.addColorStop(0, `rgba(0,0,0,${(alpha * 0.85).toFixed(3)})`);
      grad.addColorStop(1, 'rgba(0,0,0,0)');
      sCtx.save();
      sCtx.translate(cx, cy);
      sCtx.scale(1, ry / Math.max(rx, 1));
      sCtx.fillStyle = grad;
      sCtx.beginPath();
      sCtx.arc(0, 0, Math.max(rx, 1), 0, Math.PI * 2);
      sCtx.fill();
      sCtx.restore();
    }

    // Characters + ghosts + overlays
    for (const track of script.characters) {
      const pose = evaluateCharacterPose(track, time);
      if (!pose || pose.opacity <= 0.002) continue;
      activeCharacters++;

      if (track.ghost) {
        for (let i = track.ghost.count; i >= 1; i--) {
          const echo = evaluateCharacterPose(track, time - i * track.ghost.spacing);
          if (!echo) continue;
          const echoOpacity = echo.opacity * track.ghost.opacity * (1 - (i - 1) / (track.ghost.count + 1));
          const echoLook = track.ghost.tint
            ? { ...echo.look, tint: track.ghost.tint, tintAmount: Math.max(echo.look.tintAmount, 0.65) }
            : echo.look;
          this.drawCharacterPose(sCtx, { ...echo, opacity: echoOpacity, look: echoLook }, time, baseSide, script.width, script.height);
        }
      }

      this.drawCharacterPose(sCtx, pose, time, baseSide, script.width, script.height);

      // Anchored emotional overlays
      for (const ov of pose.overlays) {
        if (ov.opacity <= 0.002) continue;
        const flipSign = pose.flipX ? -1 : 1;
        const ox = pose.x * script.width + ov.offsetX * baseSide * pose.scaleX * flipSign;
        const oy = pose.y * script.height + ov.offsetY * baseSide * pose.scaleY;
        const ovSide = baseSide * ov.scale;
        sCtx.save();
        sCtx.globalAlpha = clamp(pose.opacity * ov.opacity, 0, 1);
        sCtx.translate(ox, oy);
        if (ov.rotation !== 0) sCtx.rotate(ov.rotation);
        const img = this.glyphCache.get(ov.emoji);
        if (img) {
          sCtx.drawImage(img, -ovSide * 0.5, -ovSide * 0.5, ovSide, ovSide);
        }
        sCtx.restore();
      }
    }

    // 4. Front layer
    for (const p of script.front) {
      if (this.drawParticle(sCtx, p, time, false, theme)) activeParticles++;
    }

    // 5. Vignettes
    for (const vig of script.vignettes) {
      const age = time - vig.time;
      if (age < 0 || age >= vig.life) continue;
      const progress = age / vig.life;
      const alpha = vig.strength * Math.pow(Math.sin(progress * Math.PI), 0.75);
      if (alpha <= 0.003) continue;
      const cx = script.width * 0.5;
      const cy = script.height * 0.5;
      const rad = Math.hypot(script.width, script.height) * 0.56;
      const grad = sCtx.createRadialGradient(cx, cy, rad * 0.42, cx, cy, rad);
      grad.addColorStop(0, rgbaToCss(vig.color, 0));
      grad.addColorStop(0.65, rgbaToCss(vig.color, alpha * 0.35));
      grad.addColorStop(1, rgbaToCss(vig.color, alpha));
      sCtx.fillStyle = grad;
      sCtx.fillRect(0, 0, script.width, script.height);
    }

    sCtx.restore();
    lCtx.restore();

    return { activeParticles, activeCharacters, activeLights };
  }

  private drawCharacterPose(
    ctx: CanvasRenderingContext2D,
    pose: CharacterPose,
    time: number,
    baseSide: number,
    width: number,
    height: number,
  ): void {
    const sx = pose.flipX ? -pose.scaleX : pose.scaleX;
    const x = pose.x * width;
    const y = pose.y * height;
    const rx = -baseSide * pose.anchorX;
    const ry = -baseSide * pose.anchorY;

    ctx.save();
    ctx.globalAlpha = clamp(pose.opacity, 0, 1);
    ctx.translate(x, y);
    if (pose.rotation !== 0) ctx.rotate(pose.rotation);
    if (pose.look.skewX !== 0 || pose.look.skewY !== 0) {
      ctx.transform(1, pose.look.skewY, pose.look.skewX, 1, 0, 0);
    }
    ctx.scale(sx, pose.scaleY);

    const drawEmoji = (emoji: string, alpha: number) => {
      const img = this.glyphCache.get(emoji);
      if (!img) return;
      ctx.save();
      ctx.globalAlpha *= clamp(alpha, 0, 1);

      // Silhouette glow aura
      if (pose.look.glow > 0.01) {
        ctx.shadowColor = rgbaToCss(pose.look.glowColor, clamp(pose.look.glow * 0.9, 0, 1));
        ctx.shadowBlur = baseSide * 0.28 * pose.look.glow;
      }

      // Defocus blur
      if (pose.look.blur > 0.01) {
        ctx.filter = `blur(${(pose.look.blur * 10).toFixed(1)}px)`;
      }

      // Prepare tinted source if tintAmount > 0
      let source: HTMLCanvasElement = img;
      if (pose.look.tintAmount > 0.01) {
        const wCtx = this.workCtx;
        wCtx.clearRect(0, 0, 192, 192);
        wCtx.globalCompositeOperation = 'source-over';
        wCtx.drawImage(img, 0, 0, 192, 192);
        wCtx.globalCompositeOperation = 'source-atop';
        wCtx.fillStyle = rgbaToCss(pose.look.tint, pose.look.tintAmount * 0.85);
        wCtx.fillRect(0, 0, 192, 192);
        wCtx.globalCompositeOperation = 'source-over';
        source = this.workCanvas;
      }

      // Wave / melt row-warp or direct draw
      if (!isPlainLook(pose.look) && (pose.look.wave > 0.01 || pose.look.melt > 0.01)) {
        const slices = 16;
        const srcH = 192 / slices;
        const dstH = baseSide / slices;
        for (let i = 0; i < slices; i++) {
          const u = i / slices;
          const waveX = pose.look.wave * Math.sin(u * Math.PI * 4 + time * 14) * baseSide * 0.07;
          const meltY = pose.look.melt * Math.max(0, u - 0.35) * baseSide * 0.38;
          ctx.drawImage(source, 0, i * srcH, 192, srcH, rx + waveX, ry + i * dstH + meltY, baseSide, dstH + 0.8);
        }
      } else {
        ctx.drawImage(source, 0, 0, 192, 192, rx, ry, baseSide, baseSide);
      }

      ctx.restore();
    };

    if (pose.blendFrom && pose.blend < 1) {
      drawEmoji(pose.blendFrom, 1 - pose.blend);
      drawEmoji(pose.emoji, pose.blend);
    } else {
      drawEmoji(pose.emoji, 1);
    }
    ctx.restore();
  }

  private drawParticle(
    ctx: CanvasRenderingContext2D,
    p: CompiledParticle,
    time: number,
    additive: boolean,
    theme: 'dark' | 'light',
  ): boolean {
    const age = time - p.delay;
    if (age < 0 || age > p.life) return false;
    const progress = age / p.life;

    const pos = evaluateParticlePosition(p, age);
    const sizeMul = evaluateScalarCurve(p.sizeCurve, progress, 1);
    const defaultFade = progress < 0.1 ? progress / 0.1 : Math.pow(1 - progress, 1.15);
    let alpha = p.opacityCurve.length > 0 ? evaluateScalarCurve(p.opacityCurve, progress, 1) : defaultFade;
    if (p.twinkle) {
      alpha *= 0.45 + 0.55 * Math.abs(Math.sin(age * 13 + p.phase));
    }
    if (alpha <= 0.004) return false;

    let color: RGBA = p.colorCurve.length > 0 ? evaluateColorCurve(p.colorCurve, progress, p.color) : p.color;
    if (p.material === 'ember') {
      // Black-body cooling from white-gold to deep orange-red
      color = {
        r: 1,
        g: clamp(0.95 - progress * 0.72, 0.15, 1),
        b: clamp(0.7 - progress * 0.7, 0.02, 0.8),
        a: 1,
      };
    }

    const r = Math.max(0.6, p.size * sizeMul);
    const angle = p.orientToPath ? evaluateParticleHeading(p, age) : p.spin * age + p.phase;
    const flipScale = p.flip !== 0 ? Math.cos(p.flip * age + p.phase) : 1;

    ctx.save();
    ctx.globalAlpha = clamp(alpha * color.a, 0, 1);

    switch (p.kind) {
      case 'spark':
      case 'comet': {
        if (p.trail > 0) {
          const prev = evaluateParticlePosition(p, Math.max(0, age - Math.min(p.trail, age)));
          const grad = ctx.createLinearGradient(pos.x, pos.y, prev.x, prev.y);
          grad.addColorStop(0, rgbaToCss(color, 1));
          grad.addColorStop(1, rgbaToCss(color, 0));
          ctx.strokeStyle = grad;
          ctx.lineWidth = Math.max(1.2, r * (p.kind === 'comet' ? 1.8 : 1.1));
          ctx.lineCap = 'round';
          ctx.beginPath();
          ctx.moveTo(pos.x, pos.y);
          ctx.lineTo(prev.x, prev.y);
          ctx.stroke();
        }
        const g = ctx.createRadialGradient(pos.x, pos.y, 0, pos.x, pos.y, r * 2.2);
        g.addColorStop(0, '#ffffff');
        g.addColorStop(0.35, rgbaToCss(color, 0.95));
        g.addColorStop(1, rgbaToCss(color, 0));
        ctx.fillStyle = g;
        ctx.beginPath();
        ctx.arc(pos.x, pos.y, r * 2.2, 0, Math.PI * 2);
        ctx.fill();
        break;
      }

      case 'flash':
      case 'glow': {
        const rad = r * (p.kind === 'flash' ? 1.2 + progress * 0.6 : 1);
        const g = ctx.createRadialGradient(pos.x, pos.y, 0, pos.x, pos.y, rad);
        g.addColorStop(0, p.kind === 'flash' ? 'rgba(255,255,255,0.95)' : rgbaToCss(color, 0.7));
        g.addColorStop(0.4, rgbaToCss(color, 0.45));
        g.addColorStop(1, rgbaToCss(color, 0));
        ctx.fillStyle = g;
        ctx.beginPath();
        ctx.arc(pos.x, pos.y, rad, 0, Math.PI * 2);
        ctx.fill();
        break;
      }

      case 'smoke': {
        const lobes = p.material === 'billow' ? 3 : 2;
        const rad = r * (0.85 + progress * 0.55);
        for (let i = 0; i < lobes; i++) {
          const a = p.phase + i * 2.1 + age * 0.6;
          const ox = Math.cos(a) * rad * 0.25;
          const oy = Math.sin(a) * rad * 0.22;
          const g = ctx.createRadialGradient(pos.x + ox, pos.y + oy, 0, pos.x + ox, pos.y + oy, rad);
          g.addColorStop(0, rgbaToCss(color, p.material === 'billow' ? 0.55 : 0.42));
          g.addColorStop(0.6, rgbaToCss(color, 0.2));
          g.addColorStop(1, rgbaToCss(color, 0));
          ctx.fillStyle = g;
          ctx.beginPath();
          ctx.arc(pos.x + ox, pos.y + oy, rad, 0, Math.PI * 2);
          ctx.fill();
        }
        break;
      }

      case 'flame': {
        const rad = r * (1.0 - progress * 0.35);
        const g = ctx.createRadialGradient(pos.x, pos.y, 0, pos.x, pos.y, rad);
        g.addColorStop(0, 'rgba(255,250,210,0.95)');
        g.addColorStop(0.35, rgbaToCss(color, 0.85));
        g.addColorStop(0.75, 'rgba(210,50,12,0.38)');
        g.addColorStop(1, 'rgba(120,18,6,0)');
        ctx.fillStyle = g;
        ctx.beginPath();
        ctx.arc(pos.x, pos.y, rad, 0, Math.PI * 2);
        ctx.fill();
        break;
      }

      case 'ring': {
        const rad = r * (0.2 + 0.8 * Math.pow(progress, 0.55));
        const squashY = p.flip > 0 ? clamp(1 - p.flip * 0.65, 0.22, 1) : 1;
        ctx.translate(pos.x, pos.y);
        ctx.scale(1, squashY);
        ctx.strokeStyle = rgbaToCss(color, 1);
        ctx.lineWidth = Math.max(1.5, (1 - progress) * 8);
        ctx.beginPath();
        ctx.arc(0, 0, rad, 0, Math.PI * 2);
        ctx.stroke();
        break;
      }

      case 'orb': {
        const g = ctx.createRadialGradient(pos.x - r * 0.25, pos.y - r * 0.25, r * 0.08, pos.x, pos.y, r);
        if (p.variant === 'blackHole') {
          g.addColorStop(0, '#000000');
          g.addColorStop(0.68, '#080510');
          g.addColorStop(0.84, rgbaToCss(color, 0.95));
          g.addColorStop(1, rgbaToCss(color, 0));
        } else {
          g.addColorStop(0, '#ffffff');
          g.addColorStop(0.35, rgbaToCss(color, 0.95));
          g.addColorStop(1, rgbaToCss(color, 0));
        }
        ctx.fillStyle = g;
        ctx.beginPath();
        ctx.arc(pos.x, pos.y, r, 0, Math.PI * 2);
        ctx.fill();
        break;
      }

      case 'confetti': {
        ctx.translate(pos.x, pos.y);
        ctx.rotate(angle);
        ctx.scale(1, Math.max(0.18, Math.abs(flipScale)));
        const foilBoost = p.material === 'foil' && Math.abs(flipScale) > 0.85 ? 0.45 : 0;
        ctx.fillStyle = foilBoost > 0
          ? rgbaToCss({ r: Math.min(1, color.r + foilBoost), g: Math.min(1, color.g + foilBoost), b: Math.min(1, color.b + foilBoost), a: 1 }, 1)
          : rgbaToCss(color, 1);
        if (p.variant === 'circle' || p.variant === 'coin') {
          ctx.beginPath();
          ctx.arc(0, 0, r * 0.65, 0, Math.PI * 2);
          ctx.fill();
        } else if (p.variant === 'streamer') {
          ctx.fillRect(-r * 0.25, -r * 1.4, r * 0.5, r * 2.8);
        } else if (p.variant === 'diamond') {
          ctx.beginPath();
          ctx.moveTo(0, -r);
          ctx.lineTo(r * 0.7, 0);
          ctx.lineTo(0, r);
          ctx.lineTo(-r * 0.7, 0);
          ctx.closePath();
          ctx.fill();
        } else if (p.variant === 'petal' || p.variant === 'sakura' || p.variant === 'leaf') {
          ctx.beginPath();
          ctx.ellipse(0, 0, r * 0.85, r * 0.45, 0, 0, Math.PI * 2);
          ctx.fill();
        } else {
          ctx.fillRect(-r * 0.75, -r * 0.45, r * 1.5, r * 0.9);
        }
        break;
      }

      case 'glyph': {
        const img = this.glyphCache.get(p.glyph || '✨');
        if (img) {
          ctx.translate(pos.x, pos.y);
          ctx.rotate(angle);
          ctx.drawImage(img, -r * 0.6, -r * 0.6, r * 1.2, r * 1.2);
        }
        break;
      }

      case 'balloon': {
        ctx.translate(pos.x, pos.y);
        const g = ctx.createRadialGradient(-r * 0.22, -r * 0.25, r * 0.08, 0, 0, r * 0.8);
        g.addColorStop(0, '#ffffff');
        g.addColorStop(0.28, rgbaToCss(color, 0.95));
        g.addColorStop(1, rgbaToCss({ r: color.r * 0.6, g: color.g * 0.6, b: color.b * 0.6, a: 1 }, 0.95));
        ctx.fillStyle = g;
        ctx.beginPath();
        ctx.ellipse(0, 0, r * 0.48, r * 0.62, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.strokeStyle = theme === 'dark' ? 'rgba(255,255,255,0.35)' : 'rgba(0,0,0,0.3)';
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.moveTo(0, r * 0.62);
        ctx.quadraticCurveTo(Math.sin(age * 4 + p.phase) * 5, r * 1.0, 0, r * 1.35);
        ctx.stroke();
        break;
      }

      case 'star':
      case 'flake': {
        ctx.translate(pos.x, pos.y);
        ctx.rotate(angle);
        ctx.fillStyle = rgbaToCss(color, 1);
        const arms = p.kind === 'flake' ? 6 : 4;
        ctx.beginPath();
        for (let i = 0; i < arms * 2; i++) {
          const rad = i % 2 === 0 ? r : r * 0.26;
          const a = (i * Math.PI) / arms;
          if (i === 0) ctx.moveTo(Math.cos(a) * rad, Math.sin(a) * rad);
          else ctx.lineTo(Math.cos(a) * rad, Math.sin(a) * rad);
        }
        ctx.closePath();
        ctx.fill();
        break;
      }

      case 'heart': {
        ctx.translate(pos.x, pos.y);
        ctx.rotate(angle);
        ctx.fillStyle = rgbaToCss(color, 1);
        const s = r * 0.65;
        ctx.beginPath();
        ctx.moveTo(0, s * 0.8);
        ctx.bezierCurveTo(-s * 1.2, s * 0.1, -s * 1.1, -s * 0.95, 0, -s * 0.3);
        ctx.bezierCurveTo(s * 1.1, -s * 0.95, s * 1.2, s * 0.1, 0, s * 0.8);
        ctx.fill();
        break;
      }

      case 'shard':
      case 'hex': {
        ctx.translate(pos.x, pos.y);
        ctx.rotate(angle);
        ctx.fillStyle = rgbaToCss(color, 1);
        const sides = p.kind === 'hex' ? 6 : 4;
        ctx.beginPath();
        for (let i = 0; i < sides; i++) {
          const a = (i * Math.PI * 2) / sides;
          const rad = p.kind === 'shard' && i % 2 === 1 ? r * 0.48 : r;
          if (i === 0) ctx.moveTo(Math.cos(a) * rad, Math.sin(a) * rad);
          else ctx.lineTo(Math.cos(a) * rad, Math.sin(a) * rad);
        }
        ctx.closePath();
        ctx.fill();
        break;
      }

      case 'drop': {
        ctx.translate(pos.x, pos.y);
        ctx.rotate(angle);
        ctx.fillStyle = rgbaToCss(color, 0.9);
        ctx.beginPath();
        ctx.ellipse(0, 0, r * 0.35, r * 1.1, 0, 0, Math.PI * 2);
        ctx.fill();
        break;
      }

      case 'bubble': {
        ctx.strokeStyle = rgbaToCss(color, 0.85);
        ctx.lineWidth = Math.max(1.2, r * 0.12);
        ctx.beginPath();
        ctx.arc(pos.x, pos.y, r, 0, Math.PI * 2);
        ctx.stroke();
        ctx.fillStyle = 'rgba(255,255,255,0.65)';
        ctx.beginPath();
        ctx.arc(pos.x - r * 0.3, pos.y - r * 0.3, r * 0.22, 0, Math.PI * 2);
        ctx.fill();
        break;
      }

      case 'bolt': {
        if (p.points.length >= 2) {
          ctx.strokeStyle = rgbaToCss(color, 1);
          ctx.lineWidth = Math.max(1.5, r);
          ctx.lineCap = 'round';
          ctx.lineJoin = 'round';
          ctx.beginPath();
          ctx.moveTo(p.points[0]!.x, p.points[0]!.y);
          for (let i = 1; i < p.points.length; i++) ctx.lineTo(p.points[i]!.x, p.points[i]!.y);
          ctx.stroke();
          ctx.strokeStyle = '#ffffff';
          ctx.lineWidth = Math.max(0.8, r * 0.45);
          ctx.stroke();
        }
        break;
      }

      case 'bokeh': {
        const g = ctx.createRadialGradient(pos.x, pos.y, r * 0.2, pos.x, pos.y, r);
        g.addColorStop(0, rgbaToCss(color, 0.22));
        g.addColorStop(0.82, rgbaToCss(color, 0.42));
        g.addColorStop(1, rgbaToCss(color, 0));
        ctx.fillStyle = g;
        ctx.beginPath();
        ctx.arc(pos.x, pos.y, r, 0, Math.PI * 2);
        ctx.fill();
        break;
      }

      case 'butterfly': {
        const flap = 0.25 + 0.75 * Math.abs(Math.sin(age * 14 + p.phase));
        ctx.translate(pos.x, pos.y);
        ctx.rotate(angle);
        ctx.fillStyle = rgbaToCss(color, 0.95);
        ctx.beginPath();
        ctx.ellipse(-r * 0.45 * flap, -r * 0.12, r * 0.52 * flap, r * 0.34, -0.3, 0, Math.PI * 2);
        ctx.ellipse(r * 0.45 * flap, -r * 0.12, r * 0.52 * flap, r * 0.34, 0.3, 0, Math.PI * 2);
        ctx.fill();
        break;
      }

      case 'ray':
      case 'beam':
      case 'arc':
      case 'ribbon': {
        ctx.translate(pos.x, pos.y);
        ctx.rotate(angle);
        const g = ctx.createLinearGradient(0, 0, r * 2.5, 0);
        g.addColorStop(0, rgbaToCss(color, 0.65));
        g.addColorStop(1, rgbaToCss(color, 0));
        ctx.fillStyle = g;
        ctx.fillRect(0, -r * 0.22, r * 2.5, r * 0.44);
        break;
      }

      default: {
        ctx.fillStyle = rgbaToCss(color, additive ? 0.9 : 0.85);
        ctx.beginPath();
        ctx.arc(pos.x, pos.y, r, 0, Math.PI * 2);
        ctx.fill();
        break;
      }
    }

    ctx.restore();
    return true;
  }
}
