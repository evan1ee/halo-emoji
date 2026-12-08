import SwiftUI

/// `heart_rain`: hearts of many sizes and shades, drawn and emoji, some glowing, falling and swaying
/// from the top, with a soft double heartbeat and a chime.
extension EffectStage {
    mutating func heartRain() {
        script.glyphs = pick(Self.heartSets)
        let kinds = UInt64(script.glyphs.count)
        let mist = Color(red: 1, green: 0.48, blue: 0.68)
        // Soft rose atmospheric veil glows across upper screen.
        for xFrac in [0.22, 0.5, 0.78] {
            back(.init(kind: .glow, color: mist, origin: CGPoint(x: width * xFrac, y: height * 0.16),
                       velocity: CGVector(dx: 0, dy: 14 * scale), delay: range(0, 0.4), life: 3.1, size: 145 * scale))
        }
        // Three depth layers of cascading hearts drifting on a gentle diagonal breeze.
        for index in 0..<count(26) {
            let layer = index % 3
            let size = (layer == 0 ? range(16, 24) : (layer == 1 ? range(26, 36) : range(38, 48))) * scale
            let speed = height * (layer == 0 ? range(0.24, 0.32) : (layer == 1 ? range(0.32, 0.42) : range(0.40, 0.50)))
            front(.init(kind: .glyph, color: .red, origin: CGPoint(x: width * range(0.04, 0.96), y: -size - height * range(0, 0.14)),
                        velocity: CGVector(dx: range(8, 26) * scale, dy: speed), delay: range(0, 1.7), life: range(2.6, 3.2),
                        size: size, trail: Double(random.next() % kinds), sway: range(10, 26) * scale, swayRate: range(1.4, 3.2),
                        phase: range(0, 6.28)))
        }
        drawnHeartRain()
        // Rose-gold star glints shimmering through the rain.
        for _ in 0..<count(24) {
            front(.init(kind: .star, color: Color(red: 1, green: 0.65, blue: 0.8),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.05, 0.85)),
                        velocity: CGVector(dx: 8 * scale, dy: range(12, 32) * scale), delay: range(0.2, 2.6),
                        life: range(0.6, 1.0), size: range(4, 8.5) * scale, spin: range(-1.8, 1.8), phase: range(0, 6.28)))
        }
        cue(.harp, at: 0.08, intensity: 0.52, x: width * 0.35, pitch: 1.15)
        cue(.heartbeat, at: 0.48, intensity: 0.65, x: width / 2, pitch: 1.05)
        cue(.windChime, at: 1.25, intensity: 0.48, x: width * 0.65, pitch: 1.1)
    }
}
