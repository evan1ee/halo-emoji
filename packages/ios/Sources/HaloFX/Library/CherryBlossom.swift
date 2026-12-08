import SwiftUI

/// `cherry_blossom`: pink petals carried across the screen by a breeze, tumbling and fluttering, with a few whole
/// blossoms among them; a soft wind and a chime, no buzz.
extension EffectStage {
    static let blossomColors = [Color(red: 1, green: 0.66, blue: 0.77), Color(red: 1, green: 0.8, blue: 0.86),
                                Color(red: 0.95, green: 0.52, blue: 0.68), Color(red: 1, green: 0.88, blue: 0.92)]
    static let blossomGlyphs = ["🌸"]  // l10n:exempt: emoji drawn as particles

    mutating func cherryBlossom() {
        script.glyphs = Self.blossomGlyphs
        let wind = range(55, 115) * scale * (chance(0.5) ? 1 : -1)
        // Soft sunlit spring blush glow in the upper sky.
        back(.init(kind: .glow, color: Color(red: 1, green: 0.82, blue: 0.88),
                   origin: CGPoint(x: wind > 0 ? width * 0.22 : width * 0.78, y: height * 0.16),
                   velocity: .zero, delay: 0.05, life: 3.8, size: 210 * scale))
        // Three depth layers of petals drifting on organic wave air currents.
        for index in 0..<count(78) {
            let layer = index % 3
            let size = (layer == 0 ? range(5, 7) : (layer == 1 ? range(7.5, 10) : range(10.5, 13.5))) * scale
            let fall = height * (layer == 0 ? range(0.14, 0.20) : (layer == 1 ? range(0.20, 0.28) : range(0.26, 0.34)))
            let origin = CGPoint(x: width * range(-0.15, 1.15) - wind * 0.85, y: height * range(-0.12, 0.42))
            front(.init(kind: .confetti, color: pick(Self.blossomColors), origin: origin,
                        velocity: CGVector(dx: wind + range(-22, 22) * scale, dy: fall), delay: range(0, 1.45),
                        life: range(3.0, 3.6), size: size, trail: 3, spin: range(-2.6, 2.6), flip: range(0.6, 1.5),
                        sway: range(10, 22) * scale, swayRate: range(1.2, 2.4), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 26) * scale, frequency: range(1.6, 3.2))))
        }
        for _ in 0..<count(7) {
            front(.init(kind: .glyph, color: .pink, origin: CGPoint(x: width * range(0, 1) - wind * 0.8, y: -40 * scale),
                        velocity: CGVector(dx: wind, dy: height * range(0.22, 0.3)), delay: range(0.2, 1.4), life: range(3.0, 3.4),
                        size: range(24, 36) * scale, trail: 0, sway: range(10, 24) * scale, swayRate: range(1, 2), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0, intensity: 0.58, x: width / 2)
        cue(.windChime, at: 0.45, intensity: 0.52, x: width * range(0.3, 0.7), pitch: 1.05)
        cue(.harp, at: 1.75, intensity: 0.34, x: width * range(0.3, 0.7), pitch: 1.18)
    }
}
