import SwiftUI

/// `snow`: hushed winter beauty — silver-frost vignette, soft winter bokeh, three parallax layers of flakes culminating
/// in detailed rotating 6-arm ice crystals, a crisp winter celesta motif, and ultra-delicate crystalline micro-taps.
extension EffectStage {
    static let snowGlyphs = ["❄️"]  // l10n:exempt: emoji drawn as particles

    mutating func snow() {
        script.acousticSpace = .cathedral
        let frostBlue = Color(red: 0.72, green: 0.88, blue: 1)
        vignette(at: 0.15, color: frostBlue, strength: 0.22, life: 3.9)
        back(.init(kind: .glow, color: frostBlue,
                   origin: CGPoint(x: width / 2, y: height * 0.08), velocity: .zero, delay: 0.05, life: 4.1, size: 250 * scale))
        let gust = range(-20, 20) * scale
        // Dreamy winter lens bokeh drifting slowly across the sky.
        for _ in 0..<count(14) {
            back(.init(kind: .bokeh, color: Color(red: 0.86, green: 0.94, blue: 1),
                       origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.05, 0.85)),
                       velocity: CGVector(dx: gust * 0.3, dy: range(14, 28) * scale),
                       delay: range(0, 0.9), life: range(2.8, 3.6), size: range(18, 36) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        // Three parallax depth layers: distant snow dust, midground flakes, foreground detailed 6-arm ice crystals.
        for index in 0..<count(112) {
            let layer = index % 3
            let isCrystal = layer == 2 && index % 4 == 2
            let size = isCrystal ? range(6.5, 11.5) : (layer == 0 ? range(1.5, 2.7) : range(3.0, 4.8))
            let fall = height * (layer == 0 ? range(0.11, 0.16) : (layer == 1 ? range(0.16, 0.22) : range(0.21, 0.29)))
            front(.init(kind: .flake, color: Color(red: 0.94, green: 0.98, blue: 1),
                        origin: CGPoint(x: width * range(-0.08, 1.08), y: height * range(-0.12, 0.45)),
                        velocity: CGVector(dx: gust + range(-8, 8) * scale, dy: fall),
                        delay: range(0, 1.35), life: range(3.1, 3.8), size: size * scale,
                        twinkle: isCrystal, spin: isCrystal ? range(-1.1, 1.1) : 0,
                        sway: range(8, 22) * scale, swayRate: range(0.7, 2.0), phase: range(0, 6.28)))
        }
        // Subtle diamond frost glints catching the light.
        for _ in 0..<count(16) {
            light(.init(kind: .star, color: .white, origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.1, 0.82)),
                        velocity: CGVector(dx: gust * 0.2, dy: range(10, 22) * scale), delay: range(0.3, 2.8),
                        life: range(0.55, 0.95), size: range(3.5, 7) * scale, spin: range(-1.2, 1.2), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0, intensity: 0.38, x: width / 2, pitch: 1.18)
        // Crisp winter celesta motif (A5-E6-F#6-D6-A5).
        motif([(0.22, 2.0, 0.36), (0.64, 2.996, 0.40), (1.06, 3.364, 0.38), (1.52, 2.670, 0.36), (2.04, 2.0, 0.42)])
        cue(.crystalChoir, at: 1.35, intensity: 0.3, x: width / 2, pitch: 1.35)
        haptic(.tap, at: 0.22, intensity: 0.15, sharpness: 0.94, duration: 0.03)
        haptic(.tap, at: 1.06, intensity: 0.16, sharpness: 0.95, duration: 0.03)
        haptic(.tap, at: 2.04, intensity: 0.14, sharpness: 0.92, duration: 0.03)
    }
}
