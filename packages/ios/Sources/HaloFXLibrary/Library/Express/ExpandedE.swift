import Foundation
import HaloFXCore

/// Expanded Express Pack 3 choreographies — Celebrate, Love & Romance, Fun, and Mood (16 handcrafted masterpieces).
extension EffectStage {
    // MARK: - Celebrate (4)

    /// `wedding_bells`: cathedral acoustics — twin golden bells swing in stereo beneath a pearl-gold halo arch,
    /// showering purely drawn pearl-white rose petals (`petal`, never paper confetti!), champagne bokeh, wedding chimes, and stereo bell-toll haptics.
    package mutating func weddingBells() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🔔"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.34)
        let pearl = [EffectColor(red: 1, green: 0.90, blue: 0.54), EffectColor(red: 1, green: 0.96, blue: 0.88),
                     EffectColor(red: 1, green: 0.78, blue: 0.86), .white]
        vignette(at: 0.1, color: pearl[0], strength: 0.2, life: 3.3)

        for side in [-1.0, 1.0] {
            let bellPos = CGPoint(x: center.x + side * 48 * scale, y: center.y)
            back(.init(kind: .glow, color: pearl[0], origin: bellPos, velocity: .zero, delay: 0.08, life: 2.9, size: 120 * scale))
            front(.init(kind: .glyph, color: .white, origin: bellPos, velocity: .zero, delay: 0.05, life: 2.8,
                        size: 86 * scale, trail: 0, sway: side * 12 * scale, swayRate: 5.5, phase: side * 0.4,
                        beats: [0.28, 0.62, 1.28]))
        }
        // Purely drawn dusty-rose, champagne-gold, and blush velvet rose petals (trail: 14) drifting gently down!
        let petalPalette = [EffectColor(red: 0.94, green: 0.72, blue: 0.42), EffectColor(red: 0.94, green: 0.56, blue: 0.68),
                            EffectColor(red: 0.88, green: 0.64, blue: 0.34)]
        for _ in 0..<count(60) {
            front(.init(kind: .confetti, color: pick(petalPalette),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.04, 0.36)),
                        velocity: EffectVector(dx: range(-30, 30) * scale, dy: range(40, 115) * scale),
                        gravity: height * 0.15, drag: 0.85, delay: range(0.15, 1.6), life: range(2.0, 2.7),
                        size: range(8.5, 13.5) * scale, trail: 14, spin: range(-2.6, 2.6), flip: range(0.7, 1.6),
                        sway: range(10, 22) * scale, swayRate: range(1.6, 3.0), phase: range(0, 6.28)))
        }
        for _ in 0..<count(28) {
            light(.init(kind: .star, color: pick(pearl),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.15, 0.75)),
                        velocity: .zero, delay: range(0.2, 2.0), life: range(0.7, 1.2),
                        size: range(4, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.bell, at: 0.28, intensity: 0.85, x: width * 0.32, pitch: 1.0)
        cue(.bell, at: 0.62, intensity: 0.82, x: width * 0.68, pitch: 1.22)
        // Classic wedding carillon cadence (C5-F5-F5-G5-A5) + stereo bell toll haptics!
        motif([(0.92, 1.189, 0.48), (1.18, 1.587, 0.54), (1.44, 1.587, 0.50), (1.72, 1.782, 0.56), (2.02, 2.0, 0.58)], kind: .bell, x: center.x)
        cue(.bell, at: 1.28, intensity: 0.65, x: width * 0.36, pitch: 1.0)
        haptic(.pulse, at: 0.28, intensity: 0.52, sharpness: 0.45, duration: 0.26)
        haptic(.pulse, at: 0.62, intensity: 0.48, sharpness: 0.52, duration: 0.26)
        haptic(.pulse, at: 1.28, intensity: 0.38, sharpness: 0.42, duration: 0.28)
    }

    /// `ribbon_cut`: grand opening — satin crimson ribbon stretches across screen -> scissors spring smoothly up
    /// (`stiffness: 7.5`) -> crisp metallic `snip` splits the ribbon into TWO fluttering severed crimson stroke halves
    /// falling left/right in a golden gala confetti burst and roaring applause!
    package mutating func ribbonCut() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🎀", "✂️"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let snip = 0.58
        let gala = [EffectColor(red: 0.94, green: 0.16, blue: 0.30), EffectColor(red: 1, green: 0.82, blue: 0.24),
                    EffectColor(red: 1, green: 0.48, blue: 0.62), .white]

        // Intact taut crimson ceremonial ribbon stretched edge-to-edge before the snip!
        stroke(points: [CGPoint(x: -8 * scale, y: center.y), CGPoint(x: width + 8 * scale, y: center.y)],
               color: gala[0], delay: 0, life: snip + 0.04, width: 11 * scale, segment: 0, twinkle: false, additive: false)
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y + 96 * scale),
                    velocity: .zero, delay: 0.04, life: snip + 0.06, size: 80 * scale, trail: 1,
                    beats: [snip - 0.04],
                    motion: .spring(target: center, stiffness: 7.5, damping: 3.8)))

        // Two severed fluttering crimson ribbon halves falling away left & right at snip!
        for side in [-1.0, 1.0] {
            var halfPts: [CGPoint] = []
            for step in 0...10 {
                let u = Double(step) / 10.0
                let x = center.x + side * (16 * scale + u * width * 0.52)
                let y = center.y + u * u * 120 * scale + sin(u * 6.0) * 14 * scale
                halfPts.append(CGPoint(x: x, y: y))
            }
            stroke(points: halfPts, color: gala[0], delay: snip, life: 1.5, width: 10 * scale, segment: 0, twinkle: false, additive: false)
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: snip, life: 2.15,
                    size: 108 * scale, trail: 0, beats: [0.04, 0.42]))
        flash(at: snip, color: gala[1], strength: 0.3, life: 0.22)
        light(.init(kind: .flash, color: gala[1], origin: center, velocity: .zero, delay: snip, life: 0.38, size: 180 * scale))
        for _ in 0..<count(78) {
            let angle = range(0, 2 * .pi), speed = range(130, 405) * scale
            confetti(at: center, velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 100 * scale),
                     time: snip + range(0, 0.12), palette: gala, gravity: height * 0.46, drag: 1.7)
        }
        cue(.swoosh, at: 0.06, intensity: 0.58, x: center.x, pitch: 1.12)
        cue(.snip, at: snip, intensity: 0.96, x: center.x, pitch: 1.05)
        cue(.cannon, at: snip + 0.08, intensity: 0.85, x: center.x, pitch: 1.06)
        cue(.applause, at: snip + 0.34, intensity: 0.78, x: center.x, pitch: 1.04)
        haptic(.tap, at: snip, intensity: 0.85, sharpness: 0.98, duration: 0.04)
        haptic(.thud, at: snip + 0.09, intensity: 0.72, sharpness: 0.62, duration: 0.12)
        haptic(.flutter, at: snip + 0.3, intensity: 0.32, sharpness: 0.8, duration: 0.36)
    }

    /// `pizza_party`: pizzeria fiesta — central spinning starburst blasts bouncing pizza slices radially outward
    /// with tricolor confetti, bouncy tarantella-like marimba motif, upbeat party groove, and bouncing slice haptics!
    package mutating func pizzaParty() {
        script.acousticSpace = .studio
        script.glyphs = ["🍕"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let party = [EffectColor(red: 1, green: 0.76, blue: 0.16), EffectColor(red: 0.96, green: 0.28, blue: 0.20),
                     EffectColor(red: 0.24, green: 0.80, blue: 0.42), .white]
        vignette(at: 0.12, color: party[0], strength: 0.2, life: 2.5)

        // Eight pizza slices arranged like a whole pie fanning radially outward (zero generic burst/ring).
        let sliceCount = 8
        for idx in 0..<sliceCount {
            let angle = Double(idx) / Double(sliceCount) * 2 * .pi
            let speed = range(155, 290) * scale
            let startPt = CGPoint(x: center.x + cos(angle) * 24 * scale, y: center.y + sin(angle) * 24 * scale)
            front(.init(kind: .glyph, color: .white, origin: startPt,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 115 * scale),
                        gravity: height * 0.68, delay: 0.12 + Double(idx) * 0.025, life: range(1.75, 2.35),
                        size: range(46, 62) * scale, trail: 0, spin: range(-4.5, 4.5), phase: angle,
                        motion: .bounce(floorY: height * 0.88, restitution: 0.52)))
        }
        for _ in 0..<count(64) {
            let angle = range(0, 2 * .pi), speed = range(110, 360) * scale
            confetti(at: center, velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 90 * scale),
                     time: range(0.12, 0.45), palette: party, gravity: height * 0.44, drag: 1.7)
        }
        cue(.pop, at: 0.12, intensity: 0.84, x: center.x, pitch: 1.08)
        cue(.discoBeat, at: 0.24, intensity: 0.64, x: center.x, pitch: 1.08)
        // Bouncy Italian-tarantella festive mandolin/harp riff!
        motif([(0.24, 1.335, 0.48), (0.38, 1.587, 0.50), (0.52, 1.782, 0.54),
               (0.66, 2.0, 0.56), (0.82, 1.782, 0.50), (0.98, 2.245, 0.58)], kind: .harp, x: center.x)
        cue(.laughChime, at: 1.12, intensity: 0.56, x: width * 0.55, pitch: 1.12)
        haptic(.thud, at: 0.14, intensity: 0.78, sharpness: 0.72, duration: 0.12)
        haptic(.flutter, at: 0.45, intensity: 0.34, sharpness: 0.8, duration: 0.38)
    }

    /// `crown_royalty`: regal coronation (distinct from `victory`/`gold_star`/`first_place`) — deep royal violet velvet
    /// backdrop, stately descending gold crown (`stiffness: 5.8`), descending coronation beams, noble fifths brass-and-bell
    /// motif + glass choir, and solemn coronation thud haptic!
    package mutating func crownRoyalty() {
        script.acousticSpace = .cathedral
        script.glyphs = ["👑"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = EffectColor(red: 0.08, green: 0.02, blue: 0.16)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let royal = [EffectColor(red: 1, green: 0.84, blue: 0.20), EffectColor(red: 0.72, green: 0.42, blue: 1),
                     EffectColor(red: 1, green: 0.95, blue: 0.68), .white]
        let land = 0.52
        vignette(at: 0.08, color: royal[1], strength: 0.34, life: 3.1)

        // Royal velvet ambient glow + soft gold coronation halo (zero harsh cone beams or neon ring).
        back(.init(kind: .glow, color: royal[1], origin: center, velocity: .zero, delay: 0.06, life: 3.1, size: 245 * scale))
        back(.init(kind: .ray, color: royal[0], origin: center, velocity: .zero, delay: land, life: 2.6,
                   size: 265 * scale, trail: 12, spin: 0.22, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y - 125 * scale),
                    velocity: .zero, delay: 0, life: 3.0, size: 124 * scale, trail: 0,
                    beats: [land, land + 0.62],
                    motion: .spring(target: center, stiffness: 5.8, damping: 3.4)))
        flash(at: land, color: royal[0], strength: 0.32, life: 0.28)
        light(.init(kind: .flash, color: royal[0], origin: center, velocity: .zero, delay: land, life: 0.38, size: 185 * scale))
        // Faceted amethyst & gold crown-jewel shards bursting outward in front + light layers!
        for idx in 0..<count(24) {
            let angle = range(0, 2 * .pi), speed = range(110, 290) * scale
            let shardP = EffectScript.Particle(kind: .shard, color: pick(royal), origin: center,
                                                 velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                                                 drag: 1.8, delay: land + range(0, 0.25), life: range(0.85, 1.4),
                                                 size: range(6, 11) * scale, spin: range(-5, 5), phase: range(0, 6.28))
            if idx % 2 == 0 { front(shardP) } else { light(shardP) }
        }
        for _ in 0..<count(44) {
            let angle = range(0, 2 * .pi), speed = range(90, 310) * scale
            light(.init(kind: .star, color: pick(royal), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.7, delay: land + range(0, 0.35), life: range(0.9, 1.5),
                        size: range(5, 11) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        // Noble coronation bell + stately royal fifths bell cadence (D4-A4-D5-F#5-A5) + crystal choir!
        cue(.bell, at: land, intensity: 0.86, x: center.x, pitch: 0.86)
        motif([(land + 0.14, 0.667, 0.56), (land + 0.36, 1.0, 0.60), (land + 0.60, 1.335, 0.64),
               (land + 0.86, 1.682, 0.66), (land + 1.14, 2.0, 0.70)], kind: .bell, x: center.x)
        cue(.crystalChoir, at: land + 0.42, intensity: 0.56, x: center.x, pitch: 1.0)
        haptic(.swell, at: 0.08, intensity: 0.36, sharpness: 0.25, duration: land - 0.1)
        haptic(.thud, at: land, intensity: 0.88, sharpness: 0.55, duration: 0.22)
    }

    // MARK: - Love & Romance (4)

    /// `love_lock`: genuine `🔓` -> `🔒` locking transition! Open padlock appears -> snaps shut into `🔒` with
    /// authentic metallic `lockClick`, micro-shake, golden flash, mechanical thud -> romantic bloom of hearts & heartbeat!
    package mutating func loveLock() {
        script.acousticSpace = .intimate
        script.glyphs = ["🔓", "🔒"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let lock = 0.44
        let rose = [EffectColor(red: 1, green: 0.24, blue: 0.48), EffectColor(red: 1, green: 0.82, blue: 0.30),
                    EffectColor(red: 1, green: 0.56, blue: 0.72), .white]
        vignette(at: lock, color: rose[0], strength: 0.24, life: 2.6)

        back(.init(kind: .glow, color: rose[0], origin: center, velocity: .zero, delay: 0.1, life: 2.8, size: 175 * scale))
        // Act 1: Unlocked padlock glides smoothly into place!
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y - 34 * scale),
                    velocity: .zero, delay: 0, life: lock + 0.02, size: 112 * scale, trail: 0,
                    motion: .spring(target: center, stiffness: 7.5, damping: 3.8)))
        // Act 2: Snaps shut into locked padlock 🔒!
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: lock, life: 2.45,
                    size: 116 * scale, trail: 1, beats: [0.02, 0.46]))
        flash(at: lock, color: rose[1], strength: 0.3, life: 0.2)
        shake(at: lock, amplitude: 5.5, life: 0.18, frequency: 38)
        light(.init(kind: .flash, color: rose[1], origin: center, velocity: .zero, delay: lock, life: 0.32, size: 165 * scale))
        // Crisp golden metallic lock-snap shards in front layer (zero neon pink ring).
        for _ in 0..<count(14) {
            let angle = range(0, 2 * .pi), speed = range(110, 260) * scale
            front(.init(kind: .shard, color: rose[1], origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.1, delay: lock + range(0, 0.06), life: range(0.55, 0.95),
                        size: range(5.5, 9.5) * scale, spin: range(-5, 5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(34) {
            front(.init(kind: .heart, color: pick(rose),
                        origin: CGPoint(x: center.x + range(-80, 80) * scale, y: center.y + range(-20, 60) * scale),
                        velocity: EffectVector(dx: range(-30, 30) * scale, dy: -range(65, 160) * scale),
                        drag: 0.8, delay: lock + range(0, 0.9), life: range(1.3, 2.0),
                        size: range(13, 25) * scale, twinkle: true, sway: range(6, 15) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(34) {
            let angle = range(0, 2 * .pi), speed = range(90, 290) * scale
            light(.init(kind: .spark, color: pick(rose), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: lock + range(0, 0.15), life: range(0.6, 1.1),
                        size: range(2, 3.6) * scale, twinkle: true))
        }
        cue(.lockClick, at: lock, intensity: 0.96, x: center.x, pitch: 1.02)
        cue(.sparklePing, at: lock + 0.08, intensity: 0.65, x: center.x, pitch: 1.38)
        cue(.heartbeat, at: lock + 0.36, intensity: 0.74, x: center.x, pitch: 0.96)
        haptic(.thud, at: lock, intensity: 0.9, sharpness: 0.96, duration: 0.08)
        haptic(.pulse, at: lock + 0.36, intensity: 0.42, sharpness: 0.22, duration: 0.16)
        haptic(.pulse, at: lock + 0.54, intensity: 0.3, sharpness: 0.18, duration: 0.14)
    }

    /// `cuddle_bear`: plush nursery comfort (distinct from `cozy_steam`/`warm_bowl`) — caramel bokeh & soft clouds
    /// cradle a gently breathing teddy bear, tender music-box phrase + warm squeeze, and plush heartbeat haptics.
    package mutating func cuddleBear() {
        script.acousticSpace = .intimate
        script.glyphs = ["🧸"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let plush = [EffectColor(red: 0.94, green: 0.58, blue: 0.30), EffectColor(red: 0.94, green: 0.36, blue: 0.54),
                     EffectColor(red: 0.94, green: 0.68, blue: 0.46)]
        vignette(at: 0.1, color: plush[0], strength: 0.22, life: 3.3)

        back(.init(kind: .glow, color: plush[0], origin: center, velocity: .zero, delay: 0.08, life: 3.2, size: 215 * scale))
        back(.init(kind: .glow, color: plush[1], origin: center, velocity: .zero, delay: 0.35, life: 2.8, size: 145 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 3.1,
                    size: 118 * scale, trail: 0, sway: 6 * scale, swayRate: 1.7, beats: [0.38, 1.25, 2.1]))
        for _ in 0..<count(30) {
            front(.init(kind: .heart, color: pick(plush),
                        origin: CGPoint(x: width * range(0.14, 0.86), y: height * range(0.32, 0.80)),
                        velocity: EffectVector(dx: range(-12, 12) * scale, dy: -range(45, 105) * scale),
                        drag: 0.7, delay: range(0.15, 1.6), life: range(1.3, 2.0),
                        size: range(13, 24) * scale, phase: range(0, 6.28),
                        motion: .wave(amplitude: range(8, 18) * scale, frequency: range(2.0, 3.4))))
        }
        // Soft nursery nightlight dust drifting around the plush bear (and thinnable under Low Power Mode).
        for _ in 0..<count(18) {
            light(.init(kind: .spark, color: pick(plush),
                        origin: CGPoint(x: width * range(0.14, 0.86), y: height * range(0.24, 0.78)),
                        velocity: EffectVector(dx: range(-10, 10) * scale, dy: -range(14, 34) * scale),
                        delay: range(0.18, 2.0), life: range(0.9, 1.5), size: range(1.6, 3.0) * scale, twinkle: true))
        }
        cue(.squeeze, at: 0.16, intensity: 0.7, x: center.x, pitch: 0.94)
        // Tender plush nursery harp lullaby phrase (C5-E5-G5-E5-F5-D5-C5).
        motif([(0.34, 1.189, 0.40), (0.64, 1.498, 0.42), (0.94, 1.782, 0.46),
               (1.26, 1.498, 0.42), (1.58, 1.587, 0.40), (1.92, 1.335, 0.38), (2.28, 1.189, 0.36)], kind: .harp, x: center.x)
        haptic(.pulse, at: 0.38, intensity: 0.24, sharpness: 0.1, duration: 0.46)
        haptic(.pulse, at: 1.25, intensity: 0.22, sharpness: 0.1, duration: 0.48)
    }

    /// `starry_kiss`: romantic galaxy sweep — `😘` blows a shimmering calligraphic rose-gold arc & Bezier hearts
    /// left-to-right across deep indigo space, blooming into a destination heart constellation with `kissPop` & crystal choir!
    package mutating func starryKiss() {
        script.acousticSpace = .cathedral
        script.glyphs = ["😘"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = EffectColor(red: 0.05, green: 0.03, blue: 0.14)
        let origin = CGPoint(x: width * 0.26, y: height * 0.56)
        let dest = CGPoint(x: width * 0.80, y: height * 0.28)
        let galaxy = [EffectColor(red: 1, green: 0.30, blue: 0.58), EffectColor(red: 1, green: 0.84, blue: 0.36),
                      EffectColor(red: 0.72, green: 0.52, blue: 1), .white]
        vignette(at: 0.1, color: galaxy[2], strength: 0.26, life: 3.0)

        // Glowing calligraphic rose-gold stardust arc from kiss to constellation!
        let c1 = CGPoint(x: width * 0.44, y: height * 0.22)
        let c2 = CGPoint(x: width * 0.66, y: height * 0.52)
        var arcPts: [CGPoint] = []
        for step in 0...18 {
            let t = Double(step) / 18.0
            let mt = 1 - t
            let x = mt * mt * mt * origin.x + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * dest.x
            let y = mt * mt * mt * origin.y + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * dest.y
            arcPts.append(CGPoint(x: x, y: y))
        }
        stroke(points: arcPts, color: galaxy[1], delay: 0.3, life: 1.85, width: 3.6 * scale, segment: 0.46, twinkle: true, additive: true)

        front(.init(kind: .glyph, color: .white, origin: origin, velocity: .zero, delay: 0.05, life: 2.6,
                    size: 108 * scale, trail: 0, beats: [0.32, 0.88]))
        light(.init(kind: .flash, color: galaxy[0], origin: dest, velocity: .zero, delay: 1.05, life: 0.45, size: 145 * scale))
        // Destination star-cluster constellation blooming cleanly where the blown kiss lands (no ring).
        for idx in 0..<7 {
            let a = Double(idx) / 7.0 * 2 * .pi
            let r = (idx == 0 ? 0.0 : range(22, 46)) * scale
            light(.init(kind: .star, color: galaxy[idx % galaxy.count],
                        origin: CGPoint(x: dest.x + cos(a) * r, y: dest.y + sin(a) * r),
                        velocity: .zero, delay: 1.05 + Double(idx) * 0.04, life: 1.1,
                        size: (idx == 0 ? 15 : range(7, 11)) * scale, spin: 0.8, phase: a))
        }
        for _ in 0..<count(32) {
            let target = CGPoint(x: dest.x + range(-45, 45) * scale, y: dest.y + range(-45, 55) * scale)
            front(.init(kind: .heart, color: pick(galaxy), origin: CGPoint(x: origin.x + 30 * scale, y: origin.y - 10 * scale),
                        velocity: .zero, delay: 0.3 + range(0, 0.65), life: range(1.15, 1.85),
                        size: range(14, 28) * scale, twinkle: true, phase: range(0, 6.28),
                        motion: .bezier(
                            control1: CGPoint(x: width * range(0.38, 0.52), y: height * range(0.16, 0.42)),
                            control2: CGPoint(x: width * range(0.58, 0.78), y: height * range(0.42, 0.68)),
                            target: target
                        )))
        }
        for _ in 0..<count(50) {
            light(.init(kind: .star, color: pick(galaxy),
                        origin: CGPoint(x: width * range(0.1, 0.95), y: height * range(0.12, 0.82)),
                        velocity: EffectVector(dx: range(15, 45) * scale, dy: -range(10, 35) * scale),
                        delay: range(0.15, 1.9), life: range(0.8, 1.4),
                        size: range(4, 9.5) * scale, spin: range(-2.5, 2.5), phase: range(0, 6.28)))
        }
        cue(.kissPop, at: 0.32, intensity: 0.86, x: origin.x, pitch: 1.15)
        cue(.swoosh, at: 0.42, intensity: 0.66, x: width * 0.55, pitch: 1.25)
        cue(.sparklePing, at: 1.05, intensity: 0.72, x: dest.x, pitch: 1.42)
        cue(.crystalChoir, at: 1.12, intensity: 0.52, x: dest.x, pitch: 1.24)
        haptic(.tap, at: 0.32, intensity: 0.48, sharpness: 0.86, duration: 0.04)
        haptic(.pulse, at: 1.05, intensity: 0.44, sharpness: 0.55, duration: 0.28)
    }

    /// `forever_infinity`: purely drawn mesmerizing eternity (no flat blue `♾️` box!) — continuous glowing rose-and-gold
    /// calligraphic lemniscate `stroke` infinity loop, twin orbiting glows, 60 figure-8 stardust motes, eternal harp motif,
    /// and gentle figure-8 breathing pulse haptics.
    package mutating func foreverInfinity() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.6
        script.backdropColor = EffectColor(red: 0.06, green: 0.02, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let loop = [EffectColor(red: 1, green: 0.36, blue: 0.64), EffectColor(red: 1, green: 0.84, blue: 0.34),
                    EffectColor(red: 0.70, green: 0.54, blue: 1), .white]
        vignette(at: 0.1, color: loop[0], strength: 0.26, life: 3.4)

        back(.init(kind: .glow, color: loop[0], origin: center, velocity: .zero, delay: 0.1, life: 3.3, size: 195 * scale))
        // Purely drawn glowing rose-and-gold calligraphic lemniscate (∞) strokes!
        for pass in 0..<2 {
            var pts: [CGPoint] = []
            let rx = (108.0 + Double(pass) * 6.0) * scale
            let ry = (50.0 + Double(pass) * 4.0) * scale
            for step in 0...40 {
                let theta = Double(step) / 40.0 * 2.0 * .pi + Double(pass) * .pi
                pts.append(CGPoint(x: center.x + rx * sin(theta), y: center.y + ry * sin(2 * theta) * 0.5))
            }
            stroke(points: pts, color: loop[pass], delay: 0.06 + Double(pass) * 0.16, life: 3.25,
                   width: (pass == 0 ? 5.2 : 3.2) * scale, segment: 0, twinkle: true, additive: true)
        }
        for index in 0..<2 {
            let phase = Double(index) * .pi
            back(.init(kind: .glow, color: loop[index], origin: center, velocity: .zero, delay: 0.1, life: 3.2,
                       size: 74 * scale, phase: phase,
                       motion: .figureEight(center: center, radiusX: 108 * scale, radiusY: 50 * scale, rate: 2.5)))
        }
        for _ in 0..<count(62) {
            let phase = range(0, 6.28)
            light(.init(kind: .spark, color: pick(loop), origin: center, velocity: .zero,
                        delay: range(0.1, 1.8), life: range(1.1, 1.8), size: range(2, 3.8) * scale,
                        trail: 0.08, twinkle: true, phase: phase,
                        motion: .figureEight(center: center, radiusX: range(76, 134) * scale,
                                             radiusY: range(32, 60) * scale, rate: range(2.2, 3.4))))
        }
        cue(.padSwell, at: 0.1, intensity: 0.44, x: center.x, pitch: 0.841)
        // Eternal looping figure-8 harp motif (E5-G#5-B5-E6-B5-G#5-E5).
        motif([(0.22, 1.498, 0.44), (0.56, 1.888, 0.46), (0.90, 2.245, 0.48),
               (1.24, 2.996, 0.52), (1.60, 2.245, 0.46), (1.96, 1.888, 0.44), (2.34, 1.498, 0.42)])
        haptic(.pulse, at: 0.28, intensity: 0.24, sharpness: 0.16, duration: 0.52)
        haptic(.pulse, at: 1.48, intensity: 0.24, sharpness: 0.16, duration: 0.52)
    }

    // MARK: - Fun (4)

    /// `drumroll`: rising tension masterpiece — vibrating snare drum + accelerating snare roll + rising haptic
    /// crescendo swell + buildup tremor -> explosive cymbal gong crash, flash, 13pt shake, confetti & roaring applause!
    package mutating func drumroll() {
        script.acousticSpace = .studio
        script.glyphs = ["🥁"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let crash = 1.18
        let stageColors = [EffectColor(red: 1, green: 0.82, blue: 0.22), EffectColor(red: 1, green: 0.34, blue: 0.42),
                           EffectColor(red: 0.26, green: 0.82, blue: 1), .white]

        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0, life: 2.75,
                    size: 112 * scale, trail: 0, sway: 8 * scale, swayRate: 26, beats: [0.22, 0.52, 0.82, crash]))
        // Accelerating snare drumstick sparks bouncing off the drumhead into the golden cymbal flash (no rings/burst).
        for (i, beat) in [0.22, 0.44, 0.64, 0.80, 0.94, 1.06].enumerated() {
            let side = i % 2 == 0 ? -1.0 : 1.0
            for _ in 0..<4 {
                light(.init(kind: .spark, color: stageColors[0],
                            origin: CGPoint(x: center.x + side * range(10, 28) * scale, y: center.y - 24 * scale),
                            velocity: EffectVector(dx: side * range(35, 110) * scale, dy: -range(65, 155) * scale),
                            gravity: 280 * scale, delay: beat, life: 0.35, size: range(2.2, 3.8) * scale, twinkle: true))
            }
        }
        // Subtle building tremor leading into the cymbal crash!
        shake(at: 0.2, amplitude: 2.5, life: crash - 0.22, frequency: 34)
        haptic(.swell, at: 0.08, intensity: 0.72, sharpness: 0.65, duration: crash - 0.1)

        light(.init(kind: .flash, color: stageColors[0], origin: center, velocity: .zero, delay: crash, life: 0.42, size: 225 * scale))
        flash(at: crash, color: .white, strength: 0.36, life: 0.24)
        shake(at: crash, amplitude: 13, life: 0.4, frequency: 32)
        for _ in 0..<count(74) {
            let angle = range(0, 2 * .pi), speed = range(140, 415) * scale
            confetti(at: center, velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 110 * scale),
                     time: crash + range(0, 0.1), palette: stageColors, gravity: height * 0.48, drag: 1.7)
        }
        cue(.drumroll, at: 0.08, intensity: 0.92, x: center.x, pitch: 1.0)
        cue(.gong, at: crash, intensity: 0.96, x: center.x, pitch: 1.48)
        cue(.applause, at: crash + 0.16, intensity: 0.84, x: center.x, pitch: 1.04)
        haptic(.thud, at: crash, intensity: 1.0, sharpness: 0.82, duration: 0.2)
    }

    /// `level_up`: full 8-bit retro glory — silky controller spring (`stiffness: 8.2`), rising glowing neon `.pixel`
    /// XP chevrons (`trail: 1`) & pixel cubes (`trail: 0`), synthwave rings, dual ascending arcade arpeggios, and 8-bit haptics!
    package mutating func levelUp() {
        script.acousticSpace = .studio
        script.glyphs = ["🎮"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.56
        script.backdropColor = EffectColor(red: 0.04, green: 0.02, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let neon = [EffectColor(red: 0.18, green: 0.96, blue: 0.62), EffectColor(red: 0.32, green: 0.78, blue: 1),
                    EffectColor(red: 1, green: 0.84, blue: 0.24), EffectColor(red: 0.98, green: 0.34, blue: 0.82)]
        vignette(at: 0.08, color: neon[0], strength: 0.26, life: 2.7)

        back(.init(kind: .glow, color: neon[0], origin: center, velocity: .zero, delay: 0.08, life: 2.7, size: 180 * scale))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y + 78 * scale),
                    velocity: .zero, delay: 0.04, life: 2.65, size: 112 * scale, trail: 0,
                    beats: [0.32, 0.62, 0.92],
                    motion: .spring(target: center, stiffness: 8.2, damping: 4.0)))
        // Pure 8-bit retro geometry: expanding pixel square bursts + rising XP chevrons (zero smooth rings).
        for step in 0..<12 {
            let angle = Double(step) / 12.0 * 2 * .pi
            let speed = range(120, 260) * scale
            light(.init(kind: .pixel, color: neon[step % neon.count], origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.5, delay: 0.16 + Double(step % 3) * 0.24, life: 0.85,
                        size: range(10, 16) * scale, trail: 0, twinkle: true))
        }
        // Rising glowing neon 8-bit XP chevrons (trail: 1) & pixel cubes (trail: 0)!
        for idx in 0..<count(44) {
            light(.init(kind: .pixel, color: pick(neon),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.55, 0.98)),
                        velocity: EffectVector(dx: 0, dy: -range(210, 420) * scale),
                        drag: 0.9, delay: range(0, 1.4), life: range(0.75, 1.35),
                        size: range(8, 15) * scale, trail: idx % 2 == 0 ? 1 : 0, twinkle: true))
        }
        for _ in 0..<count(42) {
            light(.init(kind: .spark, color: pick(neon),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.55, 0.98)),
                        velocity: EffectVector(dx: 0, dy: -range(220, 480) * scale),
                        drag: 1.0, delay: range(0, 1.4), life: range(0.65, 1.25),
                        size: range(2.4, 4.4) * scale, trail: 0.07, twinkle: true))
        }
        cue(.arcade, at: 0.08, intensity: 0.9, x: center.x, pitch: 1.0)
        cue(.arcade, at: 0.48, intensity: 0.78, x: center.x, pitch: 1.26)
        cue(.sparklePing, at: 0.88, intensity: 0.78, x: center.x, pitch: 1.48)
        for step in 0..<4 {
            haptic(.tap, at: 0.1 + Double(step) * 0.16, intensity: 0.36 + Double(step) * 0.12, sharpness: 0.92, duration: 0.03)
        }
        haptic(.thud, at: 0.88, intensity: 0.74, sharpness: 0.86, duration: 0.12)
    }

    /// `facepalm`: comedic defeated slump (`stiffness: 4.2`, no jitter!) — temple sweat-drop glyph (`💧`),
    /// orbiting dizzy stars, deadpan slump shake, descending trombone-like low honk, and defeated thud haptic!
    package mutating func facepalm() {
        script.acousticSpace = .studio
        script.glyphs = ["🤦", "💧"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let drop = 0.38
        let cool = [EffectColor(red: 0.42, green: 0.78, blue: 1), EffectColor(red: 1, green: 0.86, blue: 0.28), .white]

        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y - 74 * scale),
                    velocity: .zero, delay: 0, life: 2.55, size: 116 * scale, trail: 0, beats: [drop],
                    motion: .spring(target: center, stiffness: 4.2, damping: 3.6)))
        // Classic anime comedic sweat drop sliding down the temple!
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x + 48 * scale, y: center.y - 44 * scale),
                    velocity: EffectVector(dx: 4 * scale, dy: 65 * scale), gravity: 110 * scale,
                    delay: drop + 0.14, life: 1.35, size: 36 * scale, trail: 1))
        shake(at: drop, amplitude: 7, life: 0.35, frequency: 20)
        for _ in 0..<count(28) {
            front(.init(kind: .drop, color: cool[0],
                        origin: CGPoint(x: center.x + range(-95, 95) * scale, y: center.y - range(20, 70) * scale),
                        velocity: EffectVector(dx: range(-15, 15) * scale, dy: range(90, 210) * scale),
                        gravity: 160 * scale, delay: drop + range(0, 0.9), life: range(0.7, 1.3),
                        size: range(2, 3.6) * scale, trail: 0.06))
        }
        // Deadpan anime vertical gloom lines sliding down upper-right (zero celebratory stars!).
        let gloom = EffectColor(red: 0.44, green: 0.54, blue: 0.74)
        for idx in 0..<4 {
            let gx = center.x + (38 + Double(idx) * 14) * scale
            let topY = center.y - 84 * scale + Double(idx % 2) * 10 * scale
            stroke(points: [CGPoint(x: gx, y: topY), CGPoint(x: gx, y: topY + 62 * scale)],
                   color: gloom, delay: drop + 0.08 + Double(idx) * 0.06, life: 1.65,
                   width: 2.6 * scale, segment: 0, twinkle: false, additive: false)
        }
        cue(.swoosh, at: 0.05, intensity: 0.56, x: center.x, pitch: 0.82)
        cue(.honk, at: drop, intensity: 0.72, x: center.x, pitch: 0.72)
        cue(.honk, at: drop + 0.28, intensity: 0.65, x: center.x, pitch: 0.56)
        haptic(.thud, at: drop, intensity: 0.74, sharpness: 0.22, duration: 0.24)
        haptic(.pulse, at: drop + 0.28, intensity: 0.38, sharpness: 0.14, duration: 0.3)
    }

    /// `duck_parade`: cheerful parade of ducks facing FORWARD (`flip: -1`!) waddling left-to-right across elliptical
    /// pond ripples and rising water bubbles, with playful high-pitched quacks and jaunty waddle-step haptics!
    package mutating func duckParade() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🦆"]  // l10n:exempt: emoji drawn as particles
        let pond = [EffectColor(red: 0.36, green: 0.86, blue: 1), EffectColor(red: 1, green: 0.88, blue: 0.24), .white]
        let ducks = max(5, count(8))

        for index in 0..<ducks {
            let delay = Double(index) * 0.2
            let y = height * (0.66 + Double(index % 3) * 0.06)
            // Negative flip mirrors left-facing 🦆 so every duck marches forward left-to-right!
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: -50 * scale, y: y),
                        velocity: EffectVector(dx: width * 0.52, dy: 0), delay: delay, life: 2.35,
                        size: range(48, 66) * scale, trail: 0, flip: -1, phase: Double(index) * 0.9,
                        motion: .wave(amplitude: 14 * scale, frequency: 6.5)))
            front(.init(kind: .ring, color: pond[0].opacity(0.68), origin: CGPoint(x: width * (0.14 + Double(index) * 0.11), y: y + 18 * scale),
                        velocity: .zero, delay: delay + 0.35, life: 0.95, size: 78 * scale, flip: 0.32))
        }
        for _ in 0..<count(44) {
            front(.init(kind: .bubble, color: pick(pond),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.62, 0.92)),
                        velocity: EffectVector(dx: range(15, 55) * scale, dy: -range(80, 190) * scale),
                        delay: range(0.1, 1.9), life: range(1.1, 1.8), size: range(8, 18) * scale,
                        sway: range(6, 14) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.honk, at: 0.14, intensity: 0.66, x: width * 0.25, pitch: 1.52)
        cue(.bubblePop, at: 0.56, intensity: 0.6, x: width * 0.5, pitch: 1.24)
        cue(.honk, at: 0.96, intensity: 0.66, x: width * 0.72, pitch: 1.62)
        cue(.splash, at: 1.3, intensity: 0.52, x: width * 0.55, pitch: 1.18)
        for step in [0.14, 0.54, 0.96, 1.36] {
            haptic(.tap, at: step, intensity: 0.36, sharpness: 0.72, duration: 0.04)
        }
    }

    // MARK: - Mood (4)

    /// `brain_freeze`: arctic electric jolt — shivering `🥶` struck by 3 jagged cyan bolts with icy flash, frost
    /// perimeter vignette, additive crystalline shards, 6-arm snow crystals, high zap + ice, and rapid shivering haptics!
    package mutating func brainFreeze() {
        script.acousticSpace = .studio
        script.glyphs = ["🥶"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.56
        script.backdropColor = EffectColor(red: 0.03, green: 0.10, blue: 0.20)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let ice = [EffectColor(red: 0.48, green: 0.92, blue: 1), EffectColor(red: 0.78, green: 0.96, blue: 1), .white]
        vignette(at: 0.14, color: ice[0], strength: 0.44, life: 2.7)

        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.75,
                    size: 112 * scale, trail: 0, sway: 7 * scale, swayRate: 30, beats: [0.24, 1.0]))
        flash(at: 0.24, color: ice[0], strength: 0.38, life: 0.2)
        shake(at: 0.24, amplitude: 8.5, life: 0.48, frequency: 36)
        for _ in 0..<3 {
            let start = CGPoint(x: width * range(0.15, 0.85), y: 0)
            var pts = [start]
            for step in 1...5 {
                let frac = Double(step) / 5.0
                pts.append(CGPoint(x: start.x + (center.x - start.x) * frac + range(-22, 22) * scale,
                                   y: start.y + (center.y - start.y) * frac))
            }
            light(.init(kind: .bolt, color: ice[0], origin: .zero, velocity: .zero,
                        delay: range(0.15, 0.75), life: 0.45, size: 2.2 * scale, phase: range(0, 6.28), points: pts))
        }
        for idx in 0..<count(20) {
            let angle = range(0, 2 * .pi), speed = range(110, 290) * scale
            let shardP = EffectScript.Particle(kind: .shard, color: pick(ice), origin: center,
                                                 velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                                                 drag: 1.8, delay: 0.24 + range(0, 0.3), life: range(0.75, 1.35),
                                                 size: range(6, 11) * scale, spin: range(-6, 6), phase: range(0, 6.28))
            if idx % 2 == 0 { front(shardP) } else { light(shardP) }
        }
        for idx in 0..<count(58) {
            front(.init(kind: .flake, color: pick(ice),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: -20 * scale),
                        velocity: EffectVector(dx: range(-30, 30) * scale, dy: height * range(0.28, 0.5)),
                        delay: range(0, 1.5), life: range(1.6, 2.5), size: range(4, 9) * scale,
                        trail: Double(idx % 3), twinkle: true, spin: range(-2.5, 2.5),
                        sway: range(10, 24) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.ice, at: 0.22, intensity: 0.86, x: center.x, pitch: 1.18)
        cue(.zap, at: 0.28, intensity: 0.76, x: center.x, pitch: 1.38)
        cue(.breeze, at: 0.48, intensity: 0.52, x: center.x, pitch: 1.28)
        haptic(.tap, at: 0.24, intensity: 0.88, sharpness: 0.98, duration: 0.04)
        haptic(.flutter, at: 0.34, intensity: 0.56, sharpness: 0.96, duration: 0.55)
    }

    /// `spotlight`: dramatic Broadway reveal — theater darkens as twin wide spotlights sweep inward and SNAP-LOCK onto
    /// center with a crisp `cameraSnap` relay click, flash, shimmering dust bokeh, theatrical chord, and roaring applause!
    package mutating func spotlight() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🎭"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.72
        script.backdropColor = EffectColor(red: 0.04, green: 0.02, blue: 0.08)
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let snap = 0.42
        let beam = [EffectColor(red: 1, green: 0.90, blue: 0.58), EffectColor(red: 1, green: 0.68, blue: 0.34), .white]

        back(.init(kind: .beam, color: beam[0], origin: CGPoint(x: width * 0.14, y: -12 * scale), velocity: .zero,
                   delay: 0.05, life: 3.15, size: height * 0.95, trail: 0.28, spin: 0.1, phase: 1.18))
        back(.init(kind: .beam, color: beam[1], origin: CGPoint(x: width * 0.86, y: -12 * scale), velocity: .zero,
                   delay: 0.12, life: 3.05, size: height * 0.95, trail: 0.28, spin: -0.1, phase: 1.96))
        back(.init(kind: .glow, color: beam[0], origin: center, velocity: .zero, delay: snap, life: 2.65, size: 195 * scale))
        flash(at: snap, color: beam[0], strength: 0.26, life: 0.22)
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: snap - 0.04, life: 2.65,
                    size: 114 * scale, trail: 0, beats: [0.05, 0.85]))
        for _ in 0..<count(44) {
            light(.init(kind: .spark, color: pick(beam),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.15, 0.85)),
                        velocity: EffectVector(dx: range(-14, 14) * scale, dy: -range(15, 50) * scale),
                        drag: 0.7, delay: range(0.2, 2.0), life: range(0.9, 1.6),
                        size: range(1.8, 3.6) * scale, twinkle: true))
        }
        cue(.swoosh, at: 0.06, intensity: 0.56, x: width * 0.3, pitch: 0.85)
        cue(.cameraSnap, at: snap, intensity: 0.92, x: center.x, pitch: 0.95)
        cue(.applause, at: snap + 0.18, intensity: 0.84, x: center.x, pitch: 1.02)
        motif([(snap + 0.3, 1.189, 0.44), (snap + 0.46, 1.498, 0.48), (snap + 0.62, 1.782, 0.52), (snap + 0.80, 2.378, 0.56)], kind: .bell, x: center.x)
        haptic(.tap, at: snap, intensity: 0.78, sharpness: 0.95, duration: 0.04)
        haptic(.flutter, at: snap + 0.22, intensity: 0.28, sharpness: 0.75, duration: 0.38)
        // Volumetric light: the motes are dust in the air, so they only show where a beam passes through them.
        script.lights = [
            .init(origin: CGPoint(x: width * 0.14, y: -12 * scale), angle: 1.18, spin: 0.1, spread: 0.28, reach: height * 0.95,
                  start: 0.05, life: 3.15),
            .init(origin: CGPoint(x: width * 0.86, y: -12 * scale), angle: 1.96, spin: -0.1, spread: 0.28, reach: height * 0.95,
                  start: 0.12, life: 3.05),
        ]
        script.assignMaterial([.spark], .dust)
    }

    /// `bubble_tea`: handcrafted glossy opaque chewy dark boba tapioca pearls (`.orb trail: 1`) bobbing up through
    /// swirling caramel milk-tea glow & translucent bubbles, authentic straw `corkPop`, triple bubble-pops & boba haptics!
    package mutating func bubbleTea() {
        script.acousticSpace = .intimate
        script.glyphs = ["🧋"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.5)
        let boba = [EffectColor(red: 0.84, green: 0.62, blue: 0.38), EffectColor(red: 0.96, green: 0.82, blue: 0.62),
                    EffectColor(red: 0.24, green: 0.15, blue: 0.10), .white]
        vignette(at: 0.08, color: boba[0], strength: 0.22, life: 2.9)

        back(.init(kind: .glow, color: boba[0], origin: center, velocity: .zero, delay: 0.08, life: 2.95, size: 190 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.85,
                    size: 116 * scale, trail: 0, beats: [0.22, 0.72, 1.12]))
        // Glossy opaque chewy dark tapioca boba pearls (.orb trail: 1)!
        for _ in 0..<count(28) {
            front(.init(kind: .orb, color: boba[2],
                        origin: CGPoint(x: width * range(0.14, 0.86), y: height + range(0, 70) * scale),
                        velocity: EffectVector(dx: range(-14, 14) * scale, dy: -range(115, 240) * scale),
                        delay: range(0.05, 1.6), life: range(1.4, 2.2), size: range(8, 15) * scale,
                        trail: 1, phase: range(0, 6.28),
                        motion: .wave(amplitude: range(8, 18) * scale, frequency: range(2.2, 3.8))))
        }
        // Translucent warm caramel-cream foam bubbles (legible on both Light & Dark backgrounds).
        for _ in 0..<count(26) {
            front(.init(kind: .bubble, color: pick([boba[0], boba[1]]),
                        origin: CGPoint(x: width * range(0.12, 0.88), y: height + range(0, 70) * scale),
                        velocity: EffectVector(dx: range(-14, 14) * scale, dy: -range(100, 220) * scale),
                        delay: range(0, 1.6), life: range(1.4, 2.2), size: range(7, 16) * scale,
                        phase: range(0, 6.28),
                        motion: .wave(amplitude: range(8, 16) * scale, frequency: range(2.2, 3.8))))
        }
        cue(.corkPop, at: 0.12, intensity: 0.78, x: center.x, pitch: 1.18)
        cue(.bubblePop, at: 0.34, intensity: 0.72, x: width * 0.4, pitch: 0.96)
        cue(.fizz, at: 0.42, intensity: 0.5, x: center.x, pitch: 1.05)
        cue(.bubblePop, at: 0.74, intensity: 0.68, x: width * 0.58, pitch: 1.24)
        cue(.bubblePop, at: 1.12, intensity: 0.64, x: width * 0.48, pitch: 1.48)
        haptic(.tap, at: 0.12, intensity: 0.62, sharpness: 0.88, duration: 0.04)
        haptic(.tap, at: 0.34, intensity: 0.38, sharpness: 0.8, duration: 0.03)
        haptic(.tap, at: 0.74, intensity: 0.36, sharpness: 0.85, duration: 0.03)
        haptic(.tap, at: 1.12, intensity: 0.34, sharpness: 0.9, duration: 0.03)
    }

    /// `campfire`: authentic starlit woodland hearth (zero burning tent emoji!) — drawn crossed timber logs glowing
    /// ember-orange underneath, stacked organic dancing hearth flames, rising woodsmoke wisps & spiraling embers into
    /// a quiet starry night, crackling firewood audio, and delicate irregular crackle haptics.
    package mutating func campfire() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.70
        script.backdropColor = EffectColor(red: 0.04, green: 0.025, blue: 0.09)
        let fire = CGPoint(x: width / 2, y: height * 0.74)
        let embers = [EffectColor(red: 0.96, green: 0.34, blue: 0.08), EffectColor(red: 1, green: 0.64, blue: 0.16),
                      EffectColor(red: 1, green: 0.88, blue: 0.42)]
        vignette(at: 0.06, color: embers[0], strength: 0.34, life: 3.45)

        // Quiet woodland stars twinkling high above the trees.
        for _ in 0..<count(28) {
            light(.init(kind: .spark, color: EffectColor(red: 0.92, green: 0.95, blue: 1),
                        origin: CGPoint(x: width * unit(), y: height * range(0.04, 0.44)), velocity: .zero,
                        delay: range(0, 0.5), life: range(2.8, 3.5), size: range(0.7, 1.5) * scale, twinkle: true))
        }
        // Warm glowing bed of coals and ambient hearth radiance.
        back(.init(kind: .glow, color: embers[0], origin: fire, velocity: .zero, delay: 0.04, life: 3.45, size: 240 * scale))
        back(.init(kind: .glow, color: EffectColor(red: 1, green: 0.22, blue: 0.04),
                   origin: CGPoint(x: fire.x, y: fire.y + 12 * scale), velocity: .zero, delay: 0.06, life: 3.35, size: 95 * scale))
        // Two crossed dark-umber timber logs resting on the hearth floor (purely drawn, zero tent emoji).
        let logDark = EffectColor(red: 0.28, green: 0.15, blue: 0.08)
        let logWarm = EffectColor(red: 0.42, green: 0.22, blue: 0.10)
        stroke(points: [CGPoint(x: fire.x - 56 * scale, y: fire.y + 28 * scale),
                        CGPoint(x: fire.x + 52 * scale, y: fire.y + 4 * scale)],
               color: logDark, delay: 0.02, life: 3.35, width: 13 * scale, segment: 0, twinkle: false, additive: false)
        stroke(points: [CGPoint(x: fire.x - 52 * scale, y: fire.y + 4 * scale),
                        CGPoint(x: fire.x + 56 * scale, y: fire.y + 28 * scale)],
               color: logWarm, delay: 0.02, life: 3.35, width: 12 * scale, segment: 0, twinkle: false, additive: false)
        // Layered dancing organic hearth flames leaping above the crossed logs.
        for idx in 0..<count(20) {
            let isOuter = idx % 2 == 0
            let flameP = EffectScript.Particle(kind: .flame, color: isOuter ? embers[0] : embers[1],
                                               origin: CGPoint(x: fire.x + range(-32, 32) * scale, y: fire.y - range(4, 18) * scale),
                                               velocity: EffectVector(dx: range(-8, 8) * scale, dy: -range(18, 48) * scale),
                                               drag: 1.3, delay: range(0.04, 2.0), life: range(0.75, 1.3),
                                               size: range(18, 34) * scale, sway: range(3, 8) * scale, swayRate: 5.2, phase: range(0, 6.28))
            if isOuter { front(flameP) } else { light(flameP) }
        }
        // Thin curling woodsmoke rising softly into the night air.
        for _ in 0..<count(14) {
            back(.init(kind: .smoke, color: EffectColor(white: 0.46),
                       origin: CGPoint(x: fire.x + range(-22, 22) * scale, y: fire.y - 44 * scale),
                       velocity: EffectVector(dx: range(-14, 14) * scale, dy: -range(62, 118) * scale),
                       drag: 0.6, delay: range(0.15, 1.9), life: range(1.4, 2.2), size: range(30, 56) * scale,
                       sway: range(10, 22) * scale, swayRate: 1.6, phase: range(0, 6.28)))
        }
        // Spiraling golden campfire embers drifting up into the starry night.
        for _ in 0..<count(58) {
            light(.init(kind: .spark, color: pick(embers),
                        origin: CGPoint(x: fire.x + range(-38, 38) * scale, y: fire.y - range(4, 34) * scale),
                        velocity: EffectVector(dx: range(-24, 24) * scale, dy: -range(88, 225) * scale),
                        drag: 0.9, delay: range(0, 2.1), life: range(0.95, 1.75),
                        size: range(1.6, 3.2) * scale, trail: 0.06, twinkle: true, phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 26) * scale, frequency: range(1.8, 3.4))))
        }
        cue(.fire, at: 0.05, intensity: 0.66, x: fire.x, pitch: 0.88)
        cue(.crackle, at: 0.14, intensity: 0.72, x: fire.x, pitch: 0.98)
        cue(.crackle, at: 1.12, intensity: 0.60, x: fire.x, pitch: 1.08)
        cue(.breeze, at: 0.4, intensity: 0.24, x: width / 2, pitch: 0.82)
        haptic(.flutter, at: 0.16, intensity: 0.18, sharpness: 0.74, duration: 0.36)
        haptic(.flutter, at: 1.18, intensity: 0.16, sharpness: 0.70, duration: 0.38)
        // Advanced materials: layered combustion tongues, black-body cooling embers, billowing smoke.
        script.assignMaterial([.flame], .combustion)
        script.assignMaterial([.spark], .ember) { EffectScript.isWarmEmber($0.color) }
        script.assignMaterial([.smoke], .billow)
    }
}
