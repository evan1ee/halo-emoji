import Foundation
import HaloFXCore

/// `cherry_blossom`: airy Japanese spring breeze — notched sakura petals swept diagonally across sunlit air on two
/// distinct spring gusts, gossamer breeze wisps (zero soap-bubble bokeh), Hirajoshi pentatonic wind chimes, and
/// whisper-soft tactile breath.
extension EffectStage {
    package static let blossomColors = [EffectColor(red: 0.96, green: 0.40, blue: 0.60), EffectColor(red: 0.98, green: 0.56, blue: 0.72),
                                EffectColor(red: 0.88, green: 0.28, blue: 0.50), EffectColor(red: 0.99, green: 0.68, blue: 0.80)]
    package static let blossomGlyphs = ["🌸"]  // l10n:exempt: emoji drawn as particles

    package mutating func cherryBlossom() {
        script.acousticSpace = .outdoor
        let dir = chance(0.5) ? 1.0 : -1.0
        let wind = range(78, 132) * scale * dir
        vignette(at: 0.15, color: EffectColor(red: 1, green: 0.74, blue: 0.84), strength: 0.14, life: 3.4)
        back(.init(kind: .glow, color: EffectColor(red: 1, green: 0.84, blue: 0.90),
                   origin: CGPoint(x: dir > 0 ? width * 0.18 : width * 0.82, y: height * 0.14),
                   velocity: .zero, delay: 0.05, life: 3.6, size: 210 * scale))
        // Two gossamer spring breeze streamlines guiding the diagonal sakura gust.
        for g in 0..<2 {
            var pts: [CGPoint] = []
            let yBase = height * (0.26 + Double(g) * 0.28)
            for step in 0...18 {
                let u = Double(step) / 18.0
                let x = dir > 0 ? width * (-0.08 + 1.16 * u) : width * (1.08 - 1.16 * u)
                let y = yBase + height * 0.18 * u + sin(u * .pi * 2.2 + Double(g)) * 24 * scale
                pts.append(CGPoint(x: x, y: y))
            }
            stroke(points: pts, color: EffectColor(red: 0.92, green: 0.56, blue: 0.72).opacity(0.58),
                   delay: 0.18 + Double(g) * 1.05, life: 1.45, width: 1.7 * scale, segment: 0.34, twinkle: false, additive: false)
        }
        // Act 1 gentle drift + Act 2 sweeping sakura gust across 3 parallax layers of notched sakura petals (trail: 11).
        for index in 0..<count(96) {
            let layer = index % 3
            let gust2 = index >= count(48)
            let size = (layer == 0 ? range(5.2, 7.6) : (layer == 1 ? range(8.2, 11.4) : range(11.8, 15.2))) * scale
            let fall = height * (layer == 0 ? range(0.11, 0.17) : (layer == 1 ? range(0.16, 0.23) : range(0.21, 0.29)))
            let origin = CGPoint(x: width * range(-0.18, 1.18) - wind * (gust2 ? 1.1 : 0.78), y: height * range(-0.14, 0.36))
            let petal = EffectScript.Particle(kind: .confetti, color: pick(Self.blossomColors), origin: origin,
                                              velocity: EffectVector(dx: wind * (gust2 ? 1.28 : 0.92) + range(-18, 18) * scale, dy: fall),
                                              delay: gust2 ? range(1.05, 1.85) : range(0, 1.05),
                                              life: range(2.5, 3.1), size: size, trail: 11, spin: range(-3.2, 3.2), flip: range(0.8, 1.9),
                                              sway: range(8, 20) * scale, swayRate: range(1.3, 2.7), phase: range(0, 6.28),
                                              motion: .wave(amplitude: range(14, 30) * scale, frequency: range(1.8, 3.4)))
            // Two in three petals flutter and glide like falling plates; the rest tumble on the wind.
            front(petal.fallingPlate(flutter: index % 3 != 0, plate: .petal))
        }
        cue(.breeze, at: 0, intensity: 0.48, x: width * (dir > 0 ? 0.3 : 0.7), pitch: 1.08)
        cue(.flutter, at: 1.15, intensity: 0.36, x: width / 2, pitch: 1.16)
        motif([(0.22, 1.335, 0.36), (0.64, 1.587, 0.40), (1.18, 2.0, 0.42), (1.76, 2.670, 0.44)], kind: .windChime)
        haptic(.swell, at: 1.15, intensity: 0.10, sharpness: 0.14, duration: 0.48)
    }
}
