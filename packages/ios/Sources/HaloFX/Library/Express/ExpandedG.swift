import Foundation

/// iOS-first expansion, Wave A (docs/effects/expansion/HALO_EFFECTS_EXPANSION_PLAN.md): nine effects built on the
/// advanced-effects techniques (combustion fire, billow smoke, gliding plates, beam-lit dust, foil and paper sheets).
/// iOS only until the web port; their random draw order is part of the contract that port must match.
extension EffectStage {
    /// A polyline that appears at once instead of tracing itself in: strokes draw their path over the first 42% of their
    /// life, so the real path is padded to the first 5% of the point list (the rest repeats its end point).
    func solid(_ points: [CGPoint]) -> [CGPoint] {
        guard let last = points.last else { return points }
        return points + Array(repeating: last, count: points.count * 19)
    }

    /// `blow_candles`: a row of birthday candles flickering on a dark table; a breath sweeps across and puts them out one
    /// by one, each wick trailing a curl of smoke, then a soft burst of gold sparkles and paper confetti for the wish.
    mutating func blowCandles() {
        script.acousticSpace = .intimate
        script.backdrop = 0.7
        script.backdropColor = EffectColor(red: 0.07, green: 0.04, blue: 0.06)
        let flameColors = [EffectColor(red: 1, green: 0.62, blue: 0.16), EffectColor(red: 1, green: 0.84, blue: 0.4)]
        let wax = [EffectColor(red: 0.98, green: 0.72, blue: 0.8), EffectColor(red: 0.62, green: 0.82, blue: 0.98),
                   EffectColor(red: 0.98, green: 0.9, blue: 0.56), EffectColor(red: 0.7, green: 0.92, blue: 0.74)]
        let candles = 5
        let baseY = height * 0.66
        let blow = 1.2
        vignette(at: 0.05, color: flameColors[0], strength: 0.26, life: blow + 0.4)
        for index in 0..<candles {
            let x = width * (0.22 + 0.14 * Double(index))
            let top = baseY - range(70, 92) * scale
            let out = blow + 0.11 * Double(index)
            stroke(points: solid([CGPoint(x: x, y: baseY), CGPoint(x: x, y: top)]), color: pick(wax), delay: 0.02,
                   life: 3.4, width: 11 * scale, twinkle: false, additive: false)
            back(.init(kind: .glow, color: flameColors[0], origin: CGPoint(x: x, y: top - 14 * scale), velocity: .zero,
                       delay: 0.04, life: out, size: 70 * scale))
            // A candle flame is a column of short-lived tongues, so it flickers instead of hanging still.
            for _ in 0..<count(9) {
                let start = range(0.02, out - 0.3)
                light(.init(kind: .flame, color: pick(flameColors), origin: CGPoint(x: x + range(-1.5, 1.5) * scale, y: top - 6 * scale),
                            velocity: EffectVector(dx: range(-3, 3) * scale, dy: -range(8, 16) * scale), drag: 1.6,
                            delay: start, life: min(range(0.45, 0.7), out - start), size: range(13, 18) * scale,
                            sway: range(1, 2.5) * scale, swayRate: range(6, 9), phase: range(0, 6.28)))
            }
            // Blown out: a thin curl of smoke rises from the wick.
            for _ in 0..<count(4) {
                back(.init(kind: .smoke, color: EffectColor(white: 0.62), origin: CGPoint(x: x, y: top - 8 * scale),
                           velocity: EffectVector(dx: range(4, 14) * scale, dy: -range(40, 70) * scale), drag: 0.5,
                           delay: out + range(0, 0.25), life: range(1.4, 2.0), size: range(14, 24) * scale,
                           sway: range(6, 14) * scale, swayRate: range(1.4, 2.2), phase: range(0, 6.28)))
            }
        }
        // The breath: a few faint wind lines sweeping across the flames.
        for line in 0..<3 {
            let y = baseY - range(80, 120) * scale + Double(line) * 10 * scale
            stroke(points: [CGPoint(x: -20 * scale, y: y), CGPoint(x: width * 0.5, y: y - 6 * scale), CGPoint(x: width + 20 * scale, y: y)],
                   color: EffectColor.white.opacity(0.5), delay: blow - 0.18 + 0.05 * Double(line), life: 0.9, width: 1.6 * scale, segment: 0.35)
        }
        // The wish: gold sparkles and confetti once the last flame is out.
        let wish = blow + 0.11 * Double(candles) + 0.15
        let gold = [EffectColor(red: 1, green: 0.84, blue: 0.36), EffectColor(red: 1, green: 0.95, blue: 0.7), .white]
        for _ in 0..<count(46) {
            let angle = range(-.pi * 0.95, -.pi * 0.05)
            let speed = range(120, 260) * scale
            light(.init(kind: .spark, color: pick(gold), origin: CGPoint(x: width / 2, y: baseY - 110 * scale),
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 140 * scale, drag: 1.2,
                        delay: wish + range(0, 0.12), life: range(0.9, 1.5), size: range(1.6, 3.2) * scale, trail: 0.05, twinkle: true))
        }
        let paper = [EffectColor(red: 0.98, green: 0.72, blue: 0.8), EffectColor(red: 0.62, green: 0.82, blue: 0.98),
                     EffectColor(red: 1, green: 0.86, blue: 0.4), EffectColor(red: 0.7, green: 0.92, blue: 0.74)]
        for _ in 0..<count(34) {
            confetti(at: CGPoint(x: width * range(0.1, 0.9), y: -height * range(0.02, 0.12)),
                     velocity: EffectVector(dx: range(-30, 30) * scale, dy: range(40, 110) * scale),
                     time: wish + range(0.05, 0.5), palette: paper, gravity: 90 * scale, drag: 1.1)
        }
        cue(.fire, at: 0.04, intensity: 0.34, x: width / 2, pitch: 1.2)
        cue(.breeze, at: blow - 0.15, intensity: 0.62, x: width * 0.3, pitch: 1.1)
        cue(.sparklePing, at: wish, intensity: 0.74, x: width / 2, pitch: 1.1)
        motif([(wish + 0.12, 1.0, 0.46), (wish + 0.3, 1.26, 0.48), (wish + 0.48, 1.5, 0.5), (wish + 0.7, 2.0, 0.52)], kind: .bell)
        haptic(.swell, at: blow - 0.1, intensity: 0.3, sharpness: 0.2, duration: 0.6)
        haptic(.tap, at: wish, intensity: 0.5, sharpness: 0.7, duration: 0.04)
        script.assignMaterial([.flame], .combustion)
        script.assignMaterial([.smoke], .billow)
        script.assignSheetMaterials()
    }

    /// `baby_arrival`: a soft nursery dawn — pastel balloons drift up, tiny footprints patter across the bottom of the
    /// screen, the bottle bobs in the middle, and a gentle rattle shake chimes over a lullaby.
    mutating func babyArrival() {
        script.acousticSpace = .studio
        script.glyphs = ["🍼"]  // l10n:exempt: emoji drawn as particles
        let pastel = [EffectColor(red: 0.98, green: 0.76, blue: 0.84), EffectColor(red: 0.7, green: 0.84, blue: 0.99),
                      EffectColor(red: 0.99, green: 0.93, blue: 0.66), EffectColor(red: 0.76, green: 0.93, blue: 0.82),
                      EffectColor(red: 0.86, green: 0.78, blue: 0.98)]
        vignette(at: 0.05, color: pastel[0], strength: 0.2, life: 3.4)
        back(.init(kind: .glow, color: pastel[2], origin: CGPoint(x: width / 2, y: height * 0.42), velocity: .zero,
                   delay: 0.05, life: 3.3, size: 210 * scale))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: width / 2, y: height * 0.42), velocity: .zero, delay: 0.1,
                    life: 3.0, size: 92 * scale, trail: 0, sway: 6 * scale, swayRate: 2.2, beats: [0.3, 0.42, 0.54], bob: 5 * scale))
        for _ in 0..<count(16) {
            front(.init(kind: .balloon, color: pick(pastel),
                        origin: CGPoint(x: width * range(0.06, 0.94), y: height + range(20, 120) * scale),
                        velocity: EffectVector(dx: range(-10, 10) * scale, dy: -range(140, 230) * scale),
                        delay: range(0, 1.4), life: range(2.6, 3.4), size: range(26, 40) * scale,
                        sway: range(8, 18) * scale, swayRate: range(1.2, 2.0), phase: range(0, 6.28)))
        }
        // Tiny footprints: left and right in turn, pattering across the bottom.
        let steps = 12
        let walkY = height * 0.86
        for step in 0..<steps {
            let x = width * (0.08 + 0.84 * Double(step) / Double(steps - 1))
            let side = step % 2 == 0 ? -1.0 : 1.0
            let foot = CGPoint(x: x, y: walkY + side * 9 * scale)
            let time = 0.35 + 0.16 * Double(step)
            let tint = pick([pastel[0], pastel[1]])
            front(.init(kind: .confetti, color: tint, origin: foot, velocity: .zero, delay: time, life: 1.7,
                        size: range(11, 12.5) * scale, trail: 1, flip: 0.0001))
            for toe in 0..<3 {
                front(.init(kind: .confetti, color: tint,
                            origin: CGPoint(x: foot.x + 10 * scale, y: foot.y + (Double(toe) - 1) * 4.6 * scale),
                            velocity: .zero, delay: time + 0.04, life: 1.66, size: 3.8 * scale, trail: 1, flip: 0.0001))
            }
        }
        for _ in 0..<count(22) {
            front(.init(kind: .star, color: pick([.white, pastel[2], pastel[4]]),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.12, 0.7)),
                        velocity: EffectVector(dx: 0, dy: -range(6, 18) * scale), delay: range(0.2, 2.6),
                        life: range(0.6, 1.0), size: range(3, 6) * scale, spin: range(-1, 1), phase: range(0, 6.28)))
        }
        cue(.sparklePing, at: 0.12, intensity: 0.5, x: width / 2, pitch: 1.4)
        for (index, time) in [0.3, 0.42, 0.54].enumerated() {
            cue(.windChime, at: time, intensity: 0.42, x: width / 2, pitch: 1.6 + 0.12 * Double(index))
            haptic(.tap, at: time, intensity: 0.22, sharpness: 0.85, duration: 0.03)
        }
        motif([(0.8, 1.335, 0.36), (1.2, 1.189, 0.36), (1.6, 1.0, 0.38), (2.0, 1.189, 0.36), (2.4, 1.0, 0.34)], kind: .lullaby)
    }

    /// `paper_cranes`: pastel paper cranes gliding down on folded wings, swaying and banking like real falling sheets,
    /// with two swans drifting past and a soft harp line.
    mutating func paperCranes() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🦢"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.18
        script.backdropColor = EffectColor(red: 0.22, green: 0.12, blue: 0.2)
        let paper = [EffectColor(red: 0.99, green: 0.74, blue: 0.82), EffectColor(red: 0.98, green: 0.9, blue: 0.94),
                     EffectColor(red: 0.78, green: 0.86, blue: 0.99), EffectColor(red: 0.99, green: 0.86, blue: 0.66)]
        vignette(at: 0.06, color: paper[0], strength: 0.2, life: 3.6)
        for index in 0..<count(28) {
            let crane = EffectScript.Particle(
                kind: .confetti, color: pick(paper),
                origin: CGPoint(x: width * range(-0.05, 1.05), y: -height * range(0.02, 0.3)),
                velocity: EffectVector(dx: range(-18, 18) * scale, dy: height * range(0.26, 0.34)), delay: range(0, 1.8),
                life: range(2.6, 3.3), size: range(18, 27) * scale, trail: 3, spin: range(-2, 2), flip: range(0.6, 1.2),
                sway: range(10, 20) * scale, swayRate: range(1.4, 2.4), phase: range(0, 6.28),
                motion: .wave(amplitude: range(18, 34) * scale, frequency: range(1.6, 2.6)))
            front(crane.fallingPlate(flutter: index % 4 != 0, plate: .leaf))
        }
        // Two swans gliding across, mirrored to face the way they move.
        for (index, y) in [0.3, 0.58].enumerated() {
            let dir = index == 0 ? 1.0 : -1.0
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: dir > 0 ? -50 * scale : width + 50 * scale, y: height * y),
                        velocity: EffectVector(dx: dir * width * range(0.3, 0.38), dy: 0), delay: 0.2 + 0.5 * Double(index),
                        life: 3.2, size: 58 * scale, trail: 0, flip: -dir, phase: range(0, 6.28), bob: 6 * scale,
                        motion: .wave(amplitude: 6 * scale, frequency: 2.4)))
        }
        cue(.flutter, at: 0.1, intensity: 0.48, x: width * 0.4, pitch: 1.1)
        cue(.flutter, at: 1.1, intensity: 0.4, x: width * 0.6, pitch: 1.24)
        motif([(0.3, 1.0, 0.36), (0.62, 1.26, 0.38), (0.94, 1.5, 0.4), (1.3, 1.335, 0.38), (1.7, 1.0, 0.36)], kind: .harp)
        haptic(.flutter, at: 0.12, intensity: 0.16, sharpness: 0.6, duration: 0.4)
        haptic(.flutter, at: 1.12, intensity: 0.14, sharpness: 0.6, duration: 0.4)
        script.assignMaterial([.confetti], .paper)
    }

    /// `sun_after_rain`: grey rain eases off to a last few drips while the clouds part, warm sunbeams break through and
    /// light the motes in the clearing air, and the motif turns from minor to major.
    mutating func sunAfterRain() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.32
        script.backdropColor = EffectColor(red: 0.12, green: 0.15, blue: 0.22)
        script.backdropHoldEnd = 1.6
        let clear = 1.3
        let sun = CGPoint(x: width * 0.66, y: -height * 0.04)
        let warm = [EffectColor(red: 1, green: 0.86, blue: 0.5), EffectColor(red: 1, green: 0.74, blue: 0.34)]
        vignette(at: 0.05, color: EffectColor(red: 0.2, green: 0.3, blue: 0.46), strength: 0.24, life: clear + 0.3)
        vignette(at: clear, color: warm[1], strength: 0.24, life: 2.4)
        // Clouds part: the left bank drifts left, the right bank right.
        for _ in 0..<count(12) {
            let x = width * range(-0.05, 1.05)
            let away = x < width * 0.6 ? -1.0 : 1.0
            back(.init(kind: .smoke, color: EffectColor(red: 0.42, green: 0.46, blue: 0.56), origin: CGPoint(x: x, y: height * range(-0.02, 0.14)),
                       velocity: EffectVector(dx: away * range(50, 90) * scale, dy: -range(2, 8) * scale), delay: range(0, 0.4),
                       life: range(3.0, 3.6), size: range(70, 110) * scale, phase: range(0, 6.28)))
        }
        // Rain thins out: most drops early, a handful of late drips.
        for _ in 0..<count(110) {
            let speed = height * range(1.1, 1.45)
            let t = pow(unit(), 1.8) * (clear + 0.6)
            front(.init(kind: .drop, color: EffectColor(red: 0.8, green: 0.88, blue: 1).opacity(range(0.5, 0.85)),
                        origin: CGPoint(x: width * range(-0.05, 1.1), y: -height * range(0.02, 0.15)),
                        velocity: EffectVector(dx: -speed * 0.08, dy: speed), delay: t, life: range(0.7, 0.95),
                        size: range(1.1, 2.0) * scale, trail: range(0.05, 0.08)))
        }
        // Sunbeams fan down from behind the clouds.
        let angles = [1.72, 1.92, 2.12]
        for (index, angle) in angles.enumerated() {
            back(.init(kind: .beam, color: warm[index % 2], origin: sun, velocity: .zero, delay: clear + 0.12 * Double(index),
                       life: 3.4 - clear, size: height * 1.05, trail: 0.09, spin: 0.015, phase: angle))
        }
        back(.init(kind: .glow, color: warm[0], origin: CGPoint(x: sun.x, y: sun.y + 40 * scale), velocity: .zero,
                   delay: clear - 0.1, life: 3.5 - clear, size: 260 * scale))
        for _ in 0..<count(60) {
            light(.init(kind: .spark, color: pick([warm[0], .white]),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.1, 0.9)),
                        velocity: EffectVector(dx: range(-8, 8) * scale, dy: -range(4, 16) * scale), drag: 0.6,
                        delay: clear + range(0, 1.2), life: range(1.2, 1.9), size: range(1.4, 2.8) * scale, twinkle: true))
        }
        script.lights = angles.enumerated().map { index, angle in
            .init(origin: sun, angle: angle, spin: 0.015, spread: 0.09, reach: height * 1.05,
                  start: clear + 0.12 * Double(index), life: 3.4 - clear)
        }
        cue(.rain, at: 0, intensity: 0.5, x: width / 2, pitch: 1.0)
        motif([(0.3, 1.189, 0.3), (0.7, 1.0, 0.3), (1.1, 0.891, 0.3)], kind: .notePluck)
        cue(.padSwell, at: clear, intensity: 0.5, x: sun.x, pitch: 1.0)
        motif([(clear + 0.2, 1.0, 0.4), (clear + 0.45, 1.26, 0.42), (clear + 0.7, 1.5, 0.44), (clear + 1.0, 2.0, 0.46)], kind: .harp)
        haptic(.flutter, at: 0.2, intensity: 0.12, sharpness: 0.7, duration: 0.3)
        haptic(.swell, at: clear, intensity: 0.24, sharpness: 0.2, duration: 0.7)
        script.assignMaterial([.spark], .dust)
    }

    /// `morning_fog`: banks of soft fog roll in from both sides and hang low; the sun brightens behind them, the fog
    /// thins, and pale rays reach through the clearing mist.
    mutating func morningFog() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.46
        script.backdropColor = EffectColor(red: 0.2, green: 0.25, blue: 0.33)
        let mist = [EffectColor(white: 0.82), EffectColor(red: 0.84, green: 0.88, blue: 0.94)]
        let sun = CGPoint(x: width * 0.5, y: height * 0.3)
        let lift = 1.7
        back(.init(kind: .glow, color: EffectColor(red: 1, green: 0.9, blue: 0.7), origin: sun, velocity: .zero,
                   delay: 0.6, life: 3.4, size: 250 * scale))
        // Fog banks rolling in from the left and the right, low and slow.
        for index in 0..<count(30) {
            let fromLeft = index % 2 == 0
            let y = height * range(0.35, 0.95)
            back(.init(kind: .smoke, color: pick(mist),
                       origin: CGPoint(x: fromLeft ? -range(40, 160) * scale : width + range(40, 160) * scale, y: y),
                       velocity: EffectVector(dx: (fromLeft ? 1 : -1) * range(70, 130) * scale, dy: -range(0, 6) * scale), drag: 0.35,
                       delay: range(0, 1.0), life: range(2.6, 3.6), size: range(80, 140) * scale,
                       sway: range(6, 14) * scale, swayRate: range(0.4, 0.8), phase: range(0, 6.28)))
        }
        // Pale rays reach through as it clears.
        for index in 0..<4 {
            let angle = .pi / 2 + (Double(index) - 1.5) * 0.32
            back(.init(kind: .beam, color: EffectColor(red: 1, green: 0.94, blue: 0.8), origin: sun, velocity: .zero,
                       delay: lift + 0.1 * Double(index), life: 4.6 - lift, size: height * 0.8, trail: 0.07, spin: 0.01, phase: angle))
        }
        for _ in 0..<count(40) {
            light(.init(kind: .spark, color: .white, origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.3, 0.95)),
                        velocity: EffectVector(dx: range(-6, 6) * scale, dy: -range(3, 10) * scale), drag: 0.5,
                        delay: lift + range(0, 1.2), life: range(1.4, 2.2), size: range(1.2, 2.4) * scale, twinkle: true))
        }
        script.lights = (0..<4).map { index in
            .init(origin: sun, angle: .pi / 2 + (Double(index) - 1.5) * 0.32, spin: 0.01, spread: 0.07, reach: height * 0.8,
                  start: lift + 0.1 * Double(index), life: 4.6 - lift)
        }
        cue(.breeze, at: 0.05, intensity: 0.4, x: width * 0.2, pitch: 0.8)
        cue(.breeze, at: 0.35, intensity: 0.36, x: width * 0.8, pitch: 0.86)
        cue(.padSwell, at: lift, intensity: 0.44, x: sun.x, pitch: 0.9)
        motif([(lift + 0.2, 1.5, 0.3), (lift + 0.6, 1.335, 0.3), (lift + 1.0, 2.0, 0.32)], kind: .windChime)
        haptic(.swell, at: 0.3, intensity: 0.1, sharpness: 0.1, duration: 0.8)
        haptic(.swell, at: lift, intensity: 0.14, sharpness: 0.15, duration: 0.7)
        // Plain soft puffs, not billow smoke: billow darkens in Light Mode so chimney smoke shows, which turns fog into smog.
        script.assignMaterial([.spark], .dust)
    }

    /// `genie_lamp`: a golden lamp glints as it is rubbed, violet smoke pours from the spout and spirals upward, and the
    /// genie appears at the top of the plume in a burst of wishes.
    mutating func genieLamp() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🧞"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.6
        script.backdropColor = EffectColor(red: 0.08, green: 0.03, blue: 0.14)
        let gold = EffectColor(red: 1, green: 0.8, blue: 0.3)
        let deep = EffectColor(red: 0.82, green: 0.58, blue: 0.16)
        let lamp = CGPoint(x: width * 0.46, y: height * 0.78)
        let spout = CGPoint(x: lamp.x + 62 * scale, y: lamp.y - 22 * scale)
        let appear = 1.65
        let s = scale
        // The lamp: a squat body, a spout, a handle and a lid, all in gold.
        var body: [CGPoint] = []
        for step in 0...24 {
            let a = Double(step) / 24 * 2 * .pi
            body.append(CGPoint(x: lamp.x + cos(a) * 48 * s, y: lamp.y + sin(a) * 20 * s))
        }
        stroke(points: solid(body), color: gold, delay: 0.02, life: 4.6, width: 6 * s, twinkle: false, additive: false)
        stroke(points: solid([CGPoint(x: lamp.x + 40 * s, y: lamp.y - 6 * s), CGPoint(x: lamp.x + 58 * s, y: lamp.y - 14 * s), spout]),
               color: gold, delay: 0.02, life: 4.6, width: 6 * s, twinkle: false, additive: false)
        stroke(points: solid([CGPoint(x: lamp.x - 46 * s, y: lamp.y - 6 * s), CGPoint(x: lamp.x - 66 * s, y: lamp.y - 16 * s),
                              CGPoint(x: lamp.x - 64 * s, y: lamp.y + 6 * s), CGPoint(x: lamp.x - 44 * s, y: lamp.y + 6 * s)]),
               color: deep, delay: 0.02, life: 4.6, width: 4 * s, twinkle: false, additive: false)
        stroke(points: solid([CGPoint(x: lamp.x - 14 * s, y: lamp.y - 20 * s), CGPoint(x: lamp.x, y: lamp.y - 34 * s),
                              CGPoint(x: lamp.x + 14 * s, y: lamp.y - 20 * s)]),
               color: deep, delay: 0.02, life: 4.6, width: 5 * s, twinkle: false, additive: false)
        back(.init(kind: .glow, color: gold, origin: lamp, velocity: .zero, delay: 0.05, life: 4.4, size: 150 * s))
        // Rubbing: three glints travel along the body.
        for (index, time) in [0.2, 0.45, 0.7].enumerated() {
            front(.init(kind: .star, color: .white, origin: CGPoint(x: lamp.x + (Double(index) - 1) * 26 * s, y: lamp.y - 12 * s),
                        velocity: .zero, delay: time, life: 0.45, size: 9 * s, spin: 1.2, phase: range(0, 6.28)))
        }
        // Smoke pours from the spout and spirals up into a column.
        let smoke = [EffectColor(red: 0.62, green: 0.42, blue: 0.92), EffectColor(red: 0.42, green: 0.72, blue: 0.92), EffectColor(red: 0.8, green: 0.6, blue: 0.98)]
        for _ in 0..<count(34) {
            let rise = range(0, 1)
            back(.init(kind: .smoke, color: pick(smoke),
                       origin: CGPoint(x: spout.x - rise * 60 * s, y: spout.y - rise * height * 0.36),
                       velocity: EffectVector(dx: range(-18, 18) * s, dy: -range(40, 80) * s), drag: 0.6,
                       delay: 0.75 + rise * 0.8 + range(0, 0.15), life: range(1.6, 2.6), size: range(34, 64) * s,
                       sway: range(14, 30) * s, swayRate: range(1.4, 2.4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(30) {
            light(.init(kind: .spark, color: pick(smoke + [gold]), origin: CGPoint(x: spout.x - 30 * s, y: spout.y - height * 0.2),
                        velocity: .zero, delay: range(0.8, 1.6), life: range(1.0, 1.6), size: range(1.6, 3) * s, twinkle: true,
                        phase: range(0, 6.28),
                        motion: .orbital(center: CGPoint(x: spout.x - 30 * s, y: spout.y - height * 0.2), startRadius: range(20, 50) * s,
                                         radialVelocity: range(30, 60) * s, angularVelocity: range(2.6, 4.0))))
        }
        // The genie appears above the plume, with a burst of wishes.
        let top = CGPoint(x: spout.x - 50 * s, y: height * 0.3)
        front(.init(kind: .glyph, color: .white, origin: top, velocity: .zero, delay: appear, life: 2.8, size: 110 * s,
                    trail: 0, beats: [0.05, 0.6], bob: 6 * s))
        flash(at: appear, color: smoke[0], strength: 0.16, life: 0.3)
        for _ in 0..<count(44) {
            let angle = range(0, 2 * .pi)
            let speed = range(90, 230) * s
            light(.init(kind: .star, color: pick([gold, .white, smoke[1]]), origin: top,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 40 * s, drag: 1.4,
                        delay: appear + range(0, 0.1), life: range(0.9, 1.5), size: range(3, 6) * s, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 0.2, intensity: 0.4, x: lamp.x, pitch: 1.2)
        cue(.shimmer, at: 0.45, intensity: 0.44, x: lamp.x, pitch: 1.35)
        cue(.shimmer, at: 0.7, intensity: 0.48, x: lamp.x, pitch: 1.5)
        cue(.vortex, at: 0.8, intensity: 0.5, x: spout.x, pitch: 0.9)
        cue(.sparklePing, at: appear, intensity: 0.78, x: top.x, pitch: 1.0)
        motif([(appear + 0.15, 1.0, 0.44), (appear + 0.35, 1.189, 0.46), (appear + 0.55, 1.498, 0.48), (appear + 0.8, 2.0, 0.5)],
              kind: .harp, x: top.x)
        for time in [0.2, 0.45, 0.7] { haptic(.tap, at: time, intensity: 0.24, sharpness: 0.8, duration: 0.03) }
        haptic(.swell, at: 0.8, intensity: 0.22, sharpness: 0.3, duration: 0.7)
        haptic(.tap, at: appear, intensity: 0.56, sharpness: 0.6, duration: 0.05)
        script.assignMaterial([.smoke], .billow)
    }

    /// `lighthouse`: a lighthouse on a night shore, its lantern beam turning slowly through drifting sea mist and lighting
    /// the motes it passes; calm swells roll in below and a low horn sounds across the water.
    mutating func lighthouse() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.66
        script.backdropColor = EffectColor(red: 0.02, green: 0.05, blue: 0.12)
        let s = scale
        let base = CGPoint(x: width * 0.26, y: height * 0.84)
        let lantern = CGPoint(x: base.x, y: base.y - 210 * s)
        let beamColor = EffectColor(red: 1, green: 0.94, blue: 0.72)
        // Faint stars.
        for _ in 0..<count(26) {
            light(.init(kind: .spark, color: EffectColor(red: 0.86, green: 0.9, blue: 1),
                        origin: CGPoint(x: width * unit(), y: height * range(0.03, 0.5)), velocity: .zero,
                        delay: range(0, 0.5), life: range(3.2, 4.0), size: range(0.6, 1.3) * s, twinkle: true))
        }
        // The tower: a tapering white column with red bands, and the lantern room on top.
        for (index, band) in [(0.0, 0.25), (0.25, 0.5), (0.5, 0.75), (0.75, 1.0)].enumerated() {
            let y0 = base.y - band.0 * 190 * s, y1 = base.y - band.1 * 190 * s
            stroke(points: solid([CGPoint(x: base.x, y: y0), CGPoint(x: base.x, y: y1)]),
                   color: index % 2 == 0 ? EffectColor(white: 0.92) : EffectColor(red: 0.86, green: 0.24, blue: 0.22), delay: 0.02, life: 4.5,
                   width: (30 - 8 * (band.0 + band.1) / 2) * s, twinkle: false, additive: false)
        }
        stroke(points: solid([CGPoint(x: lantern.x - 16 * s, y: lantern.y - 14 * s), CGPoint(x: lantern.x, y: lantern.y - 26 * s),
                              CGPoint(x: lantern.x + 16 * s, y: lantern.y - 14 * s)]),
               color: EffectColor(white: 0.3), delay: 0.02, life: 4.5, width: 5 * s, twinkle: false, additive: false)
        back(.init(kind: .glow, color: beamColor, origin: lantern, velocity: .zero, delay: 0.1, life: 4.4, size: 90 * s))
        // Two opposed beams turning together, about one revolution every five seconds.
        let spin = 1.25
        let start = range(-0.5, -0.2)
        for offset in [0.0, Double.pi] {
            back(.init(kind: .beam, color: beamColor, origin: lantern, velocity: .zero, delay: 0.25, life: 4.3,
                       size: width * 1.4, trail: 0.11, spin: spin, phase: start + offset))
        }
        script.lights = [0.0, Double.pi].map { offset in
            .init(origin: lantern, angle: start + offset, spin: spin, spread: 0.11, reach: width * 1.4, start: 0.25, life: 4.3)
        }
        // Sea mist drifting low, and dust in the air that only shows where a beam passes through it.
        for _ in 0..<count(12) {
            back(.init(kind: .smoke, color: EffectColor(red: 0.46, green: 0.54, blue: 0.66),
                       origin: CGPoint(x: width * range(-0.1, 1.1), y: height * range(0.62, 0.86)),
                       velocity: EffectVector(dx: range(12, 28) * s, dy: -range(0, 4) * s), delay: range(0, 0.6),
                       life: range(3.4, 4.2), size: range(70, 120) * s, phase: range(0, 6.28)))
        }
        for _ in 0..<count(130) {
            light(.init(kind: .spark, color: beamColor, origin: CGPoint(x: width * range(0, 1), y: height * range(0.05, 0.8)),
                        velocity: EffectVector(dx: range(4, 14) * s, dy: range(-6, 6) * s), drag: 0.3, delay: range(0, 0.6),
                        life: range(3.4, 4.2), size: range(1.4, 2.6) * s))
        }
        // Calm swells rolling in below the tower.
        for row in 0..<4 {
            let y = height * (0.88 + 0.03 * Double(row))
            var wave: [CGPoint] = []
            let phase = range(0, 6.28)
            for step in 0...16 {
                let x = width * Double(step) / 16
                wave.append(CGPoint(x: x, y: y + sin(Double(step) * 0.9 + phase) * 4 * s))
            }
            stroke(points: wave, color: EffectColor(red: 0.36, green: 0.56, blue: 0.82).opacity(0.7), delay: 0.2 + 0.5 * Double(row),
                   life: 2.6, width: 2 * s, segment: 0.6, twinkle: false)
        }
        cue(.padSwell, at: 0.1, intensity: 0.4, x: width / 2, pitch: 0.8)
        cue(.gong, at: 0.5, intensity: 0.36, x: base.x, pitch: 0.5)
        cue(.splash, at: 1.2, intensity: 0.22, x: width * 0.7, pitch: 0.7)
        motif([(0.9, 1.0, 0.32), (1.5, 1.26, 0.34), (2.1, 1.5, 0.36), (2.9, 1.335, 0.32)], kind: .harp)
        haptic(.swell, at: 0.5, intensity: 0.2, sharpness: 0.15, duration: 0.9)
        haptic(.swell, at: 2.6, intensity: 0.14, sharpness: 0.15, duration: 0.9)
        script.assignMaterial([.spark], .dust) { $0.twinkle == false }
        script.assignMaterial([.smoke], .billow)
    }

    /// `umbrella`: rain pours, an umbrella pops open in the middle, and the drops that land on it run off its edges while
    /// a warm glow gathers in the dry space underneath.
    mutating func umbrella() {
        script.acousticSpace = .outdoor
        script.glyphs = ["☂️"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.34
        script.backdropColor = EffectColor(red: 0.1, green: 0.14, blue: 0.22)
        let s = scale
        let open = 0.45
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let canopyHalf = 78 * s
        let canopyTop = center.y - 50 * s
        let rainColor = EffectColor(red: 0.8, green: 0.88, blue: 1)
        vignette(at: 0.05, color: EffectColor(red: 0.2, green: 0.3, blue: 0.46), strength: 0.26, life: 3.6)
        back(.init(kind: .glow, color: EffectColor(red: 1, green: 0.78, blue: 0.46), origin: CGPoint(x: center.x, y: center.y + 70 * s),
                   velocity: .zero, delay: open + 0.2, life: 3.2, size: 170 * s))
        // The umbrella outlasts every drop, so the show's length never depends on which drops the screen's shape shelters.
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: open, life: 4.3, size: 170 * s,
                    trail: 0, beats: [0.02]))
        for _ in 0..<count(130) {
            let speed = height * range(1.15, 1.5)
            let x = width * range(-0.02, 1.02)
            let y0 = -height * range(0.02, 0.18)
            let delay = range(0, 3.2)
            let sheltered = abs(x - center.x) < canopyHalf && delay + (canopyTop - y0) / speed > open
            // Drops over the open umbrella stop on the canopy; the rest fall through.
            let life = sheltered ? max(0.08, (canopyTop - y0) / speed) : range(0.7, 0.95)
            front(.init(kind: .drop, color: rainColor.opacity(range(0.5, 0.9)), origin: CGPoint(x: x, y: y0),
                        velocity: EffectVector(dx: 0, dy: speed), delay: delay, life: life, size: range(1.1, 2.0) * s, trail: range(0.05, 0.08)))
            if sheltered {
                // It runs off the nearer edge and drips down.
                let side = x < center.x ? -1.0 : 1.0
                front(.init(kind: .drop, color: rainColor.opacity(0.85),
                            origin: CGPoint(x: center.x + side * canopyHalf * range(0.92, 1.05), y: canopyTop + 34 * s),
                            velocity: EffectVector(dx: side * range(20, 50) * s, dy: range(20, 60) * s), gravity: 900 * s,
                            delay: delay + life + range(0.05, 0.2), life: range(0.5, 0.7), size: range(1.4, 2.2) * s, trail: 0.06))
            }
        }
        for _ in 0..<count(30) {
            var x = width * range(0.05, 0.95)
            if abs(x - center.x) < canopyHalf { x = center.x + (x < center.x ? -1 : 1) * (canopyHalf + range(10, 60) * s) }
            front(.init(kind: .ring, color: rainColor, origin: CGPoint(x: x, y: height * range(0.8, 0.96)), velocity: .zero,
                        delay: range(0.5, 3.4), life: range(0.45, 0.65), size: range(10, 20) * s, flip: 0.3))
        }
        cue(.rain, at: 0, intensity: 0.66, x: width / 2, pitch: 1.0)
        cue(.swoosh, at: open - 0.08, intensity: 0.56, x: center.x, pitch: 1.2)
        cue(.pop, at: open, intensity: 0.6, x: center.x, pitch: 0.9)
        cue(.padSwell, at: open + 0.3, intensity: 0.38, x: center.x, pitch: 1.0)
        motif([(open + 0.5, 1.0, 0.34), (open + 0.9, 1.26, 0.36), (open + 1.3, 1.5, 0.38)], kind: .notePluck, x: center.x)
        haptic(.tap, at: open, intensity: 0.6, sharpness: 0.65, duration: 0.05)
        haptic(.flutter, at: open + 0.4, intensity: 0.12, sharpness: 0.8, duration: 0.5)
    }

    /// `puzzle_piece`: two puzzle pieces slide in from either side and snap together in the middle; a gold shine runs down
    /// the seam and a ring of foil confetti bursts out.
    mutating func puzzlePiece() {
        script.acousticSpace = .studio
        script.glyphs = ["🧩"]  // l10n:exempt: emoji drawn as particles
        let s = scale
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let snap = 0.95
        let gold = [EffectColor(red: 1, green: 0.84, blue: 0.36), EffectColor(red: 0.92, green: 0.92, blue: 0.94), EffectColor(red: 1, green: 0.95, blue: 0.7)]
        back(.init(kind: .glow, color: EffectColor(red: 0.4, green: 0.8, blue: 0.76), origin: center, velocity: .zero, delay: 0.1,
                   life: 3.3, size: 200 * s))
        // The left piece and its mirror image meet in the middle.
        for side in [-1.0, 1.0] {
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x + side * width * 0.62, y: center.y + side * 30 * s),
                        velocity: .zero, delay: 0.05, life: 3.3, size: 104 * s, trail: 0, flip: side, beats: [snap - 0.05],
                        motion: .spring(target: CGPoint(x: center.x + side * 46 * s, y: center.y), stiffness: 7.5, damping: 5.2)))
        }
        flash(at: snap, color: gold[0], strength: 0.14, life: 0.24)
        front(.init(kind: .ring, color: gold[0], origin: center, velocity: .zero, delay: snap, life: 0.7, size: 140 * s))
        // A gold shine runs down the seam.
        stroke(points: [CGPoint(x: center.x, y: center.y - 70 * s), CGPoint(x: center.x + 4 * s, y: center.y),
                        CGPoint(x: center.x, y: center.y + 70 * s)],
               color: gold[2], delay: snap + 0.05, life: 0.9, width: 4 * s, segment: 0.4)
        for _ in 0..<count(56) {
            let angle = range(0, 2 * .pi)
            let speed = range(140, 300) * s
            front(.init(kind: .confetti, color: pick(gold), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 220 * s, drag: 1.6,
                        delay: snap + range(0, 0.08), life: range(1.4, 2.2), size: range(5, 8) * s, trail: Double(random.next() % 2),
                        spin: range(-6, 6), flip: range(1.2, 3), sway: range(4, 12) * s, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(24) {
            light(.init(kind: .spark, color: pick(gold), origin: CGPoint(x: center.x + range(-90, 90) * s, y: center.y + range(-90, 90) * s),
                        velocity: EffectVector(dx: 0, dy: -range(10, 30) * s), delay: snap + range(0.1, 1.4), life: range(0.6, 1.0),
                        size: range(1.6, 3) * s, twinkle: true))
        }
        cue(.swoosh, at: 0.1, intensity: 0.48, x: width * 0.2, pitch: 1.0)
        cue(.swoosh, at: 0.16, intensity: 0.48, x: width * 0.8, pitch: 1.1)
        cue(.lockClick, at: snap, intensity: 0.86, x: center.x, pitch: 1.0)
        cue(.sparklePing, at: snap + 0.08, intensity: 0.6, x: center.x, pitch: 1.2)
        motif([(snap + 0.2, 1.0, 0.42), (snap + 0.38, 1.26, 0.44), (snap + 0.56, 1.5, 0.46)], kind: .bell, x: center.x)
        haptic(.tap, at: snap, intensity: 0.82, sharpness: 0.9, duration: 0.04)
        haptic(.tap, at: snap + 0.09, intensity: 0.3, sharpness: 0.7, duration: 0.03)
        script.assignSheetMaterials()
    }
}
