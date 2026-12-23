#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import HaloFXCore

/// Reduce Motion's picture: one still of the show's identity moment, dissolved in and out. iOS and the web share it.
package extension EffectScript {
    /// The identity moment: the recipe's `quality.poster`, else when a message has formed, else when the most particles
    /// are on screen.
    var stillTime: Double {
        if let posterTime { return posterTime }
        if let hold = textParticles.map(\.holdEnd).min(), hold > 0 { return hold * 0.9 }
        let samples = 24
        var best = (time: duration * 0.4, alive: -1)
        for k in 1..<samples {
            let t = duration * Double(k) / Double(samples)
            let alive = (back + light + front).count { $0.delay <= t && t < $0.delay + $0.life }
            if alive > best.alive { best = (t, alive) }
        }
        return best.time
    }

    /// The show with nothing that flashes or shakes.
    var stilled: EffectScript {
        var still = self
        still.flashes = []
        still.shakes = []
        return still
    }

    /// Opacity of the still at show time `t`: a slow dissolve in and out, never a cut.
    static func stillOpacity(at t: Double, duration: Double) -> Double {
        guard t >= 0, duration > 0 else { return 0 }
        let fadeIn = min(0.45, duration / 3), fadeOut = min(0.7, duration / 3)
        if t < fadeIn { return t / fadeIn }
        if t > duration - fadeOut { return max(0, (duration - t) / fadeOut) }
        return 1
    }
}
