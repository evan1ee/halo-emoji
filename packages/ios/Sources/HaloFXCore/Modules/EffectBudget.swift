#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// What a show (or a module block) costs, in the units that predict frame time on device. On an iPhone 16 frame cost tracks
/// the *area* of soft fills, not particle count (correlation 0.05 across 175 effects), so both are budgeted.
package struct EffectCost: Sendable, Equatable {
    /// Most particles alive at one instant.
    package var peakParticles = 0
    /// Most soft-fill area alive at one instant, as a fraction of the screen (1 = one full screen of soft fill).
    package var peakSoftFill = 0.0
    /// Samples stored in baked tracks.
    package var trackSamples = 0

    package static func + (a: Self, b: Self) -> Self {
        // Peaks add conservatively: a block's peak could land on the show's.
        Self(peakParticles: a.peakParticles + b.peakParticles, peakSoftFill: a.peakSoftFill + b.peakSoftFill,
             trackSamples: a.trackSamples + b.trackSamples)
    }

    /// Kinds drawn as large translucent fills, the ones that cost raster time.
    package static let softKinds: Set<EffectScript.Particle.Kind> = [.smoke, .glow, .beam, .ribbon, .bokeh, .ray]

    /// Drawn area of one soft particle at `age`, in square points (an upper bound: a disc of its largest drawn radius).
    package static func softArea(_ particle: EffectScript.Particle, screen: CGSize) -> Double {
        switch particle.kind {
        case .smoke: let r = particle.size * 1.6; return .pi * r * r
        case .glow, .bokeh: return .pi * particle.size * particle.size
        case .beam: return particle.size * particle.size * max(0.05, particle.trail)  // a cone of length `size`, spread `trail`
        case .ribbon, .ray: return Double(screen.width * screen.height) * 0.5
        default: return 0
        }
    }

    /// Measures a built script by sampling it `samples` times across its duration.
    package static func measure(_ script: EffectScript, screen: CGSize, samples: Int = 60) -> Self {
        let all = script.back + script.light + script.front
        let screenArea = max(1, Double(screen.width * screen.height))
        var cost = Self()
        for k in 0...samples {
            let t = script.duration * Double(k) / Double(samples)
            var alive = 0, soft = 0.0
            for p in all where t >= p.delay && t <= p.delay + p.life {
                alive += 1
                if softKinds.contains(p.kind) { soft += softArea(p, screen: screen) }
            }
            cost.peakParticles = max(cost.peakParticles, alive)
            cost.peakSoftFill = max(cost.peakSoftFill, soft / screenArea)
        }
        cost.trackSamples = all.reduce(0) { n, p in if case let .track(track) = p.motion { n + track.count } else { n } }
        return cost
    }
}

/// Limits a show must stay inside ([Multi-Engine §2.5]). `standard` is calibrated so every shipped effect passes;
/// tighten it as the heaviest effects get cheaper.
package struct EffectBudget: Sendable {
    package var peakParticles: Int
    package var peakSoftFill: Double
    package var trackSamples: Int

    /// 500 live particles; soft fill and track samples sized from the catalogue (see `EffectBudgetTests`).
    package static let standard = EffectBudget(peakParticles: 500, peakSoftFill: 12, trackSamples: 60_000)

    package enum Violation: Sendable, Equatable, CustomStringConvertible {
        case particles(Int, limit: Int), softFill(Double, limit: Double), trackSamples(Int, limit: Int)
        package var description: String {
            switch self {
            case let .particles(n, limit): "\(n) live particles (limit \(limit))"  // l10n:exempt: diagnostic for tests and logs
            case let .softFill(a, limit): String(format: "%.1f screens of soft fill (limit %.1f)", a, limit)  // l10n:exempt: diagnostic for tests and logs
            case let .trackSamples(n, limit): "\(n) track samples (limit \(limit))"  // l10n:exempt: diagnostic for tests and logs
            }
        }
    }

    package func violations(of cost: EffectCost) -> [Violation] {
        var out: [Violation] = []
        if cost.peakParticles > peakParticles { out.append(.particles(cost.peakParticles, limit: peakParticles)) }
        if cost.peakSoftFill > peakSoftFill { out.append(.softFill(cost.peakSoftFill, limit: peakSoftFill)) }
        if cost.trackSamples > trackSamples { out.append(.trackSamples(cost.trackSamples, limit: trackSamples)) }
        return out
    }
}
