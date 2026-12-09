import Foundation

/// Expanded Express Pack 2 choreographies — Nature & Seasons, Magic, and Support (12 handcrafted masterpieces).
extension EffectStage {
    // MARK: - Nature & Seasons (4)

    /// `jellyfish`: deep bioluminescent abyss — glowing cyan/magenta bokeh, pulsing jellyfish riding ocean waves,
    /// rising bubble streams, ethereal aquatic crystal choir + pad swell, and rhythmic swim-pulse haptics.
    mutating func jellyfish() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🪼"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.68
        script.backdropColor = EffectColor(red: 0.02, green: 0.05, blue: 0.16)
        let bio = [EffectColor(red: 0.22, green: 0.90, blue: 1), EffectColor(red: 0.66, green: 0.46, blue: 1),
                   EffectColor(red: 1, green: 0.44, blue: 0.82)]
        vignette(at: 0.1, color: bio[0], strength: 0.26, life: 3.6)

        // Tiny drifting bioluminescent plankton flecks in the abyss (no bokeh bubbles).
        for _ in 0..<count(26) {
            light(.init(kind: .spark, color: pick(bio),
                        origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.12, 0.94)),
                        velocity: EffectVector(dx: range(-10, 10) * scale, dy: -range(12, 34) * scale),
                        delay: range(0.05, 1.8), life: range(1.4, 2.4), size: range(1.4, 2.8) * scale, twinkle: true))
        }
        for _ in 0..<max(6, count(12)) {
            let x = width * range(0.1, 0.9)
            let startY = height + range(20, 140) * scale
            let speed = height * range(0.22, 0.34)
            let delay = range(0, 1.2)
            let life = range(2.6, 3.4)
            let size = range(42, 68) * scale
            let phase = range(0, 6.28)
            let motion = EffectScript.Particle.Motion.wave(amplitude: range(14, 28) * scale, frequency: range(1.2, 2.0))
            back(.init(kind: .glow, color: pick(bio), origin: CGPoint(x: x, y: startY),
                       velocity: EffectVector(dx: 0, dy: -speed), delay: delay, life: life,
                       size: size * 1.5, phase: phase, motion: motion))
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: x, y: startY),
                        velocity: EffectVector(dx: 0, dy: -speed), delay: delay, life: life,
                        size: size, trail: 0, phase: phase, beats: [0.4, 1.2, 2.0], motion: motion))
        }
        for _ in 0..<count(44) {
            front(.init(kind: .bubble, color: pick(bio + [.white]),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height + range(0, 60) * scale),
                        velocity: EffectVector(dx: range(-14, 14) * scale, dy: -range(90, 210) * scale),
                        delay: range(0, 1.8), life: range(1.6, 2.5), size: range(6, 16) * scale,
                        sway: range(6, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.splash, at: 0.08, intensity: 0.42, x: width / 2, pitch: 0.74)
        cue(.padSwell, at: 0.18, intensity: 0.44, x: width / 2, pitch: 0.78)
        cue(.crystalChoir, at: 0.65, intensity: 0.48, x: width * 0.42, pitch: 1.05)
        cue(.crystalChoir, at: 1.55, intensity: 0.42, x: width * 0.62, pitch: 1.25)
        haptic(.pulse, at: 0.42, intensity: 0.22, sharpness: 0.14, duration: 0.36)
        haptic(.pulse, at: 1.22, intensity: 0.22, sharpness: 0.14, duration: 0.36)
        haptic(.pulse, at: 2.02, intensity: 0.2, sharpness: 0.14, duration: 0.36)
    }

    /// `tropical_bloom`: sun-drenched island trade-wind breeze — soft golden coastal glow (zero sharp spotlight cone,
    /// zero cyan soap bubbles!), lush coral/magenta broad hibiscus petals (`trail: 14`) & emerald tropical leaves
    /// (`trail: 4`) drifting diagonally with 4 accent hibiscus blooms, warm island breeze + wind chimes.
    mutating func tropicalBloom() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🌺"]  // l10n:exempt: emoji drawn as particles
        let island = [EffectColor(red: 0.98, green: 0.24, blue: 0.48), EffectColor(red: 1, green: 0.58, blue: 0.18),
                      EffectColor(red: 1, green: 0.78, blue: 0.20), EffectColor(red: 0.16, green: 0.72, blue: 0.38)]
        vignette(at: 0.1, color: island[1], strength: 0.14, life: 3.1)
        back(.init(kind: .glow, color: island[2], origin: CGPoint(x: width * 0.86, y: height * 0.10),
                   velocity: .zero, delay: 0.04, life: 3.2, size: 220 * scale))
        // Four lush hibiscus hero blooms riding the warm island trade wind.
        for idx in 0..<4 {
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: -44 * scale, y: height * (0.20 + Double(idx) * 0.18) + range(-12, 12) * scale),
                        velocity: EffectVector(dx: width * range(0.36, 0.52), dy: range(-28, 28) * scale),
                        delay: Double(idx) * 0.26, life: range(2.2, 2.75), size: range(42, 56) * scale,
                        trail: 0, spin: range(-1.6, 1.6), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(16, 28) * scale, frequency: range(1.8, 2.8))))
        }
        // Rich broad tropical hibiscus petals (trail 14) & emerald palm/monstera leaves (trail 4).
        for idx in 0..<count(68) {
            let isLeaf = idx % 3 == 0
            front(.init(kind: .confetti, color: isLeaf ? island[3] : pick([island[0], island[1], island[2]]),
                        origin: CGPoint(x: -24 * scale, y: height * range(0.06, 0.88)),
                        velocity: EffectVector(dx: width * range(0.34, 0.62), dy: range(-48, 48) * scale),
                        gravity: 44 * scale, drag: 0.68, delay: range(0, 1.35), life: range(2.1, 2.95),
                        size: (isLeaf ? range(10, 15.5) : range(9.5, 15.0)) * scale,
                        trail: isLeaf ? 4 : 14, spin: range(-3.4, 3.4), flip: range(0.9, 2.2),
                        sway: range(10, 22) * scale, swayRate: range(1.8, 3.2), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 26) * scale, frequency: range(1.8, 3.2))))
        }
        // Warm golden sunlit pollen flecks.
        for _ in 0..<count(18) {
            front(.init(kind: .star, color: island[2],
                        origin: CGPoint(x: width * range(0.1, 0.92), y: height * range(0.12, 0.84)),
                        velocity: EffectVector(dx: range(16, 42) * scale, dy: -range(10, 28) * scale),
                        delay: range(0.15, 2.1), life: range(0.65, 1.1), size: range(3.5, 6.2) * scale,
                        spin: range(-1.5, 1.5), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0.04, intensity: 0.48, x: width * 0.25, pitch: 1.12)
        cue(.flutter, at: 0.24, intensity: 0.36, x: width * 0.5, pitch: 1.06)
        motif([(0.24, 1.782, 0.40), (0.58, 2.245, 0.44), (0.94, 2.670, 0.46), (1.36, 2.245, 0.40)], kind: .windChime)
        haptic(.flutter, at: 0.18, intensity: 0.16, sharpness: 0.42, duration: 0.32)
    }

    /// `spring_sprout`: crisp 2-act weather turn — gentle spring shower & raindrop flutter haptics -> golden sunbeam
    /// breaks through as sprouts & tulips spring smoothly up (`stiffness: 6.2`) with morning flute-chime melody!
    mutating func springSprout() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🌱", "🌷"]  // l10n:exempt: emoji drawn as particles
        let spring = [EffectColor(red: 0.24, green: 0.84, blue: 0.42), EffectColor(red: 0.62, green: 0.94, blue: 0.44),
                      EffectColor(red: 1, green: 0.58, blue: 0.74), EffectColor(red: 1, green: 0.88, blue: 0.36)]
        let bloom = 0.75

        for _ in 0..<count(48) {
            front(.init(kind: .drop, color: EffectColor(red: 0.56, green: 0.82, blue: 1).opacity(0.75),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: -20 * scale),
                        velocity: EffectVector(dx: 25 * scale, dy: height * range(0.95, 1.3)),
                        delay: range(0, 0.7), life: range(0.55, 0.85), size: range(1.5, 2.6) * scale, trail: 0.06))
        }
        back(.init(kind: .beam, color: spring[3], origin: CGPoint(x: width / 2, y: -12 * scale), velocity: .zero,
                   delay: bloom, life: 2.6, size: height * 0.92, trail: 0.45, spin: 0.03, phase: .pi / 2))
        vignette(at: bloom, color: spring[0], strength: 0.18, life: 2.5)
        let sproutCount = max(7, count(13))
        for index in 0..<sproutCount {
            let x = width * (0.1 + 0.8 * (Double(index) / Double(max(6, sproutCount - 1)))) + range(-14, 14) * scale
            let targetY = height * range(0.58, 0.84)
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: x, y: height + 36 * scale),
                        velocity: .zero, delay: bloom + range(0, 0.55), life: range(2.0, 2.7), size: range(40, 62) * scale,
                        trail: chance(0.6) ? 0 : 1, sway: range(5, 12) * scale, swayRate: 2.0, phase: range(0, 6.28),
                        motion: .spring(target: CGPoint(x: x, y: targetY), stiffness: 6.2, damping: 3.4)))
        }
        for _ in 0..<count(18) {
            light(.init(kind: .star, color: pick(spring),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.3, 0.88)),
                        velocity: EffectVector(dx: 0, dy: -range(20, 60) * scale),
                        delay: bloom + range(0.1, 1.4), life: range(0.8, 1.3),
                        size: range(4, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        // Morning dewdrop & sunlit glints in front layer for Light-mode legibility.
        for _ in 0..<count(14) {
            front(.init(kind: .star, color: pick([spring[0], spring[3]]),
                        origin: CGPoint(x: width * range(0.12, 0.88), y: height * range(0.42, 0.86)),
                        velocity: EffectVector(dx: range(-12, 12) * scale, dy: -range(18, 46) * scale),
                        delay: bloom + range(0.15, 1.5), life: range(0.75, 1.2),
                        size: range(4, 7.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.rain, at: 0.04, intensity: 0.5, x: width / 2, pitch: 1.08)
        cue(.splash, at: 0.52, intensity: 0.42, x: width / 2, pitch: 1.25)
        // Bright spring-morning rising harp motif as the sun breaks through!
        motif([(bloom, 1.189, 0.46), (bloom + 0.18, 1.498, 0.50), (bloom + 0.36, 1.782, 0.54),
               (bloom + 0.56, 2.378, 0.58)], kind: .harp, x: width / 2)
        cue(.windChime, at: bloom + 0.45, intensity: 0.5, x: width / 2, pitch: 1.24)
        haptic(.flutter, at: 0.08, intensity: 0.2, sharpness: 0.78, duration: 0.48)
        haptic(.pulse, at: bloom, intensity: 0.42, sharpness: 0.45, duration: 0.34)
    }

    /// `volcano`: 3-act seismic eruption — deep pre-eruption tremor rumble -> colossal lava blast with blazing additive
    /// flames, parabolic magma sparks, crimson vignette, billowing ash, mythic roar + bass drop, and seismic thuds!
    mutating func volcano() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🌋"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = EffectColor(red: 0.12, green: 0.03, blue: 0.02)
        let vent = CGPoint(x: width / 2, y: height * 0.76)
        let lava = [EffectColor(red: 1, green: 0.24, blue: 0.08), EffectColor(red: 1, green: 0.56, blue: 0.10),
                    EffectColor(red: 1, green: 0.88, blue: 0.28)]
        let erupt = 0.40

        // Act 1: Pre-eruption seismic buildup tremor!
        vignette(at: 0.05, color: lava[0], strength: 0.38, life: 3.0)
        shake(at: 0.05, amplitude: 3.5, life: erupt - 0.05, frequency: 22)
        haptic(.swell, at: 0.05, intensity: 0.62, sharpness: 0.2, duration: erupt - 0.06)

        // Act 2: Colossal volcanic blast!
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: vent.x, y: vent.y + 10 * scale),
                    velocity: .zero, delay: 0, life: 2.9, size: 112 * scale, trail: 0, beats: [erupt, erupt + 0.52]))
        flash(at: erupt, color: lava[1], strength: 0.4, life: 0.32)
        shake(at: erupt, amplitude: 16, life: 0.6, frequency: 28)
        shake(at: erupt + 0.62, amplitude: 9, life: 0.4, frequency: 24)
        for _ in 0..<count(20) {
            let angle = range(-2.1, -1.04), speed = range(150, 340) * scale
            light(.init(kind: .flame, color: pick(lava),
                        origin: CGPoint(x: vent.x + range(-22, 22) * scale, y: vent.y - 26 * scale),
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: height * 0.22, drag: 1.2, delay: erupt + range(0, 0.45), life: range(0.75, 1.35),
                        size: range(18, 32) * scale, sway: range(4, 10) * scale, swayRate: 5, phase: range(0, 6.28)))
        }
        for _ in 0..<count(28) {
            back(.init(kind: .smoke, color: EffectColor(white: range(0.28, 0.48)),
                       origin: CGPoint(x: vent.x + range(-30, 30) * scale, y: vent.y - 30 * scale),
                       velocity: EffectVector(dx: range(-90, 90) * scale, dy: -range(130, 290) * scale),
                       drag: 1.1, delay: erupt + range(0, 0.6), life: range(1.5, 2.4), size: range(48, 92) * scale))
        }
        for _ in 0..<count(78) {
            let angle = range(-2.25, -0.89), speed = range(260, 660) * scale
            light(.init(kind: .spark, color: pick(lava), origin: CGPoint(x: vent.x + range(-18, 18) * scale, y: vent.y - 25 * scale),
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: height * 0.62, drag: 0.9, delay: erupt + range(0, 0.55), life: range(1.0, 1.9),
                        size: range(2.4, 4.8) * scale, trail: 0.08, twinkle: true))
        }
        // Parabolic molten lava bombs & obsidian tephra chunks arcing from the caldera.
        for _ in 0..<count(18) {
            let angle = range(-2.18, -0.96), speed = range(240, 560) * scale
            front(.init(kind: .confetti, color: pick([lava[0], lava[1], EffectColor(red: 0.24, green: 0.14, blue: 0.12)]),
                        origin: CGPoint(x: vent.x + range(-16, 16) * scale, y: vent.y - 28 * scale),
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: height * 0.78, drag: 0.55, delay: erupt + range(0, 0.48), life: range(1.1, 1.85),
                        size: range(5.5, 9.5) * scale, trail: 1, spin: range(-6, 6), phase: range(0, 6.28)))
        }
        cue(.roar, at: erupt - 0.04, intensity: 0.92, x: vent.x, pitch: 0.72)
        cue(.bassDrop, at: erupt, intensity: 1.0, x: vent.x, pitch: 0.68)
        cue(.fire, at: erupt + 0.1, intensity: 0.85, x: vent.x, pitch: 0.9)
        cue(.thunder, at: erupt + 0.32, intensity: 0.78, x: vent.x, pitch: 0.88)
        haptic(.thud, at: erupt, intensity: 1.0, sharpness: 0.35, duration: 0.32)
        haptic(.thud, at: erupt + 0.62, intensity: 0.68, sharpness: 0.28, duration: 0.24)
        // Advanced materials: layered combustion tongues and black-body cooling embers. (Billowing ash was rejected here:
        // the eruption's huge puffs are fill-rate bound and five lobes doubled p95 frame time for a marginal visual gain.)
        script.assignMaterial([.flame], .combustion)
        script.assignMaterial([.spark], .ember) { EffectScript.isWarmEmber($0.color) }
        // The aftershock (shake + thud at erupt + 0.62) needs its own low rumble, or the hand feels a hit the ear never hears.
        cue(.bassDrop, at: erupt + 0.62, intensity: 0.52, x: vent.x, pitch: 0.78)
    }

    // MARK: - Magic (4)

    /// `portal`: sci-fi dimensional rift (distinct from `black_hole`) — interlocking glowing cyan/violet hexagonal
    /// `.hex` rift gates + spiraling calligraphic warp strokes + electric zap snap-open and warp haptics!
    mutating func portal() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.66
        script.backdropColor = EffectColor(red: 0.04, green: 0.02, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let rift = [EffectColor(red: 0.56, green: 0.28, blue: 1), EffectColor(red: 0.20, green: 0.86, blue: 1),
                    EffectColor(red: 0.96, green: 0.36, blue: 0.88), .white]
        let open = 0.95
        vignette(at: 0.08, color: rift[0], strength: 0.32, life: 3.1)

        back(.init(kind: .glow, color: rift[0], origin: center, velocity: .zero, delay: 0.05, life: 3.0, size: 195 * scale))
        // Interlocking counter-rotating hexagonal dimensional rift frames!
        for ring in 0..<4 {
            light(.init(kind: .hex, color: rift[ring % 3], origin: center, velocity: .zero,
                        delay: 0.06 + Double(ring) * 0.12, life: 2.7, size: (46 + Double(ring) * 26) * scale,
                        spin: ring % 2 == 0 ? 1.8 : -1.6, phase: Double(ring) * 0.5))
        }
        // Dual spiraling calligraphic wormhole warp strokes!
        for arm in 0..<2 {
            var pts: [CGPoint] = []
            for step in 0...22 {
                let u = Double(step) / 22.0
                let a = Double(arm) * .pi + u * 4.5 * .pi
                let r = (1 - u) * 145 * scale + 12 * scale
                pts.append(CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r))
            }
            stroke(points: pts, color: rift[arm], delay: 0.05, life: 1.8, width: 3.6 * scale, segment: 0.42, twinkle: true, additive: true)
        }
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi), radius = range(80, 195) * scale, life = range(0.6, 1.0)
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            light(.init(kind: .shard, color: pick(rift), origin: start, velocity: .zero,
                        delay: range(0, open * 0.85), life: life, size: range(6, 11) * scale,
                        spin: range(-7, 7), phase: angle,
                        motion: .orbital(center: center, startRadius: radius,
                                         radialVelocity: -radius * 0.85 / life, angularVelocity: range(4.0, 6.5))))
        }
        for _ in 0..<count(56) {
            let angle = range(0, 2 * .pi), radius = range(90, 210) * scale, life = range(0.55, 0.95)
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            light(.init(kind: .spark, color: pick(rift), origin: start, velocity: .zero,
                        delay: range(0, open), life: life, size: range(2, 3.8) * scale, trail: 0.08, twinkle: true, phase: angle,
                        motion: .orbital(center: center, startRadius: radius,
                                         radialVelocity: -radius * 0.9 / life, angularVelocity: range(3.8, 6.2))))
        }
        flash(at: open, color: rift[1], strength: 0.36, life: 0.24)
        light(.init(kind: .flash, color: rift[1], origin: center, velocity: .zero, delay: open, life: 0.38, size: 195 * scale))

        cue(.vortex, at: 0.06, intensity: 0.82, x: center.x, pitch: 1.08)
        cue(.zap, at: open, intensity: 0.88, x: center.x, pitch: 1.24)
        cue(.crystalChoir, at: open + 0.1, intensity: 0.56, x: center.x, pitch: 1.32)
        haptic(.swell, at: 0.08, intensity: 0.56, sharpness: 0.45, duration: open - 0.1)
        haptic(.thud, at: open, intensity: 0.9, sharpness: 0.86, duration: 0.16)
    }

    /// `phoenix`: purely drawn mythic firebird rebirth (zero fragile ZWJ emoji, zero horizontal ribbons) — rising
    /// twin sweeping fiery wing-arc strokes unfurling symmetrically at center, soaring flame feathers (`.butterfly trail: 2`),
    /// organic flame plumes, mythic roar + gong, and soaring haptics.
    mutating func phoenix() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.64
        script.backdropColor = EffectColor(red: 0.12, green: 0.03, blue: 0.03)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let flame = [EffectColor(red: 1, green: 0.30, blue: 0.10), EffectColor(red: 1, green: 0.62, blue: 0.12),
                     EffectColor(red: 1, green: 0.90, blue: 0.36), .white]
        let rise = 0.55
        vignette(at: 0.1, color: flame[0], strength: 0.34, life: 3.0)

        back(.init(kind: .glow, color: flame[1], origin: center, velocity: .zero, delay: 0.12, life: 2.9, size: 220 * scale))
        // Twin sweeping fiery phoenix wing-strokes unfurling majestically left & right from the rising core!
        for side in [-1.0, 1.0] {
            for tier in 0..<3 {
                var wingPts: [CGPoint] = []
                let spanX = (135.0 + Double(tier) * 28.0) * scale
                let liftY = (78.0 - Double(tier) * 24.0) * scale
                for step in 0...14 {
                    let u = Double(step) / 14.0
                    let x = center.x + side * spanX * u
                    let y = center.y + 18 * scale - sin(u * .pi * 0.78) * liftY + Double(tier) * 14 * scale * u
                    wingPts.append(CGPoint(x: x, y: y))
                }
                stroke(points: wingPts, color: flame[tier], delay: rise - 0.12 + Double(tier) * 0.08, life: 2.35,
                       width: (5.2 - Double(tier) * 0.9) * scale, segment: 0, twinkle: true, additive: true)
                stroke(points: wingPts, color: flame[tier].opacity(0.85), delay: rise - 0.12 + Double(tier) * 0.08, life: 2.35,
                       width: (4.2 - Double(tier) * 0.7) * scale, segment: 0, twinkle: false, additive: false)
            }
        }
        // Rising incandescent firebird crest & tail-plume stroke.
        var spinePts: [CGPoint] = []
        for step in 0...12 {
            let u = Double(step) / 12.0
            spinePts.append(CGPoint(x: center.x + sin(u * .pi * 2) * 10 * scale,
                                    y: height * 0.84 - u * height * 0.52))
        }
        stroke(points: spinePts, color: flame[2], delay: 0.04, life: 1.85, width: 4.5 * scale, segment: 0.48, twinkle: true, additive: true)
        flash(at: rise, color: flame[1], strength: 0.36, life: 0.28)
        light(.init(kind: .flash, color: flame[1], origin: center, velocity: .zero, delay: rise, life: 0.42, size: 205 * scale))
        shake(at: rise, amplitude: 10, life: 0.38, frequency: 28)

        // Purely drawn fiery phoenix feathers (.butterfly trail: 2) soaring outward!
        for _ in 0..<count(28) {
            let angle = range(0, 2 * .pi), speed = range(95, 250) * scale
            front(.init(kind: .butterfly, color: pick([flame[0], flame[1], flame[2]]), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 65 * scale),
                        drag: 1.2, delay: rise + range(0, 0.45), life: range(1.4, 2.2),
                        size: range(16, 26) * scale, trail: 2, spin: range(-0.4, 0.4),
                        flip: range(4.5, 7.5), swayRate: 2.4, phase: range(0, 6.28)))
        }
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi), speed = range(90, 250) * scale
            light(.init(kind: .flame, color: pick(flame),
                        origin: CGPoint(x: center.x + range(-35, 35) * scale, y: center.y + range(-10, 45) * scale),
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 75 * scale),
                        drag: 1.4, delay: rise + range(0, 0.4), life: range(0.75, 1.3),
                        size: range(16, 28) * scale, sway: range(4, 10) * scale, swayRate: 5, phase: range(0, 6.28)))
        }
        for _ in 0..<count(64) {
            let angle = range(0, 2 * .pi), speed = range(100, 360) * scale
            light(.init(kind: .spark, color: pick(flame), origin: CGPoint(x: center.x + range(-40, 40) * scale, y: center.y + range(-20, 60) * scale),
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 80 * scale),
                        drag: 1.5, delay: rise + range(0, 0.6), life: range(0.8, 1.5),
                        size: range(2, 4.2) * scale, trail: 0.07, twinkle: true))
        }
        cue(.launch, at: 0.05, intensity: 0.72, x: center.x, pitch: 0.92)
        cue(.roar, at: rise - 0.04, intensity: 0.88, x: center.x, pitch: 1.08)
        cue(.fire, at: rise + 0.04, intensity: 0.8, x: center.x, pitch: 1.12)
        cue(.gong, at: rise + 0.06, intensity: 0.88, x: center.x, pitch: 0.92)
        cue(.crystalChoir, at: rise + 0.45, intensity: 0.5, x: center.x, pitch: 1.18)
        haptic(.swell, at: 0.06, intensity: 0.54, sharpness: 0.4, duration: rise - 0.06)
        haptic(.thud, at: rise, intensity: 0.94, sharpness: 0.55, duration: 0.24)
    }

    /// `time_warp`: temporal sorcery — cascading hourglass sands, counter-orbiting chrono sparks, sweeping glowing
    /// clock-hand stroke arcs, pitched bronze chimes (1.22 -> 0.84), rhythmic clock-tick taps, and warp swell haptics.
    mutating func timeWarp() {
        script.acousticSpace = .cathedral
        script.glyphs = ["⏳"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.58
        script.backdropColor = EffectColor(red: 0.04, green: 0.05, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let chrono = [EffectColor(red: 1, green: 0.84, blue: 0.36), EffectColor(red: 0.72, green: 0.88, blue: 1), .white]

        back(.init(kind: .glow, color: chrono[0], origin: center, velocity: .zero, delay: 0.1, life: 3.1, size: 165 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 3.05,
                    size: 108 * scale, trail: 0, spin: 1.05, beats: [0.4, 1.2, 2.0]))
        // Sweeping glowing clock-dial arc strokes + Roman-dial radial ticks rewinding & forwarding time (no neon rings).
        for dir in [-1.0, 1.0] {
            var pts: [CGPoint] = []
            let rad = (dir < 0 ? 112.0 : 148.0) * scale
            for step in 0...20 {
                let u = Double(step) / 20.0
                let a = -.pi / 2 + dir * u * 2.0 * .pi
                pts.append(CGPoint(x: center.x + cos(a) * rad, y: center.y + sin(a) * rad))
            }
            stroke(points: pts, color: dir < 0 ? chrono[1] : chrono[0], delay: dir < 0 ? 0.22 : 1.05,
                   life: 1.45, width: 3.2 * scale, segment: 0.45, twinkle: true, additive: true)
        }
        // Crisp golden hour & minute clock-hand strokes pivoting around center.
        for (idx, handAngle) in [-0.95, 0.42, -2.25, 1.85].enumerated() {
            let len = (idx % 2 == 0 ? 78.0 : 114.0) * scale
            stroke(points: [center, CGPoint(x: center.x + cos(handAngle) * len, y: center.y + sin(handAngle) * len)],
                   color: idx % 2 == 0 ? chrono[0] : chrono[1], delay: 0.16 + Double(idx) * 0.42,
                   life: 1.05, width: (idx % 2 == 0 ? 3.8 : 2.6) * scale, segment: 0, twinkle: true, additive: true)
        }
        for _ in 0..<count(30) {
            let angle = range(0, 2 * .pi), radius = range(70, 155) * scale
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            light(.init(kind: .spark, color: chrono[1], origin: start, velocity: .zero,
                        delay: range(0.05, 1.6), life: range(0.9, 1.5), size: range(2, 3.6) * scale,
                        trail: 0.07, twinkle: true, phase: angle,
                        motion: .orbital(center: center, startRadius: radius, radialVelocity: 0,
                                         angularVelocity: chance(0.5) ? 3.2 : -3.2)))
        }
        for _ in 0..<count(44) {
            let x = center.x + range(-24, 24) * scale
            light(.init(kind: .spark, color: pick(chrono), origin: CGPoint(x: x, y: center.y - 60 * scale),
                        velocity: EffectVector(dx: range(-35, 35) * scale, dy: range(80, 210) * scale),
                        drag: 0.7, delay: range(0.1, 2.1), life: range(0.8, 1.4),
                        size: range(1.8, 3.4) * scale, trail: 0.05, twinkle: true))
        }
        cue(.bell, at: 0.35, intensity: 0.72, x: center.x, pitch: 1.22)
        cue(.vortex, at: 0.92, intensity: 0.68, x: center.x, pitch: 1.28)
        cue(.bell, at: 1.75, intensity: 0.64, x: center.x, pitch: 0.84)
        cue(.crystalChoir, at: 1.98, intensity: 0.42, x: center.x, pitch: 1.1)
        for tick in [0.16, 0.46, 0.76] {
            haptic(.tap, at: tick, intensity: 0.32, sharpness: 0.94, duration: 0.025)
        }
        haptic(.swell, at: 0.92, intensity: 0.48, sharpness: 0.35, duration: 0.78)
        haptic(.tap, at: 1.75, intensity: 0.46, sharpness: 0.8, duration: 0.05)
    }

    /// `glitch_rain`: cyberpunk Matrix immersion — 12 columns of emerald digital rain, glowing retro `.pixel` data
    /// blocks, cyan/emerald scanline flashes, 40Hz micro-shakes, dual glitch + arcade, and sharp digital haptics!
    mutating func glitchRain() {
        script.acousticSpace = .studio
        script.glyphs = ["👾"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.7
        script.backdropColor = EffectColor(red: 0.01, green: 0.06, blue: 0.04)
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let matrix = [EffectColor(red: 0.14, green: 0.96, blue: 0.46), EffectColor(red: 0.42, green: 1, blue: 0.68),
                      EffectColor(red: 0.22, green: 0.92, blue: 1)]
        vignette(at: 0.08, color: matrix[0], strength: 0.28, life: 2.9)

        for _ in 0..<count(74) {
            let col = Double(Int(range(0, 12))) / 12.0
            let x = width * (0.06 + col * 0.88)
            front(.init(kind: .drop, color: pick(matrix), origin: CGPoint(x: x, y: -30 * scale),
                        velocity: EffectVector(dx: 0, dy: height * range(0.55, 1.05)),
                        delay: range(0, 1.8), life: range(1.0, 1.6), size: range(2.2, 4.2) * scale, trail: 0.12))
        }
        // Glowing cyberpunk .pixel data blocks flickering in grid columns!
        for _ in 0..<count(30) {
            let col = Double(Int(range(0, 12))) / 12.0
            let x = width * (0.06 + col * 0.88)
            light(.init(kind: .pixel, color: pick(matrix),
                        origin: CGPoint(x: x, y: height * range(0.08, 0.9)), velocity: EffectVector(dx: 0, dy: 45 * scale),
                        delay: range(0.05, 2.1), life: range(0.35, 0.75), size: range(6, 12) * scale, trail: 0, twinkle: true))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.25, life: 2.35,
                    size: 98 * scale, trail: 0, sway: 14 * scale, swayRate: 20, beats: [0.5, 1.3]))
        // Horizontal neon CRT scanline tear flickers during glitch spikes.
        for (idx, tearTime) in [0.45, 0.85, 1.25].enumerated() {
            let y = height * (0.28 + Double(idx) * 0.20)
            stroke(points: [CGPoint(x: 0, y: y), CGPoint(x: width, y: y)],
                   color: matrix[idx % matrix.count], delay: tearTime, life: 0.18,
                   width: 2.8 * scale, segment: 0, twinkle: true, additive: true)
        }
        flash(at: 0.45, color: matrix[2], strength: 0.22, life: 0.12)
        flash(at: 1.25, color: matrix[0], strength: 0.22, life: 0.12)
        shake(at: 0.45, amplitude: 5.5, life: 0.16, frequency: 40)
        shake(at: 1.25, amplitude: 5.5, life: 0.16, frequency: 40)
        cue(.glitch, at: 0.12, intensity: 0.78, x: width * 0.35, pitch: 1.0)
        // The zap is the accent of the 0.45 s glitch hit (flash, shake, tap); at 0.55 it trailed the picture by 100 ms.
        cue(.zap, at: 0.45, intensity: 0.66, x: width / 2, pitch: 0.88)
        cue(.glitch, at: 1.25, intensity: 0.74, x: width * 0.65, pitch: 1.35)
        haptic(.flutter, at: 0.12, intensity: 0.45, sharpness: 0.98, duration: 0.28)
        haptic(.tap, at: 0.45, intensity: 0.65, sharpness: 0.98, duration: 0.03)
        haptic(.flutter, at: 1.25, intensity: 0.48, sharpness: 0.98, duration: 0.32)
    }

    // MARK: - Support (4)

    /// `fist_bump`: street-energy heavy collision — two fists rocket in along homing power trails -> colossal
    /// golden-orange shockwave, 14pt shake, comic starburst, heavy bass drop + clap, and bone-rattling haptic thud!
    mutating func fistBump() {
        script.acousticSpace = .studio
        script.glyphs = ["🤜", "🤛", "👊"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let hit = 0.44
        let energy = [EffectColor(red: 1, green: 0.76, blue: 0.18), EffectColor(red: 1, green: 0.46, blue: 0.20),
                      EffectColor(red: 0.28, green: 0.82, blue: 1), .white]
        vignette(at: hit - 0.04, color: energy[1], strength: 0.28, life: 1.9)

        cue(.swoosh, at: 0.04, intensity: 0.72, x: width * 0.2, pitch: 1.05)
        cue(.swoosh, at: 0.06, intensity: 0.72, x: width * 0.8, pitch: 1.15)
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: -50 * scale, y: center.y),
                    velocity: .zero, delay: 0, life: hit + 0.08, size: 92 * scale, trail: 0,
                    motion: .homing(target: CGPoint(x: center.x - 24 * scale, y: center.y), arcHeight: 16 * scale)))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: width + 50 * scale, y: center.y),
                    velocity: .zero, delay: 0, life: hit + 0.08, size: 92 * scale, trail: 1,
                    motion: .homing(target: CGPoint(x: center.x + 24 * scale, y: center.y), arcHeight: 16 * scale)))
        front(.init(kind: .burst, color: energy[0], origin: center, velocity: .zero, delay: hit, life: 0.68,
                    size: 180 * scale, spin: 0.3, phase: range(0, 6.28)))
        light(.init(kind: .ring, color: energy[0], origin: center, velocity: .zero, delay: hit, life: 0.72, size: 245 * scale))
        light(.init(kind: .ring, color: energy[2], origin: center, velocity: .zero, delay: hit + 0.1, life: 0.72, size: 295 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: hit + 0.04, life: 1.95,
                    size: 112 * scale, trail: 2, beats: [0.04]))
        flash(at: hit, color: energy[0], strength: 0.36, life: 0.22)
        shake(at: hit, amplitude: 14, life: 0.38, frequency: 32)
        for _ in 0..<count(52) {
            let angle = range(0, 2 * .pi), speed = range(140, 420) * scale
            light(.init(kind: .spark, color: pick(energy), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.0, delay: hit + range(0, 0.08), life: range(0.6, 1.1),
                        size: range(2, 4.2) * scale, trail: 0.06, twinkle: true))
        }
        // High-contrast front impact shards so fist-bump collision pops on Light mode too.
        for _ in 0..<count(16) {
            let angle = range(0, 2 * .pi), speed = range(150, 360) * scale
            front(.init(kind: .shard, color: pick([energy[0], energy[1]]), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.2, delay: hit + range(0, 0.06), life: range(0.55, 0.95),
                        size: range(6, 11) * scale, spin: range(-6, 6), phase: range(0, 6.28)))
        }
        cue(.bassDrop, at: hit, intensity: 0.96, x: center.x, pitch: 0.98)
        cue(.clap, at: hit + 0.03, intensity: 0.88, x: center.x, pitch: 0.92)
        haptic(.swell, at: 0.06, intensity: 0.35, sharpness: 0.5, duration: hit - 0.08)
        haptic(.thud, at: hit, intensity: 0.98, sharpness: 0.72, duration: 0.2)
    }

    /// `rocket_launch`: 3-act space mission — ignition rumble & roaring additive pad flames -> rocket tilts smoothly
    /// along its Bezier arc (`orientToPath: true`) with a glowing exhaust stroke -> orbital starburst + crystal choir!
    mutating func rocketLaunch() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🚀"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.6
        script.backdropColor = EffectColor(red: 0.03, green: 0.04, blue: 0.14)
        let pad = CGPoint(x: width * 0.22, y: height * 0.84)
        let apex = CGPoint(x: width * 0.78, y: height * 0.20)
        let liftoff = 0.20
        let flight = 1.25
        let exhaust = [EffectColor(red: 1, green: 0.64, blue: 0.16), EffectColor(red: 1, green: 0.32, blue: 0.18),
                       EffectColor(red: 0.38, green: 0.86, blue: 1), .white]

        shake(at: 0.05, amplitude: 9.5, life: 0.62, frequency: 26)
        haptic(.swell, at: 0.04, intensity: 0.76, sharpness: 0.32, duration: 0.65)
        for _ in 0..<count(16) {
            light(.init(kind: .flame, color: pick([exhaust[0], exhaust[1]]),
                        origin: CGPoint(x: pad.x + range(-22, 22) * scale, y: pad.y + range(-8, 18) * scale),
                        velocity: EffectVector(dx: range(-60, 40) * scale, dy: range(20, 80) * scale),
                        drag: 1.8, delay: range(0, 0.52), life: range(0.45, 0.85),
                        size: range(16, 28) * scale, sway: 4 * scale, swayRate: 6, phase: range(0, 6.28)))
        }
        for _ in 0..<count(24) {
            back(.init(kind: .smoke, color: EffectColor(white: range(0.65, 0.9)),
                       origin: CGPoint(x: pad.x + range(-35, 35) * scale, y: pad.y + range(-10, 25) * scale),
                       velocity: EffectVector(dx: range(-70, 70) * scale, dy: range(-20, 40) * scale),
                       drag: 1.4, delay: range(0, 0.62), life: range(1.3, 2.1), size: range(42, 80) * scale))
        }
        // Billowing foreground launchpad exhaust clouds hugging the pad at liftoff.
        for _ in 0..<count(12) {
            front(.init(kind: .smoke, color: EffectColor(white: 0.88).opacity(0.62),
                        origin: CGPoint(x: pad.x + range(-28, 28) * scale, y: pad.y + range(0, 22) * scale),
                        velocity: EffectVector(dx: range(-85, 85) * scale, dy: range(-15, 25) * scale),
                        drag: 1.5, delay: range(0.02, 0.45), life: range(1.1, 1.7), size: range(36, 68) * scale))
        }
        let c1 = CGPoint(x: width * 0.26, y: height * 0.48)
        let c2 = CGPoint(x: width * 0.54, y: height * 0.28)
        let trajectory = EffectScript.Particle.Motion.bezier(control1: c1, control2: c2, target: apex)
        var exhaustPts: [CGPoint] = []
        for step in 0...18 {
            let t = Double(step) / 18.0
            let mt = 1 - t
            let x = mt * mt * mt * pad.x + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * apex.x
            let y = mt * mt * mt * pad.y + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * apex.y
            exhaustPts.append(CGPoint(x: x, y: y))
        }
        stroke(points: exhaustPts, color: exhaust[0], delay: liftoff, life: flight + 0.5,
               width: 5.0 * scale, segment: 0.42, twinkle: true, additive: true)
        front(.init(kind: .glyph, color: .white, origin: pad, velocity: .zero,
                    delay: liftoff, life: flight, size: 84 * scale, trail: 0, phase: .pi * 0.25,
                    orientToPath: true, motion: trajectory))
        light(.init(kind: .comet, color: exhaust[0], origin: pad, velocity: .zero,
                    delay: liftoff + 0.03, life: flight, size: 6 * scale, trail: 0.22, motion: trajectory))

        let burstAt = liftoff + flight
        flash(at: burstAt, color: exhaust[2], strength: 0.34, life: 0.28)
        light(.init(kind: .flash, color: exhaust[2], origin: apex, velocity: .zero, delay: burstAt, life: 0.42, size: 185 * scale))
        for _ in 0..<count(60) {
            let angle = range(0, 2 * .pi), speed = range(90, 340) * scale
            light(.init(kind: .spark, color: pick(exhaust), origin: apex,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: 160 * scale, drag: 1.6, delay: burstAt + range(0, 0.1), life: range(0.9, 1.6),
                        size: range(2, 4) * scale, trail: 0.06, twinkle: true))
        }
        cue(.roar, at: 0.04, intensity: 0.74, x: pad.x, pitch: 0.82)
        cue(.launch, at: liftoff, intensity: 0.9, x: pad.x, pitch: 1.0)
        cue(.whistle, at: liftoff + 0.32, intensity: 0.62, x: width * 0.5, pitch: 1.08)
        cue(.boom, at: burstAt, intensity: 0.9, x: apex.x, pitch: 1.02)
        cue(.crystalChoir, at: burstAt + 0.14, intensity: 0.52, x: apex.x, pitch: 1.24)
        haptic(.thud, at: burstAt, intensity: 0.88, sharpness: 0.65, duration: 0.18)
    }

    /// `warm_bowl`: savory home-cooked comfort (distinct from `cozy_steam` and love effects — zero bokeh, zero hearts) —
    /// golden broth glow, curling savory broth aroma wisps, rising steam, warm scallion/sesame garnish flecks, and harp comfort.
    mutating func warmBowl() {
        script.acousticSpace = .intimate
        script.glyphs = ["🍜"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.54)
        let cozy = [EffectColor(red: 1, green: 0.72, blue: 0.32), EffectColor(red: 0.24, green: 0.68, blue: 0.32),
                    EffectColor(red: 0.96, green: 0.76, blue: 0.44)]
        vignette(at: 0.1, color: cozy[0], strength: 0.22, life: 3.3)

        back(.init(kind: .glow, color: cozy[0], origin: center, velocity: .zero, delay: 0.08, life: 3.2, size: 195 * scale))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y + 34 * scale),
                    velocity: .zero, delay: 0.04, life: 3.15, size: 112 * scale, trail: 0, beats: [0.45, 1.4],
                    motion: .spring(target: center, stiffness: 5.2, damping: 3.6)))
        // Two sweeping savory broth aroma swirls curling outward from the noodle bowl (distinct from vertical coffee steam).
        for side in [-1.0, 1.0] {
            var pts: [CGPoint] = []
            for step in 0...16 {
                let u = Double(step) / 16.0
                pts.append(CGPoint(x: center.x + side * (22 + u * 64) * scale + sin(u * 6.5) * 14 * scale,
                                   y: center.y - 34 * scale - u * height * 0.28))
            }
            stroke(points: pts, color: cozy[2], delay: 0.18 + (side > 0 ? 0.26 : 0), life: 2.35,
                   width: 2.4 * scale, segment: 0.48, twinkle: false, additive: false)
        }
        for _ in 0..<count(30) {
            back(.init(kind: .smoke, color: EffectColor(red: 1, green: 0.97, blue: 0.90),
                       origin: CGPoint(x: center.x + range(-36, 36) * scale, y: center.y - 34 * scale),
                       velocity: EffectVector(dx: range(-10, 10) * scale, dy: -range(65, 135) * scale),
                       drag: 0.5, delay: range(0.1, 1.6), life: range(1.3, 2.0), size: range(24, 48) * scale,
                       phase: range(0, 6.28),
                       motion: .wave(amplitude: range(12, 24) * scale, frequency: range(1.8, 3.0))))
        }
        // Subtle floating herb/scallion aroma flecks & warm golden glints (zero romantic hearts).
        for _ in 0..<count(18) {
            front(.init(kind: .confetti, color: pick([cozy[0], cozy[1]]),
                        origin: CGPoint(x: center.x + range(-58, 58) * scale, y: center.y - range(24, 58) * scale),
                        velocity: EffectVector(dx: range(-14, 14) * scale, dy: -range(42, 95) * scale),
                        drag: 0.85, delay: range(0.22, 1.85), life: range(1.1, 1.8), size: range(5, 8.5) * scale,
                        trail: 4, spin: range(-2.5, 2.5), sway: range(6, 14) * scale, swayRate: range(1.8, 3.0), phase: range(0, 6.28)))
        }
        cue(.steamHiss, at: 0.14, intensity: 0.36, x: center.x, pitch: 0.76)
        cue(.squeeze, at: 0.22, intensity: 0.52, x: center.x, pitch: 0.92)
        // Warm woody home-cooked pentatonic harp motif (D4-E4-G4-A4-B4-D5).
        motif([(0.34, 0.667, 0.44), (0.64, 0.749, 0.46), (0.94, 0.891, 0.48),
               (1.26, 1.0, 0.50), (1.60, 1.122, 0.52), (1.98, 1.335, 0.50)], kind: .harp, x: center.x)
        haptic(.pulse, at: 0.45, intensity: 0.28, sharpness: 0.14, duration: 0.48)
        haptic(.pulse, at: 1.4, intensity: 0.24, sharpness: 0.14, duration: 0.48)
    }

    /// `gold_star`: purely drawn beveled 5-point metallic gold star emblem (`confetti trail: 13`, distinct from
    /// 4-point `sparkles` and `victory` trophy — zero neon ring, zero full-screen starburst rays), stamping cleanly
    /// with `cameraSnap`, mini orbiting 5-point gold stars, bright bell achievement chime, and crisp stamp haptics!
    mutating func goldStar() {
        script.acousticSpace = .studio
        script.backdrop = 0.40
        script.backdropColor = EffectColor(red: 0.06, green: 0.05, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let stamp = 0.34
        let gold = [EffectColor(red: 1, green: 0.84, blue: 0.18), EffectColor(red: 1, green: 0.94, blue: 0.58), .white]
        vignette(at: stamp, color: gold[0], strength: 0.22, life: 2.6)

        back(.init(kind: .glow, color: gold[0], origin: center, velocity: .zero, delay: stamp - 0.04, life: 2.6, size: 190 * scale))
        // Hero beveled 5-point metallic gold star emblem (confetti trail: 13) stamping smoothly into center!
        front(.init(kind: .confetti, color: gold[0], origin: CGPoint(x: center.x, y: center.y - 72 * scale),
                    velocity: .zero, delay: 0.04, life: 2.85, size: 62 * scale, trail: 13, spin: 0.14,
                    beats: [stamp, stamp + 0.52],
                    motion: .spring(target: center, stiffness: 7.8, damping: 3.8)))
        light(.init(kind: .flash, color: gold[0], origin: center, velocity: .zero, delay: stamp, life: 0.36, size: 175 * scale))
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi), speed = range(150, 340) * scale
            light(.init(kind: .shard, color: pick(gold), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.0, delay: stamp + range(0, 0.12), life: range(0.7, 1.3),
                        size: range(6, 11) * scale, spin: range(-6, 6), phase: range(0, 6.28)))
        }
        // Radiating mini beveled 5-point gold stars in front layer (legible on both Dark & Light!).
        for _ in 0..<count(28) {
            let angle = range(0, 2 * .pi), speed = range(110, 340) * scale
            front(.init(kind: .confetti, color: pick([gold[0], gold[1]]), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.85, delay: stamp + range(0, 0.2), life: range(0.9, 1.6),
                        size: range(8, 14) * scale, trail: 13, spin: range(-4, 4), phase: range(0, 6.28)))
        }
        // Distinct crisp gold-star stamp + bright bell achievement chime (E5-G#5-B5-E6)!
        cue(.cameraSnap, at: stamp, intensity: 0.78, x: center.x, pitch: 1.15)
        cue(.sparklePing, at: stamp + 0.04, intensity: 0.85, x: center.x, pitch: 1.38)
        motif([(stamp + 0.12, 1.498, 0.54), (stamp + 0.24, 1.888, 0.58), (stamp + 0.36, 2.245, 0.62), (stamp + 0.50, 2.996, 0.68)], kind: .bell, x: center.x)
        haptic(.thud, at: stamp, intensity: 0.84, sharpness: 0.86, duration: 0.1)
        haptic(.tap, at: stamp + 0.5, intensity: 0.42, sharpness: 0.96, duration: 0.03)
    }
}
