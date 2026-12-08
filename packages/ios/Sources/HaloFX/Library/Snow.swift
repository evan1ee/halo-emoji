import SwiftUI

/// `snow`: snowflakes of every size fading in all over the top of the screen and drifting down (the bigger, the faster), a few ❄️ among them; a soft wind and
/// bells, no buzz.
extension EffectStage {
    static let snowGlyphs = ["❄️"]  // l10n:exempt: emoji drawn as particles

    mutating func snow() {
        script.glyphs = Self.snowGlyphs
        // Quiet winter twilight atmospheric glow at top edge.
        back(.init(kind: .glow, color: Color(red: 0.68, green: 0.84, blue: 1),
                   origin: CGPoint(x: width / 2, y: height * 0.08), velocity: .zero, delay: 0.05, life: 4.0, size: 240 * scale))
        let gust = range(-18, 18) * scale
        // Three depth layers: distant soft bokeh dots, midground gentle flakes, foreground 6-arm crystalline snowflakes.
        for index in 0..<count(102) {
            let layer = index % 3
            let isCrystal = layer == 2 && index % 6 == 2
            let size = isCrystal ? range(5.5, 9.5) : (layer == 0 ? range(1.4, 2.6) : range(2.8, 4.6))
            let fall = height * (layer == 0 ? range(0.11, 0.16) : (layer == 1 ? range(0.16, 0.22) : range(0.21, 0.28)))
            front(.init(kind: .flake, color: Color(red: 0.94, green: 0.98, blue: 1),
                        origin: CGPoint(x: width * range(-0.08, 1.08), y: height * range(-0.12, 0.45)),
                        velocity: CGVector(dx: gust + range(-8, 8) * scale, dy: fall),
                        delay: range(0, 1.3), life: range(3.2, 3.8), size: size * scale,
                        twinkle: isCrystal, spin: isCrystal ? range(-1.1, 1.1) : 0,
                        sway: range(8, 22) * scale, swayRate: range(0.7, 2.0), phase: range(0, 6.28)))
        }
        for _ in 0..<count(5) {
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: width * range(0.08, 0.92), y: -30 * scale),
                        velocity: CGVector(dx: gust * 0.6, dy: height * range(0.17, 0.23)), delay: range(0.15, 1.2), life: range(3.2, 3.6),
                        size: range(22, 32) * scale, trail: 0, sway: range(10, 22) * scale, swayRate: range(0.8, 1.6), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0, intensity: 0.42, x: width / 2)
        cue(.windChime, at: 0.35, intensity: 0.42, x: width * range(0.3, 0.7), pitch: 1.38)
        cue(.shimmer, at: 1.75, intensity: 0.32, x: width * range(0.3, 0.7), pitch: 1.25)
    }
}
