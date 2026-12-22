#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Shape & Growth: geometry made procedurally at build time and drawn with the existing kinds (bolts, strokes, shards) or
/// as a Light & Surface ring. One operator per shape family instead of hand-written point lists:
/// - `branch`: a kinked path that forks for `generations` (lightning, chain lightning, vines, cracks, frost, coral).
/// - `fragments`: a disc broken into Voronoi-like cells released along a sweep and carried by a flow field (shatter,
///   disintegration; play it backwards with a timeline remap to reconstruct).
/// - `morph`: a stroke that eases from one point list to another (material morphing, organic shape change).
/// - `helix`: two twisting strands with rungs (DNA, energy coils).
/// - `bloom`, `unfold`: filled, shaded blades that open around a centre or from a hinge (`ShapeGrowthModule+Blades.swift`).
/// - `ring`: a resolution-free SDF ring with a plasma edge (portals, shields, photon rings), radius over time as a curve.
package enum ShapeGrowthModule: EffectCapabilityModule {
    package static let name = "shapes"
    package static let schemaVersion = 1

    package struct Block: Sendable, Decodable {
        package let shape: Shape
        package var colors: [EffectRecipe.RGB]?
        /// `back`, `light` or `front` (default `light`).
        package var layer: String?
        package var delay: EffectTimeRef?
        package var life: Double?
        /// Line width or ring thickness, design points.
        package var width: Double?
        // branch
        package var from: [Double]?
        package var to: [Double]?
        package var generations: Int?
        package var kinks: Int?
        package var jitter: Double?
        package var spread: Double?
        /// `bolt` (flash at once) or `stroke` (grows along its path).
        package var draw: String?
        // fragments
        package var at: [Double]?
        package var radius: Double?
        package var cells: Int?
        /// Direction the release sweeps across the shape, `[dx, dy]`; release spreads over `releaseSpan` seconds.
        package var sweep: [Double]?
        package var release: EffectTimeRef?
        package var releaseSpan: Double?
        package var then: FlowFieldModule.Forces?
        // morph
        package var points: [[Double]]?
        package var target: [[Double]]?
        // helix
        package var turns: Double?
        package var amplitude: Double?
        // ring
        package var size: EffectParam?
        package var strength: EffectParam?
        package var name: String?
        package var identity: Bool?
        // bloom, unfold (`at`, `radius` for the length of a blade, `width` for its breadth, `spread` for the angle they open over)
        package var blade: EffectScript.Particle.Blade.Form?
        package var count: Int?
        package var whorls: Int?
        package var open: EffectParam?
        package var stagger: Double?
        package var tilt: Double?
        package var angle: Double?
        package var mirror: Bool?
        package var flap: Double?
        package var flapRate: Double?
    }

    package enum Shape: String, Sendable, Decodable { case branch, fragments, morph, helix, ring, bloom, unfold }

    package static func cost(_ block: Block, on stage: EffectStage) -> EffectCost {
        switch block.shape {
        case .branch:
            let generations = min(max(block.generations ?? 2, 0), 4)
            return EffectCost(peakParticles: (1 << (generations + 1)) - 1)
        case .fragments:
            let cells = min(max(block.cells ?? 32, 1), 400)
            let steps = Int(((block.life ?? 2) / (1.0 / 30)).rounded(.up)) + 1
            return EffectCost(peakParticles: cells, trackSamples: block.then == nil ? 0 : cells * steps)
        case .morph, .ring: return EffectCost(peakParticles: 1)
        case .bloom, .unfold: return EffectCost(peakParticles: blades(block))
        case .helix: return EffectCost(peakParticles: 2 + Int((block.turns ?? 3) * 4))
        }
    }

    package static func compose(_ block: Block, on stage: inout EffectStage) {
        let seed = stage.random.next()
        var rng = SplitMix(seed: seed)
        func unit() -> Double { Double(rng.next() >> 11) / Double(UInt64(1) << 53) }
        let s = stage.scale
        let colors = (block.colors ?? []).map(\.color)
        let color = colors.first ?? .white
        let delay = block.delay.map { stage.time($0) } ?? 0
        let life = block.life ?? 2
        func point(_ p: [Double]?, _ fallback: CGPoint) -> CGPoint {
            guard let p, p.count == 2 else { return fallback }
            return CGPoint(x: stage.width * p[0], y: stage.height * p[1])
        }
        func add(_ particle: EffectScript.Particle) {
            switch block.layer ?? ([.bloom, .unfold].contains(block.shape) ? "back" : "light") {
            case "back": stage.back(particle)
            case "front": stage.front(particle)
            default: stage.light(particle)
            }
        }
        let centre = CGPoint(x: stage.width / 2, y: stage.height / 2)
        switch block.shape {
        case .branch:
            let draw = block.draw ?? "bolt"
            let maxGeneration = min(max(block.generations ?? 2, 0), 4)
            // Breadth-first so the draw order (and the random stream) is fixed: each path draws `kinks` jitters, each child 2.
            var queue: [(CGPoint, CGPoint, Int)] = [(point(block.from, CGPoint(x: centre.x, y: 0)), point(block.to, centre), 0)]
            var index = 0
            while index < queue.count {
                let (a, b, generation) = queue[index]
                index += 1
                let kinks = max(2, (block.kinks ?? 8) >> generation)
                let jitter = (block.jitter ?? 30) * s / Double(1 << generation)
                let path = branchPath(from: a, to: b, kinks: kinks, jitter: jitter, unit: unit)
                let width = max(0.6, (block.width ?? 2.2) * s * pow(0.62, Double(generation)))
                let start = delay + (draw == "stroke" ? Double(generation) * life * 0.22 : Double(generation) * 0.03)
                var particle = EffectScript.Particle(kind: draw == "stroke" ? .stroke : .bolt, color: colors.isEmpty ? color : colors[generation % colors.count],
                                                     origin: a, velocity: .zero, delay: start,
                                                     life: max(0.2, life * pow(0.8, Double(generation))), size: width, points: path)
                if draw == "stroke" { particle.trail = 0 } else { particle.phase = unit() * 6.28 }
                add(particle)
                guard generation < maxGeneration else { continue }
                // Fork from a point along this path at ±spread radians, half as long.
                let dx = b.x - a.x, dy = b.y - a.y
                let length = hypot(dx, dy) * 0.5
                let heading = atan2(dy, dx)
                for side in [-1.0, 1.0] {
                    let at = path[min(path.count - 1, max(1, Int(unit() * Double(path.count - 1))))]
                    let angle = heading + side * (block.spread ?? 0.55) * (0.6 + 0.8 * unit())
                    queue.append((at, CGPoint(x: at.x + cos(angle) * length, y: at.y + sin(angle) * length), generation + 1))
                }
            }
        case .fragments:
            let c = point(block.at, centre)
            let r = (block.radius ?? 60) * s
            let cells = min(max(block.cells ?? 32, 1), 400)
            let sweep = block.sweep.flatMap { $0.count == 2 ? EffectVector(dx: $0[0], dy: $0[1]) : nil } ?? EffectVector(dx: 1, dy: 0)
            let sweepLength = max(1e-6, hypot(sweep.dx, sweep.dy))
            let release = block.release.map { stage.time($0) } ?? delay
            let span = block.releaseSpan ?? 0.6
            // Sites from the shared seeded distribution (a jittered sunflower: even, never a grid); each cell is the disc's share.
            let cellSize = sqrt(Double.pi * r * r / Double(cells))
            let field = block.then.map { FlowFieldModule.Field($0, stage: stage, seed: rng.next()) }
            let sites = EffectDistribution.disc(count: cells, center: c, radius: r, unit: unit)
            for (k, site) in sites.enumerated() {
                let along = ((site.x - c.x) * sweep.dx + (site.y - c.y) * sweep.dy) / (sweepLength * r)  // −1…1
                let outward = EffectVector(dx: (site.x - c.x) / max(r, 1), dy: (site.y - c.y) / max(r, 1))
                var particle = EffectScript.Particle(
                    kind: .shard, color: colors.isEmpty ? color : colors[k % colors.count], origin: site,
                    velocity: EffectVector(dx: outward.dx * 40 * s + sweep.dx / sweepLength * 30 * s, dy: outward.dy * 40 * s),
                    drag: 0.8, delay: release + (along + 1) / 2 * span, life: life, size: cellSize * 0.9, spin: (unit() - 0.5) * 6,
                    phase: unit() * 6.28)
                if let field { particle = field.bake(particle, step: 1.0 / 30) }
                if particle.captured == nil || particle.life > 0 { add(particle) }
            }
        case .morph:
            let a = (block.points ?? []).filter { $0.count == 2 }.map { CGPoint(x: stage.width * $0[0], y: stage.height * $0[1]) }
            let b = (block.target ?? []).filter { $0.count == 2 }.map { CGPoint(x: stage.width * $0[0], y: stage.height * $0[1]) }
            let n = max(a.count, b.count)
            guard a.count >= 2, b.count >= 2 else { return }
            var particle = EffectScript.Particle(kind: .stroke, color: color, origin: .zero, velocity: .zero, delay: delay, life: life,
                                                 size: (block.width ?? 3) * s, points: stage.solid(resample(a, n)))
            particle.morphTarget = stage.solid(resample(b, n))
            add(particle)
        case .helix:
            let a = point(block.from, CGPoint(x: stage.width * 0.2, y: centre.y))
            let b = point(block.to, CGPoint(x: stage.width * 0.8, y: centre.y))
            let turns = block.turns ?? 3, amp = (block.amplitude ?? 30) * s
            let steps = max(16, Int(turns * 24))
            let dx = b.x - a.x, dy = b.y - a.y, len = max(1, hypot(dx, dy))
            let nx = -dy / len, ny = dx / len
            func strand(_ phase: Double) -> [CGPoint] {
                (0...steps).map { i in
                    let u = Double(i) / Double(steps)
                    let o = sin(u * turns * 2 * .pi + phase) * amp
                    return CGPoint(x: a.x + dx * u + nx * o, y: a.y + dy * u + ny * o)
                }
            }
            for (k, phase) in [0.0, Double.pi].enumerated() {
                add(EffectScript.Particle(kind: .stroke, color: colors.isEmpty ? color : colors[k % colors.count], origin: .zero,
                                          velocity: .zero, delay: delay, life: life, size: (block.width ?? 2.5) * s, trail: 0,
                                          twinkle: true, points: strand(phase)))
            }
            let rungs = Int(turns * 4)
            for i in 0..<rungs {
                let u = (Double(i) + 0.5) / Double(rungs)
                let o = sin(u * turns * 2 * .pi) * amp
                let p = CGPoint(x: a.x + dx * u, y: a.y + dy * u)
                add(EffectScript.Particle(kind: .stroke, color: colors.last ?? color, origin: .zero, velocity: .zero,
                                          delay: delay + u * life * 0.3, life: life * (1 - u * 0.3), size: (block.width ?? 2.5) * s * 0.5,
                                          points: stage.solid([CGPoint(x: p.x + nx * o, y: p.y + ny * o), CGPoint(x: p.x - nx * o, y: p.y - ny * o)])))
            }
        case .bloom, .unfold:
            openingBlades(block, at: point(block.at, centre), delay: delay, life: life, colors: colors, on: stage, unit: unit).forEach(add)
        case .ring:
            let spec = EffectPassSpec(pass: .ring, target: .effect, at: block.at, radius: block.size ?? .number(block.radius ?? 80),
                                      strength: block.strength ?? .number(1), width: block.width ?? 6, colors: block.colors,
                                      start: block.delay, end: nil, identity: block.identity, substitute: .rings, name: block.name)
            stage.pass(spec, index: stage.script.passes.count)
        }
    }

    /// A kinked path from `a` to `b`: each interior point moves across the line by up to `jitter`, one draw each.
    package static func branchPath(from a: CGPoint, to b: CGPoint, kinks: Int, jitter: Double, unit: () -> Double) -> [CGPoint] {
        let dx = b.x - a.x, dy = b.y - a.y, len = max(1e-6, hypot(dx, dy))
        let nx = -dy / len, ny = dx / len
        var points = [a]
        for step in 1..<max(2, kinks) {
            let u = Double(step) / Double(kinks)
            let o = (unit() * 2 - 1) * jitter
            points.append(CGPoint(x: a.x + dx * u + nx * o, y: a.y + dy * u + ny * o))
        }
        points.append(b)
        return points
    }

    /// `points` resampled to `n` points evenly spaced along its length.
    package static func resample(_ points: [CGPoint], _ n: Int) -> [CGPoint] {
        guard points.count >= 2, n >= 2 else { return points }
        var lengths = [0.0]
        for (p, q) in zip(points, points.dropFirst()) { lengths.append(lengths[lengths.count - 1] + hypot(q.x - p.x, q.y - p.y)) }
        let total = max(1e-9, lengths[lengths.count - 1])
        var out: [CGPoint] = []
        var j = 0
        for i in 0..<n {
            let target = total * Double(i) / Double(n - 1)
            while j < lengths.count - 2, lengths[j + 1] < target { j += 1 }
            let span = max(1e-9, lengths[j + 1] - lengths[j])
            let u = min(1, max(0, (target - lengths[j]) / span))
            out.append(CGPoint(x: points[j].x + (points[j + 1].x - points[j].x) * u, y: points[j].y + (points[j + 1].y - points[j].y) * u))
        }
        return out
    }
}
