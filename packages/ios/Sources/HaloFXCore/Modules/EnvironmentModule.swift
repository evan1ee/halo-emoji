#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Environment: state that builds up over the show, baked at build time.
/// - `accumulate`: particles (snow, ash, petals) fall through an optional wind field and settle on a ground line, piling
///   where they land instead of passing through it.
/// - `frost`: frost creeping in from screen edges (branching growth from many edge points, thin and pale).
/// - `sky`: a time-of-day ramp, a vertical gradient between two colours whose strength follows a curve (a Light & Surface
///   generator).
package enum EnvironmentModule: EffectCapabilityModule {
    package static let name = "environment"
    package static let schemaVersion = 1

    package struct Block: Sendable, Decodable {
        package let kind: Kind
        /// accumulate: how the particles spawn and look (any recipe layer).
        package var layer: EffectRecipe.Layer?
        /// accumulate: the ground, as a fraction of the height (default 0.92).
        package var ground: Double?
        package var then: FlowFieldModule.Forces?
        /// frost: `left`, `right`, `top`, `bottom`.
        package var edges: [String]?
        package var reach: Double?
        package var density: Int?
        package var colors: [EffectRecipe.RGB]?
        package var delay: EffectTimeRef?
        package var life: Double?
        /// sky: strength over time.
        package var strength: EffectParam?
    }

    package enum Kind: String, Sendable, Decodable { case accumulate, frost, sky }

    package static func cost(_ block: Block, on stage: EffectStage) -> EffectCost {
        switch block.kind {
        case .accumulate:
            guard let layer = block.layer else { return EffectCost() }
            let count = layer.fixed == true ? Int(layer.count) : stage.count(layer.count)
            return EffectCost(peakParticles: count, trackSamples: count * (Int(layer.life.high * 30) + 1))
        case .frost:
            return EffectCost(peakParticles: (block.edges?.count ?? 1) * (block.density ?? 6) * 7)
        case .sky:
            return EffectCost()
        }
    }

    package static func compose(_ block: Block, on stage: inout EffectStage) {
        switch block.kind {
        case .accumulate:
            guard let layer = block.layer else { return }
            let seed = stage.random.next()
            let field = FlowFieldModule.Field(block.then ?? FlowFieldModule.Forces(), stage: stage, seed: seed)
            let ground = stage.height * (block.ground ?? 0.92)
            let before = (stage.script.back.count, stage.script.light.count, stage.script.front.count)
            stage.perform(layer: layer)
            func settle(_ particles: inout [EffectScript.Particle], from start: Int) {
                for index in start..<particles.count {
                    var baked = field.bake(particles[index], step: 1.0 / 30)
                    guard case let .track(track) = baked.motion else { continue }
                    // Everything past the ground stays where it first touched it, nudged up by its own size so flakes pile.
                    var landed: CGPoint?
                    let points = (0..<track.count).map { k -> CGPoint in
                        if let landed { return landed }
                        let p = CGPoint(x: Double(track.xs[k]), y: Double(track.ys[k]))
                        if p.y >= ground {
                            landed = CGPoint(x: p.x, y: ground - particles[index].size * 0.4)
                            return landed ?? p
                        }
                        return p
                    }
                    baked.motion = .track(ParticleTrack(step: track.step, points: points))
                    // What has landed lies still, out of the field's reach.
                    if landed != nil { (baked.life, baked.captured) = (particles[index].life, nil) }
                    particles[index] = baked
                }
                FlowFieldModule.Field.removeStillborn(&particles, from: start)
            }
            settle(&stage.script.back, from: before.0)
            settle(&stage.script.light, from: before.1)
            settle(&stage.script.front, from: before.2)
        case .frost:
            let colors = block.colors ?? []
            let reach = block.reach ?? 0.22
            let density = max(1, block.density ?? 6)
            for edge in block.edges ?? ["left", "right"] {
                for k in 0..<density {
                    let u = (Double(k) + 0.5) / Double(density)
                    let (from, to): ([Double], [Double]) = switch edge {
                    case "right": ([1, u], [1 - reach, u])
                    case "top": ([u, 0], [u, reach])
                    case "bottom": ([u, 1], [u, 1 - reach])
                    default: ([0, u], [reach, u])
                    }
                    let branch = ShapeGrowthModule.Block(shape: .branch, colors: colors, layer: "front", delay: block.delay,
                                                         life: block.life ?? 3, width: 1.2, from: from, to: to, generations: 2,
                                                         kinks: 6, jitter: 14, spread: 0.9, draw: "stroke")
                    ShapeGrowthModule.compose(branch, on: &stage)
                }
            }
        case .sky:
            let spec = EffectPassSpec(pass: .sky, target: .effect, at: nil, radius: nil, strength: block.strength ?? .number(1),
                                      width: nil, colors: block.colors, start: block.delay, end: nil, identity: false,
                                      substitute: nil, name: nil)
            stage.pass(spec, index: stage.script.passes.count)
        }
    }
}
