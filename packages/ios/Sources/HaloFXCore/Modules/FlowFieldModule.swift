#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Field & Flow: particles carried by a velocity field instead of a closed-form path. Smoke that curls into coherent plumes,
/// leaves caught in an eddy, sparks drawn into a vortex, dust parting around an attractor.
///
/// The particles are spawned exactly like a recipe layer (same fields, same random draws), then simulated at a fixed step
/// at build time and stored as `ParticleTrack`s. Frames replay the tracks, so the show stays a pure function of time.
///
/// Field, in design points and seconds, evaluated at a particle's position and time:
/// - `curl`: divergence-free noise (the curl of a slowly evolving 3-D value-noise potential): swirls without sinks.
/// - `vortices`: a Rankine vortex each (solid-body spin inside `radius`, 1/r falloff outside). Positive spins clockwise.
/// - `attractors`: a pull toward a point that falls off past `radius` (negative strength repels).
/// - `wind`: a uniform drift.
/// Each particle's velocity relaxes toward the field at `coupling` per second (light ash follows closely, heavy embers lag),
/// on top of its own gravity and drag.
package enum FlowFieldModule: EffectCapabilityModule {
    package static let name = "field"
    package static let schemaVersion = 1

    package struct Block: Sendable, Decodable {
        /// How the particles are spawned and drawn: any recipe layer.
        package var layer: EffectRecipe.Layer
        package var curl: Curl?
        package var vortices: [Vortex]?
        package var attractors: [Attractor]?
        /// `[vx, vy]` in design points per second.
        package var wind: [Double]?
        /// How fast particles take on the field's velocity, per second (default 3).
        package var coupling: Double?
        /// Simulation step in seconds (default 1/30).
        package var step: Double?
    }

    /// The field on its own, for other modules that carry their particles with it (fragments, accumulation).
    package struct Forces: Sendable, Decodable {
        package var curl: Curl?
        package var vortices: [Vortex]?
        package var attractors: [Attractor]?
        package var wind: [Double]?
        package var coupling: Double?
    }

    package struct Curl: Sendable, Decodable {
        /// Size of a swirl, design points.
        package let scale: Double
        /// Typical swirl speed, design points per second.
        package let strength: Double
        /// How fast the pattern changes, noise cells per second (default 0.3).
        package var evolve: Double?
    }

    package struct Vortex: Sendable, Decodable {
        /// Screen fractions.
        package let at: [Double]
        /// Tangential speed at `radius`, design points per second.
        package let strength: Double
        /// Core radius, design points.
        package let radius: Double
        /// Pulls (positive) or pushes (negative) radially at this fraction of `strength`, for spirals (default 0).
        package var inflow: Double?
    }

    package struct Attractor: Sendable, Decodable {
        package let at: [Double]
        /// Acceleration toward the point, design points per second².
        package let strength: Double
        /// Distance within which the pull is full, design points.
        package let radius: Double
        /// A particle that comes this near (design points) is consumed: its life ends there (`visual.capture`).
        package var capture: Double?
        /// The event that fires when it first consumes something (`timeline.events`).
        package var emits: String?
    }

    package static func cost(_ block: Block, on stage: EffectStage) -> EffectCost {
        let count = block.layer.fixed == true ? Int(block.layer.count) : stage.count(block.layer.count)
        let step = max(1.0 / 120, block.step ?? 1.0 / 30)
        let samples = count * (Int((block.layer.life.high / step).rounded(.up)) + 1)
        var cost = EffectCost(peakParticles: count, trackSamples: samples)
        if let kind = EffectRecipe.kinds[block.layer.kind], EffectCost.softKinds.contains(kind) {
            let probe = EffectScript.Particle(kind: kind, color: .white, origin: .zero, velocity: .zero, delay: 0, life: 1,
                                              size: block.layer.size.high * stage.scale)
            let screen = CGSize(width: stage.width, height: stage.height)
            cost.peakSoftFill = Double(count) * EffectCost.softArea(probe, screen: screen) / (stage.width * stage.height)
        }
        return cost
    }

    package static func compose(_ block: Block, on stage: inout EffectStage) {
        let field = Field(block, stage: stage, seed: stage.random.next())
        let before = (stage.script.back.count, stage.script.light.count, stage.script.front.count)
        stage.perform(layer: block.layer)
        let step = max(1.0 / 120, block.step ?? 1.0 / 30)
        func bake(_ particles: inout [EffectScript.Particle], from start: Int) {
            for index in start..<particles.count { particles[index] = field.bake(particles[index], step: step) }
            Field.removeStillborn(&particles, from: start)
        }
        bake(&stage.script.back, from: before.0)
        bake(&stage.script.light, from: before.1)
        bake(&stage.script.front, from: before.2)
    }

    /// The resolved field, in screen points.
    package struct Field: Sendable {
        package var curlScale = 0.0, curlStrength = 0.0, evolve = 0.3
        package var vortices: [(center: CGPoint, strength: Double, radius: Double, inflow: Double)] = []
        package var attractors: [(center: CGPoint, strength: Double, radius: Double, capture: Double, emits: String?)] = []
        package var wind = EffectVector.zero
        package var coupling = 3.0
        package var seed: UInt64

        package init(_ block: Block, stage: EffectStage, seed: UInt64) {
            self.init(Forces(curl: block.curl, vortices: block.vortices, attractors: block.attractors, wind: block.wind,
                             coupling: block.coupling), stage: stage, seed: seed)
        }

        package init(_ forces: Forces, stage: EffectStage, seed: UInt64) {
            let s = stage.scale
            self.seed = seed
            if let curl = forces.curl {
                curlScale = max(1, curl.scale * s)
                curlStrength = curl.strength * s
                evolve = curl.evolve ?? 0.3
            }
            func point(_ at: [Double]) -> CGPoint {
                at.count == 2 ? CGPoint(x: stage.width * at[0], y: stage.height * at[1]) : CGPoint(x: stage.width / 2, y: stage.height / 2)
            }
            vortices = (forces.vortices ?? []).map { (point($0.at), $0.strength * s, max(1, $0.radius * s), $0.inflow ?? 0) }
            attractors = (forces.attractors ?? []).map { (point($0.at), $0.strength * s, max(1, $0.radius * s), max(0, ($0.capture ?? 0) * s), $0.emits) }
            if let w = forces.wind, w.count == 2 { wind = EffectVector(dx: w[0] * s, dy: w[1] * s) }
            coupling = max(0, forces.coupling ?? 3)
        }

        /// Field velocity at `p` and time `t` (screen points per second).
        package func velocity(at p: CGPoint, time t: Double) -> EffectVector {
            var v = wind
            if curlStrength != 0 {
                // Curl of a scalar potential ψ: (∂ψ/∂y, −∂ψ/∂x). Divergence-free, so particles swirl without bunching.
                let x = p.x / curlScale, y = p.y / curlScale, z = t * evolve, e = 0.01
                let dpdy = (EffectNoise.value(x, y + e, z, seed) - EffectNoise.value(x, y - e, z, seed)) / (2 * e)
                let dpdx = (EffectNoise.value(x + e, y, z, seed) - EffectNoise.value(x - e, y, z, seed)) / (2 * e)
                // Value-noise gradients peak near 1.9 per cell; normalise so `strength` is the typical speed.
                v.dx += dpdy * curlStrength * 0.55
                v.dy -= dpdx * curlStrength * 0.55
            }
            for vortex in vortices {
                let dx = p.x - vortex.center.x, dy = p.y - vortex.center.y
                let r = max(1e-3, hypot(dx, dy))
                let speed = vortex.strength * (r < vortex.radius ? r / vortex.radius : vortex.radius / r)
                // Clockwise on screen (y down): tangent (−dy, dx)/r.
                v.dx += (-dy / r) * speed - (dx / r) * speed * vortex.inflow
                v.dy += (dx / r) * speed - (dy / r) * speed * vortex.inflow
            }
            return v
        }

        package func acceleration(at p: CGPoint) -> EffectVector {
            var a = EffectVector.zero
            for attractor in attractors {
                let dx = attractor.center.x - p.x, dy = attractor.center.y - p.y
                let r = max(1e-3, hypot(dx, dy))
                let pull = attractor.strength * min(1, attractor.radius / r)
                a.dx += dx / r * pull
                a.dy += dy / r * pull
            }
            return a
        }

        /// The same field with every vortex and attractor centred on `center`.
        package func centered(on center: CGPoint) -> Field {
            var field = self
            for i in field.vortices.indices { field.vortices[i].center = center }
            for i in field.attractors.indices { field.attractors[i].center = center }
            return field
        }

        /// Fixed-step semi-implicit Euler over the particle's life; positions sampled every `step` from its birth.
        ///
        /// `strength` scales the field itself at each moment: at 0 the particle flies on its own velocity, gravity and drag, and
        /// at 1 it feels the field as written. `center`, when given, is where the vortices and attractors are at each moment.
        package func bake(_ particle: EffectScript.Particle, step: Double, strength: EffectCurve? = nil,
                          center: ((Double) -> CGPoint)? = nil) -> EffectScript.Particle {
            var p = particle.origin, v = particle.velocity
            let samples = Int((particle.life / step).rounded(.up)) + 1
            var points: [CGPoint] = []
            points.reserveCapacity(samples)
            points.append(p)
            for k in 1..<max(2, samples) {
                let t = particle.delay + Double(k - 1) * step
                let field = center.map { centered(on: $0(t)) } ?? self
                let k = strength?.value(at: t) ?? 1
                let f = field.velocity(at: p, time: t), a = field.acceleration(at: p)
                // A weak field also holds on less, so the particle is free at 0; a strong one blows harder, not stickier.
                let relax = 1 - exp(-coupling * min(1, abs(k)) * step)
                v.dx += (f.dx * k - v.dx) * relax + a.dx * k * step
                v.dy += (f.dy * k - v.dy) * relax + (a.dy * k + particle.gravity) * step
                if particle.drag > 0 {
                    let keep = exp(-particle.drag * step)
                    v.dx *= keep
                    v.dy *= keep
                }
                p.x += v.dx * step
                p.y += v.dy * step
                points.append(p)
            }
            var baked = particle
            baked.motion = .track(ParticleTrack(step: step, points: points))
            if let entry = capture(of: baked, strength: strength, center: center) {
                (baked.life, baked.captured) = (entry.age, .init(attractor: entry.attractor, emits: attractors[entry.attractor].emits))
                // The curve through the last moment reads two samples past it.
                baked.motion = .track(ParticleTrack(step: step, points: Array(points.prefix(Int(entry.age / step) + 3))))
            }
            return baked
        }

        /// When a baked particle first comes within `capture` of an attractor, and which one. Measured on the path as it is
        /// drawn, between the baked samples too. A field at strength 0 is off, so it takes nothing.
        package func capture(of particle: EffectScript.Particle, strength: EffectCurve?, center: ((Double) -> CGPoint)?) -> (age: Double, attractor: Int)? {
            guard attractors.contains(where: { $0.capture > 0 }), case let .track(track) = particle.motion else { return nil }
            func inside(_ age: Double) -> Int? {
                let t = particle.delay + age, p = track.point(at: age), moved = center?(t)
                guard (strength?.value(at: t) ?? 1) != 0 else { return nil }
                return attractors.firstIndex {
                    let c = moved ?? $0.center
                    return $0.capture > 0 && hypot(p.x - c.x, p.y - c.y) <= $0.capture
                }
            }
            if let first = inside(0) { return (0, first) }
            let fine = track.step / 8, steps = Int((particle.life / fine).rounded(.up))
            for k in 1...max(1, steps) {
                let age = min(particle.life, Double(k) * fine)
                guard let hit = inside(age) else { continue }
                var out = Double(k - 1) * fine, into = age
                for _ in 0..<12 {
                    let mid = (out + into) / 2
                    if inside(mid) == nil { out = mid } else { into = mid }
                }
                return (out, hit)
            }
            return nil
        }

        /// A particle born where it would be consumed is never seen.
        package static func removeStillborn(_ particles: inout [EffectScript.Particle], from start: Int) {
            guard particles[start...].contains(where: { $0.captured != nil && $0.life <= 0 }) else { return }
            let kept = particles[start...].filter { $0.captured == nil || $0.life > 0 }
            particles.replaceSubrange(start..., with: kept)
        }
    }
}
