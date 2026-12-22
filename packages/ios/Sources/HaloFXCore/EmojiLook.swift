#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// How a native emoji character is drawn beyond its transform (ADR-0030, registry revision 19): shear, a luminance-keeping
/// colour tint, a silhouette aura, defocus, and two warps (a sideways wave and a downward melt). Every field is a plain
/// number or colour, interpolated between keys, so a pose stays a pure function of time. Platform-independent (ADR-0015).
package struct CharacterLook: Sendable, Equatable {
    /// Shear: `x += skewX · y`, `y += skewY · x` in the glyph's own box (−1.5…1.5).
    package var skewX: Double = 0
    package var skewY: Double = 0
    /// Recolour toward `tint`, keeping the glyph's own light and shade (0 none … 1 full).
    package var tint = EffectColor(red: 1, green: 1, blue: 1)
    package var tintAmount: Double = 0
    /// A soft aura that hugs the silhouette, in `glowColor` (0 none … 1 strong).
    package var glow: Double = 0
    package var glowColor = EffectColor(red: 1, green: 0.9, blue: 0.6)
    /// Defocus, as a fraction of the glyph (0 sharp … 1 very soft).
    package var blur: Double = 0
    /// Sideways ripple through the glyph's rows (0 … 1).
    package var wave: Double = 0
    /// Downward drip and sag from the middle down (0 … 1).
    package var melt: Double = 0

    package static let plain = CharacterLook()

    package init() {}

    package var isPlain: Bool { self == .plain || (abs(skewX) + abs(skewY) + tintAmount + glow + blur + wave + melt) < 1e-4 }

    /// Margin the drawn quad needs around the glyph's box for the aura, blur and warps, as a fraction of its side.
    package var margin: Double { min(0.9, glow * 0.35 + blur * 0.3 + wave * 0.12 + melt * 0.45) }

    package static func mix(_ a: Self, _ b: Self, _ u: Double) -> Self {
        func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * u }
        func c(_ x: EffectColor, _ y: EffectColor) -> EffectColor {
            EffectColor(red: m(x.red, y.red), green: m(x.green, y.green), blue: m(x.blue, y.blue), opacity: m(x.opacity, y.opacity))
        }
        var out = Self()
        out.skewX = m(a.skewX, b.skewX)
        out.skewY = m(a.skewY, b.skewY)
        // A colour that fades in keeps its hue: blend the hue only where both sides tint.
        out.tint = a.tintAmount < 1e-4 ? b.tint : b.tintAmount < 1e-4 ? a.tint : c(a.tint, b.tint)
        out.tintAmount = m(a.tintAmount, b.tintAmount)
        out.glow = m(a.glow, b.glow)
        out.glowColor = a.glow < 1e-4 ? b.glowColor : b.glow < 1e-4 ? a.glowColor : c(a.glowColor, b.glowColor)
        out.blur = m(a.blur, b.blur)
        out.wave = m(a.wave, b.wave)
        out.melt = m(a.melt, b.melt)
        return out
    }
}

/// A look at a time, reached from the previous key with `ease`.
package struct CharacterLookKey: Sendable, Equatable {
    package var time: Double
    package var look: CharacterLook
    package var ease: CharacterEase

    package init(time: Double, look: CharacterLook, ease: CharacterEase = .easeInOut) {
        (self.time, self.look, self.ease) = (time, look, ease)
    }
}

/// A jelly impulse: from `time` the glyph squashes and stretches about its volume, decaying (`amount` 0…1).
package struct CharacterWobble: Sendable, Equatable {
    package var time: Double
    package var amount: Double

    package init(time: Double, amount: Double) { (self.time, self.amount) = (time, amount) }

    /// The squash factor at `t` (0 before the impulse): x scales by `1 + k`, y by `1 − k`.
    package func squash(at t: Double) -> Double {
        let dt = t - time
        guard dt >= 0, dt < 1.6 else { return 0 }
        return 0.28 * amount * exp(-dt * 4.2) * sin(dt * 2 * .pi * 5.5)
    }
}

/// A glyph change that dissolves from `from` to `to` over [`start`, `end`] instead of cutting.
package struct CharacterGlyphBlend: Sendable, Equatable {
    package var start: Double
    package var end: Double
    package var from: String
    package var to: String

    package init(start: Double, end: Double, from: String, to: String) { (self.start, self.end, self.from, self.to) = (start, end, from, to) }
}

/// Afterimages: `count` copies of the character at earlier times, `spacing` seconds apart, fading.
package struct CharacterGhost: Sendable, Equatable {
    package var count: Int
    package var spacing: Double
    package var opacity: Double
    package var tint: EffectColor?

    package init(count: Int, spacing: Double, opacity: Double, tint: EffectColor? = nil) {
        self.count = max(1, min(count, 8))
        self.spacing = max(0.01, min(spacing, 0.25))
        self.opacity = max(0, min(opacity, 1))
        self.tint = tint
    }
}

/// A soft contact shadow on the ground (`ground` in stage height fractions; nil: just under the glyph), shrinking and
/// fading as the character rises above it.
package struct CharacterShadow: Sendable, Equatable {
    package var ground: Double?
    package var opacity: Double

    package init(ground: Double?, opacity: Double) { (self.ground, self.opacity) = (ground, max(0, min(opacity, 1))) }

    /// Where and how strongly the shadow falls for a glyph whose bottom is at `feet` (stage fractions): centre y, width
    /// factor and alpha.
    package func placement(feet: Double) -> (y: Double, width: Double, alpha: Double) {
        guard let ground else { return (feet + 0.004, 1, opacity) }
        let height = max(0, ground - feet)
        let k = max(0, 1 - height / 0.35)
        return (ground, 0.45 + 0.55 * k, opacity * k)
    }
}

extension CharacterTrack {
    /// The look at `time`, from the look keys.
    package func look(at time: Double) -> CharacterLook {
        guard let first = looks.first else { return .plain }
        if time <= first.time { return first.look }
        for i in 1..<looks.count where time < looks[i].time {
            let a = looks[i - 1], b = looks[i]
            return CharacterLook.mix(a.look, b.look, b.ease.evaluate((time - a.time) / max(b.time - a.time, 1e-9)))
        }
        return looks[looks.count - 1].look
    }
}

/// Parses `#RRGGBB` / `#RRGGBBAA`.
package func effectColor(hex: String) -> EffectColor? {
    var text = hex.trimmingCharacters(in: .whitespaces)
    guard text.hasPrefix("#") else { return nil }
    text.removeFirst()
    guard text.count == 6 || text.count == 8, let value = UInt64(text, radix: 16) else { return nil }
    let v = text.count == 6 ? (value << 8) | 0xFF : value
    return EffectColor(red: Double((v >> 24) & 0xFF) / 255, green: Double((v >> 16) & 0xFF) / 255,
                       blue: Double((v >> 8) & 0xFF) / 255, opacity: Double(v & 0xFF) / 255)
}
