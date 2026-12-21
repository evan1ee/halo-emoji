/**
 * Closed-form particle physics & camera shake matching packages/ios/Sources/HaloFXCore/EffectScript+Particle.swift
 * and EffectRenderer.swift.
 */
import type { CompiledParticle, CompiledShake } from '../recipe/types.ts';

function ballisticPos(p: CompiledParticle, age: number): [number, number] {
  if (p.drag < 0.001) {
    return [
      p.originX + p.vx * age,
      p.originY + p.vy * age + 0.5 * p.gravity * age * age,
    ];
  }
  const reach = (1 - Math.exp(-p.drag * age)) / p.drag;
  return [
    p.originX + p.vx * reach,
    p.originY + (p.vy - p.gravity / p.drag) * reach + (p.gravity / p.drag) * age,
  ];
}

export function evaluateParticlePosition(p: CompiledParticle, age: number): { x: number; y: number } {
  let x = p.originX;
  let y = p.originY;
  const m = p.motion;

  switch (m.type) {
    case 'ballistic': {
      [x, y] = ballisticPos(p, age);
      break;
    }
    case 'orbital': {
      if (m.radialVelocity < -25 && m.startRadius > 4) {
        const k = Math.min(2.2, Math.abs(m.radialVelocity) / m.startRadius);
        const radius = m.startRadius * Math.exp(-k * age);
        const spinIntegral = (Math.exp(0.65 * k * age) - 1) / (0.65 * k);
        const angle = p.phase + m.angularVelocity * spinIntegral;
        x = m.centerX + Math.cos(angle) * radius;
        y = m.centerY + Math.sin(angle) * radius;
      } else {
        const radius = Math.max(0, m.startRadius + m.radialVelocity * age);
        const angle = p.phase + m.angularVelocity * age;
        x = m.centerX + Math.cos(angle) * radius;
        y = m.centerY + Math.sin(angle) * radius;
      }
      break;
    }
    case 'homing': {
      const t = Math.min(1, Math.max(0, age / Math.max(0.001, p.life)));
      const u = 1 - Math.pow(1 - t, 3);
      x = p.originX + (m.targetX - p.originX) * u;
      y = p.originY + (m.targetY - p.originY) * u - Math.sin(u * Math.PI) * m.arcHeight;
      break;
    }
    case 'bounce': {
      x = p.originX + p.vx * age;
      if (p.gravity <= 0.001) {
        y = p.originY + p.vy * age;
      } else {
        const y0 = Math.min(p.originY, m.floorY);
        const disc = Math.max(0, p.vy * p.vy - 2 * p.gravity * (y0 - m.floorY));
        const t0 = (-p.vy + Math.sqrt(disc)) / p.gravity;
        if (age <= t0) {
          y = y0 + p.vy * age + 0.5 * p.gravity * age * age;
        } else {
          const r = Math.min(0.92, Math.max(0, m.restitution));
          let v = Math.abs(p.vy + p.gravity * t0) * r;
          let rem = age - t0;
          y = m.floorY;
          for (let i = 0; i < 6; i++) {
            const dur = (2 * v) / p.gravity;
            if (dur < 0.02) break;
            if (rem <= dur) {
              y = m.floorY - v * rem + 0.5 * p.gravity * rem * rem;
              break;
            }
            rem -= dur;
            v *= r;
          }
        }
      }
      break;
    }
    case 'spring': {
      const w = Math.max(0.5, m.stiffness);
      const z = Math.max(0.5, m.damping);
      const decay = Math.exp(-z * age);
      const factor = 1 - decay * (Math.cos(w * age) + (z / w) * Math.sin(w * age));
      x = p.originX + (m.targetX - p.originX) * factor;
      y = p.originY + (m.targetY - p.originY) * factor;
      break;
    }
    case 'figureEight': {
      const theta = p.phase + m.rate * age;
      x = m.centerX + m.radiusX * Math.sin(theta);
      y = m.centerY + m.radiusY * Math.sin(2 * theta) * 0.5;
      break;
    }
    case 'bezier': {
      const t = Math.min(1, Math.max(0, age / Math.max(0.001, p.life)));
      const mt = 1 - t;
      const mt2 = mt * mt;
      const t2 = t * t;
      x = mt2 * mt * p.originX + 3 * mt2 * t * m.c1x + 3 * mt * t2 * m.c2x + t2 * t * m.tx;
      y = mt2 * mt * p.originY + 3 * mt2 * t * m.c1y + 3 * mt * t2 * m.c2y + t2 * t * m.ty;
      break;
    }
    case 'glide': {
      [x, y] = ballisticPos(p, age);
      const w = Math.max(0.05, m.rate);
      const theta = w * age + p.phase;
      x += m.amplitude * (Math.sin(theta) - Math.sin(p.phase));
      y += (m.lift / (2 * w)) * (Math.sin(2 * theta) - Math.sin(2 * p.phase));
      break;
    }
    case 'gust': {
      [x, y] = ballisticPos(p, age);
      const w = Math.max(0.05, m.rate);
      const phi = -m.lag * p.originX;
      x += m.strength * (age / 2 - (Math.sin(2 * (w * age + phi)) - Math.sin(2 * phi)) / (4 * w));
      break;
    }
    case 'wave': {
      [x, y] = ballisticPos(p, age);
      const speed = Math.hypot(p.vx, p.vy);
      const perpX = speed > 0.001 ? -p.vy / speed : 0;
      const perpY = speed > 0.001 ? p.vx / speed : 1;
      const offset = m.amplitude * Math.sin(m.frequency * age + p.phase);
      x += perpX * offset;
      y += perpY * offset;
      break;
    }
    case 'track': {
      const count = m.points.length >> 1;
      if (count > 0) {
        const f = Math.max(0, Math.min(count - 1, age / Math.max(m.dt, 1e-4)));
        const i0 = Math.floor(f);
        const i1 = Math.min(count - 1, i0 + 1);
        const frac = f - i0;
        x = m.points[i0 * 2]! + (m.points[i1 * 2]! - m.points[i0 * 2]!) * frac;
        y = m.points[i0 * 2 + 1]! + (m.points[i1 * 2 + 1]! - m.points[i0 * 2 + 1]!) * frac;
      }
      break;
    }
  }

  if (p.sway !== 0) {
    const rate = p.swayRate || 2.5;
    const harmonic =
      0.74 * Math.sin(rate * age + p.phase) +
      0.26 * Math.sin(rate * 1.87 * age + p.phase * 1.63 + 1.1);
    x += p.sway * harmonic;
  }
  if (p.bob !== 0) {
    const rate = (p.swayRate || 2.5) * 0.73;
    const harmonic =
      0.76 * Math.cos(rate * age + p.phase) +
      0.24 * Math.cos(rate * 1.79 * age + p.phase * 1.41 + 0.7);
    y += p.bob * harmonic;
  }
  return { x, y };
}

export function evaluateParticleHeading(p: CompiledParticle, age: number): number {
  if (!p.orientToPath) return 0;
  const next = evaluateParticlePosition(p, Math.min(p.life, age + 0.012));
  const prev = evaluateParticlePosition(p, Math.max(0, age - 0.012));
  const dx = next.x - prev.x;
  const dy = next.y - prev.y;
  return dx * dx + dy * dy > 0.0001 ? Math.atan2(dy, dx) + p.phase : 0;
}

export function evaluateShakeOffset(shakes: readonly CompiledShake[], time: number): { dx: number; dy: number } {
  let dx = 0;
  let dy = 0;
  for (const s of shakes) {
    const age = time - s.time;
    if (age < 0 || age >= s.life) continue;
    const decay = Math.pow(1 - age / s.life, 2);
    const amp = s.amplitude * decay;
    const angle = age * s.frequency * 2 * Math.PI + s.phase;
    dx += Math.cos(angle) * amp;
    dy += Math.sin(angle * 1.37 + 1.1) * amp * 0.75;
  }
  return { dx, dy };
}
