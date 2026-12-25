#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Portable Expression Library (ADR-0030, Phase 3): reusable emotional states, procedural motion patterns,
/// glyph transitions, and native emoji overlay cues applied to any emoji character.
/// Platform-independent (ADR-0015): imports only `Foundation`.
package enum ExpressionKind: String, CaseIterable, Codable, Sendable, Equatable {
    case happyJoy = "expression.happy.joy"
    case happyExcited = "expression.happy.excited"
    case happyLaughing = "expression.happy.laughing"
    case angryAngry = "expression.angry.angry"
    case angryFurious = "expression.angry.furious"
    case angryFrustrated = "expression.angry.frustrated"
    case sadSad = "expression.sad.sad"
    case sadCrying = "expression.sad.crying"
    case sadDisappointed = "expression.sad.disappointed"
    case surpriseSurprised = "expression.surprise.surprised"
    case surpriseShocked = "expression.surprise.shocked"
    case surpriseAmazed = "expression.surprise.amazed"
    case fearScared = "expression.fear.scared"
    case fearNervous = "expression.fear.nervous"
    case loveLoving = "expression.love.loving"
    case loveShy = "expression.love.shy"
    case loveAffectionate = "expression.love.affectionate"
    case confusionConfused = "expression.confusion.confused"
    case confusionDizzy = "expression.confusion.dizzy"
    case confidenceProud = "expression.confidence.proud"
    case confidenceCool = "expression.confidence.cool"
    case confidenceDetermined = "expression.confidence.determined"
    case painHurt = "expression.pain.hurt"
    case painStunned = "expression.pain.stunned"
    case mischiefPlayful = "expression.mischief.playful"
    case mischiefTeasing = "expression.mischief.teasing"
}

package enum ExpressionMotionPattern: Sendable, Equatable {
    case bounce
    case shake
    case droop
    case pop
    case recoil
    case tremble
    case pulse
    case tilt
    case orbitSway
    case swell
    case brace
    case hopTilt
}

package struct ExpressionPreset: Sendable, Equatable {
    package let kind: ExpressionKind
    package let motion: ExpressionMotionPattern
    package let frequency: Double
    package let ampX: Double
    package let ampY: Double
    package let rotAmp: Double
    package let squashAmp: Double
    package let defaultOverlay: String?
    package let overlayOffsetX: Double
    package let overlayOffsetY: Double
}

/// Secondary native emoji cue anchored relative to a parent character (offsets in multiples of base character size).
package struct CharacterOverlayPose: Sendable, Equatable {
    package var emoji: String
    package var offsetX: Double
    package var offsetY: Double
    package var scale: Double
    package var rotation: Double
    package var opacity: Double
    /// The place on the artwork the offset is from (`emoji.acting`); nil: the character's middle, by its scale alone.
    package var part: EmojiPart?
}

/// Evaluative transform and cue delta produced by an active `ExpressionLayer` at show time `t`.
package struct ExpressionDelta: Sendable, Equatable {
    package var dx: Double
    package var dy: Double
    package var scaleXMul: Double
    package var scaleYMul: Double
    package var dRotation: Double
    package var glyphOverride: String?
    package var overlays: [CharacterOverlayPose] = []
    /// The body's own play (`emoji.acting`).
    package var flex = CharacterFlex()
}

package enum ExpressionLibrary {
    /// Safe squash/stretch clamp bounds so composed expressions never invert or blow up.
    package static let minScaleFactor: Double = 0.65
    package static let maxScaleFactor: Double = 1.45

    package static func clampScale(_ value: Double) -> Double {
        min(max(value, minScaleFactor), maxScaleFactor)
    }

    package static func preset(for kind: ExpressionKind) -> ExpressionPreset {
        switch kind {
        case .happyJoy:
            return .init(kind: kind, motion: .bounce, frequency: 3.2, ampX: 0.0, ampY: 0.028, rotAmp: 0.06, squashAmp: 0.14, defaultOverlay: nil, overlayOffsetX: 0.45, overlayOffsetY: -0.45)
        case .happyExcited:
            return .init(kind: kind, motion: .bounce, frequency: 5.2, ampX: 0.008, ampY: 0.042, rotAmp: 0.10, squashAmp: 0.20, defaultOverlay: "✨", overlayOffsetX: 0.48, overlayOffsetY: -0.48)
        case .happyLaughing:
            return .init(kind: kind, motion: .hopTilt, frequency: 4.8, ampX: 0.010, ampY: 0.032, rotAmp: 0.16, squashAmp: 0.18, defaultOverlay: "💦", overlayOffsetX: 0.48, overlayOffsetY: -0.30)
        case .angryAngry:
            return .init(kind: kind, motion: .shake, frequency: 14.0, ampX: 0.014, ampY: 0.004, rotAmp: 0.07, squashAmp: 0.10, defaultOverlay: nil, overlayOffsetX: 0.42, overlayOffsetY: -0.42)
        case .angryFurious:
            return .init(kind: kind, motion: .shake, frequency: 22.0, ampX: 0.022, ampY: 0.008, rotAmp: 0.11, squashAmp: 0.16, defaultOverlay: "💢", overlayOffsetX: 0.44, overlayOffsetY: -0.44)
        case .angryFrustrated:
            return .init(kind: kind, motion: .tilt, frequency: 6.5, ampX: 0.010, ampY: 0.004, rotAmp: 0.14, squashAmp: 0.10, defaultOverlay: nil, overlayOffsetX: 0.42, overlayOffsetY: -0.42)
        case .sadSad:
            return .init(kind: kind, motion: .droop, frequency: 1.2, ampX: 0.0, ampY: 0.022, rotAmp: -0.07, squashAmp: 0.08, defaultOverlay: nil, overlayOffsetX: 0.40, overlayOffsetY: -0.35)
        case .sadCrying:
            return .init(kind: kind, motion: .tremble, frequency: 9.0, ampX: 0.005, ampY: 0.014, rotAmp: -0.05, squashAmp: 0.09, defaultOverlay: "💧", overlayOffsetX: 0.40, overlayOffsetY: 0.10)
        case .sadDisappointed:
            return .init(kind: kind, motion: .droop, frequency: 0.9, ampX: 0.0, ampY: 0.030, rotAmp: -0.11, squashAmp: 0.10, defaultOverlay: nil, overlayOffsetX: 0.40, overlayOffsetY: -0.35)
        case .surpriseSurprised:
            return .init(kind: kind, motion: .pop, frequency: 2.5, ampX: 0.0, ampY: 0.038, rotAmp: 0.04, squashAmp: 0.22, defaultOverlay: "❗", overlayOffsetX: 0.45, overlayOffsetY: -0.50)
        case .surpriseShocked:
            return .init(kind: kind, motion: .recoil, frequency: 16.0, ampX: 0.024, ampY: 0.020, rotAmp: -0.14, squashAmp: 0.22, defaultOverlay: "⚡", overlayOffsetX: 0.46, overlayOffsetY: -0.48)
        case .surpriseAmazed:
            return .init(kind: kind, motion: .swell, frequency: 1.8, ampX: 0.0, ampY: 0.018, rotAmp: 0.05, squashAmp: 0.16, defaultOverlay: "✨", overlayOffsetX: 0.48, overlayOffsetY: -0.46)
        case .fearScared:
            return .init(kind: kind, motion: .tremble, frequency: 20.0, ampX: 0.016, ampY: 0.008, rotAmp: 0.06, squashAmp: 0.14, defaultOverlay: nil, overlayOffsetX: 0.44, overlayOffsetY: -0.40)
        case .fearNervous:
            return .init(kind: kind, motion: .tremble, frequency: 12.0, ampX: 0.010, ampY: 0.005, rotAmp: 0.04, squashAmp: 0.08, defaultOverlay: "💦", overlayOffsetX: 0.44, overlayOffsetY: -0.38)
        case .loveLoving:
            return .init(kind: kind, motion: .pulse, frequency: 2.4, ampX: 0.0, ampY: 0.012, rotAmp: 0.09, squashAmp: 0.15, defaultOverlay: "❤️", overlayOffsetX: 0.46, overlayOffsetY: -0.46)
        case .loveShy:
            return .init(kind: kind, motion: .tilt, frequency: 3.0, ampX: 0.008, ampY: 0.010, rotAmp: 0.12, squashAmp: 0.09, defaultOverlay: nil, overlayOffsetX: 0.44, overlayOffsetY: -0.42)
        case .loveAffectionate:
            return .init(kind: kind, motion: .pulse, frequency: 1.8, ampX: 0.010, ampY: 0.016, rotAmp: 0.08, squashAmp: 0.12, defaultOverlay: "💕", overlayOffsetX: 0.46, overlayOffsetY: -0.46)
        case .confusionConfused:
            return .init(kind: kind, motion: .tilt, frequency: 1.6, ampX: 0.004, ampY: 0.004, rotAmp: 0.20, squashAmp: 0.06, defaultOverlay: "❓", overlayOffsetX: 0.46, overlayOffsetY: -0.48)
        case .confusionDizzy:
            return .init(kind: kind, motion: .orbitSway, frequency: 3.6, ampX: 0.022, ampY: 0.014, rotAmp: 0.18, squashAmp: 0.10, defaultOverlay: "💫", overlayOffsetX: 0.0, overlayOffsetY: -0.58)
        case .confidenceProud:
            return .init(kind: kind, motion: .swell, frequency: 1.5, ampX: 0.0, ampY: 0.015, rotAmp: -0.04, squashAmp: 0.14, defaultOverlay: "✨", overlayOffsetX: 0.46, overlayOffsetY: -0.46)
        case .confidenceCool:
            return .init(kind: kind, motion: .tilt, frequency: 2.0, ampX: 0.006, ampY: 0.008, rotAmp: 0.08, squashAmp: 0.07, defaultOverlay: nil, overlayOffsetX: 0.44, overlayOffsetY: -0.44)
        case .confidenceDetermined:
            return .init(kind: kind, motion: .brace, frequency: 2.2, ampX: 0.010, ampY: 0.008, rotAmp: 0.09, squashAmp: 0.14, defaultOverlay: nil, overlayOffsetX: 0.44, overlayOffsetY: -0.44)
        case .painHurt:
            return .init(kind: kind, motion: .recoil, frequency: 11.0, ampX: 0.026, ampY: 0.012, rotAmp: -0.22, squashAmp: 0.22, defaultOverlay: "💥", overlayOffsetX: 0.42, overlayOffsetY: -0.42)
        case .painStunned:
            return .init(kind: kind, motion: .orbitSway, frequency: 2.8, ampX: 0.018, ampY: 0.010, rotAmp: 0.16, squashAmp: 0.10, defaultOverlay: "💫", overlayOffsetX: 0.0, overlayOffsetY: -0.58)
        case .mischiefPlayful:
            return .init(kind: kind, motion: .hopTilt, frequency: 3.8, ampX: 0.012, ampY: 0.024, rotAmp: 0.14, squashAmp: 0.14, defaultOverlay: nil, overlayOffsetX: 0.44, overlayOffsetY: -0.44)
        case .mischiefTeasing:
            return .init(kind: kind, motion: .hopTilt, frequency: 4.5, ampX: 0.016, ampY: 0.018, rotAmp: 0.18, squashAmp: 0.15, defaultOverlay: "✨", overlayOffsetX: 0.45, overlayOffsetY: -0.44)
        }
    }
}

/// One precomposed expression segment attached to a `CharacterTrack`.
package struct ExpressionLayer: Sendable, Equatable {
    package var id: String?
    package var kind: ExpressionKind
    package var start: Double
    package var duration: Double
    package var intensity: Double
    package var blendIn: Double
    package var blendOut: Double
    package var glyphSwap: String?
    package var overlayEmoji: String?
    package var seed: UInt64
    /// How much the whole body and face play it (`emoji.acting`); nil: only the motion every expression has.
    package var acting: Double?

    package init(
        id: String? = nil,
        kind: ExpressionKind,
        start: Double,
        duration: Double,
        intensity: Double = 1.0,
        blendIn: Double = 0.12,
        blendOut: Double = 0.18,
        glyphSwap: String? = nil,
        overlayEmoji: String? = nil,
        seed: UInt64 = 0,
        acting: Double? = nil
    ) {
        self.id = id
        self.kind = kind
        self.start = start
        self.duration = max(duration, 0.01)
        self.intensity = min(max(intensity, 0), 1)
        self.blendIn = max(blendIn, 0)
        self.blendOut = max(blendOut, 0)
        self.glyphSwap = glyphSwap
        self.overlayEmoji = overlayEmoji
        self.seed = seed
        self.acting = acting.map { min(max($0, 0), 1) }
    }

    package var end: Double { start + duration }

    package func evaluate(at time: Double) -> ExpressionDelta? {
        guard time >= start, time <= end else { return nil }
        let age = time - start
        let remaining = end - time
        let inW = blendIn > 0 ? min(age / blendIn, 1) : 1
        let outW = blendOut > 0 ? min(remaining / blendOut, 1) : 1
        let envelope = CharacterEase.easeInOut.evaluate(min(inW, outW))
        let w = envelope * intensity
        guard w > 1e-5 else { return nil }

        let p = ExpressionLibrary.preset(for: kind)
        var rng = SplitMix(seed: seed)
        let phase = Double(rng.next() & 0xFFFF) / 65535.0 * .pi * 2
        let theta = age * p.frequency * .pi * 2 + phase

        var dx = 0.0
        var dy = 0.0
        var sx = 1.0
        var sy = 1.0
        var rot = 0.0

        switch p.motion {
        case .bounce:
            let hop = abs(sin(age * p.frequency * .pi))
            dy = -p.ampY * hop * w
            let sq = (hop - 0.5) * 2 * p.squashAmp * w
            sx = 1 - sq * 0.65
            sy = 1 + sq
            rot = sin(theta * 0.5) * p.rotAmp * w
        case .shake:
            dx = sin(theta) * p.ampX * w
            dy = cos(theta * 1.37) * p.ampY * w
            rot = sin(theta * 0.9) * p.rotAmp * w
            let sq = abs(sin(theta * 0.5)) * p.squashAmp * w
            sx = 1 + sq
            sy = 1 - sq * 0.65
        case .droop:
            let sink = sin(min(age / max(duration, 0.1), 1) * .pi)
            dy = p.ampY * sink * w
            rot = p.rotAmp * sink * w
            sx = 1 + p.squashAmp * 0.5 * sink * w
            sy = 1 - p.squashAmp * sink * w
        case .pop:
            let burst = exp(-age * 5.0) * sin(age * p.frequency * .pi * 2)
            dy = -p.ampY * max(burst, 0) * w
            let stretch = max(burst, -0.4) * p.squashAmp * w
            sx = 1 - stretch * 0.5
            sy = 1 + stretch
            rot = burst * p.rotAmp * w
        case .recoil:
            let decay = exp(-age * 4.5)
            dx = -p.ampX * decay * w + sin(theta) * p.ampX * 0.25 * decay * w
            dy = -p.ampY * decay * 0.5 * w
            rot = p.rotAmp * decay * w
            sx = 1 + p.squashAmp * 0.6 * decay * w
            sy = 1 - p.squashAmp * 0.5 * decay * w
        case .tremble:
            dx = sin(theta) * p.ampX * w
            dy = sin(theta * 1.61) * p.ampY * w
            rot = sin(theta * 0.73) * p.rotAmp * w
            sx = 1 - p.squashAmp * 0.45 * w
            sy = 1 - p.squashAmp * 0.35 * w
        case .pulse:
            let beat = pow(max(0, sin(age * p.frequency * .pi)), 2)
            dy = -p.ampY * beat * w
            let swell = beat * p.squashAmp * w
            sx = 1 + swell
            sy = 1 + swell
            rot = sin(age * p.frequency * .pi) * p.rotAmp * w
        case .tilt:
            let wave = sin(theta)
            dx = wave * p.ampX * w
            dy = abs(wave) * p.ampY * w
            rot = wave * p.rotAmp * w
            sx = 1 + abs(wave) * p.squashAmp * 0.4 * w
            sy = 1 - abs(wave) * p.squashAmp * 0.3 * w
        case .orbitSway:
            dx = cos(theta) * p.ampX * w
            dy = sin(theta) * p.ampY * w
            rot = sin(theta) * p.rotAmp * w
            sx = 1 + sin(theta * 2) * p.squashAmp * 0.5 * w
            sy = 1 - sin(theta * 2) * p.squashAmp * 0.5 * w
        case .swell:
            let breath = 0.5 + 0.5 * sin(theta - .pi * 0.5)
            dy = -p.ampY * breath * w
            let s = p.squashAmp * breath * w
            sx = 1 + s
            sy = 1 + s
            rot = p.rotAmp * breath * w
        case .brace:
            let hold = min(age / max(blendIn, 0.08), 1)
            dx = p.ampX * hold * w
            dy = p.ampY * hold * w
            rot = p.rotAmp * hold * w
            sx = 1 + p.squashAmp * hold * w
            sy = 1 - p.squashAmp * 0.6 * hold * w
        case .hopTilt:
            let hop = abs(sin(age * p.frequency * .pi))
            let side = sin(age * p.frequency * .pi * 0.5)
            dx = side * p.ampX * w
            dy = -hop * p.ampY * w
            rot = side * p.rotAmp * w
            let sq = (hop - 0.5) * 2 * p.squashAmp * w
            sx = 1 - sq * 0.6
            sy = 1 + sq
        }

        var overlays: [CharacterOverlayPose] = [], flex = CharacterFlex()
        let played = acting ?? 0
        if played > 0 {
            let act = ExpressionActing.of(kind)
            flex = act.body(at: age, phase: phase).scaled(played * w)
            if let emoji = cueEmoji { overlays = act.cues(emoji, at: age, fade: envelope) }
        } else if let emoji = cueEmoji {
            let pulse = 0.92 + 0.14 * sin(age * max(p.frequency, 3.0) * .pi)
            overlays = [CharacterOverlayPose(
                emoji: emoji,
                offsetX: p.overlayOffsetX,
                offsetY: p.overlayOffsetY - 0.04 * abs(sin(age * 4.0 * .pi)),
                scale: 0.42 * pulse,
                rotation: sin(age * 5.0 * .pi) * 0.14,
                opacity: min(max(w, 0), 1)
            )]
        }

        return ExpressionDelta(
            dx: dx,
            dy: dy,
            scaleXMul: ExpressionLibrary.clampScale(sx),
            scaleYMul: ExpressionLibrary.clampScale(sy),
            dRotation: rot,
            glyphOverride: glyphSwap,
            overlays: overlays,
            flex: flex
        )
    }
}
