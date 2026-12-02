import SwiftUI

/// `snow` (D158): snowflakes of every size fading in all over the top of the screen and drifting down (the bigger, the faster), a few ❄️ among them; a soft wind and
/// bells, no buzz.
extension EffectStage {
    static let snowGlyphs = ["❄️"]  // l10n:exempt: emoji drawn as particles

    mutating func snow() {
        script.glyphs = Self.snowGlyphs
        for _ in 0..<count(95) {
            let size = range(1.6, 4.6)
            front(.init(kind: .flake, color: Color(red: 0.96, green: 0.98, blue: 1), origin: CGPoint(x: width * range(-0.05, 1.05), y: height * range(-0.1, 0.5)),
                        velocity: CGVector(dx: range(-10, 10) * scale, dy: height * range(0.15, 0.24) * (0.7 + size / 4.6 * 0.5)),
                        delay: range(0, 1.2), life: range(3.2, 3.8), size: size * scale, sway: range(6, 20) * scale,
                        swayRate: range(0.8, 2.2), phase: range(0, 6.28)))
        }
        for _ in 0..<count(6) {
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: width * range(0.08, 0.92), y: -30 * scale),
                        velocity: CGVector(dx: 0, dy: height * range(0.18, 0.24)), delay: range(0.1, 1.2), life: range(3.2, 3.6),
                        size: range(22, 34) * scale, trail: 0, sway: range(10, 22) * scale, swayRate: range(0.8, 1.6), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0, intensity: 0.45, x: width / 2)
        cue(.chime, at: 0.3, intensity: 0.45, x: width * range(0.3, 0.7))
        cue(.shimmer, at: 1.6, intensity: 0.35, x: width * range(0.3, 0.7))
    }
}
