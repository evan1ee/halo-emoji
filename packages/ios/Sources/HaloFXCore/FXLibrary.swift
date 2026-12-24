#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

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
        case .impactExplosion: return ["shape.flash", "shape.ring", "shape.flame", "shape.spark", "material.combustion", "material.ember"]
        case .impactShockwave: return ["shape.ring"]
        case .impactSparks: return ["shape.spark", "material.ember", "modifier.trail"]
        case .impactFlash: return ["wash.flash", "wash.shake"]
        case .impactDebris: return ["shape.shard", "motion.ballistic"]
        case .fireFlames: return ["shape.flame", "material.combustion"]
        case .fireSmoke: return ["shape.smoke", "material.billow"]
        case .celebrationConfetti: return ["shape.confetti", "material.paper", "material.foil"]
        case .energyLightning: return ["shape.bolt", "shape.glow", "shape.spark"]
        case .lightGlow: return ["shape.glow"]
        case .motionTrail: return ["shape.comet", "shape.spark", "modifier.trail"]
        case .magicSparkles: return ["shape.star", "shape.spark", "modifier.twinkle"]
        }
    }
}

/// Scalar parameter value for `fx[].params` (`number`, `string`, or `boolean` in Schema 5).
package enum FXParamValue: Sendable, Equatable {
    case number(Double)
    case string(String)
    case bool(Bool)

    package var doubleValue: Double? {
        if case let .number(v) = self { return v }
        return nil
    }
    package var intValue: Int? {
        if case let .number(v) = self { return Int(v.rounded()) }
        return nil
    }
    package var stringValue: String? {
        if case let .string(v) = self { return v }
        return nil
    }
    package var boolValue: Bool? {
        if case let .bool(v) = self { return v }
        return nil
    }
}

/// Optional target render layer override (`fx[].layer` in Schema 5).
package enum FXLayerOverride: String, Codable, Sendable, Equatable {
    case back, light, front, auto
}

/// Spatial anchor for an FX cue: fixed stage fraction, moving character pose, or interaction event position.
package enum FXAnchor: Sendable, Equatable {
    case point(x: Double, y: Double)
    /// `part` names a place on its artwork; without one it is where the character is.
    case character(id: String, offsetX: Double, offsetY: Double, part: EmojiPart? = nil)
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
        case let .character(id, ox, oy, part):
            if let track = characters.first(where: { $0.id == id }) {
                let clamped = min(max(time, track.start), track.end)
                if let pose = track.pose(at: clamped) {
                    let reach = part.map { pose.reach(to: $0, on: CGSize(width: width, height: height)) } ?? .zero
                    return CGPoint(x: (pose.x + ox) * width + reach.x, y: (pose.y + oy) * height + reach.y)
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
    package var layer: FXLayerOverride?
    package var params: [String: FXParamValue]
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
        layer: FXLayerOverride? = nil,
        params: [String: FXParamValue] = [:],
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
        self.layer = layer
        self.params = params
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

    /// Routes a particle to `cue.layer` when specified and drawable on that layer, otherwise `defaultLayer`.
    private static func emit(
        _ particle: EffectScript.Particle,
        defaultLayer: String,
        override: FXLayerOverride?,
        into stage: inout EffectStage
    ) {
        let target: String
        if let override, override != .auto,
           let allowed = EffectRecipe.drawable[override.rawValue],
           allowed.contains("\(particle.kind)") {
            target = override.rawValue
        } else {
            target = defaultLayer
        }
        switch target {
        case "back": stage.back(particle)
        case "light": stage.light(particle)
        default: stage.front(particle)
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
        // Embers take their colour from their heat, so sparks given colours of their own are plain sparks.
        let sparkMaterial: EffectScript.Particle.Material? = cue.colors.isEmpty ? .ember : nil
        let s = stage.scale * cue.scale
        let origin = cue.at.resolve(at: cue.start, characters: characters, events: events, width: stage.width, height: stage.height)
        let layerOverride = cue.layer
        let params = cue.params
        func num(_ key: String) -> Double? { params[key]?.doubleValue }
        func int(_ key: String) -> Int? { params[key]?.intValue }
        func flag(_ key: String) -> Bool? { params[key]?.boolValue }

        switch cue.kind {
        case .impactExplosion:
            // Layered incandescent flash core + flare spikes (replaces comic `.burst` polygon).
            let coreSize = (num("coreSize") ?? 88) * s * cue.intensity
            emit(.init(
                kind: .flash, color: palette[0], origin: origin, velocity: .zero,
                delay: cue.start, life: min(cue.duration * 0.22, 0.16), size: coreSize
            ), defaultLayer: "light", override: layerOverride, into: &stage)
            let starCount = max(0, min(8, int("starCount") ?? 3))
            for _ in 0..<starCount {
                let angle = range(&rng, 0, .pi * 2)
                let speed = range(&rng, 10, 38) * s
                emit(.init(
                    kind: .star, color: EffectColor(red: 1.0, green: 0.98, blue: 0.90), origin: origin,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    delay: cue.start, life: min(cue.duration * 0.28, 0.22),
                    size: range(&rng, 16, 30) * s * cue.intensity
                ), defaultLayer: "light", override: layerOverride, into: &stage)
            }
            // Expanding shockwave ring.
            if flag("shockwave") ?? true {
                emit(.init(
                    kind: .ring, color: palette[0], origin: origin, velocity: .zero,
                    delay: cue.start, life: min(cue.duration * 0.55, 0.42),
                    size: (num("shockwaveRadius") ?? 140) * s * cue.intensity
                ), defaultLayer: "light", override: layerOverride, into: &stage)
            }
            // Outward combustion flames.
            let flameCount = max(0, int("flameCount").map { stage.count(Double($0)) } ?? max(6, stage.count(18 * cue.intensity)))
            let flameDrag = num("drag") ?? 2.6
            for _ in 0..<flameCount {
                let angle = range(&rng, 0, .pi * 2)
                let speed = range(&rng, 55, 220) * s * (num("speedScale") ?? 1.0)
                emit(.init(
                    kind: .flame, color: pick(&rng, palette), origin: origin,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 35 * s),
                    gravity: (num("gravity") ?? -40) * s, drag: flameDrag,
                    delay: cue.start + range(&rng, 0, 0.08),
                    life: range(&rng, 0.35, min(cue.duration, 0.95)),
                    size: range(&rng, 22, 46) * s,
                    spin: range(&rng, -2.5, 2.5),
                    material: .combustion
                ), defaultLayer: "front", override: layerOverride, into: &stage)
            }
            // Radial hot ember sparks.
            let sparkCount = max(0, int("sparkCount").map { stage.count(Double($0)) } ?? max(10, stage.count(36 * cue.intensity)))
            for _ in 0..<sparkCount {
                let angle = range(&rng, 0, .pi * 2)
                let speed = range(&rng, 140, 420) * s * (num("speedScale") ?? 1.0)
                emit(.init(
                    kind: .spark, color: pick(&rng, palette), origin: origin,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: 260 * s, drag: 1.9,
                    delay: cue.start + range(&rng, 0, 0.06),
                    life: range(&rng, 0.35, min(cue.duration, 1.1)),
                    size: range(&rng, 3.0, 6.5) * s,
                    trail: num("trail") ?? 0.09,
                    material: sparkMaterial
                ), defaultLayer: "light", override: layerOverride, into: &stage)
            }
            // Optional PyroFXModules-style smoke & paper shreds when requested via `params`.
            if let smokeCount = int("smokeCount"), smokeCount > 0 {
                PyroFXModules.SmokePuff(
                    originX: origin.x / max(stage.width, 1),
                    originY: origin.y / max(stage.height, 1),
                    start: cue.start + 0.02,
                    count: smokeCount,
                    sizeRange: (24 * cue.scale)...(48 * cue.scale)
                ).emit(into: &stage, seed: EffectNoise.derive(cue.seed, 0x530C))
            }
            if let paperCount = int("paperCount"), paperCount > 0 {
                PyroFXModules.PaperFragment(
                    originX: origin.x / max(stage.width, 1),
                    originY: origin.y / max(stage.height, 1),
                    start: cue.start,
                    count: paperCount
                ).emit(into: &stage, seed: EffectNoise.derive(cue.seed, 0x9A9E))
            }

        case .impactShockwave:
            let rings = max(1, min(6, int("rings") ?? (cue.intensity > 0.7 ? 2 : 1)))
            let baseRadius = num("radius") ?? 150
            for i in 0..<rings {
                emit(.init(
                    kind: .ring, color: palette[i % palette.count], origin: origin, velocity: .zero,
                    delay: cue.start + Double(i) * (num("stagger") ?? 0.07),
                    life: cue.duration * (i == 0 ? 1.0 : 0.8),
                    size: (baseRadius + Double(i) * 45) * s * cue.intensity
                ), defaultLayer: "front", override: layerOverride, into: &stage)
            }

        case .impactSparks:
            let count = max(4, int("count").map { stage.count(Double($0)) } ?? max(8, stage.count(32 * cue.intensity)))
            let spread = num("spread") ?? 0.55
            let speedScale = num("speedScale") ?? 1.0
            let grav = (num("gravity") ?? 280) * s
            let drag = num("drag") ?? 1.6
            let trail = num("trail") ?? 0.08
            let twinkle = flag("twinkle") ?? false
            for i in 0..<count {
                let frac = count > 1 ? Double(i) / Double(count - 1) : 0
                let emitTime = cue.start + frac * max(cue.duration * (num("window") ?? 0.65), 0.05)
                let pt = cue.at.resolve(at: emitTime, characters: characters, events: events, width: stage.width, height: stage.height)
                let angle: Double
                if let dir = cue.direction {
                    angle = dir + range(&rng, -spread, spread)
                } else {
                    angle = range(&rng, 0, .pi * 2)
                }
                let speed = range(&rng, 110, 320) * s * speedScale
                emit(.init(
                    kind: .spark, color: pick(&rng, palette), origin: pt,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: grav, drag: drag,
                    delay: emitTime,
                    life: range(&rng, 0.25, 0.65),
                    size: range(&rng, 2.8, 5.5) * s,
                    trail: trail,
                    twinkle: twinkle,
                    material: sparkMaterial
                ), defaultLayer: "light", override: layerOverride, into: &stage)
            }
            if flag("emberCore") == true {
                let flickers = max(3, Int((cue.duration / 0.11).rounded()))
                for i in 0..<flickers {
                    let frac = Double(i) / Double(max(1, flickers - 1))
                    let t = max(0, cue.start + frac * cue.duration + range(&rng, -0.02, 0.02))
                    let pt = cue.at.resolve(at: t, characters: characters, events: events, width: stage.width, height: stage.height)
                    emit(.init(
                        kind: .flash, color: palette[0], origin: pt, velocity: .zero,
                        delay: t, life: range(&rng, 0.06, 0.10), size: range(&rng, 24, 38) * s
                    ), defaultLayer: "light", override: layerOverride, into: &stage)
                }
            }

        case .impactFlash:
            let strength = min(1.0, max(0.02, num("strength") ?? (0.65 * cue.intensity)))
            stage.flash(at: cue.start, color: palette[0], strength: strength, life: min(cue.duration, 0.35))
            let shouldShake = flag("shake") ?? (cue.intensity >= 0.5)
            if shouldShake {
                let amp = num("shakeAmplitude") ?? (11 * cue.intensity * cue.scale)
                stage.shake(at: cue.start, amplitude: amp, life: min(cue.duration + 0.15, 0.5))
            }
            if let starCount = int("starCount"), starCount > 0 {
                PyroFXModules.IgnitionFlash(
                    originX: origin.x / max(stage.width, 1),
                    originY: origin.y / max(stage.height, 1),
                    time: cue.start,
                    life: min(cue.duration, 0.14),
                    size: 64 * cue.scale * cue.intensity,
                    starCount: starCount,
                    color: palette[0]
                ).emit(into: &stage, seed: EffectNoise.derive(cue.seed, 0xF1A5))
            }

        case .impactDebris:
            if flag("paper") == true {
                PyroFXModules.PaperFragment(
                    originX: origin.x / max(stage.width, 1),
                    originY: origin.y / max(stage.height, 1),
                    start: cue.start,
                    count: int("count") ?? max(6, Int(18 * cue.intensity)),
                    colors: palette
                ).emit(into: &stage, seed: EffectNoise.derive(cue.seed, 0x9A9E))
                break
            }
            let count = max(4, int("count").map { stage.count(Double($0)) } ?? max(6, stage.count(20 * cue.intensity)))
            let spread = num("spread") ?? 0.9
            let grav = (num("gravity") ?? 540) * s
            let drag = num("drag") ?? 0.7
            for _ in 0..<count {
                let angle = cue.direction.map { $0 + range(&rng, -spread, spread) } ?? range(&rng, -2.6, -0.5)
                let speed = range(&rng, 130, 360) * s * (num("speedScale") ?? 1.0)
                emit(.init(
                    kind: .shard, color: pick(&rng, palette), origin: origin,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: grav, drag: drag,
                    delay: cue.start + range(&rng, 0, 0.05),
                    life: range(&rng, 0.55, min(cue.duration, 1.4)),
                    size: range(&rng, 6, 14) * s,
                    spin: range(&rng, -9, 9)
                ), defaultLayer: "front", override: layerOverride, into: &stage)
            }

        case .fireFlames:
            let count = max(4, int("count").map { stage.count(Double($0)) } ?? max(8, stage.count(24 * cue.intensity)))
            let spread = num("spread") ?? 0.22
            let drag = num("drag") ?? 1.1
            for i in 0..<count {
                let emitTime = cue.start + Double(i) / Double(max(count, 1)) * cue.duration * 0.7
                let pt = cue.at.resolve(at: emitTime, characters: characters, events: events, width: stage.width, height: stage.height)
                if let dir = cue.direction {
                    let angle = dir + range(&rng, -spread, spread)
                    let speed = range(&rng, 85, 165) * s * (num("speedScale") ?? 1.0)
                    let ox = pt.x + range(&rng, -12, 12) * s
                    let oy = pt.y + range(&rng, -6, 6) * s
                    let vx = cos(angle) * speed
                    let vy = sin(angle) * speed
                    emit(.init(
                        kind: .flame, color: pick(&rng, palette),
                        origin: CGPoint(x: ox, y: oy),
                        velocity: EffectVector(dx: vx, dy: vy),
                        gravity: sin(dir) * 45 * s, drag: drag,
                        delay: emitTime,
                        life: range(&rng, 0.30, 0.65),
                        size: range(&rng, 20, 42) * s,
                        phase: .pi / 2,
                        orientToPath: true,
                        material: .combustion
                    ), defaultLayer: "front", override: layerOverride, into: &stage)
                } else {
                    emit(.init(
                        kind: .flame, color: pick(&rng, palette),
                        origin: CGPoint(x: pt.x + range(&rng, -18, 18) * s, y: pt.y + range(&rng, -8, 10) * s),
                        velocity: EffectVector(dx: range(&rng, -24, 24) * s, dy: range(&rng, -135, -65) * s),
                        gravity: (num("gravity") ?? -45) * s, drag: drag,
                        delay: emitTime,
                        life: range(&rng, 0.35, 0.75),
                        size: range(&rng, 20, 42) * s,
                        material: .combustion
                    ), defaultLayer: "front", override: layerOverride, into: &stage)
                }
            }

        case .fireSmoke:
            let count = max(3, int("count").map { stage.count(Double($0)) } ?? max(6, stage.count(16 * cue.intensity)))
            let spread = num("spread") ?? 0.65
            let buoyancy = num("buoyancy") ?? -18
            let drag = num("drag") ?? 1.4
            for i in 0..<count {
                let emitTime = cue.start + Double(i) / Double(max(count, 1)) * cue.duration * 0.45
                let pt = cue.at.resolve(at: emitTime, characters: characters, events: events, width: stage.width, height: stage.height)
                if let dir = cue.direction {
                    let angle = dir + range(&rng, -spread, spread)
                    let speed = range(&rng, 40, 105) * s
                    emit(.init(
                        kind: .smoke, color: pick(&rng, palette),
                        origin: CGPoint(x: pt.x + range(&rng, -22, 22) * s, y: pt.y + range(&rng, -10, 10) * s),
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: sin(dir) * abs(buoyancy) * s, drag: drag,
                        delay: emitTime,
                        life: range(&rng, 0.7, min(cue.duration, 1.8)),
                        size: range(&rng, 44, 88) * s,
                        spin: range(&rng, -1.2, 1.2),
                        material: .billow
                    ), defaultLayer: "back", override: layerOverride, into: &stage)
                } else {
                    emit(.init(
                        kind: .smoke, color: pick(&rng, palette),
                        origin: CGPoint(x: pt.x + range(&rng, -22, 22) * s, y: pt.y + range(&rng, -12, 12) * s),
                        velocity: EffectVector(dx: range(&rng, -45, 45) * s, dy: range(&rng, -90, -35) * s),
                        gravity: buoyancy * s, drag: drag,
                        delay: emitTime,
                        life: range(&rng, 0.7, min(cue.duration, 1.8)),
                        size: range(&rng, 44, 88) * s,
                        spin: range(&rng, -1.2, 1.2),
                        material: .billow
                    ), defaultLayer: "back", override: layerOverride, into: &stage)
                }
            }

        case .celebrationConfetti:
            let count = max(6, int("count").map { stage.count(Double($0)) } ?? max(14, stage.count(48 * cue.intensity)))
            let spread = num("spread") ?? 0.75
            let grav = (num("gravity") ?? 240) * s
            let drag = num("drag") ?? 1.35
            for _ in 0..<count {
                let angle = cue.direction.map { $0 + range(&rng, -spread, spread) } ?? range(&rng, -.pi * 0.92, -.pi * 0.08)
                let speed = range(&rng, 140, 380) * s
                let variant = Double(rng.next() % 3) // rectangle, circle, streamer
                let isFoil = (rng.next() % 3) == 0
                emit(.init(
                    kind: .confetti, color: pick(&rng, palette),
                    origin: CGPoint(x: origin.x + range(&rng, -24, 24) * s, y: origin.y + range(&rng, -16, 16) * s),
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: grav, drag: drag,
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
                ), defaultLayer: "front", override: layerOverride, into: &stage)
            }

        case .energyLightning:
            // Multi-generation recursive branching via `ShapeGrowthModule.branchPath` with leader-stroke timing
            // and return-stroke flicker.
            let targetPt = cue.target?.resolve(at: cue.start, characters: characters, events: events, width: stage.width, height: stage.height)
            let maxGen = min(max(int("generations") ?? 2, 0), 3)
            let baseKinks = max(4, min(14, int("kinks") ?? 8))
            let baseJitter = (num("jitter") ?? 24) * s
            let spread = num("spread") ?? 0.55
            let pulses = max(1, min(4, int("flicker") ?? (cue.intensity >= 0.6 ? 2 : 1)))
            let leaderStep = num("leaderStep") ?? 0.025
            let baseWidth = (num("width") ?? 3.8) * s
            let mainEnd: CGPoint
            if let t = targetPt {
                mainEnd = t
            } else {
                let angle = cue.direction ?? (.pi * 0.5)
                let reach = (num("reach") ?? 175) * s
                mainEnd = CGPoint(x: origin.x + cos(angle) * reach, y: origin.y + sin(angle) * reach)
            }
            for pulse in 0..<pulses {
                let pulseStart = cue.start + Double(pulse) * min(0.11, cue.duration * 0.28)
                var queue: [(CGPoint, CGPoint, Int)] = [(origin, mainEnd, 0)]
                var qIdx = 0
                while qIdx < queue.count {
                    let (a, b, gen) = queue[qIdx]
                    qIdx += 1
                    let kinks = max(2, baseKinks >> gen)
                    let jitter = baseJitter / Double(1 << gen)
                    let path = ShapeGrowthModule.branchPath(from: a, to: b, kinks: kinks, jitter: jitter) { unit(&rng) }
                    let width = max(0.8, baseWidth * pow(0.62, Double(gen)))
                    let delay = pulseStart + Double(gen) * leaderStep
                    let life = max(0.12, min(0.32, cue.duration * 0.55) * pow(0.82, Double(gen)))
                    emit(.init(
                        kind: .bolt,
                        color: palette[gen % palette.count],
                        origin: a, velocity: .zero,
                        delay: delay, life: life, size: width,
                        phase: unit(&rng) * 6.28,
                        points: path
                    ), defaultLayer: "light", override: layerOverride, into: &stage)
                    guard gen < maxGen else { continue }
                    let dx = b.x - a.x, dy = b.y - a.y
                    let length = hypot(dx, dy) * 0.48
                    let heading = atan2(dy, dx)
                    for side in [-1.0, 1.0] {
                        let forkIdx = min(path.count - 1, max(1, Int(unit(&rng) * Double(path.count - 1))))
                        let forkPt = path[forkIdx]
                        let angle = heading + side * spread * (0.6 + 0.8 * unit(&rng))
                        queue.append((forkPt, CGPoint(x: forkPt.x + cos(angle) * length, y: forkPt.y + sin(angle) * length), gen + 1))
                    }
                }
            }
            // Impact corona glow & micro-sparks at the strike endpoint.
            emit(.init(
                kind: .glow, color: palette[0], origin: mainEnd, velocity: .zero,
                delay: cue.start, life: cue.duration, size: 130 * s * cue.intensity
            ), defaultLayer: "back", override: layerOverride, into: &stage)
            let coronaCount = max(0, int("sparks") ?? max(6, stage.count(12 * cue.intensity)))
            for _ in 0..<coronaCount {
                let angle = range(&rng, 0, .pi * 2)
                let speed = range(&rng, 70, 210) * s
                emit(.init(
                    kind: .spark, color: palette[palette.count > 1 ? 1 : 0], origin: mainEnd,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: 180 * s, drag: 2.2,
                    delay: cue.start + range(&rng, 0, 0.08),
                    life: range(&rng, 0.16, 0.36),
                    size: range(&rng, 2.0, 4.2) * s,
                    trail: 0.06
                ), defaultLayer: "light", override: layerOverride, into: &stage)
            }

        case .lightGlow:
            let follow = flag("follow") ?? false
            let pulses = max(1, min(12, int("pulses") ?? (follow ? 6 : 2)))
            let baseRadius = num("radius") ?? 115
            for i in 0..<pulses {
                let frac = pulses > 1 ? Double(i) / Double(pulses) : 0
                let emitTime = cue.start + frac * cue.duration * (follow ? 0.85 : 0.7)
                let pt = cue.at.resolve(at: emitTime, characters: characters, events: events, width: stage.width, height: stage.height)
                emit(.init(
                    kind: .glow, color: palette[i % palette.count], origin: pt, velocity: .zero,
                    delay: emitTime, life: cue.duration * (follow ? 0.35 : 0.75),
                    size: (baseRadius + Double(i % 2) * 30) * s * cue.intensity
                ), defaultLayer: "back", override: layerOverride, into: &stage)
            }

        case .motionTrail:
            let samples = max(4, int("samples").map { stage.count(Double($0)) } ?? max(8, stage.count(22 * cue.intensity)))
            let drag = num("drag") ?? 3.0
            let trail = num("trail") ?? 0.14
            for i in 0..<samples {
                let u = Double(i) / Double(max(samples - 1, 1))
                let t = cue.start + u * cue.duration * 0.8
                let pt = cue.at.resolve(at: t, characters: characters, events: events, width: stage.width, height: stage.height)
                let nextPt = cue.at.resolve(at: min(t + 0.03, cue.start + cue.duration), characters: characters, events: events, width: stage.width, height: stage.height)
                let vx = (nextPt.x - pt.x) * -4.0 + range(&rng, -25, 25) * s
                let vy = (nextPt.y - pt.y) * -4.0 + range(&rng, -25, 25) * s
                emit(.init(
                    kind: .comet, color: pick(&rng, palette), origin: pt,
                    velocity: EffectVector(dx: vx, dy: vy), drag: drag,
                    delay: t, life: 0.28, size: range(&rng, 4.0, 7.5) * s, trail: trail
                ), defaultLayer: "light", override: layerOverride, into: &stage)
            }

        case .magicSparkles:
            let count = max(4, int("count").map { stage.count(Double($0)) } ?? max(10, stage.count(28 * cue.intensity)))
            let maxRad = num("radius") ?? 85
            let twinkle = flag("twinkle") ?? true
            for i in 0..<count {
                let emitTime = cue.start + Double(i) / Double(max(count, 1)) * cue.duration * 0.55
                let pt = cue.at.resolve(at: emitTime, characters: characters, events: events, width: stage.width, height: stage.height)
                let angle = range(&rng, 0, .pi * 2)
                let radius = range(&rng, maxRad * 0.26, maxRad) * s
                let startPt = CGPoint(x: pt.x + cos(angle) * radius, y: pt.y + sin(angle) * radius)
                emit(.init(
                    kind: .star, color: pick(&rng, palette), origin: startPt,
                    velocity: EffectVector(dx: cos(angle) * 26 * s, dy: sin(angle) * 26 * s - 22 * s),
                    drag: 1.4,
                    delay: emitTime,
                    life: range(&rng, 0.45, min(cue.duration, 1.2)),
                    size: range(&rng, 7, 14) * s,
                    twinkle: twinkle,
                    spin: range(&rng, -2.5, 2.5),
                    phase: range(&rng, 0, .pi * 2)
                ), defaultLayer: "front", override: layerOverride, into: &stage)
            }
        }
    }
}
