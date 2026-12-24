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

/// One dynamic light at a frame's time, in stage points.
package struct ActiveLight: Sendable {
    package var center: CGPoint
    package var radius: Double
    package var intensity: Double
    package var falloff: Double
    package var rim: Double
    package var color: EffectColor
}

/// A character's shadow on the ground, thrown by a light that `casts`: its silhouette, laid over from its feet.
package struct CastShadow {
    package var emoji: String
    package var feet: CGPoint
    /// Across, along the ground toward the viewer, and how far it leans away from the light: shares of the glyph.
    package var width: Double
    package var length: Double
    package var shear: Double
    package var opacity: Double
    package var blur: Double
    /// Where the glyph's feet are in its square, from the top (`EmojiLandmarks`).
    package var stand: Double
    package var tag: SceneTag
}

/// What a frame holds besides its shapes, evaluated the same way for every backend.
package enum FrameRules {
    /// A character's em box on the design stage, in points.
    package static let characterDesignSize = CharacterPose.designSide

    /// The lights on at `time` (at most 8, as the compositor takes), following their characters.
    package static func activeLights(_ script: EffectScript, at time: TimeInterval, size: CGSize) -> [ActiveLight] {
        var active: [ActiveLight] = []
        for light in script.pointLights where light.isActive(at: time) {
            let intensity = light.intensity.value(at: time), radius = light.radius.value(at: time)
            guard intensity > 0.002, radius > 0.5 else { continue }
            let center = center(of: light, script, at: time, size: size)
            active.append(ActiveLight(center: center, radius: radius, intensity: intensity, falloff: light.falloff, rim: light.rim,
                                      color: light.color))
            if active.count == 8 { break }
        }
        return active
    }

    static func center(of light: EffectScript.PointLight, _ script: EffectScript, at time: TimeInterval, size: CGSize) -> CGPoint {
        guard let id = light.anchorCharacter, let track = script.characters.first(where: { $0.id == id }),
              let pose = track.pose(at: min(max(time, track.start), track.end)) else { return light.position }
        let reach = light.anchorPart.map { pose.reach(to: $0, on: size) } ?? .zero
        return CGPoint(x: (pose.x + light.offsetX) * size.width + reach.x, y: (pose.y + light.offsetY) * size.height + reach.y)
    }

    /// The scene's camera shake at `time`: the sum of the script's decaying shakes.
    package static func shakeOffset(_ script: EffectScript, at time: TimeInterval) -> EffectVector {
        var dx = 0.0, dy = 0.0
        for shake in script.shakes {
            let age = time - shake.time
            guard age >= 0, age < shake.life else { continue }
            let decay = pow(1 - age / shake.life, 2)
            let amp = shake.amplitude * decay
            let angle = age * shake.frequency * 2 * .pi + shake.phase
            dx += cos(angle) * amp
            dy += sin(angle * 1.37 + 1.1) * amp * 0.75
        }
        return EffectVector(dx: dx, dy: dy)
    }

    package static func castShadows(_ script: EffectScript, at time: Double, size: CGSize) -> [CastShadow] {
        guard script.pointLights.contains(where: { $0.casts != nil && $0.isActive(at: time) }) else { return [] }
        var out: [CastShadow] = []
        let side = characterDesignSize * min(size.width, size.height) / EffectLimits.designWidth
        for light in script.pointLights where light.isActive(at: time) {
            guard let dark = light.casts else { continue }
            let from = center(of: light, script, at: time, size: size), radius = light.radius.value(at: time)
            for track in script.characters where track.id != light.anchorCharacter {
                guard let pose = track.pose(at: time), pose.opacity > 0.01, abs(pose.scaleX) > 0.02 else { continue }
                let stand = EmojiLandmarks.of(pose.emoji).bottom
                var feet = CGPoint(x: pose.x * size.width + (0.5 - pose.anchorX) * side * pose.scaleX,
                                   y: pose.y * size.height + (stand - pose.anchorY) * side * pose.scaleY)
                let lifted = feet.y
                if let ground = track.shadow { feet.y = max(feet.y, ground.placement(feet: feet.y / size.height).y * size.height) }
                let height = feet.y - from.y, away = feet.x - from.x, reach = hypot(height, away)
                // A light on the ground or under it throws nothing on the ground.
                guard height > side * 0.15, reach < radius else { continue }
                let near = pow(1 - reach / radius, max(light.falloff, 0.25)), level = min(1, light.intensity.value(at: time) * near * 1.3)
                // The lower the light, the longer the shadow; one further off is softer.
                let long = min(1.25, max(0.3, 0.62 * side / height + 0.22))
                let gap = (feet.y - lifted) / side
                let opacity = dark * level * pose.opacity / (1 + gap * 2)
                guard opacity > 0.01 else { continue }
                let soft = min(1, 0.22 + 0.5 * reach / radius + gap)
                out.append(.init(emoji: pose.emoji, feet: feet, width: abs(pose.scaleX), length: long * abs(pose.scaleY),
                                 shear: min(1.7, max(-1.7, away / height)) * long * 1.1, opacity: opacity,
                                 blur: soft, stand: stand, tag: .init(track)))
            }
        }
        return out
    }
}
