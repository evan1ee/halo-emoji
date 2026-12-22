#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

// Plain value types of the execution plan, free of Apple UI frameworks so the plan can move to the platform-independent
// core (ADR-0015, MIGRATION_PLAN §4.1).

/// How big a show is: the sender's choice. (Formerly `EffectPlayer.Intensity`, which remains as a typealias.)
public enum EffectIntensity: Sendable, Equatable, CaseIterable { case subtle, normal, epic }

/// A 2D vector; for particles, a velocity in points per second. Portable stand-in for `CGVector`, which
/// swift-corelibs-foundation lacks. `CGFloat` is a 64-bit `Double` on every supported platform, so values are unchanged.
package struct EffectVector: Sendable, Equatable {
    package var dx: Double
    package var dy: Double

    package init(dx: Double, dy: Double) {
        self.dx = dx
        self.dy = dy
    }

    package static let zero = EffectVector(dx: 0, dy: 0)
}

/// Limits every show keeps.
package enum EffectLimits {
    /// No show plays longer than this, in seconds.
    package static let maximumDuration: TimeInterval = 5
    /// The phone width motion is designed for, in points; shows scale with the screen's shorter side over it.
    package static let designWidth: Double = 390
}
