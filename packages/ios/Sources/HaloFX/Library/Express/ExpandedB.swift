import SwiftUI

/// Expanded Express choreographies — Mood, Nature & Seasons, Magic, and Support (17 handcrafted masterpieces).
extension EffectStage {
    // MARK: - Mood (4)

    /// `rainbow`: six glowing spectral prism bands draw smoothly left-to-right across sunlit sky bokeh, scored by an
    /// ascending 6-note major scale, glass choir shimmer, and a gentle sweeping prism swell haptic.
    mutating func rainbow() {
        script.acousticSpace = .cathedral
        let prism = [
            Color(red: 1, green: 0.30, blue: 0.34),
            Color(red: 1, green: 0.62, blue: 0.18),
            Color(red: 1, green: 0.88, blue: 0.24),
            Color(red: 0.24, green: 0.84, blue: 0.48),
            Color(red: 0.22, green: 0.72, blue: 1),
            Color(red: 0.60, green: 0.42, blue: 1),
        ]
        let archCenter = CGPoint(x: width / 2, y: height * 0.64)
        // Paint all 6 rainbow bands smoothly left-to-right via glowing calligraphic trim strokes!
        for (index, color) in prism.enumerated() {
            let radius = width * 0.74 - Double(index) * 15 * scale
            var pts: [CGPoint] = []
            for step in 0...20 {
                let u = Double(step) / 20.0
                let angle = -.pi * 0.94 + u * (.pi * 0.88)
                pts.append(CGPoint(x: archCenter.x + cos(angle) * radius, y: archCenter.y + sin(angle) * radius))
            }
            stroke(points: pts, color: color, delay: 0.05 + Double(index) * 0.085, life: 3.4,
                   width: 11 * scale, segment: 0, twinkle: true, additive: true)
        }
        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(prism + [.white]),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.14, 0.68)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(6, 16) * scale),
                       delay: range(0.2, 1.2), life: range(2.2, 3.0), size: range(16, 30) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for _ in 0..<count(65) {
            light(.init(kind: .spark, color: pick(prism + [.white]), origin: CGPoint(x: width * unit(), y: height * range(0.15, 0.72)),
                        velocity: CGVector(dx: range(-18, 18) * scale, dy: -range(8, 30) * scale),
                        delay: range(0.2, 2.2), life: range(1.1, 1.8), size: range(1.4, 2.8) * scale, twinkle: true))
        }
        for _ in 0..<count(22) {
            light(.init(kind: .star, color: .white, origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.16, 0.65)),
                        velocity: .zero, delay: range(0.35, 2.6), life: range(0.6, 1.0),
                        size: range(4, 8.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        // Ascending 6-band rainbow scale (C5-D5-E5-F5-G5-A5-C6) + ethereal glass choir!
        motif([(0.08, 1.189, 0.44), (0.20, 1.335, 0.46), (0.32, 1.498, 0.48),
               (0.44, 1.587, 0.50), (0.56, 1.782, 0.54), (0.70, 2.0, 0.56), (0.88, 2.378, 0.60)])
        cue(.crystalChoir, at: 0.78, intensity: 0.52, x: width / 2, pitch: 1.12)
        haptic(.swell, at: 0.12, intensity: 0.28, sharpness: 0.32, duration: 0.78)
        haptic(.tap, at: 0.88, intensity: 0.24, sharpness: 0.88, duration: 0.03)
    }

    /// `cozy_steam`: intimate morning café — ceramic cup clink, gentle kettle hiss, curling calligraphic latte-steam
    /// wisps rising over warm espresso bokeh, acoustic morning-jazz chord motif, and cozy warm-mug pulse haptics.
    mutating func cozySteam() {
        script.acousticSpace = .intimate
        script.glyphs = ["☕️"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.62)
        let warm = [Color(red: 1, green: 0.80, blue: 0.50), Color(red: 0.86, green: 0.54, blue: 0.28),
                    Color(red: 1, green: 0.94, blue: 0.84)]
        vignette(at: 0.12, color: warm[1], strength: 0.26, life: 3.4)
        back(.init(kind: .glow, color: warm[0], origin: center, velocity: .zero, delay: 0.08, life: 3.5, size: 215 * scale))
        front(.init(kind: .glyph, color: .brown, origin: CGPoint(x: center.x, y: center.y + 44 * scale),
                    velocity: .zero, delay: 0, life: 3.35, size: 96 * scale, trail: 0, beats: [0.22],
                    motion: .spring(target: center, stiffness: 5.5, damping: 3.8)))

        // Three delicate calligraphic rising steam curls above the cup.
        for idx in -1...1 {
            var pts: [CGPoint] = []
            let bx = center.x + Double(idx) * 24 * scale
            for step in 0...14 {
                let u = Double(step) / 14.0
                pts.append(CGPoint(x: bx + sin(u * 8.5 + Double(idx) * 1.4) * 18 * scale,
                                   y: center.y - 42 * scale - u * height * 0.38))
            }
            stroke(points: pts, color: warm[2], delay: 0.26 + Double(idx + 1) * 0.22, life: 2.3,
                   width: 3.2 * scale, segment: 0.45, twinkle: false, additive: false)
        }
        for _ in 0..<count(10) {
            back(.init(kind: .bokeh, color: pick(warm),
                       origin: CGPoint(x: width * range(0.12, 0.88), y: height * range(0.22, 0.82)),
                       velocity: CGVector(dx: range(-5, 5) * scale, dy: -range(8, 18) * scale),
                       delay: range(0.1, 1.0), life: range(2.2, 3.0), size: range(14, 28) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for _ in 0..<count(44) {
            back(.init(kind: .smoke, color: pick([warm[2], .white]),
                       origin: CGPoint(x: center.x + range(-32, 32) * scale, y: center.y - 26 * scale),
                       velocity: CGVector(dx: range(-12, 12) * scale, dy: -height * range(0.16, 0.28)),
                       delay: range(0.12, 2.1), life: range(1.6, 2.4), size: range(20, 44) * scale,
                       phase: range(0, 6.28),
                       motion: .wave(amplitude: range(14, 28) * scale, frequency: range(1.5, 2.8))))
        }
        for _ in 0..<count(30) {
            light(.init(kind: .spark, color: pick(warm), origin: CGPoint(x: width * range(0.15, 0.85), y: height * range(0.25, 0.8)),
                        velocity: CGVector(dx: range(-10, 10) * scale, dy: -range(15, 42) * scale),
                        delay: range(0.2, 2.2), life: range(1.2, 2.0), size: range(1.2, 2.4) * scale, twinkle: true))
        }

        // Ceramic saucer clink + gentle steaming hiss + cozy café Maj7 motif (C5-E5-G5-B5).
        cue(.clink, at: 0.22, intensity: 0.56, x: center.x, pitch: 0.86)
        cue(.steamHiss, at: 0.34, intensity: 0.34, x: center.x, pitch: 0.78)
        motif([(0.52, 1.189, 0.42), (0.82, 1.498, 0.44), (1.12, 1.782, 0.46), (1.46, 2.245, 0.48)], x: center.x)
        haptic(.tap, at: 0.22, intensity: 0.32, sharpness: 0.86, duration: 0.03)
        haptic(.pulse, at: 0.55, intensity: 0.22, sharpness: 0.12, duration: 0.52)
    }

    /// `sleepy_zzz`: drowsy cloud-bed drift — pillowy lavender twilight bokeh, slow floating Zzz waves,
    /// unique descending drowsy kalimba motif (distinct from `good_night`), and slow rocking sleep haptics.
    mutating func sleepyZzz() {
        script.acousticSpace = .intimate
        script.glyphs = ["😴", "💤"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.58
        script.backdropColor = Color(red: 0.06, green: 0.04, blue: 0.16)
        let dream = [Color(red: 0.72, green: 0.78, blue: 1), Color(red: 0.86, green: 0.72, blue: 1),
                     Color(red: 1, green: 0.94, blue: 0.70)]
        vignette(at: 0.1, color: dream[1], strength: 0.24, life: 3.6)

        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: width * 0.48, y: height * 0.58),
                    velocity: .zero, delay: 0.05, life: 3.45, size: 90 * scale, trail: 0, beats: [0.5, 1.65]))
        for index in 0..<max(6, count(12)) {
            let delay = 0.2 + Double(index) * 0.24
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: width * range(0.45, 0.62), y: height * 0.52),
                        velocity: CGVector(dx: range(12, 40) * scale, dy: -height * range(0.14, 0.22)),
                        delay: delay, life: range(1.8, 2.4), size: range(26, 48) * scale, trail: 1,
                        phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 24) * scale, frequency: range(1.2, 2.2))))
        }
        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(dream),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.18, 0.85)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(6, 14) * scale),
                       delay: range(0.1, 1.2), life: range(2.2, 3.1), size: range(18, 36) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for _ in 0..<count(48) {
            light(.init(kind: .spark, color: pick(dream), origin: CGPoint(x: width * unit(), y: height * range(0.05, 0.82)),
                        velocity: .zero, delay: range(0, 1.4), life: range(2.2, 3.2), size: range(0.9, 2.0) * scale, twinkle: true))
        }
        for _ in 0..<count(18) {
            back(.init(kind: .smoke, color: dream[0], origin: CGPoint(x: width * unit(), y: height * range(0.65, 0.96)),
                       velocity: CGVector(dx: range(-14, 14) * scale, dy: -range(4, 14) * scale),
                       delay: range(0, 1.0), life: range(2.6, 3.4), size: range(55, 105) * scale))
        }

        // Slow drowsy descending kalimba/music-box phrase (B4-A4-F#4-E4-D4) + gentle exhales.
        cue(.breeze, at: 0.1, intensity: 0.34, x: width * 0.45, pitch: 0.72)
        cue(.padSwell, at: 0.2, intensity: 0.34, x: width / 2, pitch: 0.66)
        motif([(0.24, 1.122, 0.42), (0.72, 1.0, 0.40), (1.22, 0.841, 0.38), (1.76, 0.749, 0.36), (2.34, 0.667, 0.34)])
        haptic(.pulse, at: 0.48, intensity: 0.18, sharpness: 0.08, duration: 0.52)
        haptic(.pulse, at: 1.65, intensity: 0.16, sharpness: 0.08, duration: 0.56)
    }

    /// `steam_puff`: boiling cartoon frustration — crimson heat vignette, three escalating pressurized ear-steam jets
    /// with authentic `steamHiss` audio, additive forehead flame bursts, and synced 3-beat shakes + thud haptics.
    mutating func steamPuff() {
        script.acousticSpace = .studio
        script.glyphs = ["😤"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let heat = [Color(red: 1, green: 0.26, blue: 0.16), Color(red: 1, green: 0.58, blue: 0.16)]
        vignette(at: 0.1, color: heat[0], strength: 0.32, life: 2.8)

        back(.init(kind: .glow, color: heat[0], origin: center, velocity: .zero, delay: 0.08, life: 2.9, size: 185 * scale))
        front(.init(kind: .glyph, color: .red, origin: center, velocity: .zero, delay: 0, life: 2.95,
                    size: 110 * scale, trail: 0, beats: [0.35, 1.05, 1.75]))

        for (idx, puffTime) in [0.35, 1.05, 1.75].enumerated() {
            let power = 1.0 + Double(idx) * 0.22
            shake(at: puffTime, amplitude: 5.0 * power, life: 0.24, frequency: 34)
            haptic(.thud, at: puffTime, intensity: 0.65 + Double(idx) * 0.14, sharpness: 0.52, duration: 0.24)
            cue(.steamHiss, at: puffTime, intensity: 0.78 + Double(idx) * 0.08, x: center.x, pitch: 0.92 + Double(idx) * 0.16)
            light(.init(kind: .flame, color: heat[0], origin: CGPoint(x: center.x, y: center.y - 46 * scale),
                        velocity: CGVector(dx: 0, dy: -58 * scale), delay: puffTime, life: 0.48,
                        size: 22 * scale * power, phase: puffTime * 5))
            for dir in [-1.0, 1.0] {
                for _ in 0..<count(14) {
                    back(.init(kind: .smoke, color: Color.white.opacity(0.86),
                               origin: CGPoint(x: center.x + dir * 28 * scale, y: center.y + 8 * scale),
                               velocity: CGVector(dx: dir * range(140, 295) * scale, dy: range(-65, 25) * scale),
                               drag: 1.8, delay: puffTime + range(0, 0.16), life: range(0.8, 1.3), size: range(22, 48) * scale))
                }
                for _ in 0..<count(10) {
                    light(.init(kind: .spark, color: pick(heat),
                                origin: CGPoint(x: center.x + dir * 28 * scale, y: center.y + 6 * scale),
                                velocity: CGVector(dx: dir * range(140, 270) * scale, dy: range(-80, 40) * scale),
                                drag: 2.0, delay: puffTime + range(0, 0.12), life: range(0.45, 0.8),
                                size: range(1.6, 3.0) * scale, twinkle: true))
                }
            }
        }
        cue(.fire, at: 0.3, intensity: 0.52, x: center.x, pitch: 0.95)
        cue(.bassDrop, at: 1.75, intensity: 0.62, x: center.x, pitch: 1.05)
    }

    // MARK: - Nature & Seasons (5)

    /// `ocean_wave`: purely drawn coastal surf — rolling turquoise wave ribbons, cresting sea spray, bubbly surf wash,
    /// stereo ocean splashes, and rising-and-crashing physical ocean-swell haptics!
    mutating func oceanWave() {
        script.acousticSpace = .outdoor
        let sea = [Color(red: 0.06, green: 0.54, blue: 0.84), Color(red: 0.14, green: 0.78, blue: 0.84),
                   Color(red: 0.66, green: 0.95, blue: 0.99), .white]
        vignette(at: 0.12, color: sea[0], strength: 0.24, life: 3.4)
        for index in 0..<5 {
            back(.init(kind: .ribbon, color: sea[index % 3],
                       origin: CGPoint(x: 0, y: height * (0.38 + Double(index) * 0.105)),
                       velocity: CGVector(dx: 0, dy: -height * range(0.05, 0.095)),
                       delay: Double(index) * 0.18, life: range(2.8, 3.4), size: height * range(0.16, 0.25),
                       sway: range(16, 32) * scale, swayRate: range(1.6, 2.6), phase: range(0, 6.28)))
        }
        // Cresting foam calligraphic surf arcs sweeping across mid-screen.
        for idx in 0..<2 {
            var pts: [CGPoint] = []
            let baseY = height * (0.48 + Double(idx) * 0.14)
            for step in 0...14 {
                let u = Double(step) / 14.0
                pts.append(CGPoint(x: -10 + (width + 20) * u, y: baseY + sin(u * 7.5 + Double(idx)) * 22 * scale))
            }
            stroke(points: pts, color: .white, delay: 0.2 + Double(idx) * 0.78, life: 1.45,
                   width: 3.8 * scale, segment: 0.42, twinkle: true, additive: true)
        }
        for _ in 0..<count(58) {
            front(.init(kind: .bubble, color: pick([sea[2], .white]),
                        origin: CGPoint(x: width * unit(), y: height * range(0.45, 1.02)),
                        velocity: CGVector(dx: range(-25, 35) * scale, dy: -height * range(0.14, 0.30)),
                        delay: range(0.15, 2.0), life: range(1.4, 2.2), size: range(4, 12) * scale,
                        sway: range(6, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(68) {
            front(.init(kind: .drop, color: pick([sea[2], .white]).opacity(0.78),
                        origin: CGPoint(x: width * unit(), y: height * range(0.32, 0.68)),
                        velocity: CGVector(dx: range(40, 145) * scale, dy: -range(65, 170) * scale),
                        gravity: height * 0.46, delay: range(0.2, 2.0), life: range(0.8, 1.4),
                        size: range(1.4, 2.6) * scale, trail: 0.05))
        }

        cue(.splash, at: 0.12, intensity: 0.86, x: width * 0.28, pitch: 0.92)
        cue(.breeze, at: 0.24, intensity: 0.46, x: width / 2, pitch: 0.96)
        cue(.splash, at: 1.02, intensity: 0.74, x: width * 0.72, pitch: 1.08)
        cue(.fizz, at: 1.35, intensity: 0.5, x: width * 0.62, pitch: 1.05)
        haptic(.swell, at: 0.06, intensity: 0.48, sharpness: 0.14, duration: 0.72)
        haptic(.swell, at: 0.96, intensity: 0.42, sharpness: 0.18, duration: 0.68)
        haptic(.flutter, at: 1.55, intensity: 0.2, sharpness: 0.72, duration: 0.35)
    }

    /// `dandelion_wishes`: purely drawn sunlit meadow — handcrafted parachute pappus dandelion seeds lifting off on
    /// gentle Bezier breeze currents from bottom-left, wistful wish melody, papery air rustle, and whisper flutter haptics.
    mutating func dandelionWishes() {
        script.acousticSpace = .outdoor
        let wish = [Color.white, Color(red: 1, green: 0.97, blue: 0.84), Color(red: 0.90, green: 0.96, blue: 1)]
        let origin = CGPoint(x: width * 0.15, y: height * 0.76)

        back(.init(kind: .glow, color: wish[1], origin: origin, velocity: .zero, delay: 0, life: 3.1, size: 165 * scale))
        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(wish),
                       origin: CGPoint(x: width * range(0.1, 0.92), y: height * range(0.12, 0.84)),
                       velocity: CGVector(dx: range(10, 26) * scale, dy: -range(6, 16) * scale),
                       delay: range(0.1, 1.1), life: range(2.3, 3.2), size: range(16, 32) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        // Handcrafted dandelion parachute seed pappus (.butterfly trail: 3)!
        for _ in 0..<count(48) {
            let startPt = CGPoint(x: origin.x + range(-22, 32) * scale, y: origin.y + range(-32, 22) * scale)
            let c1 = CGPoint(x: width * range(0.32, 0.56), y: height * range(0.32, 0.66))
            let c2 = CGPoint(x: width * range(0.62, 0.88), y: height * range(0.12, 0.48))
            let endPt = CGPoint(x: width * range(0.95, 1.15), y: height * range(-0.08, 0.42))
            front(.init(kind: .butterfly, color: pick(wish), origin: startPt, velocity: .zero,
                        delay: range(0, 1.55), life: range(2.3, 3.2), size: range(9.5, 16.5) * scale,
                        trail: 3, spin: range(-0.4, 0.4), swayRate: range(1.2, 2.2), phase: range(0, 6.28),
                        motion: .bezier(control1: c1, control2: c2, target: endPt)))
        }
        for _ in 0..<count(28) {
            light(.init(kind: .star, color: wish[1], origin: CGPoint(x: width * range(0.15, 0.95), y: height * range(0.12, 0.78)),
                        velocity: .zero, delay: range(0.4, 2.8), life: range(0.6, 1.0),
                        size: range(4, 8) * scale, spin: range(-1.5, 1.5), phase: range(0, 6.28)))
        }

        cue(.breeze, at: 0.04, intensity: 0.5, x: width * 0.22, pitch: 1.15)
        cue(.flutter, at: 0.16, intensity: 0.34, x: width * 0.32, pitch: 1.35)
        // Wistful ascending wish motif (A5-B5-C#6-E6-F#6-A6).
        motif([(0.24, 2.0, 0.38), (0.56, 2.245, 0.40), (0.90, 2.52, 0.44), (1.30, 2.996, 0.46), (1.76, 3.364, 0.44)])
        haptic(.flutter, at: 0.14, intensity: 0.18, sharpness: 0.65, duration: 0.34)
        haptic(.pulse, at: 1.3, intensity: 0.16, sharpness: 0.32, duration: 0.36)
    }

    /// `lucky_clovers`: purely drawn Irish charm — swirling 4-leaf clovers and gleaming gold coins spiral into a
    /// radiant golden luck bloom, scored by a jaunty Celtic pentatonic jig motif and lucky sparkle haptics.
    mutating func luckyClovers() {
        script.acousticSpace = .outdoor
        let emerald = [Color(red: 0.12, green: 0.78, blue: 0.36), Color(red: 0.34, green: 0.9, blue: 0.46),
                       Color(red: 0.08, green: 0.58, blue: 0.26), Color(red: 1, green: 0.86, blue: 0.30)]
        let center = CGPoint(x: width / 2, y: height * 0.45)
        vignette(at: 0.12, color: emerald[0], strength: 0.2, life: 3.1)

        // Hero lucky four-leaf clover & golden halo blooming at center!
        back(.init(kind: .glow, color: emerald[3], origin: center, velocity: .zero, delay: 0.45, life: 2.4, size: 175 * scale))
        light(.init(kind: .ring, color: emerald[3], origin: center, velocity: .zero, delay: 0.72, life: 0.85, size: 175 * scale))
        for index in 0..<count(86) {
            let isCoin = index % 4 == 0
            front(.init(kind: .confetti, color: isCoin ? emerald[3] : pick(emerald),
                        origin: CGPoint(x: width * range(-0.08, 0.9), y: height * range(-0.05, 0.88)),
                        velocity: CGVector(dx: width * range(0.20, 0.42), dy: range(-22, 58) * scale),
                        delay: range(0, 1.7), life: range(2.0, 2.9), size: range(7.5, 13.5) * scale, trail: isCoin ? 6 : 5,
                        spin: range(-4, 4), flip: range(1.0, 2.4), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 24) * scale, frequency: range(1.8, 3.2))))
        }
        for _ in 0..<count(30) {
            light(.init(kind: .star, color: emerald[3], origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.88)),
                        velocity: .zero, delay: range(0.25, 2.7), life: range(0.55, 0.95),
                        size: range(4.5, 9.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        // Jaunty Celtic jig-inspired pentatonic flourish (D5-F#5-A5-B5-A5-D6).
        cue(.breeze, at: 0.05, intensity: 0.4, x: width * 0.25, pitch: 1.1)
        motif([(0.16, 1.335, 0.46), (0.32, 1.682, 0.50), (0.48, 2.0, 0.52),
               (0.64, 2.245, 0.54), (0.80, 2.0, 0.50), (1.0, 2.670, 0.62)])
        cue(.sparklePing, at: 0.72, intensity: 0.56, x: center.x, pitch: 1.32)
        haptic(.flutter, at: 0.2, intensity: 0.22, sharpness: 0.8, duration: 0.32)
        haptic(.tap, at: 0.72, intensity: 0.36, sharpness: 0.92, duration: 0.04)
    }

    /// `spooky_bats`: gothic Halloween cinema — luminous harvest moon orb, purely drawn flapping gothic bats swooping
    /// past on Bezier arcs, eerie violet lightning flicker, papery wing flutters, distant thunder, and eerie startle haptics.
    mutating func spookyBats() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🎃"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.68
        script.backdropColor = Color(red: 0.06, green: 0.02, blue: 0.12)
        let moon = CGPoint(x: width * 0.72, y: height * 0.22)
        let halloween = [Color(red: 1, green: 0.52, blue: 0.10), Color(red: 0.66, green: 0.28, blue: 0.94),
                         Color(red: 1, green: 0.82, blue: 0.34)]

        // Luminous cratered harvest moon orb glowing behind the bat flock!
        back(.init(kind: .orb, color: halloween[2], origin: moon, velocity: .zero, delay: 0.04, life: 3.5, size: 54 * scale, trail: 0))
        front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: width / 2, y: height * 0.76),
                    velocity: .zero, delay: 0.1, life: 3.25, size: 84 * scale, trail: 0, beats: [0.55, 1.55]))
        // Purely drawn gothic flapping bats (.butterfly trail: 1) swooping across the harvest moon!
        for _ in 0..<max(10, count(22)) {
            let fromLeft = chance(0.5)
            let y0 = height * range(0.12, 0.64)
            let startPt = CGPoint(x: fromLeft ? -35 * scale : width + 35 * scale, y: y0)
            let endPt = CGPoint(x: fromLeft ? width + 40 * scale : -40 * scale, y: y0 - range(20, 90) * scale)
            let c1 = CGPoint(x: width * range(0.25, 0.45), y: y0 + range(-80, 60) * scale)
            let c2 = CGPoint(x: width * range(0.55, 0.78), y: y0 + range(-90, 50) * scale)
            front(.init(kind: .butterfly, color: Color(red: 0.08, green: 0.04, blue: 0.14), origin: startPt, velocity: .zero,
                        delay: range(0.05, 1.65), life: range(1.5, 2.3), size: range(16, 28) * scale, trail: 1,
                        spin: range(-0.25, 0.25), flip: range(6.5, 9.5), swayRate: 2.4, phase: range(0, 6.28),
                        motion: .bezier(control1: c1, control2: c2, target: endPt)))
        }
        // Brief spooky violet flicker flash as thunder rolls!
        script.flashes.append(.init(time: 0.56, color: halloween[1], strength: 0.24, life: 0.16))
        vignette(at: 0.1, color: halloween[1], strength: 0.3, life: 3.2)
        for _ in 0..<count(50) {
            light(.init(kind: .spark, color: pick(halloween), origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.9)),
                        velocity: CGVector(dx: range(-30, 30) * scale, dy: -range(20, 65) * scale),
                        delay: range(0.1, 2.3), life: range(0.8, 1.5), size: range(1.4, 2.8) * scale, twinkle: true))
        }

        cue(.flutter, at: 0.12, intensity: 0.65, x: width * 0.25, pitch: 0.82)
        cue(.thunder, at: 0.56, intensity: 0.78, x: width * 0.7, pitch: 0.92)
        cue(.vortex, at: 1.25, intensity: 0.44, x: width * 0.5, pitch: 0.8)
        haptic(.flutter, at: 0.14, intensity: 0.32, sharpness: 0.7, duration: 0.36)
        haptic(.thud, at: 0.56, intensity: 0.72, sharpness: 0.24, duration: 0.38)
    }

    /// `holiday_lights`: purely drawn festive winter magic — three draped catenary cord garlands with sequential
    /// glowing multi-color bulbs, warm holiday bokeh, 6-arm snow crystals, festive glockenspiel motif, and twinkle taps.
    mutating func holidayLights() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.6
        script.backdropColor = Color(red: 0.03, green: 0.06, blue: 0.11)
        let bulbs = [Color(red: 1, green: 0.24, blue: 0.24), Color(red: 0.18, green: 0.88, blue: 0.42),
                     Color(red: 1, green: 0.82, blue: 0.24), Color(red: 0.36, green: 0.78, blue: 1)]

        let perRow = max(6, count(14))
        for row in 0..<3 {
            let baseY = height * (0.14 + Double(row) * 0.16)
            var cordPts: [CGPoint] = []
            for idx in 0..<perRow {
                let u = Double(idx) / Double(max(1, perRow - 1))
                let x = width * (0.04 + u * 0.92)
                let drape = sin(u * .pi) * 34 * scale
                let color = bulbs[(idx + row) % bulbs.count]
                let pt = CGPoint(x: x, y: baseY + drape)
                cordPts.append(pt)
                let delay = Double(row) * 0.16 + u * 0.35
                back(.init(kind: .glow, color: color, origin: pt, velocity: .zero, delay: delay, life: 3.2, size: 32 * scale))
                light(.init(kind: .spark, color: color, origin: pt, velocity: .zero, delay: delay, life: 3.2,
                            size: range(3.4, 5.0) * scale, twinkle: true))
            }
            // Draped warm-gold garland cord connecting the bulbs!
            stroke(points: cordPts, color: Color(red: 0.75, green: 0.66, blue: 0.46),
                   delay: Double(row) * 0.15, life: 3.3, width: 1.6 * scale, segment: 0, twinkle: false, additive: false)
        }
        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(bulbs),
                       origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.1, 0.72)),
                       velocity: CGVector(dx: 0, dy: range(4, 12) * scale),
                       delay: range(0.2, 1.0), life: range(2.4, 3.2), size: range(14, 28) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for index in 0..<count(58) {
            let crystal = index % 4 == 0
            front(.init(kind: .flake, color: .white, origin: CGPoint(x: width * unit(), y: -range(10, 120) * scale),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: height * range(0.16, 0.28)),
                        delay: range(0, 1.8), life: range(2.2, 3.0), size: (crystal ? range(5.5, 9) : range(2.2, 4.4)) * scale,
                        twinkle: crystal, spin: crystal ? range(-1.2, 1.2) : 0,
                        sway: range(8, 18) * scale, swayRate: range(1.4, 2.8), phase: range(0, 6.28)))
        }

        // Festive sparkling holiday glockenspiel motif (E5-E5-E5 - E5-G5-C5-D5-E5)!
        motif([(0.12, 1.498, 0.48), (0.28, 1.498, 0.48), (0.44, 1.498, 0.54),
               (0.76, 1.498, 0.50), (0.94, 1.782, 0.56), (1.14, 1.189, 0.52), (1.32, 1.335, 0.52), (1.52, 1.498, 0.60)])
        cue(.crystalChoir, at: 1.5, intensity: 0.36, x: width / 2, pitch: 1.2)
        haptic(.tap, at: 0.12, intensity: 0.22, sharpness: 0.92, duration: 0.03)
        haptic(.tap, at: 0.44, intensity: 0.24, sharpness: 0.94, duration: 0.03)
        haptic(.tap, at: 1.52, intensity: 0.26, sharpness: 0.94, duration: 0.03)
    }

    // MARK: - Magic (4)

    /// `crystal_aura`: mystic divination — orbiting translucent hexagonal arcane rune tiles, expanding violet-cyan
    /// energy rings, resonant crystal choir + temple gong, and pulsing mystical energy haptics.
    mutating func crystalAura() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🔮"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.66
        script.backdropColor = Color(red: 0.05, green: 0.02, blue: 0.15)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let mystic = [Color(red: 0.68, green: 0.36, blue: 1), Color(red: 0.32, green: 0.84, blue: 1),
                      Color(red: 1, green: 0.48, blue: 0.90), .white]
        vignette(at: 0.1, color: mystic[0], strength: 0.28, life: 3.4)

        back(.init(kind: .glow, color: mystic[0], origin: center, velocity: .zero, delay: 0.05, life: 3.5, size: 205 * scale))
        front(.init(kind: .glyph, color: .purple, origin: center, velocity: .zero, delay: 0.05, life: 3.45,
                    size: 102 * scale, trail: 0, beats: [0.5, 1.4, 2.3]))
        for (i, t) in [0.4, 1.0, 1.6, 2.2].enumerated() {
            light(.init(kind: .ring, color: mystic[i % mystic.count], origin: center, velocity: .zero,
                        delay: t, life: 1.2, size: 205 * scale))
            haptic(.pulse, at: t, intensity: 0.28 + Double(i % 2) * 0.08, sharpness: 0.45, duration: 0.28)
        }
        // Orbiting arcane hexagonal crystal tiles!
        for idx in 0..<count(12) {
            let angle = Double(idx) / 12.0 * 2 * .pi
            light(.init(kind: .hex, color: mystic[idx % 3], origin: center, velocity: .zero,
                        delay: 0.15 + Double(idx) * 0.06, life: 2.7, size: range(10, 16) * scale,
                        spin: idx % 2 == 0 ? 1.2 : -1.2, phase: angle,
                        motion: .orbital(center: center, startRadius: range(72, 132) * scale, radialVelocity: 4 * scale, angularVelocity: idx % 2 == 0 ? 1.0 : -0.85)))
        }
        for _ in 0..<count(72) {
            let angle = range(0, .pi * 2), reach = range(42, 168) * scale
            light(.init(kind: .spark, color: pick(mystic), origin: center, velocity: .zero,
                        delay: range(0.1, 1.9), life: range(1.4, 2.3), size: range(1.5, 3.0) * scale,
                        twinkle: true, phase: angle,
                        motion: .orbital(center: center, startRadius: reach, radialVelocity: range(-12, 18) * scale,
                                         angularVelocity: range(1.4, 2.8))))
        }
        for _ in 0..<count(24) {
            light(.init(kind: .shard, color: pick(mystic), origin: CGPoint(x: width * unit(), y: height * range(0.12, 0.85)),
                        velocity: .zero, delay: range(0.2, 2.7), life: range(0.6, 1.0),
                        size: range(4.5, 9.5) * scale, twinkle: true, spin: range(-2.5, 2.5), phase: range(0, 6.28)))
        }

        cue(.gong, at: 0.1, intensity: 0.42, x: center.x, pitch: 1.18)
        cue(.padSwell, at: 0.22, intensity: 0.46, x: center.x, pitch: 0.88)
        cue(.crystalChoir, at: 0.72, intensity: 0.56, x: center.x, pitch: 1.04)
        cue(.sparklePing, at: 1.6, intensity: 0.5, x: center.x, pitch: 1.38)
    }

    /// `magic_wand`: wand sweeps along an S-curve leaving a glowing calligraphic ribbon & stardust locked to its EXACT
    /// Bezier trajectory, culminating in a dazzling tip supernova, ascending Lydian magic motif, and wand-flick haptics.
    mutating func magicWand() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🪄"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.5
        script.backdropColor = Color(red: 0.04, green: 0.03, blue: 0.14)
        let magic = [Color(red: 1, green: 0.88, blue: 0.36), Color(red: 0.72, green: 0.50, blue: 1),
                     Color(red: 0.42, green: 0.88, blue: 1), .white]

        let sweepStart = CGPoint(x: width * 0.12, y: height * 0.68)
        let sweepEnd = CGPoint(x: width * 0.82, y: height * 0.28)
        let burstAt = 0.76
        let c1 = CGPoint(x: width * 0.32, y: height * 0.24)
        let c2 = CGPoint(x: width * 0.62, y: height * 0.52)

        func cubicPt(_ t: Double) -> CGPoint {
            let mt = 1 - t
            let x = mt * mt * mt * sweepStart.x + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * sweepEnd.x
            let y = mt * mt * mt * sweepStart.y + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * sweepEnd.y
            return CGPoint(x: x, y: y)
        }
        // Glowing calligraphic ribbon tracing the wand's EXACT cubic Bezier curve!
        let ribbonPts = (0...22).map { cubicPt(Double($0) / 22.0) }
        stroke(points: ribbonPts, color: magic[0], delay: 0.05, life: 1.7, width: 4.2 * scale, segment: 0.48, twinkle: true, additive: true)

        front(.init(kind: .glyph, color: .white, origin: sweepStart, velocity: .zero,
                    delay: 0.05, life: burstAt + 0.38, size: 78 * scale, trail: 0, spin: -0.5,
                    motion: .bezier(control1: c1, control2: c2, target: sweepEnd)))

        // Stardust trail locked accurately to the cubic Bezier path!
        for _ in 0..<count(95) {
            let u = unit()
            let base = cubicPt(u)
            let pt = CGPoint(x: base.x + range(-12, 12) * scale, y: base.y + range(-12, 12) * scale)
            light(.init(kind: .spark, color: pick(magic), origin: pt,
                        velocity: CGVector(dx: range(-35, 35) * scale, dy: range(-20, 60) * scale),
                        gravity: 40 * scale, drag: 1.2, delay: 0.06 + u * burstAt, life: range(1.1, 2.0),
                        size: range(1.6, 3.4) * scale, twinkle: true))
        }
        // Dazzling spell-cast supernova at wand tip!
        light(.init(kind: .flash, color: magic[0], origin: sweepEnd, velocity: .zero, delay: burstAt, life: 0.45, size: 170 * scale))
        light(.init(kind: .ring, color: magic[1], origin: sweepEnd, velocity: .zero, delay: burstAt, life: 0.85, size: 195 * scale))
        for index in 0..<count(38) {
            let angle = range(0, .pi * 2), speed = range(70, 250) * scale
            light(.init(kind: index % 2 == 0 ? .shard : .star, color: pick(magic), origin: sweepEnd,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: burstAt + range(0, 0.18), life: range(0.9, 1.65),
                        size: range(5, 11.5) * scale, twinkle: true, spin: range(-3, 3), phase: range(0, 6.28)))
        }

        cue(.swoosh, at: 0.08, intensity: 0.72, x: width * 0.25, pitch: 1.25)
        haptic(.swell, at: 0.08, intensity: 0.32, sharpness: 0.7, duration: 0.62)
        cue(.sparklePing, at: burstAt, intensity: 0.86, x: sweepEnd.x, pitch: 1.38)
        haptic(.thud, at: burstAt, intensity: 0.68, sharpness: 0.92, duration: 0.12)
        // Enchanted spell-cast Lydian arpeggio (C5-E5-F#5-G5-B5-C6).
        motif([(burstAt + 0.06, 1.189, 0.48), (burstAt + 0.16, 1.498, 0.52), (burstAt + 0.26, 1.682, 0.56),
               (burstAt + 0.36, 1.782, 0.58), (burstAt + 0.48, 2.245, 0.62), (burstAt + 0.62, 2.378, 0.66)], x: sweepEnd.x)
    }

    /// `ufo_beam`: complete 3-act sci-fi encounter — saucer zooms in & hovers -> neon tractor beam snaps on levitating
    /// alien orbs & humming vortex -> Act 3 saucer zips away into hyperspace!
    mutating func ufoBeam() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🛸"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.02, green: 0.06, blue: 0.10)
        let hover = CGPoint(x: width * 0.5, y: height * 0.24)
        let alien = [Color(red: 0.22, green: 1, blue: 0.62), Color(red: 0.26, green: 0.90, blue: 1),
                     Color(red: 0.72, green: 1, blue: 0.44)]
        let beamStart = 0.52
        let zipOut = 2.65
        vignette(at: beamStart, color: alien[0], strength: 0.26, life: 2.2)

        // Act 1-2: Saucer springs in and hovers.
        front(.init(kind: .glyph, color: .green, origin: CGPoint(x: -55 * scale, y: hover.y),
                    velocity: .zero, delay: 0, life: zipOut, size: 96 * scale, trail: 0,
                    sway: 10 * scale, swayRate: 3.2, bob: 6 * scale,
                    motion: .spring(target: hover, stiffness: 6.0, damping: 3.4)))
        // Act 3: Saucer blasts off to upper right in a neon warp streak!
        front(.init(kind: .glyph, color: .green, origin: hover,
                    velocity: CGVector(dx: width * 1.4, dy: -height * 0.55),
                    delay: zipOut, life: 0.65, size: 96 * scale, trail: 0, spin: -0.5))
        light(.init(kind: .comet, color: alien[1], origin: hover,
                    velocity: CGVector(dx: width * 1.5, dy: -height * 0.6),
                    delay: zipOut, life: 0.55, size: 4.5 * scale, trail: 0.22))

        light(.init(kind: .beam, color: alien[0], origin: CGPoint(x: hover.x, y: hover.y + 18 * scale),
                    velocity: CGVector(dx: 0, dy: 1), delay: beamStart, life: zipOut - beamStart,
                    size: height * 0.78, trail: 0.24, sway: 0.04, swayRate: 2.2, phase: 0))
        back(.init(kind: .glow, color: alien[0], origin: CGPoint(x: hover.x, y: height * 0.52),
                   velocity: .zero, delay: beamStart, life: zipOut - beamStart, size: 185 * scale))

        for i in 0..<5 {
            light(.init(kind: .ring, color: alien[i % 2], origin: CGPoint(x: hover.x, y: hover.y + 40 * scale),
                        velocity: CGVector(dx: 0, dy: height * 0.22), delay: beamStart + Double(i) * 0.32,
                        life: 1.35, size: 118 * scale, flip: 0.35))
        }
        for _ in 0..<count(68) {
            light(.init(kind: .spark, color: pick(alien),
                        origin: CGPoint(x: hover.x + range(-75, 75) * scale, y: height * range(0.55, 0.96)),
                        velocity: CGVector(dx: range(-18, 18) * scale, dy: -height * range(0.26, 0.44)),
                        delay: beamStart + range(0, 1.5), life: range(1.1, 1.8), size: range(1.8, 3.8) * scale, twinkle: true))
        }
        for _ in 0..<count(20) {
            front(.init(kind: .bubble, color: pick(alien),
                        origin: CGPoint(x: hover.x + range(-55, 55) * scale, y: height * range(0.6, 0.92)),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: -height * range(0.22, 0.36)),
                        delay: beamStart + range(0.1, 1.3), life: range(1.2, 1.9), size: range(5, 11) * scale))
        }

        cue(.swoosh, at: 0.06, intensity: 0.72, x: width * 0.2, pitch: 1.25)
        cue(.vortex, at: beamStart, intensity: 0.78, x: hover.x, pitch: 1.22)
        haptic(.swell, at: beamStart, intensity: 0.5, sharpness: 0.25, duration: 1.2)
        cue(.glitch, at: beamStart + 0.45, intensity: 0.56, x: hover.x, pitch: 1.12)
        cue(.swoosh, at: zipOut, intensity: 0.8, x: width * 0.78, pitch: 1.65)
        haptic(.tap, at: zipOut, intensity: 0.52, sharpness: 0.92, duration: 0.04)
    }

    /// `comet`: blazing cosmic visitor — dual cyan/gold comets + calligraphic ion-tail ribbon streak across deep space,
    /// triggering a mid-sky sonic-boom flash, cyan vignette, heavy bass drop, and sweeping cosmic haptics.
    mutating func comet() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.7
        script.backdropColor = Color(red: 0.02, green: 0.03, blue: 0.11)
        let palette = [Color(red: 0.45, green: 0.92, blue: 1), Color(red: 1, green: 0.86, blue: 0.42), .white]
        let start = CGPoint(x: -width * 0.08, y: height * 0.18)
        let vx = width * 1.15
        let vy = height * 0.48
        vignette(at: 0.35, color: palette[0], strength: 0.28, life: 1.6)

        // Glowing ion-tail ribbon tracing the comet's pass across the sky!
        let tailPts = (0...14).map { step -> CGPoint in
            let u = Double(step) / 14.0
            return CGPoint(x: start.x + vx * u * 1.12, y: start.y + vy * u * 1.12)
        }
        stroke(points: tailPts, color: palette[0], delay: 0.18, life: 1.5, width: 6.5 * scale, segment: 0.38, twinkle: true, additive: true)

        light(.init(kind: .comet, color: palette[0], origin: start, velocity: CGVector(dx: vx, dy: vy),
                    delay: 0.18, life: 1.15, size: 7.8 * scale, trail: 0.26))
        light(.init(kind: .comet, color: palette[1], origin: CGPoint(x: start.x - 10 * scale, y: start.y + 8 * scale),
                    velocity: CGVector(dx: vx * 0.96, dy: vy * 0.96), delay: 0.22, life: 1.15, size: 5.5 * scale, trail: 0.2))
        script.flashes.append(.init(time: 0.55, color: palette[0], strength: 0.34, life: 0.36))
        shake(at: 0.55, amplitude: 6.5, life: 0.3, frequency: 24)
        haptic(.swell, at: 0.14, intensity: 0.46, sharpness: 0.4, duration: 0.4)
        haptic(.thud, at: 0.55, intensity: 0.88, sharpness: 0.32, duration: 0.26)

        for _ in 0..<count(120) {
            let u = unit()
            let t = 0.22 + u * 0.95
            let pos = CGPoint(x: start.x + vx * u + range(-14, 14) * scale, y: start.y + vy * u + range(-14, 14) * scale)
            light(.init(kind: .spark, color: pick(palette), origin: pos,
                        velocity: CGVector(dx: -vx * range(0.06, 0.18) + range(-30, 30) * scale,
                                           dy: -vy * range(0.06, 0.18) + range(-20, 45) * scale),
                        drag: 1.2, delay: t, life: range(1.2, 2.2), size: range(1.4, 3.2) * scale, trail: 0.04, twinkle: true))
        }
        for _ in 0..<count(28) {
            light(.init(kind: .star, color: pick(palette), origin: CGPoint(x: width * unit(), y: height * range(0.08, 0.85)),
                        velocity: .zero, delay: range(0.3, 2.7), life: range(0.6, 1.0),
                        size: range(4, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        cue(.swoosh, at: 0.14, intensity: 0.88, x: width * 0.2, pitch: 0.86)
        cue(.bassDrop, at: 0.55, intensity: 0.86, x: width * 0.55, pitch: 1.02)
        cue(.crystalChoir, at: 0.78, intensity: 0.44, x: width * 0.75, pitch: 1.2)
    }

    // MARK: - Support (4)

    /// `standing_ovation`: theater crescendo — accelerating applause wave from solo claps into a roaring standing
    /// ovation, dual sweeping spotlights, golden bokeh, and escalating rhythmic clap haptics.
    mutating func standingOvation() {
        script.acousticSpace = .outdoor
        script.glyphs = ["👏"]  // l10n:exempt: emoji drawn as particles
        let gold = [Color(red: 1, green: 0.84, blue: 0.34), Color(red: 1, green: 0.66, blue: 0.24), .white]
        vignette(at: 0.15, color: gold[0], strength: 0.22, life: 2.9)

        for side in [-1.0, 1.0] {
            light(.init(kind: .beam, color: gold[0], origin: CGPoint(x: side < 0 ? 0 : width, y: 0),
                        velocity: CGVector(dx: -side * 0.45, dy: 0.9), delay: 0.08, life: 2.8,
                        size: height * 1.1, trail: 0.16, sway: 0.08, swayRate: 1.2, phase: side))
        }
        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(gold),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.18, 0.88)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(14, 30) * scale),
                       delay: range(0.15, 1.2), life: range(1.8, 2.6), size: range(16, 30) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for _ in 0..<max(8, count(16)) {
            let x = width * range(0.08, 0.92)
            let delay = range(0, 1.45)
            front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: x, y: height * range(0.56, 0.92)),
                        velocity: CGVector(dx: range(-16, 16) * scale, dy: -height * range(0.18, 0.30)),
                        delay: delay, life: range(1.6, 2.3), size: range(42, 60) * scale, trail: 0,
                        beats: [0.25, 0.65, 1.05]))
        }
        // Accelerating applause wave building from solo claps into crowd roar!
        let clapTimes = [0.16, 0.50, 0.78, 1.02, 1.22, 1.40, 1.56]
        for (idx, clapTime) in clapTimes.enumerated() {
            let x = width * range(0.22, 0.78)
            light(.init(kind: .ring, color: gold[idx % 2], origin: CGPoint(x: x, y: height * range(0.45, 0.72)),
                        velocity: .zero, delay: clapTime, life: 0.72, size: (110 + Double(idx) * 12) * scale))
            cue(.clap, at: clapTime, intensity: min(1.0, 0.62 + Double(idx) * 0.06), x: x, pitch: 0.92 + Double(idx) * 0.05)
            haptic(.tap, at: clapTime, intensity: min(0.9, 0.42 + Double(idx) * 0.07), sharpness: 0.8, duration: 0.04)
        }
        for _ in 0..<count(62) {
            light(.init(kind: .spark, color: pick(gold), origin: CGPoint(x: width * unit(), y: height * range(0.35, 0.95)),
                        velocity: CGVector(dx: range(-30, 30) * scale, dy: -range(60, 165) * scale),
                        delay: range(0.15, 2.0), life: range(1.0, 1.7), size: range(1.6, 3.2) * scale, twinkle: true))
        }
        for _ in 0..<count(24) {
            light(.init(kind: .star, color: pick(gold), origin: CGPoint(x: width * unit(), y: height * range(0.12, 0.72)),
                        velocity: .zero, delay: range(0.3, 2.5), life: range(0.6, 1.0),
                        size: range(5, 9.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        cue(.applause, at: 0.35, intensity: 0.9, x: width / 2, pitch: 1.0)
        cue(.applause, at: 1.15, intensity: 0.76, x: width * 0.62, pitch: 1.12)
        cue(.shimmer, at: 1.65, intensity: 0.52, x: width / 2, pitch: 1.16)
    }

    /// `flower_bouquet`: joyful floral presentation — papery tissue flutter as a vibrant bouquet blooms upward into
    /// lush drawn petals and sunlit garden bokeh, scored by a cheerful floral chime motif and gentle presentation pulse.
    mutating func flowerBouquet() {
        script.acousticSpace = .intimate
        script.glyphs = ["💐", "🌷", "🌼"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let floral = [Color(red: 1, green: 0.42, blue: 0.66), Color(red: 1, green: 0.78, blue: 0.24),
                      Color(red: 0.72, green: 0.46, blue: 1), Color(red: 0.26, green: 0.80, blue: 0.52)]
        vignette(at: 0.15, color: floral[0], strength: 0.18, life: 2.9)

        back(.init(kind: .glow, color: floral[0], origin: center, velocity: .zero, delay: 0.12, life: 3.0, size: 185 * scale))
        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(floral),
                       origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.16, 0.86)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(10, 22) * scale),
                       delay: range(0.2, 1.0), life: range(2.0, 2.9), size: range(14, 28) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        front(.init(kind: .glyph, color: .pink, origin: CGPoint(x: center.x, y: height + 30 * scale),
                    velocity: .zero, delay: 0, life: 3.25, size: 118 * scale, trail: 0, beats: [0.42],
                    motion: .spring(target: center, stiffness: 6.5, damping: 3.6)))
        light(.init(kind: .ring, color: floral[0], origin: center, velocity: .zero, delay: 0.42, life: 0.85, size: 175 * scale))
        for _ in 0..<max(6, count(12)) {
            let angle = -.pi / 2 + range(-0.85, 0.85), speed = range(180, 340) * scale
            front(.init(kind: .glyph, color: .pink, origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: height * 0.42, drag: 1.4, delay: 0.35 + range(0, 0.3), life: range(1.9, 2.6),
                        size: range(32, 48) * scale, trail: chance(0.5) ? 1 : 2, spin: range(-3, 3)))
        }
        for _ in 0..<count(92) {
            let angle = -.pi / 2 + range(-1.15, 1.15), speed = range(120, 340) * scale
            petal(at: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                  time: 0.35 + range(0, 0.35), palette: floral, gravity: height * 0.26, drag: 1.7)
        }

        // Joyous tissue-wrap flutter + floral spring bloom motif (F5-A5-C6-D6-C6)!
        cue(.flutter, at: 0.12, intensity: 0.64, x: center.x, pitch: 1.18)
        cue(.pop, at: 0.42, intensity: 0.56, x: center.x, pitch: 1.28)
        motif([(0.44, 1.587, 0.48), (0.60, 2.0, 0.52), (0.78, 2.378, 0.56), (0.98, 2.670, 0.54), (1.22, 2.378, 0.58)], x: center.x)
        haptic(.pulse, at: 0.42, intensity: 0.45, sharpness: 0.45, duration: 0.26)
        haptic(.flutter, at: 0.65, intensity: 0.24, sharpness: 0.68, duration: 0.35)
    }

    /// `get_well_soon`: soothing mint-and-sunlight comfort — warm breathing radial aura, gentle healing rings,
    /// floating tender hearts and bokeh, warm restorative acoustic melody, and reassuring breathing-pace pulse haptics.
    mutating func getWellSoon() {
        script.acousticSpace = .intimate
        script.glyphs = ["🩹"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let calm = [Color(red: 0.32, green: 0.88, blue: 0.74), Color(red: 0.62, green: 0.94, blue: 0.84),
                    Color(red: 1, green: 0.88, blue: 0.56), Color(red: 1, green: 0.66, blue: 0.76)]
        vignette(at: 0.1, color: calm[0], strength: 0.24, life: 3.5)

        back(.init(kind: .glow, color: calm[0], origin: center, velocity: .zero, delay: 0.08, life: 3.5, size: 215 * scale))
        for _ in 0..<count(14) {
            back(.init(kind: .bokeh, color: pick(calm),
                       origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.15, 0.88)),
                       velocity: CGVector(dx: range(-5, 5) * scale, dy: -range(8, 18) * scale),
                       delay: range(0.1, 1.0), life: range(2.3, 3.2), size: range(15, 30) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        front(.init(kind: .glyph, color: .mint, origin: CGPoint(x: center.x, y: center.y + 34 * scale), velocity: .zero,
                    delay: 0.08, life: 3.3, size: 92 * scale, trail: 0, beats: [0.6, 1.75],
                    motion: .spring(target: center, stiffness: 4.2, damping: 3.4)))
        light(.init(kind: .ring, color: calm[0], origin: center, velocity: .zero, delay: 0.6, life: 1.3, size: 190 * scale))
        light(.init(kind: .ring, color: calm[2], origin: center, velocity: .zero, delay: 1.75, life: 1.3, size: 190 * scale))

        for _ in 0..<count(26) {
            front(.init(kind: .heart, color: pick([calm[0], calm[3]]),
                        origin: CGPoint(x: width * range(0.14, 0.86), y: height * range(0.45, 0.92)),
                        velocity: CGVector(dx: range(-12, 12) * scale, dy: -height * range(0.12, 0.22)),
                        delay: range(0.15, 1.9), life: range(1.8, 2.5), size: range(12, 22) * scale,
                        twinkle: chance(0.35), sway: range(8, 16) * scale, swayRate: range(1.5, 2.8), phase: range(0, 6.28)))
        }
        for _ in 0..<count(55) {
            light(.init(kind: .spark, color: pick(calm), origin: CGPoint(x: width * unit(), y: height * range(0.15, 0.88)),
                        velocity: CGVector(dx: range(-10, 10) * scale, dy: -range(15, 42) * scale),
                        delay: range(0.1, 2.2), life: range(1.2, 2.0), size: range(1.4, 2.8) * scale, twinkle: true))
        }

        // Soothing warm restorative major-7th melody (F4-G4-A4-C5-A4-G4) + slow breathing pulse haptics!
        cue(.padSwell, at: 0.12, intensity: 0.44, x: center.x, pitch: 0.891)
        motif([(0.26, 0.794, 0.42), (0.62, 0.891, 0.44), (0.98, 1.0, 0.48),
               (1.40, 1.189, 0.50), (1.84, 1.0, 0.46), (2.28, 0.891, 0.42)], x: center.x)
        haptic(.pulse, at: 0.6, intensity: 0.26, sharpness: 0.12, duration: 0.52)
        haptic(.pulse, at: 1.75, intensity: 0.24, sharpness: 0.12, duration: 0.55)
    }

    /// `graduation_caps`: commencement climax — brief anticipation breath -> mortarboards soar skyward with golden
    /// tassel stroke arcs, dual confetti cannons, proud commencement bells & ascending chord motif, and stadium cheer.
    mutating func graduationCaps() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🎓"]  // l10n:exempt: emoji drawn as particles
        let grad = [Color(red: 1, green: 0.82, blue: 0.26), Color(red: 0.22, green: 0.52, blue: 0.96),
                    Color(red: 1, green: 0.94, blue: 0.62), .white]
        let tossAt = 0.22
        haptic(.swell, at: 0.02, intensity: 0.34, sharpness: 0.45, duration: 0.2)

        for _ in 0..<max(9, count(18)) {
            let x = width * range(0.10, 0.90)
            front(.init(kind: .glyph, color: .indigo, origin: CGPoint(x: x, y: height + 25 * scale),
                        velocity: CGVector(dx: range(-85, 85) * scale, dy: -height * range(0.84, 1.18)),
                        gravity: height * 0.95, drag: 0.45, delay: tossAt + range(0, 0.85), life: range(2.0, 2.8),
                        size: range(44, 68) * scale, trail: 0, spin: range(-4.5, 4.5), phase: range(0, 6.28)))
        }
        // Golden tassel celebration arcs soaring upward!
        for idx in 0..<3 {
            var pts: [CGPoint] = []
            let sx = width * (0.2 + Double(idx) * 0.3)
            for step in 0...12 {
                let u = Double(step) / 12.0
                pts.append(CGPoint(x: sx + (Double(idx) - 1) * 55 * scale * u,
                                   y: height * (0.94 - 0.65 * sin(u * .pi * 0.72))))
            }
            stroke(points: pts, color: grad[0], delay: tossAt + Double(idx) * 0.08, life: 1.4,
                   width: 3.2 * scale, segment: 0.42, twinkle: true, additive: true)
        }
        for corner in [0.0, 1.0] {
            let origin = CGPoint(x: width * corner, y: height * 0.94)
            cue(.cannon, at: tossAt + 0.14 + corner * 0.16, intensity: 0.82, x: origin.x, pitch: corner == 0 ? 0.95 : 1.08)
            haptic(.thud, at: tossAt + 0.14 + corner * 0.16, intensity: 0.78, sharpness: 0.62, duration: 0.12)
            for _ in 0..<count(50) {
                let angle = -.pi / 2 + (corner == 0 ? 1 : -1) * range(0.18, 0.65)
                let speed = range(0.68, 1.02) * height
                confetti(at: origin, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                         time: tossAt + 0.14 + range(0, 0.25), palette: grad, gravity: height * 0.52, drag: 1.75)
            }
        }
        for _ in 0..<count(24) {
            light(.init(kind: .star, color: grad[0], origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.65)),
                        velocity: .zero, delay: range(0.4, 2.5), life: range(0.6, 1.0),
                        size: range(5, 9.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        // Proud commencement bell + Pomp-inspired ascending triad + cheering applause!
        cue(.flutter, at: tossAt, intensity: 0.6, x: width / 2, pitch: 0.92)
        cue(.bell, at: tossAt + 0.04, intensity: 0.72, x: width * 0.35, pitch: 1.0)
        motif([(0.34, 1.335, 0.54), (0.56, 1.498, 0.58), (0.78, 1.682, 0.62), (1.02, 2.0, 0.68)], x: width / 2)
        cue(.applause, at: 0.68, intensity: 0.74, x: width / 2, pitch: 1.04)
        cue(.bell, at: 1.35, intensity: 0.58, x: width * 0.68, pitch: 1.25)
    }
}
