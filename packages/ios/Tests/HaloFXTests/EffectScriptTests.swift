import CoreGraphics
import Testing
@testable import HaloFX
@testable import HaloFXCore
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// The Halo Effects Engine (D157, D158): one effect, seed and intensity give one show everywhere; different seeds give
/// different shows; every show stays within its time and particle budget; sound and haptics come from the same cues as the
/// picture.
@Suite("Effects engine (D157, D158)")
struct EffectScriptTests {
    static let phone = CGSize(width: 390, height: 844)
    static let effects = EffectLibrary.standard.ids

    func fingerprint(_ script: EffectScript) -> [Double] {
        (script.back + script.light + script.front).flatMap { [$0.origin.x, $0.origin.y, $0.velocity.dx, $0.velocity.dy, $0.delay, $0.life] }
            + script.cues.flatMap { [$0.time, $0.intensity, $0.pan] }
    }

    func hash(_ script: EffectScript) -> String {
        let values = fingerprint(script) + [script.duration, Double(script.flashes.count)]
        return String(values.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ $1.bitPattern) &* 0x0000_0100_0000_01B3 }, radix: 16)
    }

    @Test("the same seed builds the same show; another seed builds another", arguments: effects)
    func deterministic(effect: String) {
        let one = EffectScript(effect: effect, seed: 7, size: Self.phone)
        let again = EffectScript(effect: effect, seed: 7, size: Self.phone)
        let other = EffectScript(effect: effect, seed: 8, size: Self.phone)
        #expect(fingerprint(one) == fingerprint(again))
        #expect(one.cues == again.cues)
        #expect(fingerprint(one) != fingerprint(other))
    }

    @Test("a bigger screen gets the same show, scaled: same timing and sound", arguments: effects)
    func scaled(effect: String) {
        let phone = EffectScript(effect: effect, seed: 99, size: Self.phone)
        let pad = EffectScript(effect: effect, seed: 99, size: CGSize(width: 1024, height: 1366))
        #expect(phone.cues.map(\.time) == pad.cues.map(\.time))
        #expect(phone.cues.map(\.kind) == pad.cues.map(\.kind))
        #expect(phone.particleCount == pad.particleCount)
        #expect(phone.duration == pad.duration)
    }

    @Test("every show fits the time and particle budget at every intensity, has sound cues, and Low Power Mode thins it",
          arguments: effects)
    func budget(effect: String) {
        for intensity in EffectPlayer.Intensity.allCases {
            for seed in UInt64(0)..<25 {
                let script = EffectScript(effect: effect, seed: seed, size: Self.phone, intensity: intensity)
                #expect(script.duration > 1 && script.duration <= EffectPlayer.maximumDuration)
                #expect(script.particleCount > 10 && script.particleCount < 1_400, "\(effect) \(intensity) \(script.particleCount)")
                #expect(!script.cues.isEmpty)
                #expect(script.cues.allSatisfy { $0.time >= 0 && $0.time < script.duration && (-1...1).contains($0.pan) })
                let thin = EffectScript(effect: effect, seed: seed, size: Self.phone, intensity: intensity, density: 0.55)
                #expect(thin.particleCount <= script.particleCount)  // some shows hold only kinds Low Power keeps
                #expect(thin.cues.map(\.time) == script.cues.map(\.time), "the sound keeps its timing")
            }
        }
    }

    @Test("Low Power Mode thins the catalogue")
    func lowPowerThins() {
        #expect(Self.effects.contains { effect in
            EffectScript(effect: effect, seed: 7, size: Self.phone, density: 0.55).particleCount
                < EffectScript(effect: effect, seed: 7, size: Self.phone).particleCount
        })
    }

    @Test("intensity: subtle is smaller and softer, epic bigger, for every effect", arguments: effects)
    func intensity(effect: String) {
        let subtle = EffectScript(effect: effect, seed: 11, size: Self.phone, intensity: .subtle)
        let normal = EffectScript(effect: effect, seed: 11, size: Self.phone)
        let epic = EffectScript(effect: effect, seed: 11, size: Self.phone, intensity: .epic)
        #expect(subtle.particleCount < normal.particleCount && normal.particleCount < epic.particleCount)
        #expect((subtle.cues.map(\.intensity).max() ?? 0) < (normal.cues.map(\.intensity).max() ?? 0))
    }

    @Test("an unknown effect is an empty show that ends at once")
    func unknown() {
        let script = EffectScript(effect: "laser_show", seed: 1, size: Self.phone)
        #expect(script.duration == 0 && script.particleCount == 0 && script.cues.isEmpty)
    }

    #if os(iOS)
    @Test("haptics: every effect produces bespoke synchronized physical feedback, bounded and properly spaced",
          arguments: effects)
    func haptics(effect: String) {
        let script = EffectScript(effect: effect, seed: 5, size: Self.phone)
        let events = EffectHapticsEngine.events(for: script)
        #expect(!events.isEmpty, "\(effect) must emit haptic events")
        let taps = events.filter { $0.type == .hapticTransient }
        #expect(taps.count <= EffectHapticsEngine.limit)
        for (earlier, later) in zip(taps, taps.dropFirst()) {
            #expect(later.relativeTime - earlier.relativeTime >= EffectHapticsEngine.fastSpacing - 0.001)
        }
    }
    #endif

    @Test("every spring a catalogue show uses is soft and damped")
    func smoothSprings() {
        for effect in Self.effects {
            let script = EffectScript(effect: effect, seed: 7, size: Self.phone)
            for p in script.back + script.light + script.front {
                if case let .spring(_, stiffness, damping) = p.motion {
                    #expect(stiffness <= 15, "\(effect) spring stiffness \(stiffness) must be smooth (<= 15)")
                    #expect(damping > 0, "\(effect) spring damping \(damping) must settle")
                }
            }
        }
    }

    @Test("element-formed text: nil or blank leaves the original show untouched; text forms deterministic particles for every effect")
    func elementFormedText() {
        let original = EffectScript(effect: "firework_burst", seed: 7, size: Self.phone)
        let blank = EffectScript(effect: "firework_burst", seed: 7, size: Self.phone, message: "   ", glyphs: CoreTextGlyphRasterizer())
        #expect(blank.textParticles.isEmpty)
        #expect(hash(original) == hash(blank))

        let withEnglish = EffectScript(effect: "firework_burst", seed: 7, size: Self.phone, message: "HAPPY NEW YEAR", glyphs: CoreTextGlyphRasterizer())
        let repeatEnglish = EffectScript(effect: "firework_burst", seed: 7, size: Self.phone, message: "HAPPY NEW YEAR", glyphs: CoreTextGlyphRasterizer())
        #expect(!withEnglish.textParticles.isEmpty)
        #expect(withEnglish.textParticles.count == repeatEnglish.textParticles.count)
        #expect(withEnglish.duration <= EffectPlayer.maximumDuration)

        let withCJK = EffectScript(effect: "warm_hug", seed: 7, size: Self.phone, message: "新年快乐", glyphs: CoreTextGlyphRasterizer())
        #expect(!withCJK.textParticles.isEmpty)
        #expect(withCJK.duration <= EffectPlayer.maximumDuration)

        let thin = EffectScript(effect: "firework_burst", seed: 7, size: Self.phone, density: 0.55, message: "HAPPY NEW YEAR", glyphs: CoreTextGlyphRasterizer())
        #expect(!thin.textParticles.isEmpty && thin.textParticles.count < withEnglish.textParticles.count)

        for effect in Self.effects {
            let show = EffectScript(effect: effect, seed: 3, size: Self.phone, message: "HALO", glyphs: CoreTextGlyphRasterizer())
            #expect(!show.textParticles.isEmpty, "\(effect) forms text particles")
            #expect(show.duration <= EffectPlayer.maximumDuration)
        }
    }

    @Test("element-formed text: sampled glyphs are right-side up in screen coordinates")
    func glyphOrientationIsUpright() {
        // Capital "L" has a horizontal foot at the bottom, so its bottom half contains strictly more pixels than its top half.
        let points = EffectTextFormation.samplePoints(
            message: "L",
            canvasSize: Self.phone,
            shape: .spark,
            seed: 1,
            intensity: .normal,
            density: 1,
            glyphs: CoreTextGlyphRasterizer()
        )
        #expect(points.count > 20)
        let minY = points.map(\.y).min() ?? 0
        let maxY = points.map(\.y).max() ?? 0
        let midY = (minY + maxY) * 0.5
        let topHalf = points.filter { $0.y < midY }.count
        let bottomHalf = points.filter { $0.y > midY }.count
        #expect(bottomHalf > topHalf, "L's horizontal foot should sit at the bottom (\(bottomHalf) vs \(topHalf))")
    }

    @Test("screen shake: shakes scale with intensity, stay inside the show and are deterministic")
    func screenShake() {
        var shaking = 0
        for effect in Self.effects {
            let subtle = EffectScript(effect: effect, seed: 7, size: Self.phone, intensity: .subtle)
            let normal = EffectScript(effect: effect, seed: 7, size: Self.phone, intensity: .normal)
            let epic = EffectScript(effect: effect, seed: 7, size: Self.phone, intensity: .epic)
            guard let first = normal.shakes.first else { continue }
            shaking += 1
            if let soft = subtle.shakes.first { #expect(soft.amplitude <= first.amplitude, "\(effect)") }
            if let hard = epic.shakes.first { #expect(first.amplitude <= hard.amplitude, "\(effect)") }
            #expect(normal.shakes.allSatisfy { $0.time >= 0 && $0.life > 0 && $0.time + $0.life <= normal.duration }, "\(effect)")
            let again = EffectScript(effect: effect, seed: 7, size: Self.phone).shakes
            #expect(normal.shakes.map { [$0.time, $0.life, $0.amplitude] } == again.map { [$0.time, $0.life, $0.amplitude] }, "\(effect)")
        }
        #expect(shaking > 0, "the catalogue has shows that shake")
    }

    @Test("text formation: every shape, spawn, hold and disperse behaviour stays finite")
    func textFormationBehaviorCoverage() {
        let count = max(EffectTextFormation.Shape.allCases.count, EffectTextFormation.Spawn.allCases.count,
                        EffectTextFormation.Hold.allCases.count, EffectTextFormation.Disperse.allCases.count)
        for index in 0..<count {
            func pick<T: CaseIterable>(_: T.Type) -> T { Array(T.allCases)[index % T.allCases.count] }
            let base = EffectTextFormation.defaultProfile
            let profile = EffectTextFormation.Profile(
                shape: pick(EffectTextFormation.Shape.self), spawn: pick(EffectTextFormation.Spawn.self),
                hold: pick(EffectTextFormation.Hold.self), disperse: pick(EffectTextFormation.Disperse.self),
                additive: base.additive, colors: base.colors, minBackdrop: base.minBackdrop, backdropColor: base.backdropColor)
            let formation = EffectTextFormation.build(
                message: "HALO", effect: "firework_burst", seed: 7, size: Self.phone, intensity: .normal, density: 1,
                glyphs: CoreTextGlyphRasterizer(), library: .standard, overrideProfile: profile)
            #expect(!formation.particles.isEmpty, "behaviour \(index)")
            for t in [0.35, 0.75, 1.8, 3.6, 4.2] {
                for particle in formation.particles {
                    if let state = particle.state(at: t) {
                        #expect(state.position.x.isFinite && state.position.y.isFinite)
                        #expect(state.previous.x.isFinite && state.previous.y.isFinite)
                        #expect(state.alpha >= 0 && state.alpha <= 1.0001)
                        #expect(state.scale > 0 && state.scale.isFinite)
                    }
                }
            }
        }
    }

    /// One particle that moves by `motion`, so each mode is tested on its own, whatever the catalogue happens to use.
    static func particle(_ motion: EffectScript.Particle.Motion, origin: CGPoint = CGPoint(x: 40, y: 80),
                         velocity: EffectVector = .zero) -> EffectScript.Particle {
        EffectScript.Particle(kind: .spark, color: .white, origin: origin, velocity: velocity, delay: 0, life: 4, size: 2,
                              phase: 0, motion: motion)
    }

    @Test("core particle motion modes: orbital spirals inward, homing lands on target, bounce never crosses floorY")
    func coreParticleMotionModes() {
        let center = CGPoint(x: 200, y: 300)
        let orbital = Self.particle(.orbital(center: center, startRadius: 100, radialVelocity: -40, angularVelocity: 2))
        let start = orbital.position(at: 0), end = orbital.position(at: orbital.life)
        #expect(abs(hypot(start.x - center.x, start.y - center.y) - 100) < 0.01)
        #expect(hypot(end.x - center.x, end.y - center.y) < 100)

        let homing = Self.particle(.homing(target: center, arcHeight: 60))
        let from = homing.position(at: 0), to = homing.position(at: homing.life)
        #expect(hypot(from.x - homing.origin.x, from.y - homing.origin.y) < 0.01)
        #expect(hypot(to.x - center.x, to.y - center.y) < 0.01)

        var bounce = Self.particle(.bounce(floorY: 500, restitution: 0.6), velocity: EffectVector(dx: 30, dy: 200))
        bounce.gravity = 400
        for step in 0...20 {
            let position = bounce.position(at: bounce.life * Double(step) / 20)
            #expect(position.x.isFinite && position.y.isFinite)
            #expect(position.y <= 500.01)
        }
    }

    @Test("extended particle motion modes: spring settles on target, figureEight stays bounded, bezier hits endpoints, wave stays finite")
    func extendedParticleMotionModes() {
        let target = CGPoint(x: 220, y: 260)
        let spring = Self.particle(.spring(target: target, stiffness: 12, damping: 4))
        let sprung = spring.position(at: 0), settled = spring.position(at: 3)
        #expect(hypot(sprung.x - spring.origin.x, sprung.y - spring.origin.y) < 0.01)
        #expect(hypot(settled.x - target.x, settled.y - target.y) < 1.0)

        let eight = Self.particle(.figureEight(center: target, radiusX: 50, radiusY: 20, rate: 2))
        for t in [0.0, 0.5, 1.7, 3.2] {
            let position = eight.position(at: t)
            #expect(abs(position.x - target.x) <= 50.01)
            #expect(abs(position.y - target.y) <= 20.01)
        }

        let curve = Self.particle(.bezier(control1: CGPoint(x: 10, y: 10), control2: CGPoint(x: 300, y: 40), target: target))
        let from = curve.position(at: 0), to = curve.position(at: curve.life)
        #expect(hypot(from.x - curve.origin.x, from.y - curve.origin.y) < 0.01)
        #expect(hypot(to.x - target.x, to.y - target.y) < 0.01)

        let wave = Self.particle(.wave(amplitude: 20, frequency: 3), velocity: EffectVector(dx: 30, dy: 0)).position(at: 0.8)
        #expect(wave.x.isFinite && wave.y.isFinite)
    }

    @Test("EffectPlayer.StageSize ignores degenerate sizes, absorbs sub-4pt jitter, and updates when layout settles")
    func playerStageSizeSettlement() {
        #expect(EffectPlayer.StageSize.resolved(from: .zero, previous: nil) == nil)
        #expect(EffectPlayer.StageSize.resolved(from: CGSize(width: 0, height: 250), previous: nil) == nil)
        #expect(EffectPlayer.StageSize.resolved(from: CGSize(width: 1.5, height: 250), previous: nil) == nil)

        // Initial narrow transient sheet layout pass is replaced once full sheet width arrives.
        let narrow = EffectPlayer.StageSize.resolved(from: CGSize(width: 60, height: 250), previous: nil)
        #expect(narrow == EffectPlayer.StageSize(width: 60, height: 250))

        let settled = EffectPlayer.StageSize.resolved(from: CGSize(width: 360, height: 250), previous: narrow)
        #expect(settled == EffectPlayer.StageSize(width: 360, height: 250))
        #expect(settled != narrow)

        // Sub-4pt rounding/safe-area jitter does not trigger a show restart.
        let jittered = EffectPlayer.StageSize.resolved(from: CGSize(width: 361.4, height: 248.8), previous: settled)
        #expect(jittered == settled)

        // Height resize (e.g. keyboard opening in EffectPicker) updates the stage size.
        let compact = EffectPlayer.StageSize.resolved(from: CGSize(width: 360, height: 196), previous: settled)
        #expect(compact == EffectPlayer.StageSize(width: 360, height: 196))

        // At settled preview width, fireworks shells span well past the left quarter of the card.
        let preview = EffectScript(effect: "firework_burst", seed: 1, size: settled!.cgSize)
        let maxBurstX = preview.light.filter { $0.kind == .flash }.map(\.origin.x).max() ?? 0
        #expect(maxBurstX > 220, "Fireworks bursts should spread across the full preview width, got max x \(maxBurstX)")
    }

    @Test("renderer layer safety: every particle kind in every effect is explicitly supported by its assigned layer", arguments: effects)
    func rendererLayerSafety(effect: String) {
        let backSupported: Set<EffectScript.Particle.Kind> = [.ray, .ribbon, .beam, .arc, .bokeh, .orb, .stroke, .glow, .smoke]
        let lightSupported: Set<EffectScript.Particle.Kind> = [
            .stroke, .ray, .beam, .arc, .ribbon, .bokeh, .flame, .shard, .note, .star, .heart, .ring, .orb, .pixel, .hex,
            .bolt, .flash, .spark, .comet, .emblem,
        ]
        let frontSupported: Set<EffectScript.Particle.Kind> = [
            .stroke, .bokeh, .smoke, .glow, .glyph, .balloon, .flake, .star, .heart, .bubble, .butterfly, .shard,
            .flame, .note, .orb, .pixel, .hex, .ring, .drop, .burst, .confetti, .emblem,
        ]
        let script = EffectScript(effect: effect, seed: 7, size: Self.phone)
        for p in script.back { #expect(backSupported.contains(p.kind), "\(effect) unsupported back kind \(p.kind)") }
        for p in script.light { #expect(lightSupported.contains(p.kind), "\(effect) unsupported light kind \(p.kind)") }
        for p in script.front { #expect(frontSupported.contains(p.kind), "\(effect) unsupported front kind \(p.kind)") }
    }

    @Test("evidence-backed OSS adaptations: Keplerian inward spiral and non-periodic dual-harmonic sway")
    func ossAdaptationInvariants() {
        // 1. Inward orbital accelerates angular sweep as radius exponentially contracts (never hits zero abruptly).
        let vortex = EffectScript.Particle(
            kind: .spark, color: .white, origin: .zero, velocity: .zero, delay: 0, life: 2.0, size: 2, phase: 0,
            motion: .orbital(center: .zero, startRadius: 100, radialVelocity: -80, angularVelocity: 2.0)
        )
        let p0 = vortex.position(at: 0)
        let p1 = vortex.position(at: 0.6)
        let p2 = vortex.position(at: 1.2)
        let r0 = hypot(p0.x, p0.y), r1 = hypot(p1.x, p1.y), r2 = hypot(p2.x, p2.y)
        #expect(r0 > r1 && r1 > r2 && r2 > 0)
        let dTheta1 = atan2(p1.y, p1.x) - atan2(p0.y, p0.x)
        var dTheta2 = atan2(p2.y, p2.x) - atan2(p1.y, p1.x)
        if dTheta2 < 0 { dTheta2 += 2 * .pi }
        #expect(dTheta2 > dTheta1, "Inward vortex should accelerate angular velocity as radius shrinks")

        // 2. Dual-harmonic sway breaks single-sine pendulum periodicity.
        let flake = EffectScript.Particle(
            kind: .flake, color: .white, origin: CGPoint(x: 100, y: 100), velocity: .zero,
            delay: 0, life: 4, size: 6, sway: 20, swayRate: 2.0, phase: 0.0
        )
        let period = 2 * Double.pi / 2.0
        #expect(abs(flake.position(at: period).x - flake.position(at: 0).x) > 1.0)

    }
}
