import Foundation
import HaloFXCore
import HaloFXDraw

/// The renderer's names for the motion both backends share (`ShapeBuilder`).
extension EffectRenderer {
    package static func heading(_ particle: EffectScript.Particle, age: Double) -> Double {
        ShapeBuilder.heading(particle, age: age)
    }

    package static func organic(_ particle: EffectScript.Particle, index: Int, at time: TimeInterval,
                                variation: EffectVariation) -> EffectScript.Particle {
        ShapeBuilder.organic(particle, index: index, at: time, variation: variation)
    }

    package static func matured(_ particle: EffectScript.Particle, at progress: Double) -> (particle: EffectScript.Particle, opacity: Double) {
        ShapeBuilder.matured(particle, at: progress)
    }

    package static func stretched(_ particle: EffectScript.Particle, age: Double, progress: Double, head: CGPoint) -> EffectSoftShape? {
        ShapeBuilder.stretched(particle, age: age, progress: progress, head: head)
    }
}
