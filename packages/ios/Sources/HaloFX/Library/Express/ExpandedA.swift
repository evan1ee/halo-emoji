import SwiftUI

/// Expanded Express choreographies — Celebrate, Love & Romance, and Fun (13 effects).
extension EffectStage {
    // MARK: - Celebrate (4)

    /// `birthday_cake`: a warm glowing cake rises into view with flickering candle sparks, then blows out in a celebratory burst.
    mutating func birthdayCake() {
        script.glyphs = ["🎂", "🕯️"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.34
        script.backdropColor = Color(red: 0.08, green: 0.04, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let warm = [Color(red: 1, green: 0.85, blue: 0.35), Color(red: 1, green: 0.52, blue: 0.28),
                    Color(red: 1, green: 0.45, blue: 0.68), Color(red: 0.42, green: 0.86, blue: 1)]
        let blowOut = 1.65

        back(.init(kind: .glow, color: warm[0], origin: CGPoint(x: center.x, y: center.y - 26 * scale),
                   velocity: .zero, delay: 0.1, life: 2.0, size: 155 * scale))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y + 88 * scale),
                    velocity: .zero, delay: 0, life: 3.1, size: 112 * scale, trail: 0, beats: [0.35, blowOut],
                    motion: .spring(target: center, stiffness: 7.0, damping: 3.8)))

        // Drawn flickering candle flames above the cake that extinguish at blowOut.
        for offset in [-24.0, 0.0, 24.0] {
            front(.init(kind: .flame, color: warm[1],
                        origin: CGPoint(x: center.x + offset * scale, y: center.y - 54 * scale),
                        velocity: .zero, delay: 0.18, life: blowOut - 0.18, size: 13 * scale, phase: offset))
        }
        for _ in 0..<count(34) {
            let x = center.x + range(-36, 36) * scale
            let y = center.y - range(40, 64) * scale
            light(.init(kind: .spark, color: pick([warm[0], warm[1], .white]), origin: CGPoint(x: x, y: y),
                        velocity: CGVector(dx: range(-18, 18) * scale, dy: -range(30, 85) * scale),
                        drag: 1.4, delay: range(0.2, blowOut - 0.15), life: range(0.4, 0.85),
                        size: range(1.6, 3.0) * scale, twinkle: true))
        }

        // Blow-out puff of smoke + celebratory sparkles & confetti.
        light(.init(kind: .flash, color: warm[0], origin: center, velocity: .zero, delay: blowOut, life: 0.35, size: 145 * scale))
        for _ in 0..<count(18) {
            back(.init(kind: .smoke, color: Color.white.opacity(0.65),
                       origin: CGPoint(x: center.x + range(-30, 30) * scale, y: center.y - 44 * scale),
                       velocity: CGVector(dx: range(-45, 45) * scale, dy: -range(40, 100) * scale),
                       drag: 1.5, delay: blowOut + range(0, 0.2), life: range(0.9, 1.4), size: range(22, 44) * scale))
        }
        for _ in 0..<count(72) {
            let angle = range(0, .pi * 2), speed = range(110, 340) * scale
            confetti(at: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 90 * scale),
                     time: blowOut + range(0, 0.16), palette: warm, gravity: height * 0.45, drag: 1.7)
        }
        for _ in 0..<count(20) {
            front(.init(kind: .star, color: pick(warm), origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.15, 0.7)),
                        velocity: .zero, delay: blowOut + range(0, 1.0), life: range(0.6, 1.0),
                        size: range(5, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        cue(.fire, at: 0.15, intensity: 0.35, x: center.x)
        cue(.breeze, at: blowOut - 0.2, intensity: 0.55, x: center.x)
        cue(.pop, at: blowOut, intensity: 0.9, x: center.x, pitch: 1.08)
        cue(.applause, at: blowOut + 0.12, intensity: 0.65, x: center.x)
        cue(.chime, at: blowOut + 0.2, intensity: 0.6, x: center.x, pitch: 1.15)
    }

    /// `sky_lanterns`: dusk settles as warm glowing lanterns float lazily up through amber embers.
    mutating func skyLanterns() {
        script.glyphs = ["🏮"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.04, green: 0.04, blue: 0.12)
        let amber = [Color(red: 1, green: 0.72, blue: 0.25), Color(red: 1, green: 0.54, blue: 0.18),
                     Color(red: 1, green: 0.88, blue: 0.52)]

        for index in 0..<max(8, count(18)) {
            let layer = index % 3
            let x = width * range(0.08, 0.92)
            let startY = height + range(20, 140) * scale
            let speed = height * (layer == 0 ? range(0.18, 0.24) : (layer == 1 ? range(0.24, 0.30) : range(0.30, 0.36)))
            let delay = range(0, 1.35)
            let life = range(2.8, 3.5)
            let size = (layer == 0 ? range(26, 36) : (layer == 1 ? range(38, 50) : range(52, 64))) * scale
            let phase = range(0, 6.28)
            let drift = EffectScript.Particle.Motion.wave(amplitude: range(12, 26) * scale, frequency: range(0.9, 1.7))
            back(.init(kind: .glow, color: pick(amber), origin: CGPoint(x: x, y: startY),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -speed), delay: delay, life: life,
                       size: size * 1.55, phase: phase, motion: drift))
            front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: x, y: startY),
                        velocity: CGVector(dx: range(-6, 6) * scale, dy: -speed), delay: delay, life: life,
                        size: size, trail: 0, phase: phase, motion: drift))
            if index.isMultiple(of: 2) {
                light(.init(kind: .spark, color: amber[2], origin: CGPoint(x: x, y: startY + size * 0.4),
                            velocity: CGVector(dx: range(-14, 14) * scale, dy: -speed * 0.85), delay: delay + 0.1,
                            life: life * 0.85, size: range(1.2, 2.2) * scale, twinkle: true))
            }
        }
        for _ in 0..<count(55) {
            light(.init(kind: .spark, color: pick(amber), origin: CGPoint(x: width * unit(), y: height * range(0.1, 1.0)),
                        velocity: CGVector(dx: range(-8, 8) * scale, dy: -range(20, 60) * scale),
                        delay: range(0, 1.8), life: range(1.6, 2.6), size: range(1.0, 2.2) * scale, twinkle: true))
        }

        cue(.breeze, at: 0.05, intensity: 0.38, x: width / 2)
        cue(.lullaby, at: 0.25, intensity: 0.48, x: width * 0.4, pitch: 0.92)
        cue(.windChime, at: 1.45, intensity: 0.45, x: width * 0.65, pitch: 0.88)
    }

    /// `red_envelopes`: lucky red packets tumble down amid golden coins and festive sparks.
    mutating func redEnvelopes() {
        script.glyphs = ["🧧", "🪙"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.28
        script.backdropColor = Color(red: 0.14, green: 0.02, blue: 0.02)
        let festive = [Color(red: 0.92, green: 0.15, blue: 0.15), Color(red: 1, green: 0.80, blue: 0.22),
                       Color(red: 1, green: 0.45, blue: 0.16), Color(red: 1, green: 0.92, blue: 0.55)]

        for _ in 0..<max(8, count(18)) {
            let isPacket = chance(0.7)
            front(.init(kind: .glyph, color: .red, origin: CGPoint(x: width * range(0.06, 0.94), y: -range(20, 120) * scale),
                        velocity: CGVector(dx: range(-30, 30) * scale, dy: height * range(0.28, 0.46)),
                        gravity: height * 0.12, delay: range(0, 1.5), life: range(2.2, 2.9),
                        size: range(isPacket ? 42 : 28, isPacket ? 64 : 40) * scale, trail: isPacket ? 0 : 1,
                        spin: range(-2.2, 2.2), sway: range(12, 28) * scale, swayRate: range(2.0, 4.0), phase: range(0, 6.28)))
        }
        for index in 0..<count(82) {
            let isCoin = index % 2 == 0
            front(.init(kind: .confetti, color: isCoin ? festive[1] : festive[0],
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(-0.08, 0.22)),
                        velocity: CGVector(dx: range(-65, 65) * scale, dy: range(45, 165) * scale),
                        gravity: height * 0.34, drag: 1.4, delay: range(0, 1.25), life: range(2.0, 2.8),
                        size: range(6, 10) * scale, trail: isCoin ? 6 : 7, spin: range(-5, 5), flip: range(1.2, 3.2),
                        sway: range(8, 18) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(35) {
            light(.init(kind: .spark, color: festive[1], origin: CGPoint(x: width * unit(), y: height * range(0.05, 0.85)),
                        velocity: CGVector(dx: range(-25, 25) * scale, dy: range(20, 80) * scale),
                        delay: range(0.1, 2.2), life: range(0.8, 1.4), size: range(1.5, 3.0) * scale, twinkle: true))
        }

        cue(.gong, at: 0.08, intensity: 0.72, x: width / 2, pitch: 1.15)
        cue(.cannon, at: 0.24, intensity: 0.75, x: width * 0.35)
        cue(.bell, at: 0.65, intensity: 0.65, x: width * 0.7, pitch: 1.1)
        cue(.shimmer, at: 1.55, intensity: 0.5, x: width / 2)
    }

    /// `disco_ball`: a spinning mirror ball drops in from the top, casting rainbow rays and dancing light dots everywhere.
    mutating func discoBall() {
        script.glyphs = ["🪩"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.04, green: 0.02, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.26)
        let disco = [Color(red: 1, green: 0.25, blue: 0.72), Color(red: 0.22, green: 0.88, blue: 1),
                     Color(red: 1, green: 0.86, blue: 0.22), Color(red: 0.64, green: 0.36, blue: 1), .white]

        back(.init(kind: .ray, color: disco[0], origin: center, velocity: .zero, delay: 0.15, life: 3.4,
                   size: max(width, height) * 0.95, trail: 12, spin: 0.9, phase: range(0, 6.28)))
        for idx in 0..<4 {
            back(.init(kind: .beam, color: disco[idx], origin: center,
                       velocity: CGVector(dx: cos(Double(idx) * 1.5), dy: sin(Double(idx) * 1.5)),
                       delay: 0.18, life: 3.3, size: max(width, height) * 0.95, trail: 0.14,
                       spin: idx % 2 == 0 ? 1.1 : -0.95, phase: Double(idx) * 1.2))
        }
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: -44 * scale),
                    velocity: .zero, delay: 0, life: 3.6, size: 92 * scale, trail: 0, spin: 1.8,
                    motion: .spring(target: center, stiffness: 6.5, damping: 3.2)))

        for _ in 0..<count(85) {
            let x = width * unit(), y = height * range(0.08, 0.95)
            light(.init(kind: .spark, color: pick(disco), origin: CGPoint(x: x, y: y),
                        velocity: CGVector(dx: range(-60, 60) * scale, dy: range(-18, 18) * scale),
                        delay: range(0.15, 2.2), life: range(0.8, 1.5), size: range(2.2, 4.6) * scale, twinkle: true))
        }
        for _ in 0..<count(28) {
            front(.init(kind: .shard, color: pick(disco), origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.9)),
                        velocity: .zero, delay: range(0.25, 2.6), life: range(0.5, 0.9),
                        size: range(4, 9) * scale, twinkle: true, spin: range(-3, 3), phase: range(0, 6.28)))
        }

        cue(.pop, at: 0.2, intensity: 0.75, x: center.x, pitch: 1.15)
        cue(.sparklePing, at: 0.55, intensity: 0.6, x: width * 0.3, pitch: 1.0)
        cue(.sparklePing, at: 1.05, intensity: 0.6, x: width * 0.7, pitch: 1.25)
        cue(.clink, at: 1.55, intensity: 0.55, x: center.x, pitch: 1.3)
        cue(.shimmer, at: 2.2, intensity: 0.5, x: center.x)
    }

    // MARK: - Love & Romance (3)

    /// `flying_kisses`: lipstick kisses drift across the screen trailing tiny rose hearts and pink sparkles.
    mutating func flyingKisses() {
        script.glyphs = ["💋"]  // l10n:exempt: emoji drawn as particles
        let rose = [Color(red: 1, green: 0.22, blue: 0.45), Color(red: 1, green: 0.48, blue: 0.68),
                    Color(red: 1, green: 0.74, blue: 0.84)]

        for _ in 0..<max(6, count(14)) {
            let fromLeft = chance(0.5)
            let startX = fromLeft ? -35 * scale : width + 35 * scale
            let endX = fromLeft ? width + 45 * scale : -45 * scale
            let y0 = height * range(0.22, 0.82)
            let c1 = CGPoint(x: width * range(0.25, 0.45), y: y0 - range(40, 120) * scale)
            let c2 = CGPoint(x: width * range(0.55, 0.75), y: y0 + range(-60, 60) * scale)
            front(.init(kind: .glyph, color: .pink, origin: CGPoint(x: startX, y: y0),
                        velocity: .zero, delay: range(0, 1.5), life: range(2.0, 2.7),
                        size: range(40, 66) * scale, trail: 0, spin: range(-0.4, 0.4),
                        phase: range(0, 6.28),
                        motion: .bezier(control1: c1, control2: c2, target: CGPoint(x: endX, y: y0 - range(30, 90) * scale))))
        }
        for _ in 0..<count(30) {
            front(.init(kind: .heart, color: pick(rose), origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.25, 0.9)),
                        velocity: CGVector(dx: range(-30, 30) * scale, dy: -height * range(0.15, 0.3)),
                        delay: range(0.1, 2.0), life: range(1.4, 2.2), size: range(12, 22) * scale,
                        twinkle: true, spin: range(-0.3, 0.3), sway: range(8, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(45) {
            light(.init(kind: .spark, color: pick(rose), origin: CGPoint(x: width * unit(), y: height * range(0.15, 0.85)),
                        velocity: CGVector(dx: range(-30, 30) * scale, dy: -range(20, 60) * scale),
                        delay: range(0.1, 2.2), life: range(0.8, 1.4), size: range(1.5, 2.8) * scale, twinkle: true))
        }

        cue(.sparklePing, at: 0.22, intensity: 0.65, x: width * 0.35, pitch: 1.1)
        cue(.sparklePing, at: 0.85, intensity: 0.6, x: width * 0.68, pitch: 1.28)
        cue(.harp, at: 1.25, intensity: 0.48, x: width / 2, pitch: 1.15)
    }

    /// `love_letter`: a sealed envelope swoops to the center and bursts open into hearts, petals, and warm shimmer.
    mutating func loveLetter() {
        script.glyphs = ["💌"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let burstTime = 0.65
        let rose = [Color(red: 1, green: 0.24, blue: 0.44), Color(red: 1, green: 0.52, blue: 0.68),
                    Color(red: 1, green: 0.82, blue: 0.88), Color(red: 1, green: 0.88, blue: 0.55)]

        back(.init(kind: .glow, color: rose[0], origin: center, velocity: .zero, delay: burstTime - 0.1, life: 2.6, size: 170 * scale))
        front(.init(kind: .glyph, color: .pink, origin: CGPoint(x: -55 * scale, y: center.y + 95 * scale),
                    velocity: .zero, delay: 0, life: 3.1, size: 108 * scale, trail: 0, beats: [burstTime],
                    motion: .spring(target: center, stiffness: 6.8, damping: 3.8)))
        front(.init(kind: .ring, color: rose[1], origin: center, velocity: .zero, delay: burstTime, life: 0.9, size: 165 * scale))

        for _ in 0..<count(38) {
            let angle = range(0, .pi * 2), speed = range(90, 290) * scale
            front(.init(kind: .heart, color: pick(rose), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 60 * scale),
                        drag: 1.5, delay: burstTime + range(0, 0.22), life: range(1.6, 2.4), size: range(12, 24) * scale,
                        twinkle: true, spin: range(-0.35, 0.35), sway: range(6, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(55) {
            let angle = range(0, .pi * 2), speed = range(70, 240) * scale
            front(.init(kind: .confetti, color: pick(rose), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 30 * scale),
                        gravity: height * 0.22, drag: 1.8, delay: burstTime + range(0, 0.25), life: range(1.8, 2.6),
                        size: range(5, 9) * scale, trail: 3, spin: range(-4, 4), flip: range(1, 2.5),
                        sway: range(8, 18) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(28) {
            light(.init(kind: .spark, color: rose[3], origin: center,
                        velocity: CGVector(dx: range(-180, 180) * scale, dy: range(-180, 180) * scale),
                        drag: 2.2, delay: burstTime + range(0, 0.2), life: range(0.9, 1.5), size: range(1.4, 2.8) * scale, twinkle: true))
        }

        cue(.swoosh, at: 0.08, intensity: 0.65, x: width * 0.25)
        cue(.sparklePing, at: burstTime, intensity: 0.78, x: center.x, pitch: 1.05)
        cue(.harp, at: burstTime + 0.16, intensity: 0.58, x: center.x, pitch: 0.98)
    }

    /// `ring_sparkle`: a diamond ring shimmers over velvet dusk with concentric golden rings and prismatic star glints.
    mutating func ringSparkle() {
        script.glyphs = ["💍"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.56
        script.backdropColor = Color(red: 0.04, green: 0.04, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let diamond = [Color.white, Color(red: 0.78, green: 0.92, blue: 1), Color(red: 1, green: 0.88, blue: 0.50)]

        back(.init(kind: .ray, color: diamond[2], origin: center, velocity: .zero, delay: 0.2, life: 3.2,
                   size: 260 * scale, trail: 10, spin: 0.22, phase: range(0, 6.28)))
        back(.init(kind: .glow, color: diamond[1], origin: center, velocity: .zero, delay: 0.15, life: 3.2, size: 155 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.1, life: 3.3,
                    size: 112 * scale, trail: 0, beats: [0.55, 1.45, 2.35]))

        for beat in [0.55, 1.45, 2.35] {
            front(.init(kind: .ring, color: diamond[2], origin: center, velocity: .zero, delay: beat, life: 0.9, size: 170 * scale))
            light(.init(kind: .flash, color: .white, origin: CGPoint(x: center.x, y: center.y - 26 * scale),
                        velocity: .zero, delay: beat, life: 0.35, size: 95 * scale))
        }
        for index in 0..<count(38) {
            let angle = range(0, .pi * 2), reach = range(36, 165) * scale
            front(.init(kind: index % 2 == 0 ? .shard : .star, color: pick(diamond),
                        origin: CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach),
                        velocity: .zero, delay: range(0.25, 2.7), life: range(0.6, 1.05),
                        size: range(4.5, 10) * scale, twinkle: true, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        for _ in 0..<count(48) {
            let angle = range(0, .pi * 2), speed = range(25, 95) * scale
            light(.init(kind: .spark, color: pick(diamond), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.2, delay: range(0.2, 2.2), life: range(1.1, 1.8), size: range(1.2, 2.4) * scale, twinkle: true))
        }

        cue(.windChime, at: 0.18, intensity: 0.55, x: center.x, pitch: 1.45)
        cue(.harp, at: 0.62, intensity: 0.55, x: center.x, pitch: 1.3)
        cue(.shimmer, at: 1.55, intensity: 0.5, x: center.x)
    }

    // MARK: - Fun (6)

    /// `ghost_boo`: playful translucent ghosts swoop across a spooky misty veil with bouncy boings.
    mutating func ghostBoo() {
        script.glyphs = ["👻"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.42
        script.backdropColor = Color(red: 0.06, green: 0.04, blue: 0.14)
        let mist = [Color(red: 0.72, green: 0.62, blue: 1), Color(red: 0.58, green: 0.92, blue: 0.96), .white]

        for _ in 0..<max(6, count(14)) {
            let fromLeft = chance(0.5)
            let startX = fromLeft ? -48 * scale : width + 48 * scale
            let endX = fromLeft ? width + 55 * scale : -55 * scale
            let y0 = height * range(0.18, 0.78)
            let c1 = CGPoint(x: width * range(0.2, 0.45), y: y0 + range(-95, 95) * scale)
            let c2 = CGPoint(x: width * range(0.55, 0.8), y: y0 + range(-95, 95) * scale)
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: startX, y: y0),
                        velocity: .zero, delay: range(0, 1.55), life: range(1.75, 2.45),
                        size: range(48, 84) * scale, trail: 0, phase: range(0, 6.28),
                        motion: .bezier(control1: c1, control2: c2, target: CGPoint(x: endX, y: y0 + range(-50, 50) * scale))))
        }
        for _ in 0..<count(28) {
            back(.init(kind: .smoke, color: pick(mist), origin: CGPoint(x: width * unit(), y: height * range(0.2, 0.9)),
                       velocity: CGVector(dx: range(-30, 30) * scale, dy: -range(15, 45) * scale),
                       delay: range(0, 1.4), life: range(1.8, 2.8), size: range(40, 85) * scale))
        }
        for _ in 0..<count(40) {
            light(.init(kind: .spark, color: pick(mist), origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.9)),
                        velocity: CGVector(dx: range(-40, 40) * scale, dy: -range(20, 60) * scale),
                        delay: range(0.1, 2.2), life: range(0.7, 1.3), size: range(1.4, 2.8) * scale, twinkle: true))
        }

        cue(.vortex, at: 0.12, intensity: 0.52, x: width * 0.35, pitch: 1.35)
        cue(.boing, at: 0.65, intensity: 0.7, x: width * 0.75, pitch: 0.82)
        cue(.swoosh, at: 1.25, intensity: 0.65, x: width * 0.4)
    }

    /// `popcorn_pop`: kernels burst rapidly upward from the bottom into tumbling popcorn and buttery crumbs.
    mutating func popcornPop() {
        script.glyphs = ["🍿"]  // l10n:exempt: emoji drawn as particles
        let butter = [Color(red: 1, green: 0.92, blue: 0.64), Color(red: 1, green: 0.80, blue: 0.30),
                      Color(red: 1, green: 0.97, blue: 0.86), Color(red: 0.92, green: 0.24, blue: 0.22)]

        for _ in 0..<max(10, count(24)) {
            let x = width * range(0.15, 0.85)
            let popTime = range(0.05, 1.8)
            front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: x, y: height * 0.89),
                        velocity: CGVector(dx: range(-110, 110) * scale, dy: -height * range(0.72, 1.12)),
                        gravity: height * 1.18, delay: popTime, life: range(1.6, 2.3),
                        size: range(34, 58) * scale, trail: 0, spin: range(-5, 5), phase: range(0, 6.28),
                        motion: .bounce(floorY: height * 0.90, restitution: 0.54)))
        }
        for _ in 0..<count(80) {
            let x = width * range(0.15, 0.85)
            front(.init(kind: .confetti, color: pick(butter), origin: CGPoint(x: x, y: height * 0.96),
                        velocity: CGVector(dx: range(-130, 130) * scale, dy: -height * range(0.55, 0.95)),
                        gravity: height * 1.1, drag: 0.7, delay: range(0.05, 1.9), life: range(1.4, 2.0),
                        size: range(4, 8) * scale, trail: 1, spin: range(-6, 6), flip: range(1, 3), phase: range(0, 6.28)))
        }

        for step in 0..<7 {
            let t = 0.12 + Double(step) * 0.22
            cue(.pop, at: t, intensity: range(0.55, 0.9), x: width * range(0.2, 0.8), pitch: 0.82 + Double(step) * 0.09)
        }
        cue(.boing, at: 1.85, intensity: 0.6, x: width / 2, pitch: 1.15)
    }

    /// `make_it_rain`: banknotes flutter down in a playful wind gust with green & gold sparkles.
    mutating func makeItRain() {
        script.glyphs = ["💸", "💵"]  // l10n:exempt: emoji drawn as particles
        let cash = [Color(red: 0.18, green: 0.74, blue: 0.36), Color(red: 0.45, green: 0.88, blue: 0.52),
                    Color(red: 1, green: 0.84, blue: 0.30)]

        for _ in 0..<max(10, count(22)) {
            let idx: Double = chance(0.65) ? 0 : 1
            front(.init(kind: .glyph, color: .green, origin: CGPoint(x: width * range(0.05, 0.95), y: -range(20, 120) * scale),
                        velocity: CGVector(dx: range(-35, 55) * scale, dy: height * range(0.26, 0.44)),
                        delay: range(0, 1.5), life: range(2.3, 3.0), size: range(38, 60) * scale, trail: idx,
                        spin: range(-2.4, 2.4), sway: range(16, 36) * scale, swayRate: range(2.0, 3.8), phase: range(0, 6.28)))
        }
        for _ in 0..<count(75) {
            front(.init(kind: .confetti, color: pick(cash), origin: CGPoint(x: width * range(0, 1), y: -range(10, 80) * scale),
                        velocity: CGVector(dx: range(-45, 70) * scale, dy: height * range(0.18, 0.32)),
                        gravity: height * 0.14, drag: 1.5, delay: range(0, 1.6), life: range(2.2, 2.9),
                        size: range(6, 10) * scale, trail: 7, spin: range(-4, 4), flip: range(1.2, 3.2),
                        sway: range(12, 26) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(30) {
            front(.init(kind: .star, color: cash[2], origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.9)),
                        velocity: .zero, delay: range(0.2, 2.5), life: range(0.5, 0.9),
                        size: range(4, 8) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        cue(.cannon, at: 0.1, intensity: 0.75, x: width * 0.3)
        cue(.swoosh, at: 0.45, intensity: 0.7, x: width * 0.7)
        cue(.swoosh, at: 1.15, intensity: 0.65, x: width * 0.4)
        cue(.windChime, at: 1.7, intensity: 0.48, x: width / 2, pitch: 1.25)
    }

    /// `silly_honk`: goofy comic bursts, bouncy clown/star icons, and wild rainbow streamers pop everywhere.
    mutating func sillyHonk() {
        script.glyphs = ["🤡", "🤪"]  // l10n:exempt: emoji drawn as particles
        let circus = [Color(red: 1, green: 0.24, blue: 0.34), Color(red: 1, green: 0.80, blue: 0.12),
                      Color(red: 0.16, green: 0.76, blue: 1), Color(red: 0.62, green: 0.36, blue: 1),
                      Color(red: 0.22, green: 0.84, blue: 0.48)]
        let center = CGPoint(x: width / 2, y: height * 0.44)

        front(.init(kind: .burst, color: circus[1], origin: center, velocity: .zero, delay: 0.18, life: 1.8,
                    size: 135 * scale, spin: 0.9, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.15, life: 2.3,
                    size: 98 * scale, trail: 0, spin: 0.35, beats: [0.22, 0.78, 1.35]))
        for _ in 0..<max(4, count(8)) {
            let angle = range(0, .pi * 2), speed = range(120, 260) * scale
            front(.init(kind: .glyph, color: .white, origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 90 * scale),
                        gravity: height * 0.7, delay: 0.25 + range(0, 0.6), life: range(1.6, 2.2),
                        size: range(34, 52) * scale, trail: 1, spin: range(-5, 5),
                        motion: .bounce(floorY: height * 0.88, restitution: 0.65)))
        }
        for _ in 0..<count(95) {
            let angle = range(0, .pi * 2), speed = range(110, 380) * scale
            confetti(at: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 60 * scale),
                     time: 0.2 + range(0, 0.35), palette: circus, gravity: height * 0.5, drag: 1.6)
        }

        cue(.honk, at: 0.16, intensity: 0.85, x: center.x, pitch: 0.92)
        cue(.cannon, at: 0.32, intensity: 0.75, x: center.x)
        cue(.honk, at: 0.78, intensity: 0.78, x: width * 0.35, pitch: 1.18)
        cue(.boing, at: 1.32, intensity: 0.7, x: width * 0.65, pitch: 1.04)
    }

    /// `freeze`: an icy blue frost creeps in from the edges with crackling frost sparks and crystalline flakes.
    mutating func freeze() {
        script.glyphs = ["🧊"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.44
        script.backdropColor = Color(red: 0.04, green: 0.12, blue: 0.24)
        let ice = [Color.white, Color(red: 0.72, green: 0.92, blue: 1), Color(red: 0.38, green: 0.78, blue: 1)]

        script.flashes.append(.init(time: 0.12, color: ice[1], strength: 0.42, life: 0.26))
        shake(at: 0.12, amplitude: 4.5, life: 0.22, frequency: 38)
        for edge in 0..<count(50) {
            let side = edge % 4
            let x: Double = side == 0 ? range(0, width * 0.22) : side == 1 ? range(width * 0.78, width) : width * unit()
            let y: Double = side == 2 ? range(0, height * 0.2) : side == 3 ? range(height * 0.8, height) : height * unit()
            back(.init(kind: .glow, color: pick(ice), origin: CGPoint(x: x, y: y), velocity: .zero,
                       delay: range(0.05, 0.8), life: range(2.4, 3.2), size: range(50, 105) * scale))
        }
        for index in 0..<count(85) {
            front(.init(kind: .flake, color: pick(ice), origin: CGPoint(x: width * unit(), y: height * unit()),
                        velocity: CGVector(dx: range(-18, 18) * scale, dy: range(-18, 28) * scale),
                        delay: range(0.08, 1.4), life: range(2.0, 2.9), size: range(3.5, 7.5) * scale,
                        twinkle: index % 2 == 0, spin: range(-1.5, 1.5),
                        sway: range(4, 12) * scale, swayRate: range(1, 2.5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(32) {
            front(.init(kind: .shard, color: pick(ice), origin: CGPoint(x: width * unit(), y: height * unit()),
                        velocity: .zero, delay: range(0.12, 2.2), life: range(0.65, 1.15),
                        size: range(5, 11) * scale, twinkle: true, spin: range(-1.5, 1.5), phase: range(0, 6.28)))
        }
        front(.init(kind: .glyph, color: .cyan, origin: CGPoint(x: width / 2, y: height * 0.44), velocity: .zero,
                    delay: 0.15, life: 2.8, size: 92 * scale, trail: 0, beats: [0.22]))

        cue(.ice, at: 0.12, intensity: 0.88, x: width / 2, pitch: 1.05)
        cue(.zap, at: 0.18, intensity: 0.65, x: width * 0.35, pitch: 1.3)
        cue(.ice, at: 0.88, intensity: 0.58, x: width * 0.7, pitch: 1.25)
    }

    /// `wind_gust`: sweeping silver wind ribbons and swirling leaves/wisps rush across the screen.
    mutating func windGust() {
        let air = [Color(red: 0.82, green: 0.92, blue: 0.98), Color(red: 0.66, green: 0.84, blue: 0.96), .white]
        for index in 0..<4 {
            back(.init(kind: .ribbon, color: air[index % air.count],
                       origin: CGPoint(x: 0, y: height * (0.18 + 0.18 * Double(index)) + range(-18, 18) * scale),
                       velocity: CGVector(dx: 0, dy: range(-10, 10) * scale), delay: 0.08 + Double(index) * 0.22,
                       life: range(2.5, 3.2), size: height * range(0.08, 0.14), sway: range(18, 36) * scale,
                       swayRate: range(2.8, 4.2), phase: range(0, 6.28)))
        }
        for _ in 0..<count(95) {
            let speed = width * range(1.1, 1.85)
            front(.init(kind: .drop, color: pick(air).opacity(0.7), origin: CGPoint(x: -width * range(0.05, 0.35), y: height * unit()),
                        velocity: CGVector(dx: speed, dy: range(-35, 35) * scale), delay: range(0, 2.2),
                        life: range(0.7, 1.2), size: range(1.2, 2.4) * scale, trail: range(0.08, 0.16),
                        sway: 0, swayRate: range(4, 7), phase: range(0, 6.28), bob: range(10, 26) * scale))
        }
        for _ in 0..<count(28) {
            front(.init(kind: .confetti, color: Color(red: 0.56, green: 0.82, blue: 0.52),
                        origin: CGPoint(x: -30 * scale, y: height * range(0.1, 0.9)),
                        velocity: CGVector(dx: width * range(0.75, 1.25), dy: range(-45, 45) * scale),
                        delay: range(0.1, 1.8), life: range(1.4, 2.1), size: range(6, 10) * scale, trail: 4,
                        spin: range(-7, 7), flip: range(1.5, 3.5), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(18, 36) * scale, frequency: range(3.5, 6.5))))
        }

        cue(.breeze, at: 0.05, intensity: 0.82, x: width * 0.18)
        cue(.breeze, at: 1.15, intensity: 0.68, x: width * 0.82)
        cue(.windChime, at: 1.75, intensity: 0.44, x: width * 0.5, pitch: 1.15)
    }
}
