#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Solid shapes particles cannot pass through (`visual.colliders`, ADR-0037). Like a force field, they act while the show is
/// built: each particle's path is integrated once at a fixed step and kept as a `ParticleTrack`, so a frame stays a pure
/// function of time. A collider on a character moves with it, and what it strikes takes on its speed.
package struct CollisionWorld: Sendable {
    package enum Shape: Sendable { case circle, capsule, slope }

    /// One collider on one stage, in points.
    package struct Collider: Sendable {
        package var id: String
        package var shape: Shape
        package var at: Place
        package var to: Place?
        package var radius: EffectCurve
        package var angle: Double
        package var bounce: Double
        package var friction: Double
        package var absorb: Bool
        package var start: Double
        package var end: Double
        package var emits: String?

        /// The nearest surface at `t`: how far `p` is from it (negative inside) and the way out.
        package func surface(_ p: CGPoint, _ t: Double) -> (distance: Double, normal: EffectVector, along: Double) {
            let a = at.point(t)
            switch shape {
            case .slope:
                let n = EffectVector(dx: sin(angle), dy: -cos(angle))
                return ((p.x - a.x) * n.dx + (p.y - a.y) * n.dy, n, 0)
            case .circle: return Self.round(p, a, radius.value(at: t), 0)
            case .capsule:
                let b = to?.point(t) ?? a, ex = b.x - a.x, ey = b.y - a.y
                let h = min(max(((p.x - a.x) * ex + (p.y - a.y) * ey) / max(ex * ex + ey * ey, 1e-9), 0), 1)
                return Self.round(p, CGPoint(x: a.x + ex * h, y: a.y + ey * h), radius.value(at: t), h)
            }
        }

        private static func round(_ p: CGPoint, _ c: CGPoint, _ radius: Double, _ along: Double) -> (Double, EffectVector, Double) {
            let dx = p.x - c.x, dy = p.y - c.y, d = hypot(dx, dy)
            return (d - radius, d > 1e-6 ? EffectVector(dx: dx / d, dy: dy / d) : EffectVector(dx: 0, dy: -1), along)
        }

        /// How fast the surface itself moves there.
        func speed(_ normal: EffectVector, _ along: Double, _ t: Double, _ dt: Double) -> EffectVector {
            func moved(_ place: Place) -> EffectVector {
                let now = place.point(t), before = place.point(t - dt)
                return EffectVector(dx: (now.x - before.x) / dt, dy: (now.y - before.y) / dt)
            }
            var v = moved(at)
            if along > 0, let to { let w = moved(to); v = EffectVector(dx: v.dx + (w.dx - v.dx) * along, dy: v.dy + (w.dy - v.dy) * along) }
            if shape != .slope {
                let grow = (radius.value(at: t) - radius.value(at: t - dt)) / dt
                v.dx += normal.dx * grow
                v.dy += normal.dy * grow
            }
            return v
        }
    }

    /// A fixed place, or one that moves with a character. Sampled finely, and read between samples.
    package enum Place: Sendable {
        case fixed(CGPoint)
        case moving([CGPoint])

        static let step = 1.0 / 240

        package func point(_ t: Double) -> CGPoint {
            switch self {
            case let .fixed(p): return p
            case let .moving(points):
                let u = min(max(t / Self.step, 0), Double(points.count - 1)), i = min(Int(u), max(0, points.count - 2)), f = u - Double(i)
                guard points.count > 1 else { return points.first ?? .zero }
                return CGPoint(x: points[i].x + (points[i + 1].x - points[i].x) * f, y: points[i].y + (points[i + 1].y - points[i].y) * f)
            }
        }
    }

    package var colliders: [Collider] = []
    /// Speeds below this die instead of bouncing on for ever, points per second.
    package var rest = 14.0

    /// Samples kept, and steps between two of them.
    package static let step = 1.0 / 60
    static let substeps = 4

    package init(colliders: [Collider] = [], scale: Double = 1) {
        self.colliders = colliders
        rest = 14 * scale
    }

    /// The same world with only `ids` in it; nil when none is.
    package func only(_ ids: [String]) -> CollisionWorld? {
        var world = self
        world.colliders = colliders.filter { ids.contains($0.id) }
        return world.colliders.isEmpty ? nil : world
    }

    /// `particle` with its path worked out among the colliders, carried by `field` when there is one. A particle born inside a
    /// collider leaves it freely, and meets it from outside after that.
    package func bake(_ particle: EffectScript.Particle, field: FlowFieldModule.Field? = nil, strength: EffectCurve? = nil,
                      center: ((Double) -> CGPoint)? = nil) -> EffectScript.Particle {
        var p = particle.origin, v = particle.velocity
        let h = Self.step / Double(Self.substeps), steps = max(1, Int((particle.life / Self.step).rounded(.up)))
        let drag = particle.drag, keep = exp(-drag * h), reach = drag < 0.001 ? h : (1 - keep) / drag
        var points = [p]
        points.reserveCapacity(steps + 1)
        var hits: [EffectScript.Particle.Hit?] = Array(repeating: nil, count: colliders.count)
        var order: [Int] = []
        var freed = colliders.map { _ in false }
        var gone: Double?

        simulation: for k in 0..<steps {
            let t0 = particle.delay + Double(k) * Self.step
            if let field {
                let here = center.map { field.centered(on: $0(t0)) } ?? field
                let power = strength?.value(at: t0) ?? 1
                let f = here.velocity(at: p, time: t0), a = here.acceleration(at: p)
                let relax = 1 - exp(-field.coupling * min(1, abs(power)) * Self.step)
                v.dx += (f.dx * power - v.dx) * relax + a.dx * power * Self.step
                v.dy += (f.dy * power - v.dy) * relax + a.dy * power * Self.step
            }
            for s in 1...Self.substeps {
                let age = Double(k) * Self.step + Double(s) * h, t = particle.delay + age
                // One exact step of the closed-form flight, so a particle that meets nothing flies as it always did.
                if drag < 0.001 {
                    p.x += v.dx * h
                    p.y += v.dy * h + 0.5 * particle.gravity * h * h
                    v.dy += particle.gravity * h
                } else {
                    let fall = particle.gravity / drag
                    p.x += v.dx * reach
                    p.y += (v.dy - fall) * reach + fall * h
                    v.dx *= keep
                    v.dy = fall + (v.dy - fall) * keep
                }
                for (i, c) in colliders.enumerated() where t >= c.start && t <= c.end {
                    let near = c.surface(p, t)
                    if !freed[i] {
                        // Anything already well inside when they first meet is let out.
                        if near.distance < -max(2, hypot(v.dx, v.dy) * h * 2) { continue }
                        freed[i] = true
                    }
                    guard near.distance < 0 else { continue }
                    let n = near.normal, w = c.speed(n, near.along, t, h)
                    p.x -= n.dx * near.distance
                    p.y -= n.dy * near.distance
                    if hits[i] == nil {
                        hits[i] = .init(age: min(age, particle.life), point: p, emits: c.emits)
                        order.append(i)
                    }
                    if c.absorb { gone = min(age, particle.life); points.append(p); break simulation }
                    let rx = v.dx - w.dx, ry = v.dy - w.dy, into = rx * n.dx + ry * n.dy
                    guard into < 0 else { continue }
                    let sx = rx - into * n.dx, sy = ry - into * n.dy, slide = hypot(sx, sy)
                    let bounces = -into > rest
                    // A blow takes a share of the sliding speed; at rest, friction holds in proportion to the load.
                    let left = bounces ? 1 - c.friction : slide > 1e-9 ? max(0, 1 - c.friction * -into / slide) : 0
                    let back = bounces ? -into * c.bounce : 0
                    v.dx = w.dx + sx * left + n.dx * back
                    v.dy = w.dy + sy * left + n.dy * back
                }
            }
            points.append(p)
        }

        var baked = particle
        if let gone { baked.life = gone }
        if let end = gone, let last = points.last {
            // The curve through the last moment reads two samples past it: carry on straight, so it ends on the surface.
            let whole = Int((end / Self.step).rounded(.down)), from = points[whole]
            let part = max(0.05, end / Self.step - Double(whole)), dx = (last.x - from.x) / part, dy = (last.y - from.y) / part
            points = Array(points.prefix(whole + 1)) + (1...2).map { CGPoint(x: from.x + dx * Double($0), y: from.y + dy * Double($0)) }
        }
        baked.motion = .track(ParticleTrack(step: Self.step, points: points))
        baked.hits = order.compactMap { hits[$0] }
        if let field, let entry = field.capture(of: baked, strength: strength, center: center) {
            (baked.life, baked.captured) = (entry.age, .init(attractor: entry.attractor, emits: field.attractors[entry.attractor].emits))
            baked.hits.removeAll { $0.age > entry.age }
        }
        return baked
    }

    /// A particle born where it would end at once is never seen.
    package static func removeStillborn(_ particles: inout [EffectScript.Particle], from start: Int) {
        guard particles[start...].contains(where: { $0.life <= 0 }) else { return }
        particles.replaceSubrange(start..., with: particles[start...].filter { $0.life > 0 })
    }
}
