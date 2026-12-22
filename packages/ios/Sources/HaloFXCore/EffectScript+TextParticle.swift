#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

// A message letter particle (`EffectTextFormation`): assemble, hold, disperse.
extension EffectScript {
    /// One element particle forming an optional message on screen (`EffectTextFormation`, Style A).
    package struct TextParticle: Sendable {
        package var shape: EffectTextFormation.Shape
        package var spawn: EffectTextFormation.Spawn
        package var hold: EffectTextFormation.Hold
        package var disperse: EffectTextFormation.Disperse
        package var color: EffectColor
        package var origin: CGPoint
        package var target: CGPoint
        package var center: CGPoint
        package var delay: Double
        package var assembleDuration: Double
        package var holdEnd: Double
        package var life: Double
        package var size: Double
        package var arcHeight: Double
        package var phase: Double
        package var spin: Double
        package var twinkleRate: Double
        package var disperseVelocity: EffectVector

        package func state(at time: TimeInterval) -> (position: CGPoint, previous: CGPoint, alpha: Double, scale: Double)? {
            let age = time - delay
            guard age >= 0, age <= life else { return nil }

            let holdLocalEnd = holdEnd - delay
            if age < assembleDuration {
                let pos = assembledPosition(at: age)
                let prev = assembledPosition(at: max(0, age - 0.04))
                let t = min(1, age / max(0.001, assembleDuration))
                let u = 1 - pow(1 - t, 3)
                let scale: Double
                if spawn == .popIn {
                    scale = t < 0.7 ? (0.12 + 1.13 * (t / 0.7)) : (1.25 - 0.25 * ((t - 0.7) / 0.3))
                } else {
                    scale = 0.65 + 0.35 * u
                }
                return (pos, prev, min(1, age / 0.14), scale)
            } else if age < holdLocalEnd {
                return holdState(at: time)
            } else {
                let dt = max(0, age - holdLocalEnd)
                let pdt = max(0, dt - 0.04)
                let disperseSpan = max(0.2, life - holdLocalEnd)
                let prog = min(1, dt / disperseSpan)
                let pos = dispersedPosition(dt: dt, span: disperseSpan)
                let prev = dispersedPosition(dt: pdt, span: disperseSpan)
                var alpha = max(0, 1 - pow(prog, 1.35))
                if shape == .spark || shape == .ember {
                    alpha *= max(0, 0.45 + 0.55 * sin(time * 26 + phase))
                }
                if disperse == .glitchOut {
                    alpha *= sin(time * 38 + phase) > -0.25 ? 1.0 : 0.15
                }
                alpha = min(1, max(0, alpha))
                let scale: Double = switch disperse {
                case .implode: max(0.12, 1 - prog * 0.85)
                case .steamDissipate: 1.0 + prog * 0.75
                case .popBurst: 1.0 + prog * 0.55
                default: max(0.3, 1 - prog * 0.35)
                }
                return (pos, prev, alpha, scale)
            }
        }

        private func assembledPosition(at age: Double) -> CGPoint {
            let t = min(1, max(0, age / max(0.001, assembleDuration)))
            let u = 1 - pow(1 - t, 3)
            if spawn == .vortexIn {
                let dx = origin.x - target.x
                let dy = origin.y - target.y
                let rem = 1 - u
                let theta = rem * 2.4
                let cosT = cos(theta), sinT = sin(theta)
                return CGPoint(
                    x: target.x + (dx * cosT - dy * sinT) * rem,
                    y: target.y + (dx * sinT + dy * cosT) * rem
                )
            }
            let arc = arcHeight > 0 ? -sin(u * .pi) * arcHeight : 0
            return CGPoint(
                x: origin.x + (target.x - origin.x) * u,
                y: origin.y + (target.y - origin.y) * u + arc
            )
        }

        private func holdState(at time: TimeInterval) -> (position: CGPoint, previous: CGPoint, alpha: Double, scale: Double) {
            switch hold {
            case .gentleBob:
                let bobAmp: Double = shape == .balloon ? 1.3 : (shape == .firefly || shape == .wisp ? 1.1 : 0.55)
                let point = CGPoint(
                    x: target.x + cos(time * 3.1 + phase) * bobAmp * 0.7,
                    y: target.y + sin(time * 3.6 + phase) * bobAmp
                )
                let alpha = (shape == .spark || shape == .firefly) ? 0.70 + 0.30 * sin(time * twinkleRate + phase) : 1.0
                return (point, point, alpha, 1.0)
            case .heartbeat:
                let cycle = (time * 1.14).truncatingRemainder(dividingBy: 1.0)
                let beat1 = exp(-pow((cycle - 0.14) / 0.055, 2))
                let beat2 = 0.72 * exp(-pow((cycle - 0.30) / 0.055, 2))
                let pulse = min(1, beat1 + beat2)
                let point = CGPoint(
                    x: target.x + (target.x - center.x) * pulse * 0.035,
                    y: target.y + (target.y - center.y) * pulse * 0.035
                )
                return (point, point, min(1, 0.88 + 0.12 * pulse), 1.0 + pulse * 0.18)
            case .shimmer:
                let point = CGPoint(
                    x: target.x + cos(time * 2.4 + phase) * 0.45,
                    y: target.y + sin(time * 2.8 + phase) * 0.45
                )
                let tw = 0.55 + 0.45 * sin(time * twinkleRate + phase)
                return (point, point, tw, 0.88 + 0.24 * tw)
            case .wave:
                let wavePhase = target.x * 0.032 - time * 5.2
                let point = CGPoint(
                    x: target.x + cos(wavePhase + phase * 0.2) * 1.2,
                    y: target.y + sin(wavePhase) * 3.6
                )
                return (point, point, 0.84 + 0.16 * sin(wavePhase + 1.0), 0.94 + 0.10 * sin(wavePhase))
            case .heatRise:
                let point = CGPoint(
                    x: target.x + sin(time * 9.5 + phase) * 1.1,
                    y: target.y - abs(sin(time * 6.0 + phase)) * 1.8
                )
                let alpha = 0.76 + 0.24 * sin(time * (twinkleRate * 0.8) + phase)
                let scale = 0.92 + 0.16 * sin(time * 7.5 + phase)
                return (point, point, alpha, scale)
            case .freezeLock:
                let glint = pow(max(0, sin((target.x + target.y) * 0.018 - time * 4.2)), 6)
                return (target, target, 0.86 + 0.14 * glint, 1.0 + 0.14 * glint)
            case .glitchJitter:
                let tick = floor(time * 14)
                let raw = sin(tick * 12.9898 + phase * 78.233) * 43_758.5453
                let frac = raw - floor(raw)
                if frac > 0.82 {
                    let point = CGPoint(
                        x: target.x + (frac - 0.91) * 46,
                        y: target.y + sin(tick + phase) * 1.5
                    )
                    return (point, point, 0.45 + 0.55 * abs(sin(tick * 3 + phase)), 1.0)
                }
                return (target, target, 0.95, 1.0)
            case .vortexHum:
                let dx = target.x - center.x
                let dy = target.y - center.y
                let swirl = 0.028 * sin(time * 3.4)
                let breathe = 1.0 + 0.025 * sin(time * 2.8 + phase * 0.15)
                let cosS = cos(swirl), sinS = sin(swirl)
                let point = CGPoint(
                    x: center.x + (dx * cosS - dy * sinS) * breathe,
                    y: center.y + (dx * sinS + dy * cosS) * breathe
                )
                return (point, point, 0.82 + 0.18 * sin(time * 5.0 + phase), 0.94 + 0.12 * sin(time * 4.2 + phase))
            }
        }

        private func dispersedPosition(dt: Double, span: Double) -> CGPoint {
            switch disperse {
            case .gravity:
                return CGPoint(x: target.x + disperseVelocity.dx * dt * 0.65,
                               y: target.y + disperseVelocity.dy * dt * 0.75 + 210 * dt * dt)
            case .floatUp:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + sin(dt * 4 + phase) * 16,
                               y: target.y + disperseVelocity.dy * dt)
            case .windRight:
                return CGPoint(x: target.x + disperseVelocity.dx * dt,
                               y: target.y + disperseVelocity.dy * dt + sin(dt * 5 + phase) * 18)
            case .flutterDown:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + sin(dt * 6 + phase) * 14,
                               y: target.y + disperseVelocity.dy * dt + 140 * dt * dt)
            case .crackle:
                return CGPoint(x: target.x + disperseVelocity.dx * dt,
                               y: target.y + disperseVelocity.dy * dt + 165 * dt * dt)
            case .wander:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + cos(phase + dt * 2.5) * 24,
                               y: target.y + disperseVelocity.dy * dt + sin(phase + dt * 2.1) * 24)
            case .implode:
                let pull = min(1, pow(dt / span, 1.45))
                let dx = target.x - center.x
                let dy = target.y - center.y
                let angle = pull * 4.2
                let rem = 1 - pull
                return CGPoint(
                    x: center.x + (dx * cos(angle) - dy * sin(angle)) * rem,
                    y: center.y + (dx * sin(angle) + dy * cos(angle)) * rem
                )
            case .shatter:
                return CGPoint(x: target.x + disperseVelocity.dx * dt,
                               y: target.y + disperseVelocity.dy * dt + 260 * dt * dt)
            case .steamDissipate:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + sin(dt * 3.2 + phase) * 22,
                               y: target.y + disperseVelocity.dy * dt)
            case .waveWash:
                return CGPoint(x: target.x + disperseVelocity.dx * dt,
                               y: target.y + disperseVelocity.dy * dt + sin(target.x * 0.025 + dt * 7.0) * 24)
            case .glitchOut:
                let step = floor(dt * 18) / 18
                return CGPoint(x: target.x + disperseVelocity.dx * step,
                               y: target.y + disperseVelocity.dy * step)
            case .popBurst:
                let reach = (1 - exp(-4.5 * dt)) * 0.35
                return CGPoint(x: target.x + disperseVelocity.dx * reach,
                               y: target.y + disperseVelocity.dy * reach)
            case .emberAscend:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + sin(dt * 7.5 + phase) * 18,
                               y: target.y + disperseVelocity.dy * dt - 120 * dt * dt)
            }
        }
    }
}
