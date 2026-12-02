import SwiftUI

/// `heart` (D157): a big beating heart with sparks on its beats and emoji hearts rising around it.
extension EffectStage {
    // MARK: Hearts

    static let heartSets: [[String]] = [["❤️"], ["💖", "💗", "💕"], ["❤️", "🩷", "🤍"], ["💘", "💝", "❤️"]]  // l10n:exempt: emoji drawn as particles

    mutating func hearts() {
        script.glyphs = pick(Self.heartSets)
        let glyphCount = Double(script.glyphs.count)
        let beats = [0.22, 0.42, 0.95, 1.15]
        script.front.append(.init(kind: .glyph, color: .red, origin: CGPoint(x: width / 2, y: height * 0.42), velocity: .zero,
                                  delay: 0, life: 1.6, size: 120 * scale, trail: 0, beats: beats))
        for (index, beat) in beats.enumerated() {
            cue(.heartbeat, at: beat, intensity: index % 2 == 0 ? 0.9 : 0.6, x: width / 2)
            guard index % 2 == 0 else { continue }
            let sparks = count(18)
            for spark in 0..<sparks {
                let angle = Double(spark) / Double(sparks) * 2 * .pi
                let speed = range(130, 190) * scale
                script.light.append(.init(kind: .spark, color: Color(red: 1, green: 0.45, blue: 0.6),
                                          origin: CGPoint(x: width / 2, y: height * 0.42),
                                          velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), drag: 2.4,
                                          delay: beat, life: 0.7, size: 1.6 * scale, trail: 0.08, twinkle: true))
            }
        }
        for _ in 0..<count(30) {
            script.front.append(.init(kind: .glyph, color: .red, origin: CGPoint(x: width * range(0.06, 0.94), y: height + 30),
                                      velocity: CGVector(dx: range(-15, 15) * scale, dy: -(height * range(0.42, 0.62))), gravity: 0,
                                      drag: 0.35, delay: range(0.5, 1.6), life: range(1.5, 2.1), size: range(22, 44) * scale,
                                      trail: Double(random.next() % UInt64(glyphCount)), sway: range(10, 26) * scale,
                                      swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 1.0, intensity: 0.45, x: width / 2)
    }
}
