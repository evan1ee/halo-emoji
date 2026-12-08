import SwiftUI

/// `cherry_blossom`: purely drawn Japanese spring poetry — sunlit morning blush, creamy petal bokeh, two wind gusts
/// carrying 3 depth layers of tumbling silk petals, a Hirajoshi pentatonic motif, and whisper-soft tactile flutters.
extension EffectStage {
    static let blossomColors = [Color(red: 1, green: 0.66, blue: 0.78), Color(red: 1, green: 0.82, blue: 0.88),
                                Color(red: 0.95, green: 0.5, blue: 0.68), Color(red: 1, green: 0.92, blue: 0.95)]
    static let blossomGlyphs = ["🌸"]  // l10n:exempt: emoji drawn as particles

    mutating func cherryBlossom() {
        script.acousticSpace = .outdoor
        let dir = chance(0.5) ? 1.0 : -1.0
        let wind = range(60, 118) * scale * dir
        vignette(at: 0.15, color: Color(red: 1, green: 0.76, blue: 0.85), strength: 0.18, life: 3.6)
        back(.init(kind: .glow, color: Color(red: 1, green: 0.84, blue: 0.9),
                   origin: CGPoint(x: dir > 0 ? width * 0.2 : width * 0.8, y: height * 0.15),
                   velocity: .zero, delay: 0.05, life: 3.9, size: 230 * scale))
        // Soft sunlit sakura bokeh drifting behind the petals.
        for _ in 0..<count(14) {
            back(.init(kind: .bokeh, color: pick(Self.blossomColors),
                       origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.1, 0.85)),
                       velocity: CGVector(dx: wind * 0.25, dy: range(10, 24) * scale),
                       delay: range(0, 0.9), life: range(2.5, 3.4), size: range(16, 36) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        // Act 1 gentle drift + Act 2 fuller spring gust across 3 parallax petal layers.
        for index in 0..<count(92) {
            let layer = index % 3
            let gust2 = index >= count(50)
            let size = (layer == 0 ? range(5, 7.5) : (layer == 1 ? range(8, 11) : range(11.5, 15.5))) * scale
            let fall = height * (layer == 0 ? range(0.13, 0.19) : (layer == 1 ? range(0.19, 0.27) : range(0.25, 0.34)))
            let origin = CGPoint(x: width * range(-0.15, 1.15) - wind * (gust2 ? 1.05 : 0.75), y: height * range(-0.14, 0.42))
            front(.init(kind: .confetti, color: pick(Self.blossomColors), origin: origin,
                        velocity: CGVector(dx: wind * (gust2 ? 1.25 : 0.88) + range(-20, 20) * scale, dy: fall),
                        delay: gust2 ? range(1.15, 2.0) : range(0, 1.15),
                        life: range(2.8, 3.5), size: size, trail: 3, spin: range(-2.8, 2.8), flip: range(0.6, 1.6),
                        sway: range(10, 24) * scale, swayRate: range(1.2, 2.5), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 28) * scale, frequency: range(1.6, 3.2))))
        }
        // Delicate Hirajoshi Japanese pentatonic motif (D5-E5-F5-A5-Bb5-D6).
        cue(.breeze, at: 0, intensity: 0.52, x: width * (dir > 0 ? 0.3 : 0.7), pitch: 1.06)
        cue(.flutter, at: 1.25, intensity: 0.38, x: width / 2, pitch: 1.15)
        motif([(0.24, 1.335, 0.42), (0.52, 1.498, 0.46), (0.80, 1.587, 0.48),
               (1.14, 2.0, 0.52), (1.48, 2.119, 0.48), (1.88, 2.670, 0.56)])
        cue(.windChime, at: 1.4, intensity: 0.38, x: width * (dir > 0 ? 0.7 : 0.3), pitch: 1.12)
        haptic(.flutter, at: 0.25, intensity: 0.16, sharpness: 0.45, duration: 0.28)
        haptic(.flutter, at: 1.35, intensity: 0.22, sharpness: 0.52, duration: 0.34)
    }
}
