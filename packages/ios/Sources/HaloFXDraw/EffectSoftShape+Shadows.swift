#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import HaloFXCore

extension EffectSoftShape {
    /// Soft contact shadows under the characters that have one: three nested ellipses with radial falloff.
    package static func characterShadows(_ script: EffectScript, at time: Double, size: CGSize) -> [Self] {
        characterShadows(script.characters, at: time, size: size)
    }

    package static func characterShadows(_ characters: [CharacterTrack], at time: Double, size: CGSize) -> [Self] {
        var out: [Self] = []
        let stageScale = min(size.width, size.height) / EffectLimits.designWidth
        let baseSide = 96.0 * stageScale
        for track in characters {
            guard let shadow = track.shadow, let pose = track.pose(at: time), pose.opacity > 0.01 else { continue }
            // On a `ground` the bottom of the square is what recipes were tuned to; without one it lies where the artwork ends.
            let stand = shadow.ground == nil ? EmojiLandmarks.of(pose.emoji).bottom : 1
            let feet = pose.y + (stand - pose.anchorY) * baseSide * pose.scaleY / size.height
            let place = shadow.placement(feet: feet)
            let alpha = place.alpha * pose.opacity
            guard alpha > 0.01 else { continue }
            let cx = pose.x * size.width + (0.5 - pose.anchorX) * baseSide * pose.scaleX
            let cy = place.y * size.height
            let rx = baseSide * 0.42 * abs(pose.scaleX) * place.width
            for (k, a) in [(1.0, 0.35), (0.7, 0.35), (0.42, 0.4)] {
                let outline = (0..<28).map { i -> CGPoint in
                    let th = Double(i) / 28 * 2 * .pi
                    return CGPoint(x: cx + cos(th) * rx * k, y: cy + sin(th) * rx * k * 0.18)
                }
                out.append(.ramped(outline, EffectColor(red: 0.02, green: 0.01, blue: 0.04).opacity(alpha * a),
                                   Ramp(radial: true, from: CGPoint(x: cx, y: cy), to: CGPoint(x: cx + rx * k, y: cy),
                                        alpha0: 1, at1: 0.5, alpha1: 0.6, at2: 0.8, alpha2: 0.25)))
            }
        }
        return out
    }
}
