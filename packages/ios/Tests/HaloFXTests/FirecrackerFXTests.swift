import Foundation
import Testing
@testable import HaloFXCore
@testable import HaloFXLibrary

@Suite("Realistic Firecrackers & Pyro FX Modules")
struct FirecrackerFXTests {
    private static let stageSize = CGSize(width: 390, height: 844)

    @Test("All eight reusable PyroFXModules emit expected deterministic primitives")
    func pyroFXModulesEmitDeterministically() {
        func build(seed: UInt64) -> EffectScript {
            var stage = EffectStage(seed: seed, size: Self.stageSize)
            PyroFXModules.FuseSpark(originX: 0.5, originY: 0.8, start: 0.02, duration: 0.5, count: 20)
                .emit(into: &stage, seed: EffectNoise.derive(seed, 1))
            PyroFXModules.IgnitionFlash(originX: 0.46, originY: 0.77, time: 0.62, life: 0.09, size: 66, starCount: 2)
                .emit(into: &stage, seed: EffectNoise.derive(seed, 2))
            PyroFXModules.SparkTrail(originX: 0.54, originY: 0.72, start: 0.85, count: 16)
                .emit(into: &stage, seed: EffectNoise.derive(seed, 3))
            PyroFXModules.PaperFragment(originX: 0.5, originY: 0.68, start: 0.85, count: 14)
                .emit(into: &stage, seed: EffectNoise.derive(seed, 4))
            PyroFXModules.SmokePuff(originX: 0.5, originY: 0.68, start: 0.88, count: 4)
                .emit(into: &stage, seed: EffectNoise.derive(seed, 5))
            PyroFXModules.Ember(originX: 0.5, originY: 0.4, start: 2.4, count: 12)
                .emit(into: &stage, seed: EffectNoise.derive(seed, 6))
            PyroFXModules.FlashPulse(time: 0.62, strength: 0.12, life: 0.08, shakeAmplitude: 4.5, shakeLife: 0.12)
                .emit(into: &stage)
            PyroFXModules.ExplosionBurst(originX: 0.5, originY: 0.25, time: 2.2, intensity: 1.2, sparkCount: 24, paperCount: 16, smokeCount: 3, pulseStrength: 0.16, shakeAmplitude: 7.0)
                .emit(into: &stage, seed: EffectNoise.derive(seed, 7))
            return stage.script
        }

        let a = build(seed: 101)
        let b = build(seed: 101)
        let c = build(seed: 202)

        // Expected primitives and materials present.
        #expect(a.light.contains { $0.kind == .spark && $0.material == .ember && $0.trail > 0 })
        #expect(a.light.contains { $0.kind == .spark && $0.material == .ember && $0.twinkle })
        #expect(a.light.contains { $0.kind == .flash })
        #expect(a.light.contains { $0.kind == .star })
        #expect(a.front.contains { $0.kind == .confetti && $0.material == .paper && $0.spin != 0 })
        #expect(a.back.contains { $0.kind == .smoke && $0.material == .billow })
        #expect(a.flashes.count == 2)
        #expect(a.shakes.count == 2)

        // Identical seed produces identical particles.
        #expect(a.light.count == b.light.count)
        #expect(a.front.count == b.front.count)
        #expect(a.back.count == b.back.count)
        for (p1, p2) in zip(a.light, b.light) {
            #expect(p1.delay == p2.delay)
            #expect(p1.life == p2.life)
            #expect(p1.velocity.dx == p2.velocity.dx)
            #expect(p1.velocity.dy == p2.velocity.dy)
        }

        // Different seeds produce distinct spark/paper trajectories.
        let diffs = zip(a.front, c.front).filter { $0.velocity.dx != $1.velocity.dx }.count
        #expect(diffs > 0)
    }

    @Test("firecracker_burst compiles 12 crackers, washes, 5 phases, and deterministic replay")
    func firecrackerRecipeDeterminismAndBoundaries() throws {
        let def = try #require(EffectLibrary.haloEmoji.definition("firecracker_burst"))

        func compile(seed: UInt64) -> EffectScript {
            var stage = EffectStage(seed: seed, size: Self.stageSize)
            def.compose(&stage)
            return stage.script
        }

        let s1 = compile(seed: 4242)
        let s2 = compile(seed: 4242)
        let s3 = compile(seed: 9876)

        // 12 hanging 🧨 emoji characters.
        #expect(s1.characters.count == 12)
        #expect(s1.characters.allSatisfy { $0.keyframes.first?.emoji == "🧨" })

        // Brief brightness pulses & recoil shakes compiled from visual.washes.
        #expect(s1.flashes.count == 6)
        #expect(s1.shakes.count == 5)
        #expect(s1.flashes.allSatisfy { $0.life <= 0.12 && $0.strength <= 0.2 })

        // Sound and haptic synchronization across ignition, sequential pops, and climax.
        let fizzKind = EffectRecipe.cueKinds["fizz"]
        let popKind = EffectRecipe.cueKinds["pop"]
        let bangKind = EffectRecipe.cueKinds["bang"]
        #expect(s1.cues.contains { $0.kind == fizzKind && $0.time < 0.1 })
        let impactCues = s1.cues.filter { $0.kind == popKind || $0.kind == bangKind }
        #expect(impactCues.count >= 14)
        #expect(s1.haptics.count >= 16)

        // Verify animation & particle lifetime boundaries (Phase A..E, clean aftermath under 4.6s).
        let allParticles = s1.back + s1.light + s1.front
        #expect(!allParticles.isEmpty)
        let maxEnd = allParticles.map { $0.delay + $0.life }.max() ?? 0
        #expect(maxEnd >= 3.6 && maxEnd <= 4.6)

        // Verify random-access evaluation across all 5 phases.
        let phaseTimes: [Double] = [0.25, 0.63, 1.45, 2.25, 3.30]
        for t in phaseTimes {
            let active = allParticles.filter { t >= $0.delay && t <= $0.delay + $0.life }
            #expect(!active.isEmpty, "Expected active particles at t=\(t)")
            // Identical seed evaluates to identical random-access positions.
            let pos1 = active.prefix(10).map { $0.position(at: t - $0.delay) }
            let active2 = (s2.back + s2.light + s2.front).filter { t >= $0.delay && t <= $0.delay + $0.life }
            let pos2 = active2.prefix(10).map { $0.position(at: t - $0.delay) }
            #expect(pos1 == pos2)
        }

        // Different seeds produce different particle velocities while keeping structure intact.
        #expect(s1.light.count == s3.light.count)
        let velocityDiffs = zip(s1.light, s3.light).filter { $0.velocity.dx != $1.velocity.dx }.count
        #expect(velocityDiffs > 10)
    }
}
