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

/// How a particle stands at one moment, for every backend.
extension ShapeBuilder {
    /// A path-oriented particle's heading at `age` plus its phase; 0 when it doesn't orient or barely moves.
    package static func heading(_ particle: EffectScript.Particle, age: Double) -> Double {
        guard particle.orientToPath else { return 0 }
        let nextPt = particle.position(at: min(particle.life, age + 0.012))
        let prevPt = particle.position(at: max(0, age - 0.012))
        let dx = nextPt.x - prevPt.x, dy = nextPt.y - prevPt.y
        return dx * dx + dy * dy > 0.0001 ? atan2(dy, dx) + particle.phase : 0
    }

    /// Temporal variation: soft kinds breathe with coherent noise of show time (zero cost when the instance has none).
    package static func organic(_ particle: EffectScript.Particle, index: Int, at time: TimeInterval,
                        variation: EffectVariation) -> EffectScript.Particle {
        guard variation.flicker > 0, EffectScript.breathing.contains(particle.kind) else { return particle }
        var copy = particle
        copy.size *= 1 + variation.temporal(at: time, index: index)
        return copy
    }

    /// `particle` with its life curves evaluated at `progress`: size and colour applied, opacity returned.
    package static func matured(_ particle: EffectScript.Particle, at progress: Double) -> (particle: EffectScript.Particle, opacity: Double) {
        var copy = particle
        if !particle.sizeCurve.isEmpty { copy.size *= particle.sizeMultiplier(at: progress) }
        if !particle.colorCurve.isEmpty { copy.color = particle.resolvedColor(at: progress) }
        return (copy, particle.opacityMultiplier(at: progress))
    }

    /// The velocity-aligned streak of a stretched particle, nil when it has no stretch or barely moves.
    package static func stretched(_ particle: EffectScript.Particle, age: Double, progress: Double, head: CGPoint) -> EffectSoftShape? {
        guard particle.stretch > 0.01, [.spark, .comet, .shard, .drop].contains(particle.kind) else { return nil }
        let previous = particle.position(at: max(0, age - 0.016)), next = particle.position(at: min(particle.life, age + 0.016))
        let vx = (next.x - previous.x) / 0.032, vy = (next.y - previous.y) / 0.032, speed = hypot(vx, vy)
        guard speed > 8 else { return nil }
        let length = min(particle.size * 12, particle.size * (1 + particle.stretch * speed * 0.012))
        let tail = CGPoint(x: head.x - vx / speed * length, y: head.y - vy / speed * length)
        let path = (0...3).map { CGPoint(x: tail.x + (head.x - tail.x) * Double($0) / 3, y: tail.y + (head.y - tail.y) * Double($0) / 3) }
        return .streak(path, max(1, particle.size * 0.6), .init(color: particle.color, alpha: sin(min(1, progress) * .pi)))
    }
}
