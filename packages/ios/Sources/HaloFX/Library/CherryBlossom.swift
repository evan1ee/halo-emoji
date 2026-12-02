import SwiftUI

/// `cherry_blossom` (D158): pink petals carried across the screen by a breeze, tumbling and fluttering, with a few whole
/// blossoms among them; a soft wind and a chime, no buzz.
extension EffectStage {
    static let blossomColors = [Color(red: 1, green: 0.66, blue: 0.77), Color(red: 1, green: 0.8, blue: 0.86),
                                Color(red: 0.95, green: 0.52, blue: 0.68), Color(red: 1, green: 0.88, blue: 0.92)]
    static let blossomGlyphs = ["🌸"]  // l10n:exempt: emoji drawn as particles

    mutating func cherryBlossom() {
        script.glyphs = Self.blossomGlyphs
        let wind = range(50, 110) * scale * (chance(0.5) ? 1 : -1)
        for _ in 0..<count(70) {
            let origin = CGPoint(x: width * range(-0.15, 1.15) - wind * 0.8, y: height * range(-0.1, 0.45))
            front(.init(kind: .confetti, color: pick(Self.blossomColors), origin: origin,
                        velocity: CGVector(dx: wind + range(-25, 25) * scale, dy: height * range(0.2, 0.3)), delay: range(0, 1.4),
                        life: range(3.0, 3.6), size: range(7, 11) * scale, trail: 3, spin: range(-2.5, 2.5), flip: range(0.6, 1.4),
                        sway: range(14, 34) * scale, swayRate: range(1.2, 2.6), phase: range(0, 6.28)))
        }
        for _ in 0..<count(7) {
            front(.init(kind: .glyph, color: .pink, origin: CGPoint(x: width * range(0, 1) - wind * 0.8, y: -40 * scale),
                        velocity: CGVector(dx: wind, dy: height * range(0.22, 0.3)), delay: range(0.2, 1.4), life: range(3.0, 3.4),
                        size: range(24, 36) * scale, trail: 0, sway: range(10, 24) * scale, swayRate: range(1, 2), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0, intensity: 0.6, x: width / 2)
        cue(.chime, at: 0.5, intensity: 0.4, x: width * range(0.3, 0.7))
        cue(.shimmer, at: 1.8, intensity: 0.35, x: width * range(0.3, 0.7))
    }
}
