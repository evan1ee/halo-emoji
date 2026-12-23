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
        EffectSoftShape.draw(EffectSoftShape.bolt(particle, age: age, progress: progress, time: particle.delay + age), in: context)
    }
}
