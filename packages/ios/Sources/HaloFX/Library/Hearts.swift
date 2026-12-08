import SwiftUI

/// `heart`: a big beating heart with sparks on its beats and emoji hearts rising around it.
extension EffectStage {
    // MARK: Hearts

    static let heartSets: [[String]] = [["❤️"], ["💖", "💗", "💕"], ["❤️", "🩷", "🤍"], ["💘", "💝", "❤️"]]  // l10n:exempt: emoji drawn as particles

    mutating func hearts() {
        script.glyphs = pick(Self.heartSets)
        let glyphCount = Double(script.glyphs.count)
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let beats = [0.22, 0.42, 0.98, 1.18]
        let rose = Color(red: 1, green: 0.34, blue: 0.54)
        let blush = Color(red: 1, green: 0.65, blue: 0.78)

        // Warm intimate aura blooming behind the beating heart.
        back(.init(kind: .glow, color: rose, origin: center, velocity: .zero, delay: 0.04, life: 2.3, size: 195 * scale))
        front(.init(kind: .heart, color: rose, origin: center, velocity: .zero, delay: 0, life: 1.85,
                    size: 138 * scale, twinkle: true, spin: 0.04, swayRate: 2.2, beats: beats))
        for (index, beat) in beats.enumerated() {
            let strong = index % 2 == 0
            cue(.heartbeat, at: beat, intensity: strong ? 0.92 : 0.62, x: center.x, pitch: strong ? 1.0 : 1.12)
            guard strong else { continue }
            front(.init(kind: .ring, color: blush, origin: center, velocity: .zero, delay: beat, life: 0.72, size: 205 * scale))
            let sparks = count(18)
            for spark in 0..<sparks {
                let angle = Double(spark) / Double(sparks) * 2 * .pi
                let speed = range(125, 195) * scale
                script.light.append(.init(kind: .spark, color: Color(red: 1, green: 0.52, blue: 0.68), origin: center,
                                          velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), drag: 2.4,
                                          delay: beat, life: 0.75, size: 1.7 * scale, trail: 0.08, twinkle: true))
            }
        }
        // Intimate resolution: gentle floating hearts rising on soft sinusoidal breath.
        for _ in 0..<count(28) {
            script.front.append(.init(kind: .glyph, color: .red, origin: CGPoint(x: width * range(0.06, 0.94), y: height + 30),
                                      velocity: CGVector(dx: range(-14, 14) * scale, dy: -(height * range(0.38, 0.58))), gravity: 0,
                                      drag: 0.35, delay: range(0.55, 1.65), life: range(1.6, 2.2), size: range(22, 42) * scale,
                                      trail: Double(random.next() % UInt64(glyphCount)), sway: range(10, 24) * scale,
                                      swayRate: range(1.8, 3.6), phase: range(0, 6.28)))
        }
        cue(.harp, at: 1.28, intensity: 0.42, x: center.x, pitch: 0.92)
    }
}
