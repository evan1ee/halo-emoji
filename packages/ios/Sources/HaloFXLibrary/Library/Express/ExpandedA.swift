import Foundation
import HaloFXCore

/// Expanded Express choreographies — Celebrate, Love & Romance, and Fun (13 handcrafted masterpieces).
extension EffectStage {
    // MARK: - Celebrate (4)

    /// `birthday_cake`: room dims for flickering candle glow + birthday chime motif -> breath blows candles out into
    /// swirling smoke as the lights snap bright in a joyous burst of confetti, stars, and applause.
    package mutating func birthdayCake() {
        script.acousticSpace = .intimate
        script.glyphs = ["🎂"]  // l10n:exempt: emoji drawn as particles
        let blowOut = 1.72
        script.backdrop = 0.42
        script.backdropColor = EffectColor(red: 0.08, green: 0.04, blue: 0.14)
        script.backdropHoldEnd = blowOut + 0.12
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let warm = [EffectColor(red: 1, green: 0.85, blue: 0.35), EffectColor(red: 1, green: 0.52, blue: 0.28),
                    EffectColor(red: 1, green: 0.45, blue: 0.68), EffectColor(red: 0.42, green: 0.86, blue: 1)]

        back(.init(kind: .glow, color: warm[0], origin: CGPoint(x: center.x, y: center.y - 26 * scale),
                   velocity: .zero, delay: 0.08, life: blowOut + 0.2, size: 170 * scale))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y + 88 * scale),
                    velocity: .zero, delay: 0, life: 3.3, size: 112 * scale, trail: 0, beats: [0.35, blowOut],
                    motion: .spring(target: center, stiffness: 7.0, damping: 3.8)))

        // Three glowing additive candle flames flickering softly atop the cake candles until blowOut.
        for offset in [-15.0, 0.0, 15.0] {
            light(.init(kind: .flame, color: warm[1],
                        origin: CGPoint(x: center.x + offset * scale, y: center.y - 46 * scale),
                        velocity: .zero, delay: 0.16, life: blowOut - 0.16, size: 13 * scale, phase: offset))
        }
        for _ in 0..<count(34) {
            let x = center.x + range(-36, 36) * scale
            let y = center.y - range(40, 64) * scale
            light(.init(kind: .spark, color: pick([warm[0], warm[1], .white]), origin: CGPoint(x: x, y: y),
                        velocity: EffectVector(dx: range(-18, 18) * scale, dy: -range(30, 85) * scale),
                        drag: 1.4, delay: range(0.2, blowOut - 0.15), life: range(0.4, 0.85),
                        size: range(1.6, 3.0) * scale, twinkle: true))
        }

        // Act 2: Blow-out puff of smoke, bright wish flash, celebratory confetti & stars (no neon ring).
        script.flashes.append(.init(time: blowOut, color: warm[0], strength: 0.28, life: 0.32))
        light(.init(kind: .flash, color: warm[0], origin: center, velocity: .zero, delay: blowOut, life: 0.38, size: 165 * scale))
        for _ in 0..<count(20) {
            back(.init(kind: .smoke, color: EffectColor.white.opacity(0.68),
                       origin: CGPoint(x: center.x + range(-30, 30) * scale, y: center.y - 44 * scale),
                       velocity: EffectVector(dx: range(-45, 45) * scale, dy: -range(45, 105) * scale),
                       drag: 1.5, delay: blowOut + range(0, 0.2), life: range(0.9, 1.4), size: range(22, 44) * scale))
        }
        for _ in 0..<count(78) {
            let angle = range(0, .pi * 2), speed = range(115, 350) * scale
            confetti(at: center, velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 90 * scale),
                     time: blowOut + range(0, 0.16), palette: warm, gravity: height * 0.45, drag: 1.7)
        }
        for _ in 0..<count(22) {
            light(.init(kind: .star, color: pick(warm), origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.15, 0.7)),
                        velocity: .zero, delay: blowOut + range(0, 1.0), life: range(0.6, 1.0),
                        size: range(5, 9.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        // Warm birthday-bell opening phrase (G4-G4-A4-G4-C5-B4) -> breath -> wish burst!
        motif([(0.16, 0.891, 0.46), (0.34, 0.891, 0.48), (0.54, 1.0, 0.54),
               (0.80, 0.891, 0.52), (1.06, 1.189, 0.60), (1.32, 1.122, 0.56)], kind: .bell, x: center.x)
        cue(.breeze, at: blowOut - 0.22, intensity: 0.58, x: center.x, pitch: 1.15)
        haptic(.swell, at: blowOut - 0.22, intensity: 0.34, sharpness: 0.35, duration: 0.22)
        cue(.pop, at: blowOut, intensity: 0.92, x: center.x, pitch: 1.12)
        haptic(.thud, at: blowOut, intensity: 0.82, sharpness: 0.75, duration: 0.14)
        cue(.applause, at: blowOut + 0.12, intensity: 0.68, x: center.x, pitch: 1.05)
        haptic(.flutter, at: blowOut + 0.22, intensity: 0.32, sharpness: 0.82, duration: 0.34)
    }

    /// `sky_lanterns`: purely drawn glowing golden Kongming paper sky lanterns rising in three parallax depth layers
    /// through amber twilight bokeh and embers, set to a soulful pentatonic motif and gentle rising pulse haptics.
    package mutating func skyLanterns() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.66
        script.backdropColor = EffectColor(red: 0.04, green: 0.04, blue: 0.12)
        let amber = [EffectColor(red: 1, green: 0.72, blue: 0.24), EffectColor(red: 1, green: 0.52, blue: 0.16),
                     EffectColor(red: 1, green: 0.88, blue: 0.5)]
        vignette(at: 0.15, color: amber[1], strength: 0.2, life: 3.9)

        // Purely drawn glowing paper Kongming sky lanterns (.orb trail: 5) across 3 parallax layers (no bokeh bubbles).
        for index in 0..<max(9, count(20)) {
            let layer = index % 3
            let x = width * range(0.08, 0.92)
            let startY = height + range(20, 140) * scale
            let speed = height * (layer == 0 ? range(0.17, 0.23) : (layer == 1 ? range(0.23, 0.29) : range(0.29, 0.36)))
            let delay = range(0, 1.35)
            let life = range(2.9, 3.6)
            let radius = (layer == 0 ? range(13, 18) : (layer == 1 ? range(20, 26) : range(28, 36))) * scale
            let phase = range(0, 6.28)
            let drift = EffectScript.Particle.Motion.wave(amplitude: range(12, 26) * scale, frequency: range(0.9, 1.7))
            let color = pick(amber)
            back(.init(kind: .glow, color: color, origin: CGPoint(x: x, y: startY),
                       velocity: EffectVector(dx: range(-6, 6) * scale, dy: -speed), delay: delay, life: life,
                       size: radius * 2.8, phase: phase, motion: drift))
            front(.init(kind: .orb, color: color, origin: CGPoint(x: x, y: startY),
                        velocity: EffectVector(dx: range(-6, 6) * scale, dy: -speed), delay: delay, life: life,
                        size: radius, trail: 5, phase: phase, motion: drift))
            if index.isMultiple(of: 2) {
                light(.init(kind: .spark, color: amber[2], origin: CGPoint(x: x, y: startY + radius),
                            velocity: EffectVector(dx: range(-14, 14) * scale, dy: -speed * 0.85), delay: delay + 0.1,
                            life: life * 0.85, size: range(1.2, 2.2) * scale, twinkle: true))
            }
        }
        for _ in 0..<count(55) {
            light(.init(kind: .spark, color: pick(amber), origin: CGPoint(x: width * unit(), y: height * range(0.1, 1.0)),
                        velocity: EffectVector(dx: range(-8, 8) * scale, dy: -range(20, 60) * scale),
                        delay: range(0, 1.8), life: range(1.6, 2.6), size: range(1.0, 2.2) * scale, twinkle: true))
        }

        cue(.breeze, at: 0.05, intensity: 0.34, x: width / 2, pitch: 0.88)
        cue(.padSwell, at: 0.18, intensity: 0.42, x: width / 2, pitch: 0.82)
        // Soulful floating wish pentatonic harp motif (C5-D5-G5-A5-C6-G5).
        motif([(0.24, 1.189, 0.44), (0.64, 1.335, 0.46), (1.06, 1.782, 0.50),
               (1.52, 2.0, 0.52), (2.0, 2.378, 0.54), (2.52, 1.782, 0.46)], kind: .harp)
        haptic(.swell, at: 0.45, intensity: 0.14, sharpness: 0.10, duration: 0.65)
    }

    /// `red_envelopes`: a hero lucky red packet springs to center and bursts open in a radiant golden shockwave,
    /// unleashing cascading coins, festive envelopes, Chinese pentatonic gong + chimes, and lucky-coin haptics.
    package mutating func redEnvelopes() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🧧", "🪙"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.32
        script.backdropColor = EffectColor(red: 0.16, green: 0.02, blue: 0.02)
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let burstAt = 0.52
        let festive = [EffectColor(red: 0.94, green: 0.14, blue: 0.14), EffectColor(red: 1, green: 0.82, blue: 0.22),
                       EffectColor(red: 1, green: 0.46, blue: 0.14), EffectColor(red: 1, green: 0.94, blue: 0.58)]
        vignette(at: 0.08, color: festive[0], strength: 0.28, life: 3.1)

        // Hero lucky packet springs in and pops open at burstAt!
        back(.init(kind: .glow, color: festive[1], origin: center, velocity: .zero, delay: burstAt - 0.1, life: 2.3, size: 195 * scale))
        front(.init(kind: .glyph, color: .red, origin: CGPoint(x: center.x, y: height * 0.78), velocity: .zero,
                    delay: 0, life: 1.75, size: 112 * scale, trail: 0, beats: [burstAt],
                    motion: .spring(target: center, stiffness: 7.5, damping: 3.8)))
        light(.init(kind: .flash, color: festive[3], origin: center, velocity: .zero, delay: burstAt, life: 0.36, size: 165 * scale))
        shake(at: burstAt, amplitude: 5.5, life: 0.25, frequency: 30)

        for _ in 0..<max(8, count(16)) {
            let isPacket = chance(0.7)
            front(.init(kind: .glyph, color: .red, origin: CGPoint(x: width * range(0.06, 0.94), y: -range(20, 120) * scale),
                        velocity: EffectVector(dx: range(-30, 30) * scale, dy: height * range(0.28, 0.46)),
                        gravity: height * 0.12, delay: burstAt + range(0, 1.3), life: range(2.1, 2.8),
                        size: range(isPacket ? 40 : 28, isPacket ? 60 : 40) * scale, trail: isPacket ? 0 : 1,
                        spin: range(-2.2, 2.2), sway: range(12, 28) * scale, swayRate: range(2.0, 4.0), phase: range(0, 6.28)))
        }
        // Fountain of metallic gold coins (trail 6) and red packets (trail 7) bursting from the hero envelope!
        for index in 0..<count(88) {
            let isCoin = index % 2 == 0
            let angle = -.pi / 2 + range(-1.35, 1.35)
            let speed = range(150, 420) * scale
            front(.init(kind: .confetti, color: isCoin ? festive[1] : festive[0],
                        origin: index < count(48) ? center : CGPoint(x: width * range(0.08, 0.92), y: -20 * scale),
                        velocity: index < count(48)
                            ? EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
                            : EffectVector(dx: range(-55, 55) * scale, dy: range(45, 165) * scale),
                        gravity: height * 0.38, drag: 1.4, delay: burstAt + range(0, 1.05), life: range(2.0, 2.7),
                        size: range(6, 10) * scale, trail: isCoin ? 6 : 7, spin: range(-5, 5), flip: range(1.2, 3.2),
                        sway: range(8, 18) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(38) {
            light(.init(kind: .spark, color: festive[1], origin: CGPoint(x: width * unit(), y: height * range(0.05, 0.85)),
                        velocity: EffectVector(dx: range(-25, 25) * scale, dy: range(20, 80) * scale),
                        delay: range(0.2, 2.2), life: range(0.8, 1.4), size: range(1.5, 3.0) * scale, twinkle: true))
        }

        cue(.gong, at: 0.06, intensity: 0.7, x: center.x, pitch: 1.12)
        cue(.cannon, at: burstAt, intensity: 0.84, x: center.x, pitch: 1.06)
        haptic(.thud, at: burstAt, intensity: 0.88, sharpness: 0.65, duration: 0.16)
        // Festive Chinese pentatonic bell flourish (C5-D5-E5-G5-A5-C6).
        motif([(burstAt + 0.14, 1.189, 0.56), (burstAt + 0.26, 1.335, 0.58), (burstAt + 0.38, 1.498, 0.62),
               (burstAt + 0.50, 1.782, 0.66), (burstAt + 0.64, 2.378, 0.72)], kind: .bell, x: center.x)
        haptic(.flutter, at: burstAt + 0.32, intensity: 0.36, sharpness: 0.9, duration: 0.42)
    }

    /// `disco_ball`: room lights dim as a handcrafted rotating faceted mirror ball drops on a cord, sweeping neon
    /// beams, dancing floor dots, a real 4-on-the-floor disco groove beat, and pulsing club-kick haptics.
    package mutating func discoBall() {
        script.acousticSpace = .studio
        script.backdrop = 0.68
        script.backdropColor = EffectColor(red: 0.04, green: 0.02, blue: 0.12)
        script.backdropDelay = 0.06
        let center = CGPoint(x: width / 2, y: height * 0.26)
        let disco = [EffectColor(red: 1, green: 0.25, blue: 0.72), EffectColor(red: 0.22, green: 0.88, blue: 1),
                     EffectColor(red: 1, green: 0.86, blue: 0.22), EffectColor(red: 0.64, green: 0.36, blue: 1), .white]

        back(.init(kind: .ray, color: disco[0], origin: center, velocity: .zero, delay: 0.15, life: 3.5,
                   size: max(width, height) * 0.95, trail: 12, spin: 0.95, phase: range(0, 6.28)))
        for idx in 0..<4 {
            light(.init(kind: .beam, color: disco[idx], origin: center,
                        velocity: EffectVector(dx: cos(Double(idx) * 1.5), dy: sin(Double(idx) * 1.5)),
                        delay: 0.18, life: 3.4, size: max(width, height) * 0.95, trail: 0.14,
                        spin: idx % 2 == 0 ? 1.15 : -0.95, phase: Double(idx) * 1.2))
        }
        // Handcrafted rotating faceted mirror ball (.orb trail: 4) dropping smoothly on its cord!
        front(.init(kind: .orb, color: disco[1], origin: CGPoint(x: center.x, y: -56 * scale),
                    velocity: .zero, delay: 0, life: 3.65, size: 46 * scale, trail: 4, spin: 2.2,
                    beats: [0.24, 0.73, 1.22, 1.71, 2.20],
                    motion: .spring(target: center, stiffness: 6.2, damping: 3.2)))

        for _ in 0..<count(92) {
            let x = width * unit(), y = height * range(0.08, 0.95)
            light(.init(kind: .spark, color: pick(disco), origin: CGPoint(x: x, y: y),
                        velocity: EffectVector(dx: range(-65, 65) * scale, dy: range(-18, 18) * scale),
                        delay: range(0.15, 2.3), life: range(0.8, 1.5), size: range(2.2, 4.8) * scale, twinkle: true))
        }
        for _ in 0..<count(30) {
            light(.init(kind: .shard, color: pick(disco), origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.9)),
                        velocity: .zero, delay: range(0.25, 2.7), life: range(0.5, 0.9),
                        size: range(4, 9) * scale, twinkle: true, spin: range(-3, 3), phase: range(0, 6.28)))
        }

        // Authentic 4-on-the-floor disco groove + synced club kick haptics!
        cue(.discoBeat, at: 0.24, intensity: 0.88, x: center.x, pitch: 1.0)
        cue(.discoBeat, at: 2.20, intensity: 0.72, x: center.x, pitch: 1.0)
        cue(.sparklePing, at: 0.73, intensity: 0.55, x: width * 0.28, pitch: 1.18)
        cue(.sparklePing, at: 1.71, intensity: 0.55, x: width * 0.72, pitch: 1.38)
        let beatDur = 60.0 / 122.0
        for step in 0..<6 {
            haptic(.tap, at: 0.24 + Double(step) * beatDur, intensity: step % 2 == 0 ? 0.62 : 0.44, sharpness: 0.45, duration: 0.05)
        }
    }

    // MARK: - Love & Romance (3)

    /// `flying_kisses`: lipstick kisses swoop across on graceful Bezier curves, emitting synchronized ruby hearts
    /// and rose sparks directly from each kiss's path with playful pitched kiss-pop audio and cheek-kiss haptics.
    package mutating func flyingKisses() {
        script.acousticSpace = .intimate
        script.glyphs = ["💋"]  // l10n:exempt: emoji drawn as particles
        let rose = [EffectColor(red: 1, green: 0.22, blue: 0.45), EffectColor(red: 1, green: 0.48, blue: 0.68),
                    EffectColor(red: 1, green: 0.74, blue: 0.84)]
        vignette(at: 0.1, color: rose[0], strength: 0.2, life: 3.1)

        let kisses = max(6, count(12))
        for idx in 0..<kisses {
            let fromLeft = idx % 2 == 0
            let startX = fromLeft ? -35 * scale : width + 35 * scale
            let endX = fromLeft ? width + 45 * scale : -45 * scale
            let y0 = height * range(0.22, 0.78)
            let c1 = CGPoint(x: width * range(0.25, 0.45), y: y0 - range(40, 115) * scale)
            let c2 = CGPoint(x: width * range(0.55, 0.75), y: y0 + range(-55, 55) * scale)
            let delay = Double(idx) * 0.14 + range(0, 0.08)
            let life = range(1.9, 2.5)
            let kiss = EffectScript.Particle(kind: .glyph, color: .pink, origin: CGPoint(x: startX, y: y0),
                                             velocity: .zero, delay: delay, life: life,
                                             size: range(40, 64) * scale, trail: 0, spin: range(-0.35, 0.35),
                                             phase: range(0, 6.28),
                                             motion: .bezier(control1: c1, control2: c2, target: CGPoint(x: endX, y: y0 - range(30, 85) * scale)))
            front(kiss)
            // Synchronized drawn hearts & sparkles emitted along the kiss's true Bezier path!
            for sample in [0.22, 0.48, 0.72] {
                let pt = kiss.position(at: life * sample)
                front(.init(kind: .heart, color: pick(rose), origin: pt,
                            velocity: EffectVector(dx: range(-18, 18) * scale, dy: -range(30, 72) * scale),
                            delay: delay + life * sample, life: range(0.9, 1.4), size: range(11, 20) * scale,
                            twinkle: true, spin: range(-0.3, 0.3), sway: range(6, 14) * scale, swayRate: range(2, 3.8), phase: range(0, 6.28)))
                light(.init(kind: .spark, color: pick(rose), origin: pt,
                            velocity: EffectVector(dx: range(-30, 30) * scale, dy: -range(15, 50) * scale),
                            delay: delay + life * sample, life: range(0.65, 1.1), size: range(1.6, 2.8) * scale, twinkle: true))
            }
        }

        // Playful playful kiss-pops ("muah!") across stereo field + flirty rose motif.
        cue(.kissPop, at: 0.16, intensity: 0.85, x: width * 0.28, pitch: 0.96)
        cue(.kissPop, at: 0.62, intensity: 0.82, x: width * 0.72, pitch: 1.14)
        cue(.kissPop, at: 1.18, intensity: 0.78, x: width * 0.48, pitch: 1.28)
        haptic(.tap, at: 0.16, intensity: 0.42, sharpness: 0.82, duration: 0.04)
        haptic(.tap, at: 0.62, intensity: 0.46, sharpness: 0.86, duration: 0.04)
        haptic(.tap, at: 1.18, intensity: 0.4, sharpness: 0.88, duration: 0.04)
        motif([(0.34, 1.498, 0.42), (0.58, 1.782, 0.46), (0.92, 2.0, 0.48), (1.36, 2.378, 0.52)], kind: .harp)
    }

    /// `love_letter`: a sealed envelope swoops in with papery flutter, unseals in a warm golden-rose ribbon swirl,
    /// and blooms into hearts, silk petals, a romantic motif, and an intimate unseal haptic pulse.
    package mutating func loveLetter() {
        script.acousticSpace = .intimate
        script.glyphs = ["💌"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let burstTime = 0.65
        let rose = [EffectColor(red: 1, green: 0.24, blue: 0.44), EffectColor(red: 1, green: 0.52, blue: 0.68),
                    EffectColor(red: 1, green: 0.82, blue: 0.88), EffectColor(red: 1, green: 0.88, blue: 0.55)]
        vignette(at: burstTime - 0.1, color: rose[0], strength: 0.24, life: 2.7)

        // Glowing golden calligraphy ribbon tracing the letter's glide into center.
        var glidePts: [CGPoint] = []
        for step in 0...12 {
            let u = Double(step) / 12.0
            glidePts.append(CGPoint(x: -40 * scale + (center.x + 40 * scale) * u,
                                    y: center.y + 95 * scale * (1 - u) - sin(u * .pi) * 32 * scale))
        }
        stroke(points: glidePts, color: rose[3], delay: 0.02, life: 1.25, width: 3.2 * scale, segment: 0.45, twinkle: true, additive: true)

        back(.init(kind: .glow, color: rose[0], origin: center, velocity: .zero, delay: burstTime - 0.1, life: 2.7, size: 195 * scale))
        front(.init(kind: .glyph, color: .pink, origin: CGPoint(x: -55 * scale, y: center.y + 95 * scale),
                    velocity: .zero, delay: 0, life: 3.15, size: 108 * scale, trail: 0, beats: [burstTime],
                    motion: .spring(target: center, stiffness: 6.8, damping: 3.8)))
        light(.init(kind: .flash, color: rose[3], origin: center, velocity: .zero, delay: burstTime, life: 0.36, size: 135 * scale))

        for _ in 0..<count(38) {
            let angle = range(0, .pi * 2), speed = range(90, 290) * scale
            front(.init(kind: .heart, color: pick(rose), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 60 * scale),
                        drag: 1.5, delay: burstTime + range(0, 0.22), life: range(1.6, 2.4), size: range(12, 24) * scale,
                        twinkle: true, spin: range(-0.35, 0.35), sway: range(6, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(58) {
            let angle = range(0, .pi * 2), speed = range(70, 240) * scale
            front(.init(kind: .confetti, color: pick(rose), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 30 * scale),
                        gravity: height * 0.22, drag: 1.8, delay: burstTime + range(0, 0.25), life: range(1.8, 2.6),
                        size: range(7.5, 12.0) * scale, trail: 14, spin: range(-4, 4), flip: range(1, 2.5),
                        sway: range(8, 18) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(30) {
            light(.init(kind: .spark, color: rose[3], origin: center,
                        velocity: EffectVector(dx: range(-180, 180) * scale, dy: range(-180, 180) * scale),
                        drag: 2.2, delay: burstTime + range(0, 0.2), life: range(0.9, 1.5), size: range(1.4, 2.8) * scale, twinkle: true))
        }

        cue(.flutter, at: 0.06, intensity: 0.56, x: width * 0.25, pitch: 1.15)
        cue(.pop, at: burstTime, intensity: 0.58, x: center.x, pitch: 1.24)
        haptic(.tap, at: burstTime, intensity: 0.58, sharpness: 0.78, duration: 0.05)
        haptic(.pulse, at: burstTime + 0.16, intensity: 0.34, sharpness: 0.18, duration: 0.42)
        // Warm love-letter confession harp motif (G4-B4-D5-F#5-G5).
        motif([(burstTime + 0.06, 0.891, 0.48), (burstTime + 0.24, 1.122, 0.52), (burstTime + 0.44, 1.335, 0.56),
               (burstTime + 0.66, 1.682, 0.54), (burstTime + 0.92, 1.782, 0.60)], kind: .harp, x: center.x)
    }

    /// `ring_sparkle`: luxury diamond showcase — velvet night, prismatic hexagonal crystal facets, three dazzling
    /// diamond-glint camera snaps synchronized with razor-sharp micro-taps and glass-harmonica crystal choir.
    package mutating func ringSparkle() {
        script.acousticSpace = .cathedral
        script.glyphs = ["💍"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = EffectColor(red: 0.04, green: 0.04, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let diamond = [EffectColor.white, EffectColor(red: 0.76, green: 0.92, blue: 1), EffectColor(red: 1, green: 0.88, blue: 0.52),
                       EffectColor(red: 0.95, green: 0.72, blue: 1)]

        back(.init(kind: .ray, color: diamond[2], origin: center, velocity: .zero, delay: 0.18, life: 3.3,
                   size: 280 * scale, trail: 12, spin: 0.24, phase: range(0, 6.28)))
        back(.init(kind: .glow, color: diamond[1], origin: center, velocity: .zero, delay: 0.12, life: 3.3, size: 170 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.08, life: 3.4,
                    size: 112 * scale, trail: 0, beats: [0.55, 1.45, 2.35]))

        for (idx, beat) in [0.55, 1.45, 2.35].enumerated() {
            light(.init(kind: .flash, color: .white, origin: CGPoint(x: center.x, y: center.y - 26 * scale),
                        velocity: .zero, delay: beat, life: 0.36, size: 115 * scale))
            light(.init(kind: .star, color: .white, origin: CGPoint(x: center.x + Double(idx - 1) * 14 * scale, y: center.y - 34 * scale),
                        velocity: .zero, delay: beat, life: 0.65, size: 34 * scale, spin: 0.8, phase: Double(idx)))
            cue(.sparklePing, at: beat, intensity: 0.72, x: center.x, pitch: 1.25 + Double(idx) * 0.18)
            haptic(.tap, at: beat, intensity: 0.42, sharpness: 0.98, duration: 0.03)
        }
        // Faceted prismatic diamond shards orbiting cleanly (no sci-fi hex honeycomb).
        for idx in 0..<count(16) {
            let a = Double(idx) / 16.0 * 2 * .pi
            light(.init(kind: .shard, color: pick(diamond), origin: center, velocity: .zero,
                        delay: 0.25 + Double(idx) * 0.08, life: range(1.4, 2.2), size: range(6, 12) * scale,
                        twinkle: true, spin: range(-1.6, 1.6), phase: a,
                        motion: .orbital(center: center, startRadius: range(68, 145) * scale, radialVelocity: 6 * scale, angularVelocity: 0.7)))
        }
        for index in 0..<count(38) {
            let angle = range(0, .pi * 2), reach = range(36, 170) * scale
            light(.init(kind: index % 2 == 0 ? .shard : .star, color: pick(diamond),
                        origin: CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach),
                        velocity: .zero, delay: range(0.25, 2.7), life: range(0.6, 1.05),
                        size: range(4.5, 10) * scale, twinkle: true, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        for _ in 0..<count(48) {
            let angle = range(0, .pi * 2), speed = range(25, 95) * scale
            light(.init(kind: .spark, color: pick(diamond), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.2, delay: range(0.2, 2.2), life: range(1.1, 1.8), size: range(1.2, 2.4) * scale, twinkle: true))
        }

        cue(.cameraSnap, at: 0.54, intensity: 0.45, x: center.x, pitch: 1.3)
        cue(.crystalChoir, at: 0.6, intensity: 0.56, x: center.x, pitch: 1.32)
        cue(.crystalChoir, at: 1.5, intensity: 0.48, x: center.x, pitch: 1.58)
    }

    // MARK: - Fun (6)

    /// `ghost_boo`: genuine peek-a-boo comedy — eerie quiet mist & drifting whispers build suspense -> giant cheeky
    /// ghost leaps straight out at center with a flash, shake, jump-scare honk-boing, and cheeky giggle tail!
    package mutating func ghostBoo() {
        script.acousticSpace = .cathedral
        script.glyphs = ["👻"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.52
        script.backdropColor = EffectColor(red: 0.05, green: 0.03, blue: 0.14)
        let mist = [EffectColor(red: 0.72, green: 0.62, blue: 1), EffectColor(red: 0.58, green: 0.92, blue: 0.96), .white]
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let booAt = 0.88

        // Act 1: Eerie suspense mist + creepy rising haptic swell.
        vignette(at: 0.05, color: mist[0], strength: 0.3, life: 2.9)
        for _ in 0..<count(28) {
            back(.init(kind: .smoke, color: pick(mist), origin: CGPoint(x: width * unit(), y: height * range(0.2, 0.9)),
                       velocity: EffectVector(dx: range(-30, 30) * scale, dy: -range(15, 45) * scale),
                       delay: range(0, 1.4), life: range(1.8, 2.8), size: range(42, 86) * scale))
        }
        cue(.vortex, at: 0.08, intensity: 0.46, x: width * 0.4, pitch: 1.38)
        haptic(.swell, at: 0.15, intensity: 0.34, sharpness: 0.25, duration: 0.68)

        // Act 2: BOO!! Giant mischievous ghost pops straight out at center!
        script.flashes.append(.init(time: booAt, color: mist[1], strength: 0.38, life: 0.24))
        shake(at: booAt, amplitude: 9.5, life: 0.32, frequency: 34)
        haptic(.thud, at: booAt, intensity: 0.92, sharpness: 0.78, duration: 0.16)
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y + 110 * scale),
                    velocity: .zero, delay: booAt - 0.04, life: 1.9, size: 138 * scale, trail: 0, beats: [0.06, 0.58],
                    motion: .spring(target: center, stiffness: 9.5, damping: 4.0)))
        cue(.honk, at: booAt, intensity: 0.78, x: center.x, pitch: 0.82)
        cue(.boing, at: booAt + 0.08, intensity: 0.68, x: center.x, pitch: 0.95)

        // Act 3: Playful mini-ghosts swoop away giggling.
        for _ in 0..<max(5, count(10)) {
            let fromLeft = chance(0.5)
            let startX = fromLeft ? -48 * scale : width + 48 * scale
            let endX = fromLeft ? width + 55 * scale : -55 * scale
            let y0 = height * range(0.18, 0.78)
            let c1 = CGPoint(x: width * range(0.2, 0.45), y: y0 + range(-95, 95) * scale)
            let c2 = CGPoint(x: width * range(0.55, 0.8), y: y0 + range(-95, 95) * scale)
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: startX, y: y0),
                        velocity: .zero, delay: booAt + range(0.15, 1.0), life: range(1.5, 2.2),
                        size: range(42, 70) * scale, trail: 0, phase: range(0, 6.28),
                        motion: .bezier(control1: c1, control2: c2, target: CGPoint(x: endX, y: y0 + range(-50, 50) * scale))))
        }
        for _ in 0..<count(40) {
            light(.init(kind: .spark, color: pick(mist), origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.9)),
                        velocity: EffectVector(dx: range(-40, 40) * scale, dy: -range(20, 60) * scale),
                        delay: range(0.1, 2.2), life: range(0.7, 1.3), size: range(1.4, 2.8) * scale, twinkle: true))
        }
        cue(.laughChime, at: booAt + 0.48, intensity: 0.56, x: width * 0.62, pitch: 1.22)
    }

    /// `popcorn_pop`: cinema kernel popper — puffy buttered cream-and-gold drawn popcorn kernels (`confetti` trail 12)
    /// erupting from a single hero bottom popcorn tub with lively bounce physics (zero flying striped buckets!),
    /// accelerating staccato pops, warm buttery aroma glow, and crisp pop-tick haptics.
    package mutating func popcornPop() {
        script.acousticSpace = .studio
        script.glyphs = ["🍿"]  // l10n:exempt: emoji drawn as particles
        let cream = [
            EffectColor(red: 0.99, green: 0.93, blue: 0.72),
            EffectColor(red: 0.99, green: 0.88, blue: 0.56),
            EffectColor(red: 0.96, green: 0.80, blue: 0.38),
        ]
        let butterGold = EffectColor(red: 1, green: 0.80, blue: 0.28)
        back(.init(kind: .glow, color: butterGold, origin: CGPoint(x: width / 2, y: height * 0.92),
                   velocity: .zero, delay: 0.05, life: 2.8, size: 220 * scale))
        // One playful hero popcorn tub wobbling at bottom-center as kernels erupt out of it.
        front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: width / 2, y: height * 0.90),
                    velocity: .zero, delay: 0.02, life: 2.55, size: 78 * scale, trail: 0,
                    spin: 0.14, sway: 4 * scale, swayRate: 6.5, phase: 0,
                    beats: [0.22, 0.58, 0.92, 1.32]))
        // 56 custom-drawn puffy buttered popcorn kernels erupting with energetic bounce physics!
        for _ in 0..<max(24, count(56)) {
            let x = width * range(0.32, 0.68)
            let popTime = range(0.05, 1.72)
            front(.init(kind: .confetti, color: pick(cream), origin: CGPoint(x: x, y: height * 0.85),
                        velocity: EffectVector(dx: range(-145, 145) * scale, dy: -height * range(0.66, 1.08)),
                        gravity: height * 1.24, delay: popTime, life: range(1.55, 2.25),
                        size: range(11, 18.5) * scale, trail: 12,
                        spin: range(-6, 6), flip: range(0.3, 0.8), phase: range(0, 6.28),
                        motion: .bounce(floorY: height * 0.91, restitution: range(0.46, 0.64))))
        }
        // Fine golden butter salt & crumb flecks.
        for _ in 0..<count(38) {
            let x = width * range(0.28, 0.72)
            front(.init(kind: .confetti, color: pick([butterGold, cream[0]]), origin: CGPoint(x: x, y: height * 0.88),
                        velocity: EffectVector(dx: range(-130, 130) * scale, dy: -height * range(0.50, 0.92)),
                        gravity: height * 1.05, drag: 0.72, delay: range(0.08, 1.78), life: range(1.2, 1.85),
                        size: range(3.5, 6.2) * scale, trail: 1, spin: range(-5, 5), flip: range(1, 2.5), phase: range(0, 6.28)))
        }
        // Accelerating pitch-climbing popcorn cadence with crisp staccato pop taps!
        let popTimes = [0.10, 0.34, 0.56, 0.74, 0.90, 1.04, 1.16, 1.30, 1.46, 1.64]
        for (step, t) in popTimes.enumerated() {
            let px = width * range(0.25, 0.75)
            cue(.pop, at: t, intensity: range(0.62, 0.92), x: px, pitch: 0.80 + Double(step) * 0.072)
            haptic(.tap, at: t, intensity: 0.34 + Double(step) * 0.035, sharpness: 0.9, duration: 0.03)
            light(.init(kind: .flash, color: butterGold, origin: CGPoint(x: px, y: height * 0.84),
                        velocity: .zero, delay: t, life: 0.14, size: 34 * scale))
        }
        cue(.laughChime, at: 1.78, intensity: 0.52, x: width / 2, pitch: 1.18)
    }

    /// `make_it_rain`: bottom-center cash-flick fan launch with rapid papery flutter snaps, soaring banknotes,
    /// fluttering green-and-gold bills, punchy swagger bass drop, and crisp bill-flick flutter haptics.
    package mutating func makeItRain() {
        script.acousticSpace = .studio
        script.glyphs = ["💸", "💵"]  // l10n:exempt: emoji drawn as particles
        let cash = [EffectColor(red: 0.16, green: 0.76, blue: 0.36), EffectColor(red: 0.44, green: 0.9, blue: 0.52),
                    EffectColor(red: 1, green: 0.84, blue: 0.28)]
        let flickOrigin = CGPoint(x: width / 2, y: height * 0.94)
        vignette(at: 0.1, color: cash[0], strength: 0.2, life: 2.9)

        // Rapid fan-out cash flick from bottom center + fluttering rain of bills!
        for idx in 0..<max(10, count(22)) {
            let isWinged = idx % 2 == 0
            let angle = -.pi / 2 + range(-0.58, 0.58)
            let speed = height * range(0.75, 1.15)
            front(.init(kind: .glyph, color: .green, origin: flickOrigin,
                        velocity: EffectVector(dx: cos(angle) * speed * 0.55, dy: sin(angle) * speed),
                        gravity: height * 0.48, drag: 1.2, delay: Double(idx) * 0.055, life: range(2.2, 2.9),
                        size: range(38, 58) * scale, trail: isWinged ? 0 : 1,
                        spin: range(-2.6, 2.6), sway: range(14, 32) * scale, swayRate: range(2.0, 3.6), phase: range(0, 6.28)))
        }
        for _ in 0..<count(82) {
            let angle = -.pi / 2 + range(-0.72, 0.72)
            let speed = height * range(0.65, 1.05)
            front(.init(kind: .confetti, color: pick(cash), origin: flickOrigin,
                        velocity: EffectVector(dx: cos(angle) * speed * 0.65, dy: sin(angle) * speed),
                        gravity: height * 0.34, drag: 1.65, delay: range(0, 1.25), life: range(2.2, 3.0),
                        size: range(6.5, 10.5) * scale, trail: 7, spin: range(-4, 4), flip: range(1.4, 3.4),
                        sway: range(14, 28) * scale, swayRate: range(2.2, 4.0), phase: range(0, 6.28)))
        }
        for _ in 0..<count(20) {
            light(.init(kind: .star, color: cash[2], origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.9)),
                        velocity: .zero, delay: range(0.2, 2.5), life: range(0.5, 0.9),
                        size: range(4, 8.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        for _ in 0..<count(16) {
            front(.init(kind: .confetti, color: cash[2], origin: CGPoint(x: width * unit(), y: height * range(0.12, 0.85)),
                        velocity: EffectVector(dx: range(-18, 18) * scale, dy: -range(15, 45) * scale),
                        delay: range(0.2, 2.2), life: range(0.65, 1.15), size: range(6, 9.5) * scale,
                        trail: 13, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        cue(.flutter, at: 0.04, intensity: 0.82, x: width * 0.45, pitch: 1.1)
        cue(.bassDrop, at: 0.14, intensity: 0.72, x: width / 2, pitch: 0.94)
        cue(.flutter, at: 0.62, intensity: 0.74, x: width * 0.58, pitch: 1.25)
        cue(.clink, at: 1.35, intensity: 0.52, x: width / 2, pitch: 1.35)
        haptic(.flutter, at: 0.04, intensity: 0.48, sharpness: 0.78, duration: 0.42)
        haptic(.thud, at: 0.14, intensity: 0.72, sharpness: 0.35, duration: 0.16)
        haptic(.flutter, at: 0.62, intensity: 0.42, sharpness: 0.82, duration: 0.38)
        // Advanced materials: gold/silver sheets flash like foil as they flip; coloured sheets shade like paper.
        script.assignSheetMaterials()
    }

    /// `silly_honk`: comedic circus timing — deadpan pause -> double pitch-stepped clown honk -> wild rainbow
    /// streamers, bouncy goofy faces, bubbly giggle cascade, and playful slapstick haptics.
    package mutating func sillyHonk() {
        script.acousticSpace = .studio
        script.glyphs = ["🤡", "🤪"]  // l10n:exempt: emoji drawn as particles
        let circus = [EffectColor(red: 1, green: 0.24, blue: 0.34), EffectColor(red: 1, green: 0.80, blue: 0.12),
                      EffectColor(red: 0.16, green: 0.76, blue: 1), EffectColor(red: 0.62, green: 0.36, blue: 1),
                      EffectColor(red: 0.22, green: 0.84, blue: 0.48)]
        let center = CGPoint(x: width / 2, y: height * 0.44)

        // Three curling circus party-streamer arcs radiating playfully (distinct from comic boom/slap bursts).
        for idx in 0..<3 {
            let baseAngle = -2.3 + Double(idx) * 2.1
            var pts: [CGPoint] = []
            for step in 0...14 {
                let u = Double(step) / 14.0
                let ang = baseAngle + u * 1.4
                let r = (24 + u * 155) * scale
                pts.append(CGPoint(x: center.x + cos(ang) * r + sin(u * 12) * 8 * scale,
                                   y: center.y + sin(ang) * r + cos(u * 12) * 8 * scale))
            }
            stroke(points: pts, color: circus[idx], delay: 0.16 + Double(idx) * 0.08, life: 1.45,
                   width: 4.5 * scale, segment: 0.45, twinkle: false, additive: false)
        }
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y + 85 * scale), velocity: .zero,
                    delay: 0.12, life: 2.4, size: 102 * scale, trail: 0, spin: 0.35, beats: [0.22, 0.78, 1.32],
                    motion: .spring(target: center, stiffness: 9.0, damping: 3.6)))
        for _ in 0..<max(4, count(8)) {
            let angle = range(0, .pi * 2), speed = range(120, 260) * scale
            front(.init(kind: .glyph, color: .white, origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 90 * scale),
                        gravity: height * 0.7, delay: 0.25 + range(0, 0.6), life: range(1.6, 2.2),
                        size: range(34, 52) * scale, trail: 1, spin: range(-5, 5),
                        motion: .bounce(floorY: height * 0.88, restitution: 0.68)))
        }
        for _ in 0..<count(95) {
            let angle = range(0, .pi * 2), speed = range(110, 380) * scale
            confetti(at: center, velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 60 * scale),
                     time: 0.2 + range(0, 0.35), palette: circus, gravity: height * 0.5, drag: 1.6)
        }

        cue(.honk, at: 0.16, intensity: 0.86, x: center.x, pitch: 0.88)
        haptic(.tap, at: 0.16, intensity: 0.68, sharpness: 0.5, duration: 0.06)
        cue(.cannon, at: 0.32, intensity: 0.74, x: center.x, pitch: 1.15)
        cue(.honk, at: 0.78, intensity: 0.82, x: width * 0.35, pitch: 1.26)
        haptic(.tap, at: 0.78, intensity: 0.72, sharpness: 0.65, duration: 0.06)
        cue(.boing, at: 1.28, intensity: 0.7, x: width * 0.65, pitch: 1.12)
        cue(.laughChime, at: 1.48, intensity: 0.6, x: center.x, pitch: 1.15)
    }

    /// `freeze`: crisp windowpane flash-freeze — organic branching dendritic frost crystal ferns creeping inward from
    /// all four corners (zero sci-fi hex honeycomb!), icy perimeter vignette, sharp faceted ice shards + 3-variant snow
    /// crystals, brittle ice crackle audio, and razor-sharp frost-snap haptics.
    package mutating func freeze() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.44
        script.backdropColor = EffectColor(red: 0.03, green: 0.12, blue: 0.26)
        let ice = [EffectColor.white, EffectColor(red: 0.74, green: 0.93, blue: 1), EffectColor(red: 0.42, green: 0.82, blue: 1)]

        script.flashes.append(.init(time: 0.08, color: ice[1], strength: 0.36, life: 0.24))
        vignette(at: 0.06, color: ice[2], strength: 0.46, life: 3.1)
        shake(at: 0.08, amplitude: 5.0, life: 0.22, frequency: 40)

        // Branching dendritic frost crystal ferns growing inward from all 4 corners + side edges.
        let corners: [(CGPoint, Double)] = [
            (CGPoint(x: 0, y: 0), 0.72),
            (CGPoint(x: width, y: 0), .pi - 0.72),
            (CGPoint(x: 0, y: height), -0.72),
            (CGPoint(x: width, y: height), -.pi + 0.72),
            (CGPoint(x: 0, y: height * 0.38), 0.18),
            (CGPoint(x: width, y: height * 0.38), .pi - 0.18),
            (CGPoint(x: 0, y: height * 0.68), -0.18),
            (CGPoint(x: width, y: height * 0.68), -.pi + 0.18),
        ]
        for (idx, corner) in corners.enumerated() {
            let root = corner.0
            let baseAngle = corner.1
            let delay = 0.06 + Double(idx) * 0.06
            let reach = min(width, height) * range(0.32, 0.46)
            var spine: [CGPoint] = []
            for step in 0...6 {
                let u = Double(step) / 6.0
                let jitter = (step == 0 ? 0 : range(-8, 8) * scale)
                spine.append(CGPoint(x: root.x + cos(baseAngle) * reach * u + jitter,
                                     y: root.y + sin(baseAngle) * reach * u + jitter))
            }
            stroke(points: spine, color: ice[1], delay: delay, life: 2.8, width: 2.2 * scale, segment: 0, twinkle: true, additive: false)
            // Side fern twigs branching at ±52° off the frost spine.
            for bIdx in [2, 4] {
                let stem = spine[bIdx]
                for side in [-1.0, 1.0] {
                    let bAngle = baseAngle + side * 0.88
                    let bLen = reach * (bIdx == 2 ? 0.34 : 0.24)
                    let twig = [stem, CGPoint(x: stem.x + cos(bAngle) * bLen, y: stem.y + sin(bAngle) * bLen)]
                    stroke(points: twig, color: .white.opacity(0.9), delay: delay + 0.14 + Double(bIdx) * 0.04,
                           life: 2.55, width: 1.4 * scale, segment: 0, twinkle: false, additive: false)
                }
            }
            // Anchored crystalline frost blossom at the tip of the dendrite.
            front(.init(kind: .flake, color: .white, origin: spine[spine.count - 1], velocity: .zero,
                        delay: delay + 0.28, life: 2.45, size: range(11, 16) * scale, trail: Double(idx % 3),
                        twinkle: true, spin: range(-0.4, 0.4), phase: range(0, 6.28)))
        }
        // Perimeter ice crystal flurry + sparkling diamond frost shards.
        for index in 0..<count(68) {
            front(.init(kind: .flake, color: pick(ice), origin: CGPoint(x: width * unit(), y: height * unit()),
                        velocity: EffectVector(dx: range(-14, 14) * scale, dy: range(-10, 22) * scale),
                        delay: range(0.08, 1.25), life: range(1.9, 2.75), size: range(4.5, 9.5) * scale,
                        trail: Double(index % 3), twinkle: index % 2 == 0, spin: range(-1.2, 1.2),
                        sway: range(4, 10) * scale, swayRate: range(1, 2.2), phase: range(0, 6.28)))
        }
        for _ in 0..<count(32) {
            front(.init(kind: .shard, color: pick(ice), origin: CGPoint(x: width * unit(), y: height * unit()),
                        velocity: .zero, delay: range(0.12, 2.0), life: range(0.65, 1.15),
                        size: range(5.5, 11.5) * scale, twinkle: true, spin: range(-1.4, 1.4), phase: range(0, 6.28)))
        }

        cue(.ice, at: 0.08, intensity: 0.90, x: width / 2, pitch: 1.05)
        haptic(.tap, at: 0.08, intensity: 0.78, sharpness: 0.98, duration: 0.04)
        cue(.breeze, at: 0.14, intensity: 0.42, x: width * 0.35, pitch: 1.38)
        haptic(.flutter, at: 0.22, intensity: 0.42, sharpness: 0.96, duration: 0.38)
        cue(.ice, at: 0.84, intensity: 0.60, x: width * 0.7, pitch: 1.28)
        cue(.crystalChoir, at: 1.15, intensity: 0.34, x: width / 2, pitch: 1.45)
    }

    /// `wind_gust`: crisp kinetic park breeze — slender looping calligraphic airflow streamlines (zero wavy aurora
    /// ribbon stripes!), fast horizontal air streaks, tumbling green/gold veined leaves on wave trajectories,
    /// stereo left-to-right wind rush, and sweeping physical gust-swell haptics.
    package mutating func windGust() {
        script.acousticSpace = .outdoor
        let air = [EffectColor(red: 0.28, green: 0.54, blue: 0.74), EffectColor(red: 0.42, green: 0.66, blue: 0.82), EffectColor(red: 0.58, green: 0.78, blue: 0.90)]
        let leaves = [EffectColor(red: 0.36, green: 0.76, blue: 0.42), EffectColor(red: 0.54, green: 0.84, blue: 0.46),
                      EffectColor(red: 0.82, green: 0.76, blue: 0.30)]

        // Seven slender calligraphic looping wind streamlines whipping left-to-right (legible on both light and dark).
        for idx in 0..<7 {
            var pts: [CGPoint] = []
            let baseY = height * (0.14 + Double(idx) * 0.115) + range(-14, 14) * scale
            let curlStart = range(0.58, 0.78)
            for step in 0...22 {
                let u = Double(step) / 22.0
                var x = -28 + (width + 56) * u
                var y = baseY + sin(u * 7.5 + Double(idx) * 1.1) * 26 * scale
                if u > curlStart {
                    let cu = (u - curlStart) / (1.0 - curlStart)
                    let theta = cu * .pi * 2.1
                    let r = 20 * scale * (1 - cu * 0.42)
                    x += cos(theta) * r - r
                    y -= sin(theta) * r
                }
                pts.append(CGPoint(x: x, y: y))
            }
            stroke(points: pts, color: air[idx % 2], delay: 0.04 + Double(idx) * 0.19, life: 1.75,
                   width: range(1.8, 2.8) * scale, segment: 0.34, twinkle: false, additive: false)
        }
        // High-velocity translucent air streaks reinforcing airflow speed.
        for _ in 0..<count(82) {
            let speed = width * range(1.15, 1.9)
            front(.init(kind: .drop, color: pick(air).opacity(0.62), origin: CGPoint(x: -width * range(0.05, 0.35), y: height * unit()),
                        velocity: EffectVector(dx: speed, dy: range(-30, 30) * scale), delay: range(0, 2.1),
                        life: range(0.65, 1.1), size: range(1.1, 2.1) * scale, trail: range(0.08, 0.15),
                        sway: 0, swayRate: range(4, 7), phase: range(0, 6.28), bob: range(8, 22) * scale))
        }
        // Tumbling veined spring/park leaves swept briskly across the frame.
        for _ in 0..<count(44) {
            front(.init(kind: .confetti, color: pick(leaves),
                        origin: CGPoint(x: -30 * scale, y: height * range(0.08, 0.92)),
                        velocity: EffectVector(dx: width * range(0.82, 1.32), dy: range(-45, 45) * scale),
                        delay: range(0.06, 1.85), life: range(1.35, 2.05), size: range(7.5, 12.5) * scale, trail: 4,
                        spin: range(-7.5, 7.5), flip: range(1.5, 3.6), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(18, 38) * scale, frequency: range(3.6, 6.6))))
        }

        cue(.swoosh, at: 0.04, intensity: 0.72, x: width * 0.15, pitch: 0.94)
        cue(.breeze, at: 0.08, intensity: 0.85, x: width * 0.22, pitch: 0.98)
        cue(.flutter, at: 0.35, intensity: 0.46, x: width * 0.5, pitch: 1.05)
        cue(.breeze, at: 1.08, intensity: 0.72, x: width * 0.82, pitch: 1.14)
        haptic(.swell, at: 0.06, intensity: 0.38, sharpness: 0.25, duration: 0.68)
        haptic(.swell, at: 1.08, intensity: 0.30, sharpness: 0.28, duration: 0.58)
    }
}
