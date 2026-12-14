import Foundation

/// Portable Emoji Library (ADR-0030, Phase 2): native emoji identity validation, character configuration, and
/// precomposed deterministic character pose tracks (`CharacterTrack`) evaluated by `frame = f(plan, t)`.
/// Platform-independent (ADR-0015): imports only `Foundation`.
package enum EmojiLibrary {
    /// Returns true iff `value` is a single extended grapheme cluster representing a native emoji
    /// (including ZWJ sequences, variation selector VS16, regional-indicator flags, and keycap sequences).
    package static func isSingleNativeEmoji(_ value: String) -> Bool {
        guard !value.isEmpty, value.count == 1 else { return false }
        let scalars = Array(value.unicodeScalars)
        // Regional indicator flag pair (e.g. 🇯🇵).
        if scalars.count == 2,
           scalars.allSatisfy({ (0x1F1E6...0x1F1FF).contains($0.value) }) {
            return true
        }
        // Keycap sequence (e.g. 1️⃣, #️⃣, *️⃣).
        if scalars.contains(where: { $0.value == 0x20E3 }) {
            return true
        }
        // Standard emoji presentation or extended pictographic with emoji properties.
        return scalars.contains { scalar in
            let p = scalar.properties
            return p.isEmojiPresentation || (p.isEmoji && scalars.contains { $0.value == 0xFE0F || $0.value == 0x200D })
        }
    }
}

package enum CharacterFacing: String, Codable, Sendable, Equatable {
    case left
    case right
}

package enum CharacterTransitionStyle: String, Codable, Sendable, Equatable {
    case none
    case pop
    case fade
    case bounce
}

package enum CharacterEase: String, Codable, Sendable, Equatable {
    case linear
    case easeIn
    case easeOut
    case easeInOut
    case outBack
    case hold

    package func evaluate(_ raw: Double) -> Double {
        let u = min(max(raw, 0), 1)
        switch self {
        case .linear: return u
        case .easeIn: return u * u
        case .easeOut: return 1 - (1 - u) * (1 - u)
        case .easeInOut: return u < 0.5 ? 2 * u * u : 1 - pow(-2 * u + 2, 2) / 2
        case .outBack:
            let c1 = 1.70158
            let c3 = c1 + 1
            let m = u - 1
            return 1 + c3 * m * m * m + c1 * m * m
        case .hold: return u < 1 ? 0 : 1
        }
    }
}

/// One precomposed pose keyframe on a `CharacterTrack` (positions in stage-fraction 0...1).
package struct CharacterKeyframe: Sendable, Equatable {
    package var time: Double
    package var x: Double
    package var y: Double
    package var scaleX: Double
    package var scaleY: Double
    package var rotation: Double
    package var opacity: Double
    package var flipX: Bool
    package var emoji: String
    package var ease: CharacterEase

    package init(
        time: Double,
        x: Double,
        y: Double,
        scaleX: Double = 1,
        scaleY: Double = 1,
        rotation: Double = 0,
        opacity: Double = 1,
        flipX: Bool = false,
        emoji: String,
        ease: CharacterEase = .easeInOut
    ) {
        self.time = time
        self.x = x
        self.y = y
        self.scaleX = scaleX
        self.scaleY = scaleY
        self.rotation = rotation
        self.opacity = opacity
        self.flipX = flipX
        self.emoji = emoji
        self.ease = ease
    }
}

/// Sampled pose of one emoji character at a given show timestamp `t`.
package struct CharacterPose: Sendable, Equatable {
    package var id: String
    package var emoji: String
    package var x: Double
    package var y: Double
    package var scaleX: Double
    package var scaleY: Double
    package var rotation: Double
    package var opacity: Double
    package var flipX: Bool
    package var zIndex: Int
    package var anchorX: Double
    package var anchorY: Double
    package var overlays: [CharacterOverlayPose] = []
}

/// Immutable, precomposed character animation track stored inside `EffectScript` (ADR-0003).
package struct CharacterTrack: Sendable, Equatable {
    package var id: String
    package var role: String?
    package var zIndex: Int
    package var anchorX: Double
    package var anchorY: Double
    package var start: Double
    package var end: Double
    package var enterStyle: CharacterTransitionStyle
    package var enterDuration: Double
    package var exitStyle: CharacterTransitionStyle
    package var exitDuration: Double
    package var keyframes: [CharacterKeyframe]
    package var expressions: [ExpressionLayer]

    package init(
        id: String,
        role: String? = nil,
        zIndex: Int = 0,
        anchorX: Double = 0.5,
        anchorY: Double = 0.5,
        start: Double = 0,
        end: Double = 2.5,
        enterStyle: CharacterTransitionStyle = .pop,
        enterDuration: Double = 0.25,
        exitStyle: CharacterTransitionStyle = .fade,
        exitDuration: Double = 0.3,
        keyframes: [CharacterKeyframe],
        expressions: [ExpressionLayer] = []
    ) {
        self.id = id
        self.role = role
        self.zIndex = zIndex
        self.anchorX = anchorX
        self.anchorY = anchorY
        self.start = start
        self.end = end
        self.enterStyle = enterStyle
        self.enterDuration = enterDuration
        self.exitStyle = exitStyle
        self.exitDuration = exitDuration
        self.keyframes = keyframes.sorted { $0.time < $1.time }
        self.expressions = expressions
    }

    /// Deterministically evaluates the character's pose at show time `t`, or `nil` when inactive.
    package func pose(at time: Double) -> CharacterPose? {
        guard !keyframes.isEmpty, time >= start, time <= end else { return nil }
        let base: CharacterKeyframe
        if time <= keyframes[0].time {
            base = keyframes[0]
        } else if time >= keyframes[keyframes.count - 1].time {
            base = keyframes[keyframes.count - 1]
        } else {
            var idx = 0
            while idx + 1 < keyframes.count && keyframes[idx + 1].time < time {
                idx += 1
            }
            let a = keyframes[idx]
            let b = keyframes[idx + 1]
            let span = max(b.time - a.time, 1e-9)
            let u = b.ease.evaluate((time - a.time) / span)
            base = CharacterKeyframe(
                time: time,
                x: a.x + (b.x - a.x) * u,
                y: a.y + (b.y - a.y) * u,
                scaleX: a.scaleX + (b.scaleX - a.scaleX) * u,
                scaleY: a.scaleY + (b.scaleY - a.scaleY) * u,
                rotation: a.rotation + (b.rotation - a.rotation) * u,
                opacity: a.opacity + (b.opacity - a.opacity) * u,
                flipX: u >= 0.5 ? b.flipX : a.flipX,
                emoji: u >= 0.5 ? b.emoji : a.emoji,
                ease: b.ease
            )
        }

        var x = base.x
        var y = base.y
        var sx = base.scaleX
        var sy = base.scaleY
        var rot = base.rotation
        var opacity = base.opacity
        var activeEmoji = base.emoji
        var overlays: [CharacterOverlayPose] = []

        // Compose active expression layers deterministically with clamped squash/stretch deltas.
        var exprSX = 1.0
        var exprSY = 1.0
        for layer in expressions {
            guard let delta = layer.evaluate(at: time) else { continue }
            x += delta.dx
            y += delta.dy
            exprSX *= delta.scaleXMul
            exprSY *= delta.scaleYMul
            rot += delta.dRotation
            if let swap = delta.glyphOverride { activeEmoji = swap }
            if let ov = delta.overlay { overlays.append(ov) }
        }
        sx *= ExpressionLibrary.clampScale(exprSX)
        sy *= ExpressionLibrary.clampScale(exprSY)

        let age = time - start
        if enterDuration > 0, age < enterDuration {
            let u = min(max(age / enterDuration, 0), 1)
            switch enterStyle {
            case .none: break
            case .fade: opacity *= u
            case .pop:
                let k = CharacterEase.outBack.evaluate(u)
                sx *= max(k, 0.01)
                sy *= max(k, 0.01)
            case .bounce:
                let k = sin(u * .pi * 0.5)
                let squash = 1 + 0.18 * sin(u * .pi)
                sx *= max(k * squash, 0.01)
                sy *= max(k / squash, 0.01)
            }
        }
        let remaining = end - time
        if exitDuration > 0, remaining < exitDuration {
            let u = min(max(remaining / exitDuration, 0), 1)
            switch exitStyle {
            case .none: break
            case .fade: opacity *= u
            case .pop:
                let k = CharacterEase.easeIn.evaluate(u)
                sx *= max(k, 0.01)
                sy *= max(k, 0.01)
                opacity *= u
            case .bounce:
                opacity *= u
            }
        }

        return CharacterPose(
            id: id,
            emoji: activeEmoji,
            x: x,
            y: y,
            scaleX: sx,
            scaleY: sy,
            rotation: rot,
            opacity: min(max(opacity, 0), 1),
            flipX: base.flipX,
            zIndex: zIndex,
            anchorX: anchorX,
            anchorY: anchorY,
            overlays: overlays
        )
    }
}
