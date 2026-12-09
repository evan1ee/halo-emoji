import Foundation
import HaloFXCore

/// `snow`: hushed winter stillness — cool twilight atmospheric veil so white snow reads crisply on both light and dark
/// chat themes, three organic parallax depth tiers of soft feathered snow tufts and 3 rotating ice-crystal silhouettes
/// (zero soap-bubble bokeh), gentle wind-shear drift, airy winter chimes, and a barely-there silky breath haptic.
extension EffectStage {
    package static let snowGlyphs = ["❄️"]  // l10n:exempt: emoji drawn as particles

    package mutating func snow() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.16
        script.backdropColor = EffectColor(red: 0.10, green: 0.16, blue: 0.28)
        let frostBlue = EffectColor(red: 0.62, green: 0.80, blue: 0.98)
        vignette(at: 0.08, color: frostBlue, strength: 0.18, life: 3.7)
        back(.init(kind: .glow, color: frostBlue,
                   origin: CGPoint(x: width / 2, y: height * 0.06), velocity: .zero, delay: 0.04, life: 3.6, size: 220 * scale))
        let gust = range(-26, 26) * scale
        // Three true snowfall depth tiers: distant soft snow dust, midground 2-lobe tufts, foreground 3-variant ice crystals.
        for index in 0..<count(118) {
            let layer = index % 3
            let isCrystal = layer == 2
            let size = isCrystal ? range(6.8, 11.8) : (layer == 0 ? range(1.8, 3.0) : range(3.6, 5.4))
            let fall = height * (layer == 0 ? range(0.12, 0.17) : (layer == 1 ? range(0.17, 0.24) : range(0.22, 0.31)))
            let earlyEntry = index < count(28)
            let spawnY = earlyEntry ? height * range(-0.02, 0.42) : height * range(-0.14, 0.04)
            let delay = earlyEntry ? range(0, 0.22) : range(0.08, 1.35)
            // Far flakes are fainter (aerial perspective); the near crystal layer stays crisp.
            let tint = isCrystal ? EffectColor(red: 0.76, green: 0.88, blue: 0.99)
                : EffectColor(red: 0.80, green: 0.90, blue: 0.99).opacity(layer == 0 ? 0.62 : 1)
            var flake = EffectScript.Particle(kind: .flake, color: tint,
                                              origin: CGPoint(x: width * range(-0.1, 1.1), y: spawnY),
                                              velocity: EffectVector(dx: gust * (0.65 + 0.35 * Double(layer)) + range(-10, 10) * scale, dy: fall),
                                              delay: delay, life: range(2.4, 2.85), size: size * scale,
                                              trail: Double(index % 3), twinkle: isCrystal,
                                              spin: isCrystal ? range(-0.95, 0.95) : 0,
                                              sway: range(9, 24) * scale, swayRate: range(0.55, 1.65), phase: range(0, 6.28))
            // One shared gust front sweeps the whole field (near layers ride it harder: parallax), replacing most of the
            // per-flake sway, and crystal plates tumble in 3D. Derived from values already drawn: the stream is unchanged.
            flake.motion = .gust(strength: Self.gustSign(gust) * 46 * (0.45 + 0.4 * Double(layer)) * scale, rate: 1.25, lag: 0.006 / scale)
            flake.sway *= 0.45
            if isCrystal { flake.flip = 0.25 + 0.05 * Double(index % 7) }
            front(flake)
        }
        // Sparse cold diamond glints catching twilight light.
        for _ in 0..<count(10) {
            front(.init(kind: .star, color: EffectColor(red: 0.66, green: 0.82, blue: 0.98),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.12, 0.82)),
                        velocity: EffectVector(dx: gust * 0.25, dy: range(12, 24) * scale), delay: range(0.35, 2.6),
                        life: range(0.5, 0.85), size: range(3.2, 6.0) * scale, spin: range(-1.0, 1.0), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0, intensity: 0.36, x: width / 2, pitch: 1.12)
        cue(.crystalChoir, at: 0.55, intensity: 0.26, x: width / 2, pitch: 1.32)
        motif([(0.24, 1.498, 0.28), (0.88, 2.0, 0.32), (1.58, 1.782, 0.30), (2.34, 1.335, 0.28)], kind: .windChime)
        // Snow is weightless and hushed: one barely perceptible silky breath rather than mechanical taps.
        haptic(.swell, at: 0.45, intensity: 0.08, sharpness: 0.06, duration: 0.65)
        // Near-lens flakes: a few large defocused blurs crossing fast in front of everything give the scene depth.
        // Drawn last from the seeded stream so every earlier particle, cue and haptic is unchanged.
        for _ in 0..<count(8) {
            front(.init(kind: .flake, color: EffectColor(red: 0.9, green: 0.95, blue: 1),
                        origin: CGPoint(x: width * range(0, 1), y: height * range(-0.3, 0.35)),
                        velocity: EffectVector(dx: gust * 1.4, dy: height * range(0.36, 0.48)),
                        delay: range(0, 1.7), life: range(1.8, 2.4), size: range(15, 24) * scale, phase: range(0, 6.28),
                        motion: .gust(strength: Self.gustSign(gust) * 80 * scale, rate: 1.25, lag: 0.006 / scale),
                        material: .defocus))
        }
    }

    /// Direction of the snow's wind (`Math.sign(gust || 1)` on the web): a still day still drifts one way.
    package static func gustSign(_ gust: Double) -> Double { gust < 0 ? -1 : 1 }
}
