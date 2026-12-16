import Foundation

/// Portable FX Library (ADR-0030, Phase 4): reusable procedural visual FX presets that compile down to
/// existing `EffectScript` primitives (particles, sprites, washes, passes) without per-FX engines.
/// Platform-independent (ADR-0015): imports only `Foundation`.
package enum FXKind: String, CaseIterable, Codable, Sendable, Equatable {
    case impactExplosion = "fx.impact.explosion"
    case impactShockwave = "fx.impact.shockwave"
    case impactSparks = "fx.impact.sparks"
    case impactFlash = "fx.impact.flash"
    case impactDebris = "fx.impact.debris"
    case fireFlames = "fx.fire.flames"
    case fireSmoke = "fx.fire.smoke"
    case celebrationConfetti = "fx.celebration.confetti"
    case energyLightning = "fx.energy.lightning"
    case lightGlow = "fx.light.glow"
    case motionTrail = "fx.motion.trail"
    case magicSparkles = "fx.magic.sparkles"

    /// Underlying engine primitives this reusable FX compiles to (Rule 4 capability transparency).
    package var requiredPrimitives: [String] {
        switch self {
        case .impactExplosion: return ["shape.burst", "shape.flame", "shape.spark", "material.combustion", "material.ember"]
        case .impactShockwave: return ["shape.ring"]
        case .impactSparks: return ["shape.spark", "material.ember", "modifier.trail"]
        case .impactFlash: return ["wash.flash", "wash.shake"]
        case .impactDebris: return ["shape.shard", "motion.ballistic"]
        case .fireFlames: return ["shape.flame", "material.combustion"]
        case .fireSmoke: return ["shape.smoke", "material.billow"]
        case .celebrationConfetti: return ["shape.confetti", "material.paper", "material.foil"]
        case .energyLightning: return ["shape.bolt", "shape.glow"]
        case .lightGlow: return ["shape.glow"]
        case .motionTrail: return ["shape.comet", "shape.spark", "modifier.trail"]
        case .magicSparkles: return ["shape.star", "shape.spark", "modifier.twinkle"]
        }
    }
}

/// Spatial anchor for an FX cue: fixed stage fraction, moving character pose, or interaction event position.
package enum FXAnchor: Sendable, Equatable {
    case point(x: Double, y: Double)
    case character(id: String, offsetX: Double, offsetY: Double)
    case event(id: String, offsetX: Double, offsetY: Double)

    package func resolve(
        at time: Double,
        characters: [CharacterTrack],
        events: [String: (t: Double, x: Double, y: Double)],
        width: Double,
        height: Double
    ) -> CGPoint {
        switch self {
        case let .point(x, y):
            return CGPoint(x: x * width, y: y * height)
        case let .character(id, ox, oy):
            if let track = characters.first(where: { $0.id == id }) {
                let clamped = min(max(time, track.start), track.end)
                if let pose = track.pose(at: clamped) {
                    return CGPoint(x: (pose.x + ox) * width, y: (pose.y + oy) * height)
                }
            }
            return CGPoint(x: (0.5 + ox) * width, y: (0.5 + oy) * height)
        case let .event(id, ox, oy):
            if let ev = events[id] {
                return CGPoint(x: (ev.x + ox) * width, y: (ev.y + oy) * height)
            }
            return CGPoint(x: (0.5 + ox) * width, y: (0.5 + oy) * height)
        }
    }
}

package struct FXCue: Sendable, Equatable {
    package var id: String?
    package var kind: FXKind
    package var at: FXAnchor
    package var target: FXAnchor?
    package var start: Double
    package var duration: Double
    package var intensity: Double
    package var scale: Double
    package var direction: Double?
    package var colors: [EffectColor]
    package var seed: UInt64

    package init(
        id: String? = nil,
        kind: FXKind,
        at: FXAnchor,
        target: FXAnchor? = nil,
        start: Double,
        duration: Double,
        intensity: Double = 1.0,
        scale: Double = 1.0,
        direction: Double? = nil,
        colors: [EffectColor] = [],
        seed: UInt64 = 0
    ) {
        self.id = id
        self.kind = kind
        self.at = at
        self.target = target
        self.start = max(0, start)
        self.duration = max(duration, 0.05)
        self.intensity = min(max(intensity, 0.05), 1.0)
        self.scale = min(max(scale, 0.1), 4.0)
        self.direction = direction
        self.colors = colors
        self.seed = seed
    }
}

package enum FXLibrary {
    private static func unit(_ rng: inout SplitMix) -> Double {
        Double(rng.next() >> 11) / Double(UInt64(1) << 53)
    }
    private static func range(_ rng: inout SplitMix, _ lo: Double, _ hi: Double) -> Double {
        lo + (hi - lo) * unit(&rng)
    }
    private static func pick<T>(_ rng: inout SplitMix, _ items: [T]) -> T {
        items[Int(rng.next() % UInt64(items.count))]
    }

    private static func defaultPalette(for kind: FXKind) -> [EffectColor] {
        switch kind {
        case .impactExplosion, .fireFlames:
            return [EffectColor(red: 1.0, green: 0.92, blue: 0.55), EffectColor(red: 1.0, green: 0.52, blue: 0.12), EffectColor(red: 0.92, green: 0.22, blue: 0.06)]
        case .impactShockwave:
            return [EffectColor(red: 1.0, green: 0.88, blue: 0.65), EffectColor(red: 1.0, green: 0.58, blue: 0.2)]
        case .impactSparks:
            return [EffectColor(red: 1.0, green: 0.95, blue: 0.65), EffectColor(red: 1.0, green: 0.68, blue: 0.18)]
        case .impactFlash:
            return [EffectColor(red: 1.0, green: 0.96, blue: 0.86)]
        case .impactDebris:
            return [EffectColor(red: 0.28, green: 0.25, blue: 0.24), EffectColor(red: 0.48, green: 0.42, blue: 0.38), EffectColor(red: 0.85, green: 0.42, blue: 0.16)]
        case .fireSmoke:
            return [EffectColor(red: 0.36, green: 0.35, blue: 0.38, opacity: 0.72), EffectColor(red: 0.24, green: 0.24, blue: 0.27, opacity: 0.65)]
        case .celebrationConfetti:
            return [
                EffectColor(red: 1.0, green: 0.26, blue: 0.42),
                EffectColor(red: 1.0, green: 0.80, blue: 0.14),
                EffectColor(red: 0.20, green: 0.78, blue: 1.0),
                EffectColor(red: 0.45, green: 0.92, blue: 0.42),
                EffectColor(red: 0.78, green: 0.36, blue: 1.0),
            ]
        case .energyLightning:
            return [EffectColor(red: 0.55, green: 0.88, blue: 1.0), EffectColor(red: 0.82, green: 0.96, blue: 1.0)]
        case .lightGlow:
            return [EffectColor(red: 1.0, green: 0.84, blue: 0.36, opacity: 0.78)]
        case .motionTrail:
            return [EffectColor(red: 0.95, green: 0.92, blue: 1.0), EffectColor(red: 0.55, green: 0.82, blue: 1.0)]
        case .magicSparkles:
            return [EffectColor(red: 1.0, green: 0.92, blue: 0.48), EffectColor(red: 1.0, green: 0.72, blue: 0.92), EffectColor(red: 0.72, green: 0.92, blue: 1.0)]
        }
    }

    /// Compiles one reusable `FXCue` into `stage.script` using exclusively its own seeded `SplitMix` stream.
    package static func compile(
        _ cue: FXCue,
        into stage: inout EffectStage,
        characters: [CharacterTrack] = [],
        events: [String: (t: Double, x: Double, y: Double)] = [:]
    ) {
        var rng = SplitMix(seed: cue.seed)
        let palette = cue.colors.isEmpty ? defaultPalette(for: cue.kind) : cue.colors
        let s = stage.scale * cue.scale
        let origin = cue.at.resolve(at: cue.start, characters: characters, events: events, width: stage.width, height: stage.height)

        switch cue.kind {
        case .impactExplosion:
            // Bright blast core.
            stage.light(.init(
                kind: .burst, color: palette[0], origin: origin, velocity: .zero,
                delay: cue.start, life: min(cue.duration * 0.45, 0.45), size: 95 * s * cue.intensity
            ))
            // Outward combustion flames.
            let flameCount = max(6, stage.count(18 * cue.intensity))
            for _ in 0..<flameCount {
                let angle = range(&rng, 0, .pi * 2)
                let speed = range(&rng, 55, 220) * s
                stage.front(.init(
                    kind: .flame, color: pick(&rng, palette), origin: origin,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 35 * s),
                    gravity: -40 * s, drag: 2.6,
                    delay: cue.start + range(&rng, 0, 0.08),
                    life: range(&rng, 0.35, min(cue.duration, 0.95)),
                    size: range(&rng, 22, 46) * s,
                    spin: range(&rng, -2.5, 2.5),
                    material: .combustion
                ))
            }
            // Radial hot ember sparks.
            let sparkCount = max(10, stage.count(36 * cue.intensity))
            for _ in 0..<sparkCount {
                let angle = range(&rng, 0, .pi * 2)
                let speed = range(&rng, 140, 420) * s
                stage.light(.init(
                    kind: .spark, color: pick(&rng, palette), origin: origin,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: 260 * s, drag: 1.9,
                    delay: cue.start + range(&rng, 0, 0.06),
                    life: range(&rng, 0.35, min(cue.duration, 1.1)),
                    size: range(&rng, 3.0, 6.5) * s,
                    trail: 0.09,
                    material: .ember
                ))
            }

        case .impactShockwave:
            let rings = cue.intensity > 0.7 ? 2 : 1
            for i in 0..<rings {
                stage.front(.init(
                    kind: .ring, color: palette[i % palette.count], origin: origin, velocity: .zero,
                    delay: cue.start + Double(i) * 0.07,
                    life: cue.duration * (i == 0 ? 1.0 : 0.8),
                    size: (150 + Double(i) * 45) * s * cue.intensity
                ))
            }

        case .impactSparks:
            let count = max(8, stage.count(32 * cue.intensity))
            for i in 0..<count {
                let frac = count > 1 ? Double(i) / Double(count - 1) : 0
                let emitTime = cue.start + frac * max(cue.duration * 0.65, 0.05)
                let pt = cue.at.resolve(at: emitTime, characters: characters, events: events, width: stage.width, height: stage.height)
                let angle: Double
                if let dir = cue.direction {
                    angle = dir + range(&rng, -0.55, 0.55)
                } else {
                    angle = range(&rng, 0, .pi * 2)
                }
                let speed = range(&rng, 110, 320) * s
                stage.light(.init(
                    kind: .spark, color: pick(&rng, palette), origin: pt,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: 280 * s, drag: 1.6,
                    delay: emitTime,
                    life: range(&rng, 0.25, 0.65),
                    size: range(&rng, 2.8, 5.5) * s,
                    trail: 0.08,
                    material: .ember
                ))
            }

        case .impactFlash:
            stage.flash(at: cue.start, color: palette[0], strength: 0.65 * cue.intensity, life: min(cue.duration, 0.35))
            if cue.intensity >= 0.5 {
                stage.shake(at: cue.start, amplitude: 11 * cue.intensity * cue.scale, life: min(cue.duration + 0.15, 0.5))
            }

        case .impactDebris:
            let count = max(6, stage.count(20 * cue.intensity))
            for _ in 0..<count {
                let angle = cue.direction.map { $0 + range(&rng, -0.9, 0.9) } ?? range(&rng, -2.6, -0.5)
                let speed = range(&rng, 130, 360) * s
                stage.front(.init(
                    kind: .shard, color: pick(&rng, palette), origin: origin,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: 540 * s, drag: 0.7,
                    delay: cue.start + range(&rng, 0, 0.05),
                    life: range(&rng, 0.55, min(cue.duration, 1.4)),
                    size: range(&rng, 6, 14) * s,
                    spin: range(&rng, -9, 9)
                ))
            }

        case .fireFlames:
            let count = max(8, stage.count(24 * cue.intensity))
            for i in 0..<count {
                let emitTime = cue.start + Double(i) / Double(max(count, 1)) * cue.duration * 0.7
                let pt = cue.at.resolve(at: emitTime, characters: characters, events: events, width: stage.width, height: stage.height)
                if let dir = cue.direction {
                    let angle = dir + range(&rng, -0.22, 0.22)
                    let speed = range(&rng, 85, 165) * s
                    let ox = pt.x + range(&rng, -12, 12) * s
                    let oy = pt.y + range(&rng, -6, 6) * s
                    let vx = cos(angle) * speed
                    let vy = sin(angle) * speed
                    stage.front(.init(
                        kind: .flame, color: pick(&rng, palette),
                        origin: CGPoint(x: ox, y: oy),
                        velocity: EffectVector(dx: vx, dy: vy),
                        gravity: sin(dir) * 45 * s, drag: 1.1,
                        delay: emitTime,
                        life: range(&rng, 0.30, 0.65),
                        size: range(&rng, 20, 42) * s,
                        phase: .pi / 2,
                        orientToPath: true,
                        material: .combustion
                    ))
                } else {
                    stage.front(.init(
                        kind: .flame, color: pick(&rng, palette),
                        origin: CGPoint(x: pt.x + range(&rng, -18, 18) * s, y: pt.y + range(&rng, -8, 10) * s),
                        velocity: EffectVector(dx: range(&rng, -24, 24) * s, dy: range(&rng, -135, -65) * s),
                        gravity: -45 * s, drag: 1.1,
                        delay: emitTime,
                        life: range(&rng, 0.35, 0.75),
                        size: range(&rng, 20, 42) * s,
                        material: .combustion
                    ))
                }
            }

        case .fireSmoke:
            let count = max(6, stage.count(16 * cue.intensity))
            for i in 0..<count {
                let emitTime = cue.start + Double(i) / Double(max(count, 1)) * cue.duration * 0.45
                let pt = cue.at.resolve(at: emitTime, characters: characters, events: events, width: stage.width, height: stage.height)
                if let dir = cue.direction {
                    let angle = dir + range(&rng, -0.65, 0.65)
                    let speed = range(&rng, 40, 105) * s
                    stage.back(.init(
                        kind: .smoke, color: pick(&rng, palette),
                        origin: CGPoint(x: pt.x + range(&rng, -22, 22) * s, y: pt.y + range(&rng, -10, 10) * s),
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: sin(dir) * 18 * s, drag: 1.4,
                        delay: emitTime,
                        life: range(&rng, 0.7, min(cue.duration, 1.8)),
                        size: range(&rng, 44, 88) * s,
                        spin: range(&rng, -1.2, 1.2),
                        material: .billow
                    ))
                } else {
                    stage.back(.init(
                        kind: .smoke, color: pick(&rng, palette),
                        origin: CGPoint(x: pt.x + range(&rng, -22, 22) * s, y: pt.y + range(&rng, -12, 12) * s),
                        velocity: EffectVector(dx: range(&rng, -45, 45) * s, dy: range(&rng, -90, -35) * s),
                        gravity: -18 * s, drag: 1.4,
                        delay: emitTime,
                        life: range(&rng, 0.7, min(cue.duration, 1.8)),
                        size: range(&rng, 44, 88) * s,
                        spin: range(&rng, -1.2, 1.2),
                        material: .billow
                    ))
                }
            }

        case .celebrationConfetti:
            let count = max(14, stage.count(48 * cue.intensity))
            for _ in 0..<count {
                let angle = cue.direction.map { $0 + range(&rng, -0.75, 0.75) } ?? range(&rng, -.pi * 0.92, -.pi * 0.08)
                let speed = range(&rng, 140, 380) * s
                let variant = Double(rng.next() % 3) // rectangle, circle, streamer
                let isFoil = (rng.next() % 3) == 0
                stage.front(.init(
                    kind: .confetti, color: pick(&rng, palette),
                    origin: CGPoint(x: origin.x + range(&rng, -24, 24) * s, y: origin.y + range(&rng, -16, 16) * s),
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: 240 * s, drag: 1.35,
                    delay: cue.start + range(&rng, 0, min(0.25, cue.duration * 0.25)),
                    life: range(&rng, max(0.8, cue.duration * 0.65), min(cue.duration, 2.8)),
                    size: range(&rng, 6.5, 11.5) * s,
                    trail: variant,
                    spin: range(&rng, -7, 7),
                    flip: range(&rng, 1.4, 3.6),
                    sway: range(&rng, 8, 22) * s,
                    swayRate: range(&rng, 2.0, 4.5),
                    phase: range(&rng, 0, .pi * 2),
                    material: isFoil ? .foil : .paper
                ))
            }

        case .energyLightning:
            let targetPt = cue.target?.resolve(at: cue.start, characters: characters, events: events, width: stage.width, height: stage.height)
            let boltCount = max(2, Int((3 + 3 * cue.intensity).rounded()))
            for b in 0..<boltCount {
                let endPt: CGPoint
                if let t = targetPt {
                    endPt = t
                } else {
                    let angle = cue.direction.map { $0 + range(&rng, -0.5, 0.5) } ?? range(&rng, 0, .pi * 2)
                    let reach = range(&rng, 110, 195) * s
                    endPt = CGPoint(x: origin.x + cos(angle) * reach, y: origin.y + sin(angle) * reach)
                }
                let segments = 7
                var pts: [CGPoint] = []
                let dx = endPt.x - origin.x
                let dy = endPt.y - origin.y
                let len = max(hypot(dx, dy), 1)
                let nx = -dy / len
                let ny = dx / len
                for k in 0...segments {
                    let u = Double(k) / Double(segments)
                    let jitter = (k == 0 || k == segments) ? 0 : range(&rng, -18, 18) * s
                    pts.append(CGPoint(x: origin.x + dx * u + nx * jitter, y: origin.y + dy * u + ny * jitter))
                }
                stage.light(.init(
                    kind: .bolt, color: pick(&rng, palette), origin: origin, velocity: .zero,
                    delay: cue.start + Double(b) * 0.06,
                    life: min(0.32, cue.duration * 0.6),
                    size: range(&rng, 2.8, 5.0) * s,
                    points: pts
                ))
            }
            stage.back(.init(
                kind: .glow, color: palette[0], origin: origin, velocity: .zero,
                delay: cue.start, life: cue.duration, size: 130 * s * cue.intensity
            ))

        case .lightGlow:
            let pulses = 2
            for i in 0..<pulses {
                let emitTime = cue.start + Double(i) * cue.duration * 0.35
                let pt = cue.at.resolve(at: emitTime, characters: characters, events: events, width: stage.width, height: stage.height)
                stage.back(.init(
                    kind: .glow, color: palette[i % palette.count], origin: pt, velocity: .zero,
                    delay: emitTime, life: cue.duration * 0.75, size: (115 + Double(i) * 30) * s * cue.intensity
                ))
            }

        case .motionTrail:
            let samples = max(8, stage.count(22 * cue.intensity))
            for i in 0..<samples {
                let u = Double(i) / Double(max(samples - 1, 1))
                let t = cue.start + u * cue.duration * 0.8
                let pt = cue.at.resolve(at: t, characters: characters, events: events, width: stage.width, height: stage.height)
                let nextPt = cue.at.resolve(at: min(t + 0.03, cue.start + cue.duration), characters: characters, events: events, width: stage.width, height: stage.height)
                let vx = (nextPt.x - pt.x) * -4.0 + range(&rng, -25, 25) * s
                let vy = (nextPt.y - pt.y) * -4.0 + range(&rng, -25, 25) * s
                stage.light(.init(
                    kind: .comet, color: pick(&rng, palette), origin: pt,
                    velocity: EffectVector(dx: vx, dy: vy), drag: 3.0,
                    delay: t, life: 0.28, size: range(&rng, 4.0, 7.5) * s, trail: 0.14
                ))
            }

        case .magicSparkles:
            let count = max(10, stage.count(28 * cue.intensity))
            for i in 0..<count {
                let emitTime = cue.start + Double(i) / Double(max(count, 1)) * cue.duration * 0.55
                let pt = cue.at.resolve(at: emitTime, characters: characters, events: events, width: stage.width, height: stage.height)
                let angle = range(&rng, 0, .pi * 2)
                let radius = range(&rng, 22, 85) * s
                let startPt = CGPoint(x: pt.x + cos(angle) * radius, y: pt.y + sin(angle) * radius)
                stage.front(.init(
                    kind: .star, color: pick(&rng, palette), origin: startPt,
                    velocity: EffectVector(dx: cos(angle) * 26 * s, dy: sin(angle) * 26 * s - 22 * s),
                    drag: 1.4,
                    delay: emitTime,
                    life: range(&rng, 0.45, min(cue.duration, 1.2)),
                    size: range(&rng, 7, 14) * s,
                    twinkle: true,
                    spin: range(&rng, -2.5, 2.5),
                    phase: range(&rng, 0, .pi * 2)
                ))
            }
        }
    }
}
