import SwiftUI
import HaloFXCore
import HaloFXDraw

/// The back and light layers' drawn shapes: sun rays, aurora curtains, light beams, luminous arcs and lightning.
extension EffectRenderer {
    /// Soft beams fanning out from a sun, turning slowly (`EffectSoftShape.rays`, shared with the GPU compositor).
    static func drawRays(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint, in context: GraphicsContext) {
        EffectSoftShape.draw(EffectSoftShape.rays(particle, age: age, progress: progress, center: center), in: context)
    }

    /// An aurora curtain or sea band across the whole stage (`EffectSoftShape.ribbon`).
    static func drawRibbon(_ particle: EffectScript.Particle, age: Double, progress: Double, width: Double, in context: GraphicsContext) {
        EffectSoftShape.draw(EffectSoftShape.ribbon(particle, age: age, progress: progress, width: width), in: context)
    }

    /// A directional light cone with soft lateral falloff (`EffectSoftShape.beam`).
    static func drawBeam(_ particle: EffectScript.Particle, age: Double, progress: Double, origin: CGPoint,
                         in context: GraphicsContext) {
        EffectSoftShape.draw(EffectSoftShape.beam(particle, age: age, progress: progress, origin: origin), in: context)
    }

    /// A glowing luminous curved arc (`EffectSoftShape.arc`).
    static func drawArc(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint,
                        in context: GraphicsContext) {
        EffectSoftShape.draw(EffectSoftShape.arc(particle, age: age, progress: progress, center: center), in: context)
    }

    /// A lightning bolt along `points`: bright at once, then flickering out.
    static func drawBolt(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        let flicker = progress < 0.2 ? 1 : (sin(age * 70 + particle.phase) > -0.2 ? 1 - progress : 0.15 * (1 - progress))
        // Tapered from its origin to its tip (capability C3), so a branch reads as discharge rather than a drawn line.
        func band(_ width: Double) -> Path {
            var path = Path()
            path.addLines(EffectSoftShape.taperedOutline(particle.points, halfWidth: width / 2) { u in 1 - 0.7 * u })
            path.closeSubpath()
            return path
        }
        var glow = context
        glow.addFilter(.blur(radius: particle.size * 1.2))
        glow.fill(band(particle.size * 5), with: .color(particle.color.swiftUI.opacity(0.35 * flicker)))
        context.fill(band(particle.size * 1.8), with: .color(particle.color.swiftUI.opacity(0.8 * flicker)))
        context.fill(band(particle.size * 0.7), with: .color(.white.opacity(flicker)))
    }
}
