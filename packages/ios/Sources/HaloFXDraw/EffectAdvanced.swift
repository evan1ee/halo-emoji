#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import HaloFXCore

/// Advanced effect primitives: combustion flames, cooling embers, billowing smoke, foil/paper flip shading, beam-lit dust
/// and defocused near-field snow. Every function is a pure function of (particle, age) — no frame state — so frames stay
/// scrubbable. Mirrors `web/src/features/effects/effectAdvanced.ts` line for line; keep the two in step.
package enum EffectAdvanced {
    /// sRGB components as the plan writes them. A system colour carries Apple's light-appearance values.
    package static func components(_ color: EffectColor) -> (r: Double, g: Double, b: Double) {
        (color.red, color.green, color.blue)
    }

    /// Three incommensurate harmonics in [-1, 1]: flicker that never visibly repeats within a 5 s show.
    package static func harmonicNoise(_ t: Double, _ phase: Double) -> Double {
        0.5 * sin(t * 11.3 + phase) + 0.3 * sin(t * 17.9 + phase * 1.7 + 0.9) + 0.2 * sin(t * 29.1 + phase * 0.6 + 2.3)
    }

    private static let emberStops: [(Double, Double, Double, Double)] = [
        (0.0, 0.32, 0.05, 0.02), (0.25, 0.84, 0.19, 0.05), (0.5, 1.0, 0.5, 0.12), (0.75, 1.0, 0.8, 0.36), (1.0, 1.0, 0.97, 0.86),
    ]

    /// Approximate incandescent (black-body) colour for a normalised temperature: 1 = white-hot, 0 = dull ember.
    package static func emberRGB(_ heat: Double) -> (Double, Double, Double) {
        let h = min(1, max(0, heat))
        for i in 1..<emberStops.count where h <= emberStops[i].0 {
            let lo = emberStops[i - 1], hi = emberStops[i]
            let u = (h - lo.0) / (hi.0 - lo.0)
            return (lo.1 + (hi.1 - lo.1) * u, lo.2 + (hi.2 - lo.2) * u, lo.3 + (hi.3 - lo.3) * u)
        }
        return (1, 0.97, 0.86)
    }

    package static func emberColor(_ heat: Double) -> EffectColor {
        let c = emberRGB(heat)
        return EffectColor(red: c.0, green: c.1, blue: c.2)
    }

    /// One sprite of a combustion flame, about the flame's root: `x` leans by `lean` × `y`.
    package struct CombustionSprite: Sendable {
        package var rect: CGRect
        package var lean: Double
        package var frame: Int
        /// The pale core (baked colour), else the envelope (multiplied by the flame's colour).
        package var isCore: Bool
        package var opacity: Double
    }

    /// The same flame as `drawCombustionFlame`, for the compositor: cross-faded envelopes and cores, then the flamelet a dying
    /// tongue sheds (drawn here with the envelope sprite instead of a path).
    package static func combustionSprites(_ particle: EffectScript.Particle, age: Double, progress: Double) -> [CombustionSprite] {
        let side = particle.size
        let n1 = harmonicNoise(age, particle.phase)
        let n2 = harmonicNoise(age * 0.83 + 3.1, particle.phase * 1.3)
        let grow = min(1, age / 0.14)
        let h = side * (2.25 + 0.42 * n1) * grow * (1 - 0.45 * progress)
        let w = side * (0.8 + 0.1 * n2) * (1 - 0.3 * progress)
        guard h > 0.5 else { return [] }
        let opacity = min(1, age / 0.08) * (progress < 0.7 ? 1 : (1 - progress) / 0.3)
        let tipX = side * 0.55 * n2, midX = side * 0.22 * n1
        let lean = -(tipX + midX) / max(h, 1e-3)
        let clock = age * 7 + particle.phase * 3
        let frame = Int(floor(clock)), blend = clock - floor(clock), count = SpriteSheets.flameFrames
        let rect = CGRect(x: -w * 1.15, y: -h * 0.9, width: w * 2.3, height: h * 1.18)
        var out: [CombustionSprite] = []
        for (k, weight) in [(frame, 1 - blend), (frame + 1, blend)] where weight > 0.01 {
            let sprite = ((k % count) + count) % count
            out.append(.init(rect: rect, lean: lean, frame: sprite, isCore: false, opacity: opacity * weight * 0.95 * (1 - 0.6 * progress)))
            out.append(.init(rect: rect.insetBy(dx: w * 0.12, dy: 0).offsetBy(dx: 0, dy: h * 0.06), lean: lean, frame: sprite, isCore: true,
                             opacity: opacity * weight))
        }
        if progress > 0.45 {
            let shed = (progress - 0.45) / 0.55, fr = side * 0.26 * (1 - shed)
            if fr > 0.3 {
                out.append(.init(rect: CGRect(x: tipX * 1.2 - fr, y: -h * 0.78 - side * 0.9 * shed - fr * 1.87, width: fr * 2, height: fr * 2.4),
                                 lean: 0, frame: ((frame % count) + count) % count, isCore: false, opacity: opacity * 0.6 * (1 - shed)))
            }
        }
        return out
    }

    /// Theme-aware smoke tone: lit grey reads against a dark veil, ink grey against white chat chrome.
    package static func smokeTone(_ color: EffectColor, lightMode: Bool) -> EffectColor {
        let c = components(color)
        let luma = 0.3 * c.r + 0.59 * c.g + 0.11 * c.b
        let target = lightMode ? min(luma, 0.44) : max(luma, 0.55)
        let k = target / max(0.01, luma)
        return EffectColor(red: min(1, c.r * k), green: min(1, c.g * k), blue: min(1, c.b * k))
    }

    /// The lobes of `drawBillowSmoke`, as soft shapes both renderers draw.
    package static func billowLobes(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint,
                            lightMode: Bool) -> [EffectSoftShape] {
        let radius = particle.size * (0.45 + 1.15 * sqrt(progress))
        // Dense enough at birth that the billows hide each other, thin as air at the end.
        let density = (lightMode ? 0.24 : 0.23) * pow(1 - progress, 1.05) * min(1, age / 0.12)
        guard radius > 0.5, density > 0.003 else { return [] }
        let tone = smokeTone(particle.color, lightMode: lightMode)
        let roll = 0.4 * age + particle.phase
        var lobes: [EffectSoftShape] = []
        for i in 0..<5 {
            let index = Double(i)
            let a = roll + index * 2.39996 + particle.phase * 1.7
            let dist = radius * (0.18 + 0.3 * hash01(index, particle.phase))
            var lx = center.x + cos(a) * dist
            var ly = center.y + sin(a) * dist * 0.8
            let upper = ly < center.y
            if upper { ly -= radius * 0.22 * progress }
            lx += sin(age * 0.9 + index + particle.phase) * radius * 0.06
            let r = radius * (0.5 + 0.32 * hash01(index + 7, particle.phase)) * (upper ? 1 + 0.18 * progress : 1)
            let la = density * (i == 0 ? 0.95 : 0.62)
            // The puff is one body lit from above, not five.
            let lit = 1 - 0.3 * max(-1, min(1, (ly - center.y) / (radius * 0.45)))
            guard r > 0.01, la > 0.0005 else { continue }
            lobes.append(.disc(CGPoint(x: lx, y: ly), r * 1.25, .puff(.init(color: toned(tone, lit), alpha: min(1, la * (lightMode ? 2.2 : 3.0))), sprite: i + Int(particle.phase * 7),
                                                                    rotation: upright(particle.phase * 3 + index * 1.3) + age * 0.1, wear: progress, flow: age + particle.phase + index * 3)))
        }
        return lobes
    }

    /// `color` brighter or darker.
    private static func toned(_ color: EffectColor, _ k: Double) -> EffectColor {
        let c = components(color)
        return EffectColor(red: min(1, c.r * k), green: min(1, c.g * k), blue: min(1, c.b * k))
    }

    /// A small lean out of any angle: a puff is painted lit from above, so it must never stand on its head.
    package static func upright(_ angle: Double) -> Double { 0.45 * sin(angle) }

    /// Flip-angle material shading for confetti. Paper: Lambert-like diffuse. Foil: diffuse plus a narrow specular glint.
    package static func flipShade(_ color: EffectColor, turn: Double, material: EffectScript.Particle.Material) -> EffectColor {
        let c = components(color)
        let facing = abs(turn)
        let foil = material == .foil
        let diffuse = foil ? 0.5 + 0.5 * facing : 0.62 + 0.38 * facing
        let glint = foil ? pow(facing, 18) : 0
        func mix(_ v: Double) -> Double { min(1, v * diffuse + glint * (1 - v * diffuse)) }
        return EffectColor(red: mix(c.r), green: mix(c.g), blue: mix(c.b))
    }

    /// Light a cone gives a point at `time`: Gaussian across the cone × gentle distance falloff × the beam's envelope.
    package static func beamIllumination(_ lights: [EffectScript.LightCone], at point: CGPoint, time: Double) -> Double {
        var best = 0.0
        for light in lights {
            let age = time - light.start
            guard age >= 0, age <= light.life else { continue }
            let env = pow(sin(age / light.life * .pi), 0.5)
            let dx = point.x - light.origin.x, dy = point.y - light.origin.y
            let dist = hypot(dx, dy)
            guard dist <= light.reach, dist >= 0.001 else { continue }
            var diff = atan2(dy, dx) - (light.angle + light.spin * age)
            diff = atan2(sin(diff), cos(diff))
            let across = diff / max(0.01, light.spread)
            best = max(best, exp(-across * across * 1.6) * (1 - 0.55 * (dist / light.reach)) * env)
        }
        return best
    }

    /// Ember heat over life: starts white-hot, cools quickly at first (radiative loss ∝ T⁴), then lingers as a red glow.
    package static func emberHeat(_ progress: Double) -> Double { pow(max(0, 1 - progress), 1.6) }

    private static func hash01(_ i: Double, _ phase: Double) -> Double {
        let v = sin(i * 12.9898 + phase * 78.233) * 43758.5453
        return v - floor(v)
    }
}
