#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Reusable, deterministic procedural pyrotechnic FX modules (Foundation-only, ADR-0015).
/// Each module compiles configurable physical parameters into closed-form `EffectStage` primitives
/// (`spark`, `flash`, `star`, `confetti`, `smoke`, and `wash` flashes/shakes) using a dedicated `SplitMix` stream.
package enum PyroFXModules {
    static func unit(_ rng: inout SplitMix) -> Double {
        Double(rng.next() >> 11) / Double(UInt64(1) << 53)
    }

    static func range(_ rng: inout SplitMix, _ lo: Double, _ hi: Double) -> Double {
        lo + (hi - lo) * unit(&rng)
    }

    static func pick<T>(_ rng: inout SplitMix, _ items: [T]) -> T {
        items[Int(rng.next() % UInt64(items.count))]
    }

    static func resolvePoint(_ fraction: (Double, Double), on stage: EffectStage) -> CGPoint {
        CGPoint(x: fraction.0 * stage.width, y: fraction.1 * stage.height)
    }

    /// Directional fuse-burning sparks plus a flickering ignition ember.
    package struct FuseSpark: Sendable, Equatable {
        package var originX: Double
        package var originY: Double
        package var start: Double
        package var duration: Double
        package var direction: Double
        package var spread: Double
        package var count: Int
        package var speedRange: ClosedRange<Double>
        package var gravity: Double
        package var drag: Double
        package var lifeRange: ClosedRange<Double>
        package var sizeRange: ClosedRange<Double>
        package var trail: Double
        package var colors: [EffectColor]
        package var includeEmberCore: Bool

        package init(
            originX: Double = 0.5,
            originY: Double = 0.8,
            start: Double = 0.02,
            duration: Double = 0.58,
            direction: Double = 1.57,
            spread: Double = 1.15,
            count: Int = 34,
            speedRange: ClosedRange<Double> = 75...195,
            gravity: Double = 240,
            drag: Double = 1.85,
            lifeRange: ClosedRange<Double> = 0.16...0.34,
            sizeRange: ClosedRange<Double> = 1.3...2.4,
            trail: Double = 0.14,
            colors: [EffectColor] = [
                EffectColor(red: 1.0, green: 1.0, blue: 1.0),
                EffectColor(red: 1.0, green: 0.95, blue: 0.69),
                EffectColor(red: 1.0, green: 0.62, blue: 0.11),
                EffectColor(red: 1.0, green: 0.30, blue: 0.18),
            ],
            includeEmberCore: Bool = true
        ) {
            self.originX = originX
            self.originY = originY
            self.start = max(0, start)
            self.duration = max(0.04, duration)
            self.direction = direction
            self.spread = max(0.05, spread)
            self.count = max(1, count)
            self.speedRange = speedRange
            self.gravity = gravity
            self.drag = max(0, drag)
            self.lifeRange = lifeRange
            self.sizeRange = sizeRange
            self.trail = max(0, trail)
            self.colors = colors.isEmpty ? [EffectColor(red: 1.0, green: 0.82, blue: 0.32)] : colors
            self.includeEmberCore = includeEmberCore
        }

        package func emit(into stage: inout EffectStage, seed: UInt64) {
            var rng = SplitMix(seed: seed)
            let pt = resolvePoint((originX, originY), on: stage)
            let s = stage.scale
            let n = max(1, stage.count(Double(count)))
            for _ in 0..<n {
                let angle = direction + range(&rng, -spread, spread)
                let speed = range(&rng, speedRange.lowerBound, speedRange.upperBound) * s
                stage.light(.init(
                    kind: .spark,
                    color: pick(&rng, colors),
                    origin: pt,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: gravity * s,
                    drag: drag,
                    delay: start + range(&rng, 0, duration),
                    life: range(&rng, lifeRange.lowerBound, lifeRange.upperBound),
                    size: range(&rng, sizeRange.lowerBound, sizeRange.upperBound) * s,
                    trail: trail,
                    material: .ember
                ))
            }
            if includeEmberCore {
                let flickers = max(3, Int((duration / 0.11).rounded()))
                for i in 0..<flickers {
                    let frac = Double(i) / Double(max(1, flickers - 1))
                    let jitter = range(&rng, -0.02, 0.02)
                    stage.light(.init(
                        kind: .flash,
                        color: EffectColor(red: 1.0, green: 0.91, blue: 0.64),
                        origin: pt,
                        velocity: .zero,
                        delay: max(0, start + frac * duration + jitter),
                        life: range(&rng, 0.06, 0.10),
                        size: range(&rng, 24, 38) * s
                    ))
                }
            }
        }
    }

    /// Short-lived ignition / detonation illumination core (soft flash + crisp star spike).
    package struct IgnitionFlash: Sendable, Equatable {
        package var originX: Double
        package var originY: Double
        package var time: Double
        package var life: Double
        package var size: Double
        package var starCount: Int
        package var starSizeRange: ClosedRange<Double>
        package var color: EffectColor

        package init(
            originX: Double = 0.5,
            originY: Double = 0.5,
            time: Double = 0.0,
            life: Double = 0.09,
            size: Double = 68,
            starCount: Int = 2,
            starSizeRange: ClosedRange<Double> = 14...24,
            color: EffectColor = EffectColor(red: 1.0, green: 0.95, blue: 0.78)
        ) {
            self.originX = originX
            self.originY = originY
            self.time = max(0, time)
            self.life = max(0.03, life)
            self.size = max(8, size)
            self.starCount = max(0, starCount)
            self.starSizeRange = starSizeRange
            self.color = color
        }

        package func emit(into stage: inout EffectStage, seed: UInt64) {
            var rng = SplitMix(seed: seed)
            let pt = resolvePoint((originX, originY), on: stage)
            let s = stage.scale
            stage.light(.init(
                kind: .flash,
                color: color,
                origin: pt,
                velocity: .zero,
                delay: time,
                life: life,
                size: size * s
            ))
            for _ in 0..<starCount {
                let angle = range(&rng, 0, .pi * 2)
                let speed = range(&rng, 8, 36) * s
                stage.light(.init(
                    kind: .star,
                    color: EffectColor(red: 1.0, green: 1.0, blue: 0.94),
                    origin: pt,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    delay: time,
                    life: life * 1.15,
                    size: range(&rng, starSizeRange.lowerBound, starSizeRange.upperBound) * s
                ))
            }
        }
    }

    /// Fast-moving glowing spark particles with velocity-aligned trails.
    package struct SparkTrail: Sendable, Equatable {
        package var originX: Double
        package var originY: Double
        package var start: Double
        package var emissionWindow: Double
        package var count: Int
        package var speedRange: ClosedRange<Double>
        package var angleRange: ClosedRange<Double>
        package var gravity: Double
        package var drag: Double
        package var lifeRange: ClosedRange<Double>
        package var sizeRange: ClosedRange<Double>
        package var trail: Double
        package var colors: [EffectColor]

        package init(
            originX: Double = 0.5,
            originY: Double = 0.5,
            start: Double = 0.0,
            emissionWindow: Double = 0.03,
            count: Int = 24,
            speedRange: ClosedRange<Double> = 180...370,
            angleRange: ClosedRange<Double> = 0...(.pi * 2),
            gravity: Double = 135,
            drag: Double = 2.3,
            lifeRange: ClosedRange<Double> = 0.22...0.44,
            sizeRange: ClosedRange<Double> = 1.4...2.6,
            trail: Double = 0.16,
            colors: [EffectColor] = [
                EffectColor(red: 1.0, green: 1.0, blue: 1.0),
                EffectColor(red: 1.0, green: 0.95, blue: 0.69),
                EffectColor(red: 1.0, green: 0.62, blue: 0.11),
                EffectColor(red: 1.0, green: 0.23, blue: 0.18),
            ]
        ) {
            self.originX = originX
            self.originY = originY
            self.start = max(0, start)
            self.emissionWindow = max(0, emissionWindow)
            self.count = max(1, count)
            self.speedRange = speedRange
            self.angleRange = angleRange
            self.gravity = gravity
            self.drag = max(0, drag)
            self.lifeRange = lifeRange
            self.sizeRange = sizeRange
            self.trail = max(0, trail)
            self.colors = colors.isEmpty ? [EffectColor(red: 1.0, green: 0.85, blue: 0.45)] : colors
        }

        package func emit(into stage: inout EffectStage, seed: UInt64) {
            var rng = SplitMix(seed: seed)
            let pt = resolvePoint((originX, originY), on: stage)
            let s = stage.scale
            let n = max(1, stage.count(Double(count)))
            for _ in 0..<n {
                let angle = range(&rng, angleRange.lowerBound, angleRange.upperBound)
                let speed = range(&rng, speedRange.lowerBound, speedRange.upperBound) * s
                stage.light(.init(
                    kind: .spark,
                    color: pick(&rng, colors),
                    origin: pt,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: gravity * s,
                    drag: drag,
                    delay: start + range(&rng, 0, emissionWindow),
                    life: range(&rng, lifeRange.lowerBound, lifeRange.upperBound),
                    size: range(&rng, sizeRange.lowerBound, sizeRange.upperBound) * s,
                    trail: trail,
                    material: .ember
                ))
            }
        }
    }

    /// Lightweight red paper firecracker fragments that tumble, flip, sway, and settle under gravity and drag.
    package struct PaperFragment: Sendable, Equatable {
        package var originX: Double
        package var originY: Double
        package var start: Double
        package var emissionWindow: Double
        package var count: Int
        package var speedRange: ClosedRange<Double>
        package var gravity: Double
        package var drag: Double
        package var lifeRange: ClosedRange<Double>
        package var sizeRange: ClosedRange<Double>
        package var spinRange: ClosedRange<Double>
        package var flipRange: ClosedRange<Double>
        package var swayRange: ClosedRange<Double>
        package var swayRateRange: ClosedRange<Double>
        package var colors: [EffectColor]

        package init(
            originX: Double = 0.5,
            originY: Double = 0.5,
            start: Double = 0.0,
            emissionWindow: Double = 0.03,
            count: Int = 16,
            speedRange: ClosedRange<Double> = 110...285,
            gravity: Double = 155,
            drag: Double = 1.9,
            lifeRange: ClosedRange<Double> = 1.15...1.85,
            sizeRange: ClosedRange<Double> = 4.5...8.5,
            spinRange: ClosedRange<Double> = -13...13,
            flipRange: ClosedRange<Double> = 4...10,
            swayRange: ClosedRange<Double> = 16...36,
            swayRateRange: ClosedRange<Double> = 2.0...4.0,
            colors: [EffectColor] = [
                EffectColor(red: 0.90, green: 0.10, blue: 0.18),
                EffectColor(red: 0.78, green: 0.06, blue: 0.18),
                EffectColor(red: 0.64, green: 0.09, blue: 0.10),
                EffectColor(red: 1.0, green: 0.82, blue: 0.40),
            ]
        ) {
            self.originX = originX
            self.originY = originY
            self.start = max(0, start)
            self.emissionWindow = max(0, emissionWindow)
            self.count = max(1, count)
            self.speedRange = speedRange
            self.gravity = gravity
            self.drag = max(0, drag)
            self.lifeRange = lifeRange
            self.sizeRange = sizeRange
            self.spinRange = spinRange
            self.flipRange = flipRange
            self.swayRange = swayRange
            self.swayRateRange = swayRateRange
            self.colors = colors.isEmpty ? [EffectColor(red: 0.85, green: 0.12, blue: 0.18)] : colors
        }

        package func emit(into stage: inout EffectStage, seed: UInt64) {
            var rng = SplitMix(seed: seed)
            let pt = resolvePoint((originX, originY), on: stage)
            let s = stage.scale
            let n = max(1, stage.count(Double(count)))
            for _ in 0..<n {
                let angle = range(&rng, 0, .pi * 2)
                let speed = range(&rng, speedRange.lowerBound, speedRange.upperBound) * s
                stage.front(.init(
                    kind: .confetti,
                    color: pick(&rng, colors),
                    origin: pt,
                    velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                    gravity: gravity * s,
                    drag: drag,
                    delay: start + range(&rng, 0, emissionWindow),
                    life: range(&rng, lifeRange.lowerBound, lifeRange.upperBound),
                    size: range(&rng, sizeRange.lowerBound, sizeRange.upperBound) * s,
                    trail: 0, // rectangle paper shred
                    spin: range(&rng, spinRange.lowerBound, spinRange.upperBound),
                    flip: range(&rng, flipRange.lowerBound, flipRange.upperBound),
                    sway: range(&rng, swayRange.lowerBound, swayRange.upperBound) * s,
                    swayRate: range(&rng, swayRateRange.lowerBound, swayRateRange.upperBound),
                    phase: range(&rng, 0, .pi * 2),
                    material: .paper
                ))
            }
        }
    }

    /// Expanding translucent gunpowder smoke puff that drifts upward and dissipates naturally.
    package struct SmokePuff: Sendable, Equatable {
        package var originX: Double
        package var originY: Double
        package var start: Double
        package var emissionWindow: Double
        package var count: Int
        package var driftXRange: ClosedRange<Double>
        package var riseSpeedRange: ClosedRange<Double>
        package var buoyancy: Double
        package var drag: Double
        package var lifeRange: ClosedRange<Double>
        package var sizeRange: ClosedRange<Double>
        package var colors: [EffectColor]

        package init(
            originX: Double = 0.5,
            originY: Double = 0.5,
            start: Double = 0.0,
            emissionWindow: Double = 0.06,
            count: Int = 3,
            driftXRange: ClosedRange<Double> = -22...22,
            riseSpeedRange: ClosedRange<Double> = -56...(-18),
            buoyancy: Double = -16,
            drag: Double = 1.25,
            lifeRange: ClosedRange<Double> = 0.95...1.65,
            sizeRange: ClosedRange<Double> = 22...42,
            colors: [EffectColor] = [
                EffectColor(red: 0.78, green: 0.77, blue: 0.75, opacity: 0.48),
                EffectColor(red: 0.66, green: 0.62, blue: 0.59, opacity: 0.42),
                EffectColor(red: 0.56, green: 0.53, blue: 0.51, opacity: 0.36),
            ]
        ) {
            self.originX = originX
            self.originY = originY
            self.start = max(0, start)
            self.emissionWindow = max(0, emissionWindow)
            self.count = max(1, count)
            self.driftXRange = driftXRange
            self.riseSpeedRange = riseSpeedRange
            self.buoyancy = buoyancy
            self.drag = max(0, drag)
            self.lifeRange = lifeRange
            self.sizeRange = sizeRange
            self.colors = colors.isEmpty ? [EffectColor(red: 0.72, green: 0.70, blue: 0.68, opacity: 0.42)] : colors
        }

        package func emit(into stage: inout EffectStage, seed: UInt64) {
            var rng = SplitMix(seed: seed)
            let pt = resolvePoint((originX, originY), on: stage)
            let s = stage.scale
            let n = max(1, stage.count(Double(count)))
            for _ in 0..<n {
                stage.back(.init(
                    kind: .smoke,
                    color: pick(&rng, colors),
                    origin: pt,
                    velocity: EffectVector(
                        dx: range(&rng, driftXRange.lowerBound, driftXRange.upperBound) * s,
                        dy: range(&rng, riseSpeedRange.lowerBound, riseSpeedRange.upperBound) * s
                    ),
                    gravity: buoyancy * s,
                    drag: drag,
                    delay: start + range(&rng, 0, emissionWindow),
                    life: range(&rng, lifeRange.lowerBound, lifeRange.upperBound),
                    size: range(&rng, sizeRange.lowerBound, sizeRange.upperBound) * s,
                    phase: range(&rng, 0, .pi * 2),
                    material: .billow
                ))
            }
        }
    }

    /// Slowly fading, twinkling glowing embers that linger during the aftermath.
    package struct Ember: Sendable, Equatable {
        package var originX: Double
        package var originY: Double
        package var start: Double
        package var emissionWindow: Double
        package var count: Int
        package var driftXRange: ClosedRange<Double>
        package var driftYRange: ClosedRange<Double>
        package var gravity: Double
        package var drag: Double
        package var lifeRange: ClosedRange<Double>
        package var sizeRange: ClosedRange<Double>
        package var colors: [EffectColor]

        package init(
            originX: Double = 0.5,
            originY: Double = 0.45,
            start: Double = 0.0,
            emissionWindow: Double = 0.35,
            count: Int = 14,
            driftXRange: ClosedRange<Double> = -42...42,
            driftYRange: ClosedRange<Double> = -45...18,
            gravity: Double = 18,
            drag: Double = 1.4,
            lifeRange: ClosedRange<Double> = 0.95...1.55,
            sizeRange: ClosedRange<Double> = 1.4...2.8,
            colors: [EffectColor] = [
                EffectColor(red: 1.0, green: 0.78, blue: 0.32),
                EffectColor(red: 1.0, green: 0.46, blue: 0.14),
                EffectColor(red: 0.92, green: 0.22, blue: 0.10),
            ]
        ) {
            self.originX = originX
            self.originY = originY
            self.start = max(0, start)
            self.emissionWindow = max(0, emissionWindow)
            self.count = max(1, count)
            self.driftXRange = driftXRange
            self.driftYRange = driftYRange
            self.gravity = gravity
            self.drag = max(0, drag)
            self.lifeRange = lifeRange
            self.sizeRange = sizeRange
            self.colors = colors.isEmpty ? [EffectColor(red: 1.0, green: 0.55, blue: 0.15)] : colors
        }

        package func emit(into stage: inout EffectStage, seed: UInt64) {
            var rng = SplitMix(seed: seed)
            let pt = resolvePoint((originX, originY), on: stage)
            let s = stage.scale
            let n = max(1, stage.count(Double(count)))
            for _ in 0..<n {
                stage.light(.init(
                    kind: .spark,
                    color: pick(&rng, colors),
                    origin: pt,
                    velocity: EffectVector(
                        dx: range(&rng, driftXRange.lowerBound, driftXRange.upperBound) * s,
                        dy: range(&rng, driftYRange.lowerBound, driftYRange.upperBound) * s
                    ),
                    gravity: gravity * s,
                    drag: drag,
                    delay: start + range(&rng, 0, emissionWindow),
                    life: range(&rng, lifeRange.lowerBound, lifeRange.upperBound),
                    size: range(&rng, sizeRange.lowerBound, sizeRange.upperBound) * s,
                    twinkle: true,
                    sway: range(&rng, 8, 22) * s,
                    swayRate: range(&rng, 1.4, 2.8),
                    phase: range(&rng, 0, .pi * 2),
                    material: .ember
                ))
            }
        }
    }

    /// Short-duration screen-space illumination flash and optional micro recoil shake.
    package struct FlashPulse: Sendable, Equatable {
        package var time: Double
        package var strength: Double
        package var life: Double
        package var color: EffectColor
        package var shakeAmplitude: Double
        package var shakeLife: Double

        package init(
            time: Double = 0.0,
            strength: Double = 0.18,
            life: Double = 0.08,
            color: EffectColor = EffectColor(red: 1.0, green: 0.94, blue: 0.78),
            shakeAmplitude: Double = 0,
            shakeLife: Double = 0.12
        ) {
            self.time = max(0, time)
            self.strength = min(max(strength, 0.02), 1.0)
            self.life = max(0.03, life)
            self.color = color
            self.shakeAmplitude = max(0, shakeAmplitude)
            self.shakeLife = max(0.04, shakeLife)
        }

        package func emit(into stage: inout EffectStage) {
            stage.flash(at: time, color: color, strength: strength, life: life)
            if shakeAmplitude > 0.01 {
                stage.shake(at: time, amplitude: shakeAmplitude, life: shakeLife)
            }
        }
    }

    /// Composite single firecracker detonation composing `IgnitionFlash`, `SparkTrail`, `PaperFragment`,
    /// `SmokePuff`, and optional `FlashPulse` from deterministic sub-streams.
    package struct ExplosionBurst: Sendable, Equatable {
        package var originX: Double
        package var originY: Double
        package var time: Double
        package var intensity: Double
        package var sparkCount: Int
        package var paperCount: Int
        package var smokeCount: Int
        package var pulseStrength: Double
        package var shakeAmplitude: Double

        package init(
            originX: Double = 0.5,
            originY: Double = 0.5,
            time: Double = 0.0,
            intensity: Double = 1.0,
            sparkCount: Int = 22,
            paperCount: Int = 14,
            smokeCount: Int = 2,
            pulseStrength: Double = 0.0,
            shakeAmplitude: Double = 0.0
        ) {
            self.originX = originX
            self.originY = originY
            self.time = max(0, time)
            self.intensity = min(max(intensity, 0.2), 1.8)
            self.sparkCount = max(4, sparkCount)
            self.paperCount = max(0, paperCount)
            self.smokeCount = max(0, smokeCount)
            self.pulseStrength = max(0, pulseStrength)
            self.shakeAmplitude = max(0, shakeAmplitude)
        }

        package func emit(into stage: inout EffectStage, seed: UInt64) {
            IgnitionFlash(
                originX: originX,
                originY: originY,
                time: time,
                life: 0.08 + 0.03 * min(intensity, 1.4),
                size: 64 * intensity,
                starCount: intensity >= 1.1 ? 3 : 2
            ).emit(into: &stage, seed: EffectNoise.derive(seed, 0xF1A5))

            SparkTrail(
                originX: originX,
                originY: originY,
                start: time,
                emissionWindow: 0.025,
                count: sparkCount,
                speedRange: (165 * intensity)...(350 * intensity)
            ).emit(into: &stage, seed: EffectNoise.derive(seed, 0x5A9C))

            if paperCount > 0 {
                PaperFragment(
                    originX: originX,
                    originY: originY,
                    start: time,
                    emissionWindow: 0.03,
                    count: paperCount,
                    speedRange: (105 * intensity)...(275 * intensity)
                ).emit(into: &stage, seed: EffectNoise.derive(seed, 0x9A9E))
            }

            if smokeCount > 0 {
                SmokePuff(
                    originX: originX,
                    originY: originY,
                    start: time + 0.02,
                    emissionWindow: 0.05,
                    count: smokeCount,
                    sizeRange: (20 * intensity)...(38 * intensity)
                ).emit(into: &stage, seed: EffectNoise.derive(seed, 0x530C))
            }

            if pulseStrength > 0.01 || shakeAmplitude > 0.01 {
                FlashPulse(
                    time: time,
                    strength: max(pulseStrength, 0.02),
                    life: 0.08,
                    shakeAmplitude: shakeAmplitude,
                    shakeLife: 0.12
                ).emit(into: &stage)
            }
        }
    }
}
