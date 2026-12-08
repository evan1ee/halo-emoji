import SwiftUI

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
enum FlowFieldModule: EffectCapabilityModule {
    static let name = "field"
    static let schemaVersion = 1

    struct Block: Sendable, Decodable {
        /// How the particles are spawned and drawn: any recipe layer.
        let layer: EffectRecipe.Layer
        var curl: Curl?
        var vortices: [Vortex]?
        var attractors: [Attractor]?
        /// `[vx, vy]` in design points per second.
        var wind: [Double]?
        /// How fast particles take on the field's velocity, per second (default 3).
        var coupling: Double?
        /// Simulation step in seconds (default 1/30).
        var step: Double?
    }

    struct Curl: Sendable, Decodable {
        /// Size of a swirl, design points.
        let scale: Double
        /// Typical swirl speed, design points per second.
        let strength: Double
        /// How fast the pattern changes, noise cells per second (default 0.3).
        var evolve: Double?
    }

    struct Vortex: Sendable, Decodable {
        /// Screen fractions.
        let at: [Double]
        /// Tangential speed at `radius`, design points per second.
        let strength: Double
        /// Core radius, design points.
        let radius: Double
        /// Pulls (positive) or pushes (negative) radially at this fraction of `strength`, for spirals (default 0).
        var inflow: Double?
    }

    struct Attractor: Sendable, Decodable {
        let at: [Double]
        /// Acceleration toward the point, design points per second².
        let strength: Double
        /// Distance within which the pull is full, design points.
        let radius: Double
    }

    static func cost(_ block: Block, on stage: EffectStage) -> EffectCost {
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

    static func compose(_ block: Block, on stage: inout EffectStage) {
        let field = Field(block, stage: stage, seed: stage.random.next())
        let before = (stage.script.back.count, stage.script.light.count, stage.script.front.count)
        stage.perform(layer: block.layer)
        let step = max(1.0 / 120, block.step ?? 1.0 / 30)
        func bake(_ particles: inout [EffectScript.Particle], from start: Int) {
            for index in start..<particles.count { particles[index] = field.bake(particles[index], step: step) }
        }
        bake(&stage.script.back, from: before.0)
        bake(&stage.script.light, from: before.1)
        bake(&stage.script.front, from: before.2)
    }

    /// The resolved field, in screen points.
    struct Field: Sendable {
        var curlScale = 0.0, curlStrength = 0.0, evolve = 0.3
        var vortices: [(center: CGPoint, strength: Double, radius: Double, inflow: Double)] = []
        var attractors: [(center: CGPoint, strength: Double, radius: Double)] = []
        var wind = CGVector.zero
        var coupling = 3.0
        var seed: UInt64

        init(_ block: Block, stage: EffectStage, seed: UInt64) {
            let s = stage.scale
            self.seed = seed
            if let curl = block.curl {
                curlScale = max(1, curl.scale * s)
                curlStrength = curl.strength * s
                evolve = curl.evolve ?? 0.3
            }
            func point(_ at: [Double]) -> CGPoint {
                at.count == 2 ? CGPoint(x: stage.width * at[0], y: stage.height * at[1]) : CGPoint(x: stage.width / 2, y: stage.height / 2)
            }
            vortices = (block.vortices ?? []).map { (point($0.at), $0.strength * s, max(1, $0.radius * s), $0.inflow ?? 0) }
            attractors = (block.attractors ?? []).map { (point($0.at), $0.strength * s, max(1, $0.radius * s)) }
            if let w = block.wind, w.count == 2 { wind = CGVector(dx: w[0] * s, dy: w[1] * s) }
            coupling = max(0, block.coupling ?? 3)
        }

        /// Field velocity at `p` and time `t` (screen points per second).
        func velocity(at p: CGPoint, time t: Double) -> CGVector {
            var v = wind
            if curlStrength != 0 {
                // Curl of a scalar potential ψ: (∂ψ/∂y, −∂ψ/∂x). Divergence-free, so particles swirl without bunching.
                let x = p.x / curlScale, y = p.y / curlScale, z = t * evolve, e = 0.01
                let dpdy = (Self.noise(x, y + e, z, seed) - Self.noise(x, y - e, z, seed)) / (2 * e)
                let dpdx = (Self.noise(x + e, y, z, seed) - Self.noise(x - e, y, z, seed)) / (2 * e)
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

        func acceleration(at p: CGPoint) -> CGVector {
            var a = CGVector.zero
            for attractor in attractors {
                let dx = attractor.center.x - p.x, dy = attractor.center.y - p.y
                let r = max(1e-3, hypot(dx, dy))
                let pull = attractor.strength * min(1, attractor.radius / r)
                a.dx += dx / r * pull
                a.dy += dy / r * pull
            }
            return a
        }

        /// Fixed-step semi-implicit Euler over the particle's life; positions sampled every `step` from its birth.
        func bake(_ particle: EffectScript.Particle, step: Double) -> EffectScript.Particle {
            var p = particle.origin, v = particle.velocity
            let samples = Int((particle.life / step).rounded(.up)) + 1
            var points: [CGPoint] = []
            points.reserveCapacity(samples)
            points.append(p)
            for k in 1..<max(2, samples) {
                let t = particle.delay + Double(k - 1) * step
                let f = velocity(at: p, time: t), a = acceleration(at: p)
                let relax = 1 - exp(-coupling * step)
                v.dx += (f.dx - v.dx) * relax + a.dx * step
                v.dy += (f.dy - v.dy) * relax + (a.dy + particle.gravity) * step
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
            return baked
        }

        // MARK: Noise

        /// Smooth 3-D value noise in about [−1, 1]: hashed lattice values, quintic fade. Pure, so iOS and Web agree.
        static func noise(_ x: Double, _ y: Double, _ z: Double, _ seed: UInt64) -> Double {
            let xi = floor(x), yi = floor(y), zi = floor(z)
            let fx = x - xi, fy = y - yi, fz = z - zi
            func fade(_ t: Double) -> Double { t * t * t * (t * (t * 6 - 15) + 10) }
            let u = fade(fx), v = fade(fy), w = fade(fz)
            func lattice(_ i: Double, _ j: Double, _ k: Double) -> Double {
                var h = seed ^ UInt64(bitPattern: Int64(i)) &* 0x9E37_79B9_7F4A_7C15
                h ^= UInt64(bitPattern: Int64(j)) &* 0xC2B2_AE3D_27D4_EB4F
                h ^= UInt64(bitPattern: Int64(k)) &* 0x1656_67B1_9E37_79F9
                h = (h ^ (h >> 30)) &* 0xBF58_476D_1CE4_E5B9
                h = (h ^ (h >> 27)) &* 0x94D0_49BB_1331_11EB
                h ^= h >> 31
                return Double(h >> 11) / Double(UInt64(1) << 52) - 1
            }
            func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
            let x00 = mix(lattice(xi, yi, zi), lattice(xi + 1, yi, zi), u)
            let x10 = mix(lattice(xi, yi + 1, zi), lattice(xi + 1, yi + 1, zi), u)
            let x01 = mix(lattice(xi, yi, zi + 1), lattice(xi + 1, yi, zi + 1), u)
            let x11 = mix(lattice(xi, yi + 1, zi + 1), lattice(xi + 1, yi + 1, zi + 1), u)
            return mix(mix(x00, x10, v), mix(x01, x11, v), w)
        }
    }
}
