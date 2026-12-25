#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Style A — Pure Element Formation for optional effect messages (`EFFECTS_ENGINE §5`).
///
/// Rasterizes the sender's message off the main thread through the injected `GlyphRasterizer` (CoreText on Apple platforms;
/// Latin, CJK and multi-line text) and places closed-form animated particles made of the chosen effect's own native
/// elements onto the sampled letter coordinates: burst/swarm into shape → hold & shimmer → disperse with effect-specific physics.
///
/// Only runs when `message` is non-empty; effects without a message stay 100% untouched.
package enum EffectTextFormation {
    package enum Shape: String, Sendable, CaseIterable {
        case spark
        case firefly
        case balloon
        case confetti
        case heart
        case petal
        case leaf
        case flake
        case star
        case bubble
        case butterfly
        case drop
        case crystal
        case pixel
        case ember
        case wisp
        case coin
        case wing
    }

    package enum Spawn: String, Sendable, CaseIterable {
        case burst
        case bottom
        case corners
        case swirl
        case windLeft
        case top
        case random
        case fountain
        case sidesMeet
        case vortexIn
        case beamDown
        case matrixDrop
        case edgeFreeze
        case popIn
    }

    package enum Hold: String, Sendable, CaseIterable {
        case gentleBob
        case heartbeat
        case shimmer
        case wave
        case heatRise
        case freezeLock
        case glitchJitter
        case vortexHum
    }

    package enum Disperse: String, Sendable, CaseIterable {
        case gravity
        case floatUp
        case windRight
        case flutterDown
        case crackle
        case wander
        case implode
        case shatter
        case steamDissipate
        case waveWash
        case glitchOut
        case popBurst
        case emberAscend
    }

    package struct Profile: Sendable {
        package let shape: Shape
        package let spawn: Spawn
        package let hold: Hold
        package let disperse: Disperse
        package let additive: Bool
        package let colors: [EffectColor]
        package let minBackdrop: Double
        package let backdropColor: EffectColor
        package let anchorY: Double
        package let startDelay: Double

        package init(
            shape: Shape,
            spawn: Spawn,
            hold: Hold,
            disperse: Disperse,
            additive: Bool,
            colors: [EffectColor],
            minBackdrop: Double,
            backdropColor: EffectColor,
            anchorY: Double = 0.43,
            startDelay: Double = 0
        ) {
            self.shape = shape
            self.spawn = spawn
            self.hold = hold
            self.disperse = disperse
            self.additive = additive
            self.colors = colors
            self.minBackdrop = minBackdrop
            self.backdropColor = backdropColor
            self.anchorY = anchorY
            self.startDelay = startDelay
        }
    }

    package struct Result: Sendable {
        package let particles: [EffectScript.TextParticle]
        package let additive: Bool
        package let minBackdrop: Double
        package let backdropColor: EffectColor
    }

    /// Builds element-formed text particles for `message` using `overrideProfile` when supplied, else `effect`'s visual profile.
    package static func build(message: String, effect: String, seed: UInt64, size: CGSize,
                      intensity: EffectIntensity, density: Double, glyphs: any GlyphRasterizer,
                      library: EffectLibrary, overrideProfile: Profile? = nil) -> Result {
        let profile = overrideProfile ?? self.profile(for: effect, in: library)
        guard size.width >= 60, size.height >= 60 else {
            return Result(particles: [], additive: profile.additive, minBackdrop: 0, backdropColor: profile.backdropColor)
        }

        let targetPoints = samplePoints(message: message, canvasSize: size, shape: profile.shape,
                                        seed: seed ^ 0x517C_C1B7_2722_0A95, intensity: intensity, density: density,
                                        glyphs: glyphs, anchorY: profile.anchorY)
        guard !targetPoints.isEmpty else {
            return Result(particles: [], additive: profile.additive, minBackdrop: 0, backdropColor: profile.backdropColor)
        }

        var rng = SplitMix(seed: seed ^ 0xA5A5_5A5A_1234_5678)
        func nextUnit() -> Double { Double(rng.next() >> 11) / Double(UInt64(1) << 53) }
        func range(_ low: Double, _ high: Double) -> Double { low + (high - low) * nextUnit() }

        let width = Double(size.width)
        let height = Double(size.height)
        let scale = min(width / 390, height / 760)
        let sizeScale = max(0.55, min(1.15, scale))

        let minX = targetPoints.map { Double($0.x) }.min() ?? 0
        let maxX = targetPoints.map { Double($0.x) }.max() ?? width
        let minY = targetPoints.map { Double($0.y) }.min() ?? 0
        let maxY = targetPoints.map { Double($0.y) }.max() ?? height
        let spanX = max(1, maxX - minX)
        let textCenter = CGPoint(x: (minX + maxX) * 0.5, y: (minY + maxY) * 0.5)

        // Fit comfortably inside EffectLimits.maximumDuration (5.0 s).
        let assembleDuration: Double = switch profile.spawn {
        case .burst: 0.72
        case .popIn: 0.52
        case .vortexIn, .sidesMeet: 0.88
        default: 0.82
        }
        let holdEnd: Double = 3.35
        let disperseDuration: Double = 1.25
        let totalLife: Double = holdEnd + disperseDuration

        let burstCenters: [CGPoint] = [
            CGPoint(x: width * 0.28, y: height * 0.44),
            CGPoint(x: width * 0.50, y: height * 0.42),
            CGPoint(x: width * 0.72, y: height * 0.45),
        ]

        var particles: [EffectScript.TextParticle] = []
        particles.reserveCapacity(targetPoints.count)

        for point in targetPoints {
            let color = profile.colors[Int(rng.next() % UInt64(profile.colors.count))]
            let origin: CGPoint
            switch profile.spawn {
            case .burst:
                let bucket = min(2, max(0, Int(((Double(point.x) - minX) / spanX) * 3)))
                let center = burstCenters[bucket]
                origin = CGPoint(x: Double(center.x) + range(-18, 18), y: Double(center.y) + range(-18, 18))
            case .bottom:
                origin = CGPoint(x: Double(point.x) + range(-90, 90), y: height + range(24, 150))
            case .corners:
                let fromLeft = nextUnit() < 0.5
                origin = CGPoint(x: fromLeft ? 16 : width - 16, y: height - 20)
            case .swirl:
                let angle = range(0, .pi * 2)
                let radius = max(width, height) * 0.55 + range(0, 90)
                origin = CGPoint(x: width * 0.5 + cos(angle) * radius, y: height * 0.45 + sin(angle) * radius)
            case .windLeft:
                origin = CGPoint(x: -range(30, 140), y: Double(point.y) + range(-120, 120))
            case .top:
                origin = CGPoint(x: Double(point.x) + range(-100, 100), y: -range(24, 150))
            case .random:
                origin = CGPoint(x: range(0, width), y: range(0, height))
            case .fountain:
                origin = CGPoint(x: width * 0.5 + range(-28, 28), y: height + range(12, 64))
            case .sidesMeet:
                let fromLeft = Double(point.x) < Double(textCenter.x)
                origin = CGPoint(x: fromLeft ? -range(28, 120) : width + range(28, 120),
                                 y: Double(point.y) + range(-36, 36))
            case .vortexIn:
                let angle = atan2(Double(point.y) - Double(textCenter.y), Double(point.x) - Double(textCenter.x))
                let radius = max(width, height) * 0.52 + range(20, 110)
                origin = CGPoint(x: Double(textCenter.x) + cos(angle) * radius,
                                 y: Double(textCenter.y) + sin(angle) * radius)
            case .beamDown:
                origin = CGPoint(x: width * 0.5 + range(-26, 26), y: -range(24, 130))
            case .matrixDrop:
                let col = floor(Double(point.x) / 14) * 14 + 7
                origin = CGPoint(x: col, y: -range(20, 170))
            case .edgeFreeze:
                let dLeft = Double(point.x), dRight = width - Double(point.x)
                let dTop = Double(point.y), dBottom = height - Double(point.y)
                let m = min(min(dLeft, dRight), min(dTop, dBottom))
                if m == dLeft {
                    origin = CGPoint(x: -range(16, 60), y: Double(point.y) + range(-28, 28))
                } else if m == dRight {
                    origin = CGPoint(x: width + range(16, 60), y: Double(point.y) + range(-28, 28))
                } else if m == dTop {
                    origin = CGPoint(x: Double(point.x) + range(-28, 28), y: -range(16, 60))
                } else {
                    origin = CGPoint(x: Double(point.x) + range(-28, 28), y: height + range(16, 60))
                }
            case .popIn:
                origin = CGPoint(x: Double(point.x) + range(-18, 18), y: Double(point.y) + range(-18, 18))
            }

            let delay: Double = switch profile.spawn {
            case .burst: range(0.26, 0.44)
            case .matrixDrop:
                0.04 + ((Double(point.x) - minX) / spanX) * 0.22 + range(0, 0.14)
            case .popIn:
                0.06 + ((Double(point.x) - minX) / spanX) * 0.24 + range(0, 0.08)
            default:
                range(0.06, 0.34)
            }
            let baseSize: Double
            switch profile.shape {
            case .balloon: baseSize = range(5.2, 7.6) * sizeScale
            case .heart: baseSize = range(3.8, 5.8) * sizeScale
            case .petal, .leaf: baseSize = range(3.6, 5.6) * sizeScale
            case .confetti: baseSize = range(3.0, 4.8) * sizeScale
            case .flake: baseSize = range(2.8, 4.4) * sizeScale
            case .star: baseSize = range(3.2, 5.2) * sizeScale
            case .bubble: baseSize = range(3.4, 5.4) * sizeScale
            case .butterfly: baseSize = range(3.8, 5.8) * sizeScale
            case .firefly: baseSize = range(2.0, 3.4) * sizeScale
            case .drop: baseSize = range(1.6, 2.6) * sizeScale
            case .spark: baseSize = range(1.7, 2.9) * sizeScale
            case .crystal: baseSize = range(3.0, 4.8) * sizeScale
            case .pixel: baseSize = range(2.6, 4.0) * sizeScale
            case .ember: baseSize = range(2.0, 3.4) * sizeScale
            case .wisp: baseSize = range(3.2, 5.2) * sizeScale
            case .coin: baseSize = range(3.2, 5.0) * sizeScale
            case .wing: baseSize = range(3.4, 5.4) * sizeScale
            }

            let outDx = Double(point.x) - Double(textCenter.x)
            let outDy = Double(point.y) - Double(textCenter.y)
            let outLen = max(1, hypot(outDx, outDy))
            let disperseVelocity: EffectVector
            switch profile.disperse {
            case .gravity:
                disperseVelocity = EffectVector(dx: range(-65, 65), dy: range(-80, -15))
            case .floatUp:
                disperseVelocity = EffectVector(dx: range(-28, 28), dy: -range(115, 220))
            case .windRight:
                disperseVelocity = EffectVector(dx: range(140, 260), dy: range(-45, 45))
            case .flutterDown:
                disperseVelocity = EffectVector(dx: range(-60, 60), dy: range(20, 70))
            case .crackle:
                disperseVelocity = EffectVector(dx: range(-160, 160), dy: range(-150, 90))
            case .wander:
                let angle = range(0, .pi * 2)
                let speed = range(70, 150)
                disperseVelocity = EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 35)
            case .implode:
                disperseVelocity = .zero
            case .shatter:
                let speed = range(130, 260)
                disperseVelocity = EffectVector(dx: (outDx / outLen) * speed + range(-35, 35),
                                            dy: (outDy / outLen) * speed - range(30, 90))
            case .steamDissipate:
                disperseVelocity = EffectVector(dx: range(-24, 24), dy: -range(75, 145))
            case .waveWash:
                disperseVelocity = EffectVector(dx: range(150, 260), dy: -range(30, 85))
            case .glitchOut:
                let dir: Double = nextUnit() < 0.5 ? -1 : 1
                disperseVelocity = EffectVector(dx: dir * range(140, 290), dy: range(-18, 18))
            case .popBurst:
                let speed = range(90, 210)
                disperseVelocity = EffectVector(dx: (outDx / outLen) * speed + range(-30, 30),
                                            dy: (outDy / outLen) * speed + range(-30, 30))
            case .emberAscend:
                disperseVelocity = EffectVector(dx: range(-36, 36), dy: -range(80, 160))
            }

            let arcHeight: Double = switch profile.spawn {
            case .corners: range(65, 115) * sizeScale
            case .fountain: range(40, 90) * sizeScale
            default: 0
            }

            let jitteredTarget = CGPoint(x: Double(point.x) + range(-0.35, 0.35), y: Double(point.y) + range(-0.35, 0.35))
            let effectiveDelay = min(EffectLimits.maximumDuration - 0.85, delay + profile.startDelay)
            let effectiveHoldEnd = min(EffectLimits.maximumDuration - 0.45, holdEnd + profile.startDelay)
            let effectiveLife = max(0.8, min(EffectLimits.maximumDuration - effectiveDelay, totalLife - delay))
            let particle = EffectScript.TextParticle(
                shape: profile.shape,
                spawn: profile.spawn,
                hold: profile.hold,
                disperse: profile.disperse,
                color: color,
                origin: origin,
                target: jitteredTarget,
                center: textCenter,
                delay: effectiveDelay,
                assembleDuration: assembleDuration,
                holdEnd: effectiveHoldEnd,
                life: effectiveLife,
                size: baseSize,
                arcHeight: arcHeight,
                phase: range(0, .pi * 2),
                spin: range(-4.5, 4.5),
                twinkleRate: range(9, 20),
                disperseVelocity: disperseVelocity
            )
            particles.append(particle)
        }

        return Result(
            particles: particles,
            additive: profile.additive,
            minBackdrop: profile.minBackdrop,
            backdropColor: profile.backdropColor
        )
    }
}
