#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Depth of field (`stage.focus`, registry 31, ADR-0050): how far each depth is out of focus.
extension EffectScript.Camera {
    package struct Focus: Sendable, Equatable {
        /// 0 far … 1 near: what is sharp.
        package var depth: EffectCurve
        package var aperture: EffectCurve

        package init(depth: EffectCurve, aperture: EffectCurve) { (self.depth, self.aperture) = (depth, aperture) }

        /// The lens at one moment.
        package struct Lens: Sendable, Equatable {
            var depth: Double
            /// Points of blur a whole depth away.
            var reach: Double

            /// Points a thing at `depth` spreads to each side; 0 where it is sharp, which a small range around the focus is.
            package func blur(_ depth: Double?) -> Double {
                let off = max(0, abs(min(max(depth ?? 0.5, 0), 1) - self.depth) - 0.04) * reach
                return off < 0.4 ? 0 : min(off, reach * 0.8)
            }
        }

        /// Nil while everything is sharp.
        package func lens(at time: Double, size: CGSize) -> Lens? {
            let open = min(max(aperture.value(at: time), 0), 1)
            guard open > 0.01 else { return nil }
            return Lens(depth: min(max(depth.value(at: time), 0), 1), reach: open * 56 * min(size.width, size.height) / EffectLimits.designWidth)
        }
    }
}
