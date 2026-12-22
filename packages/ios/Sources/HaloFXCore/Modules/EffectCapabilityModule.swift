#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// A capability module: something a show can be composed *with* that the closed-form particle model cannot express on its
/// own (flow fields, growth, baked environment). Modules run at script-build time only, drawing every random number from
/// the stage in a fixed order, so the script they leave behind is still `frame = f(script, t)`: scrubbable, deterministic,
/// testable with goldens. See `docs/effects/audit/HALO_MULTI_ENGINE_ARCHITECTURE.md` §2.
package protocol EffectCapabilityModule {
    /// The module's configuration, decodable so recipes can address it by `name`.
    associatedtype Block: Sendable, Decodable
    /// Recipe-addressable name ("field", "growth", …).
    static var name: String { get }
    /// Bumps whenever the meaning of `Block` changes; recipes declare the version they were written against.
    static var schemaVersion: Int { get }
    /// An upper bound on what `compose` adds, checked against `EffectBudget` before composing.
    static func cost(_ block: Block, on stage: EffectStage) -> EffectCost
    /// Adds the block's particles (and cues) to the stage. Deterministic: only `stage`'s random stream, fixed-step maths.
    static func compose(_ block: Block, on stage: inout EffectStage)
}

extension EffectStage {
    /// Composes `block` with module `M` after checking its declared cost against the budget. Over budget is a programming or
    /// authoring error, so it is reported and the block is skipped rather than shipping a show that drops frames.
    @discardableResult
    package mutating func compose<M: EffectCapabilityModule>(_ module: M.Type, _ block: M.Block, budget: EffectBudget? = nil) -> [EffectBudget.Violation] {
        let violations = (budget ?? tier.budget).violations(of: M.cost(block, on: self))
        guard violations.isEmpty else { return violations }
        M.compose(block, on: &self)
        return []
    }
}

/// Baked motion: a particle's position sampled at a fixed step from its birth, replayed with Catmull-Rom interpolation so a
/// 30 Hz bake looks smooth at 120 Hz. Stored as `Float` pairs to keep a 5-second, few-hundred-particle bake small.
package struct ParticleTrack: Sendable, Equatable, CustomStringConvertible {
    /// Seconds between samples.
    package var step: Double
    package var xs: [Float]
    package var ys: [Float]

    package init(step: Double, points: [CGPoint]) {
        self.step = max(1e-3, step)
        xs = points.map { Float($0.x) }
        ys = points.map { Float($0.y) }
    }

    package var count: Int { xs.count }
    package var duration: Double { Double(max(0, count - 1)) * step }

    /// Position at `age` seconds after birth; holds the first and last sample outside the baked span.
    package func point(at age: Double) -> CGPoint {
        guard count > 1 else { return count == 1 ? CGPoint(x: Double(xs[0]), y: Double(ys[0])) : CGPoint(x: 0, y: 0) }
        let u = min(max(age / step, 0), Double(count - 1))
        let i = min(Int(u), count - 2)
        let t = u - Double(i)
        func at(_ k: Int, _ v: [Float]) -> Double { Double(v[min(max(k, 0), count - 1)]) }
        func spline(_ v: [Float]) -> Double {
            let p0 = at(i - 1, v), p1 = at(i, v), p2 = at(i + 1, v), p3 = at(i + 2, v)
            let t2 = t * t, t3 = t2 * t
            return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (3 * p1 - p0 - 3 * p2 + p3) * t3)
        }
        return CGPoint(x: spline(xs), y: spline(ys))
    }

    /// Short and stable, so golden hashes of scripts that use tracks stay readable and do not depend on float printing.
    package var description: String {
        let checksum = zip(xs, ys).reduce(UInt64(0xcbf2_9ce4_8422_2325)) { acc, p in
            ((acc ^ UInt64(p.0.bitPattern)) &* 0x0000_0100_0000_01B3 ^ UInt64(p.1.bitPattern)) &* 0x0000_0100_0000_01B3
        }
        return "track(\(count)@\(step),\(String(checksum, radix: 16)))"  // l10n:exempt: diagnostic for tests and logs
    }
}
