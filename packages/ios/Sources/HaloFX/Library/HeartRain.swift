import SwiftUI

/// `heart_rain` (D158, drawn hearts D159): hearts of many sizes and shades, drawn and emoji, some glowing, falling and swaying
/// from the top, with a soft double heartbeat and a chime.
extension EffectStage {
    mutating func heartRain() {
        script.glyphs = pick(Self.heartSets)
        let kinds = UInt64(script.glyphs.count)
        for _ in 0..<count(24) {
            let size = range(20, 44) * scale
            // Crosses the screen in about two and a half seconds, whatever its height.
            let speed = height * range(0.32, 0.46)
            front(.init(kind: .glyph, color: .red, origin: CGPoint(x: width * range(0.04, 0.96), y: -size - height * range(0, 0.12)),
                        velocity: CGVector(dx: range(-12, 12) * scale, dy: speed), delay: range(0, 1.7), life: range(2.6, 3.1),
                        size: size, trail: Double(random.next() % kinds), sway: range(8, 22) * scale, swayRate: range(1.5, 3.5),
                        phase: range(0, 6.28)))
        }
        drawnHeartRain()
        // Pink glints among the hearts.
        for _ in 0..<count(24) {
            front(.init(kind: .star, color: Color(red: 1, green: 0.6, blue: 0.75), origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.05, 0.85)),
                        velocity: CGVector(dx: 0, dy: range(10, 30) * scale), delay: range(0.2, 2.6), life: range(0.6, 1.0), size: range(4, 8) * scale,
                        spin: range(-1.5, 1.5), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 0.05, intensity: 0.55, x: width / 2)
        cue(.heartbeat, at: 0.35, intensity: 0.75, x: width / 2)
        cue(.heartbeat, at: 0.55, intensity: 0.5, x: width / 2)
        cue(.chime, at: 1.4, intensity: 0.5, x: width * range(0.3, 0.7))
    }
}
