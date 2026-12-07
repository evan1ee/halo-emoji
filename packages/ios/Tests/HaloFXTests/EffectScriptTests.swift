import CoreGraphics
import Testing
@testable import HaloDesignSystem

/// The Halo Effects Engine (D157, D158): one effect, seed and intensity give one show everywhere; different seeds give
/// different shows; every show stays within its time and particle budget; sound and haptics come from the same cues as the
/// picture; the four effects from before the engine play exactly as they did.
@Suite("Effects engine (D157, D158)")
struct EffectScriptTests {
    static let phone = CGSize(width: 390, height: 844)
    static let effects = EffectRegistry.ids
    /// Effects whose show is ambient: no buzz at all.
    static let still: Set<String> = [
        "snow", "cherry_blossom", "sparkles", "golden_rain", "rose_petals", "sunshine", "rain", "good_night",
        "autumn_leaves", "butterflies", "fireflies", "aurora",
        "sky_lanterns", "ring_sparkle", "wind_gust", "rainbow", "cozy_steam", "sleepy_zzz",
        "ocean_wave", "dandelion_wishes", "lucky_clovers", "holiday_lights", "crystal_aura", "get_well_soon",
        "diwali_lamps", "full_moon", "blush", "slow_dance", "zen_lotus", "sunset_glow", "jellyfish", "spring_sprout",
        "forever_infinity", "campfire", "sakura_night", "coral_reef", "alpine_gust",
    ]

    func fingerprint(_ script: EffectScript) -> [Double] {
        (script.back + script.light + script.front).flatMap { [$0.origin.x, $0.origin.y, $0.velocity.dx, $0.velocity.dy, $0.delay, $0.life] }
            + script.cues.flatMap { [$0.time, $0.intensity, $0.pan] }
    }

    func hash(_ script: EffectScript) -> String {
        let values = fingerprint(script) + [script.duration, Double(script.flashes.count)]
        return String(values.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ $1.bitPattern) &* 0x0000_0100_0000_01B3 }, radix: 16)
    }

    @Test("the effects from before the engine give exactly the shows they gave then (golden, seed 7, normal)")
    func unchanged() {
        // Captured from the D157 implementation (commit 8624a9f) before the engine refactor.
        let golden = ["fireworks": "98bcfbf8b6ba5c0", "firecrackers": "72ea238d221df131", "celebration": "2e5094b82f4befd4",
                      "heart": "48e2d3732d62d8f8"]
        for (effect, value) in golden {
            #expect(hash(EffectScript(effect: effect, seed: 7, size: Self.phone)) == value, "\(effect)")
        }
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
                #expect(thin.particleCount < script.particleCount)
                #expect(thin.cues.map(\.time) == script.cues.map(\.time), "the sound keeps its timing")
            }
        }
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

    @Test("seeds give varied fireworks: the shell count and the number of whistles change")
    func variety() {
        let shows = (UInt64(0)..<30).map { EffectScript(effect: "fireworks", seed: $0, size: Self.phone) }
        #expect(Set(shows.map { $0.cues.filter { $0.kind == .boom }.count }).count > 1)
        #expect(Set(shows.map { $0.cues.filter { $0.kind == .whistle }.count }).count > 1)
    }

    #if os(iOS)
    @Test("the synthesised sound is audible, never clips, and is silent before the first cue", arguments: effects)
    func sound(effect: String) {
        let script = EffectScript(effect: effect, seed: 3, size: Self.phone)
        let channels = EffectAudioEngine.render(script.cues, duration: script.duration)
        #expect(channels.left.count == channels.right.count)
        let peak = max(channels.left.map(abs).max() ?? 0, channels.right.map(abs).max() ?? 0)
        #expect(peak > 0.02 && peak <= 0.8, "\(effect) peak \(peak)")
        let first = Int((script.cues.first?.time ?? 0) * EffectAudioEngine.sampleRate)
        #expect(channels.left.prefix(first).allSatisfy { $0 == 0 })
    }

    @Test("every cue kind has a voice", arguments: EffectScript.Cue.Kind.allCases)
    func voices(kind: EffectScript.Cue.Kind) {
        let channels = EffectAudioEngine.render([.init(time: 0, kind: kind, intensity: 1, pan: 0, variation: 5)], duration: 1)
        #expect((channels.left.map(abs).max() ?? 0) > 0.01)
    }

    @Test("haptics: taps on booms, pops, cannons, beats, meteors and hugs only; spaced and capped; none for ambient shows",
          arguments: effects)
    func haptics(effect: String) {
        let script = EffectScript(effect: effect, seed: 5, size: Self.phone)
        let taps = EffectHapticsEngine.events(script.cues).filter { $0.type == .hapticTransient }
        #expect(Self.still.contains(effect) ? taps.isEmpty : !taps.isEmpty)
        #expect(taps.count <= EffectHapticsEngine.limit)
        for (earlier, later) in zip(taps, taps.dropFirst()) { #expect(later.relativeTime - earlier.relativeTime >= 0.06) }
    }
    #endif

    @Test("element-formed text: nil or blank leaves the original show untouched; text forms deterministic particles for every effect")
    func elementFormedText() {
        let original = EffectScript(effect: "fireworks", seed: 7, size: Self.phone)
        let blank = EffectScript(effect: "fireworks", seed: 7, size: Self.phone, message: "   ")
        #expect(blank.textParticles.isEmpty)
        #expect(hash(original) == hash(blank))

        let withEnglish = EffectScript(effect: "fireworks", seed: 7, size: Self.phone, message: "HAPPY NEW YEAR")
        let repeatEnglish = EffectScript(effect: "fireworks", seed: 7, size: Self.phone, message: "HAPPY NEW YEAR")
        #expect(!withEnglish.textParticles.isEmpty)
        #expect(withEnglish.textParticles.count == repeatEnglish.textParticles.count)
        #expect(withEnglish.duration <= EffectPlayer.maximumDuration)
        #expect(withEnglish.textAdditive)

        let withCJK = EffectScript(effect: "balloons", seed: 7, size: Self.phone, message: "新年快乐")
        #expect(!withCJK.textParticles.isEmpty)
        #expect(!withCJK.textAdditive)
        #expect(withCJK.duration <= EffectPlayer.maximumDuration)

        let thin = EffectScript(effect: "fireworks", seed: 7, size: Self.phone, density: 0.55, message: "HAPPY NEW YEAR")
        #expect(!thin.textParticles.isEmpty && thin.textParticles.count < withEnglish.textParticles.count)

        for effect in Self.effects {
            let show = EffectScript(effect: effect, seed: 3, size: Self.phone, message: "HALO")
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
            density: 1
        )
        #expect(points.count > 20)
        let minY = points.map(\.y).min() ?? 0
        let maxY = points.map(\.y).max() ?? 0
        let midY = (minY + maxY) * 0.5
        let topHalf = points.filter { $0.y < midY }.count
        let bottomHalf = points.filter { $0.y > midY }.count
        #expect(bottomHalf > topHalf, "L's horizontal foot should sit at the bottom (\(bottomHalf) vs \(topHalf))")
    }

    @Test("screen shake: heavy impacts emit deterministic scaled shakes; golden classics stay shake-free")
    func screenShake() {
        for effect in ["mic_drop", "volcano", "fist_bump", "pinata", "red_alert", "slap",
                       "drumroll", "dragon_flight", "black_hole"] {
            let subtle = EffectScript(effect: effect, seed: 7, size: Self.phone, intensity: .subtle)
            let normal = EffectScript(effect: effect, seed: 7, size: Self.phone, intensity: .normal)
            let epic = EffectScript(effect: effect, seed: 7, size: Self.phone, intensity: .epic)
            #expect(!normal.shakes.isEmpty, "\(effect) has shakes")
            #expect(subtle.shakes[0].amplitude < normal.shakes[0].amplitude)
            #expect(normal.shakes[0].amplitude < epic.shakes[0].amplitude)
            #expect(normal.shakes.allSatisfy { $0.time >= 0 && $0.life > 0 && $0.time + $0.life <= normal.duration })
        }
        for classic in ["fireworks", "firecrackers", "celebration", "heart"] {
            #expect(EffectScript(effect: classic, seed: 7, size: Self.phone).shakes.isEmpty)
        }
    }

    @Test("text-formation profiles: all 119 effects have explicit profiles and exercise every behavior model with finite states")
    func textFormationBehaviorCoverage() {
        var usedShapes = Set<EffectTextFormation.Shape>()
        var usedSpawns = Set<EffectTextFormation.Spawn>()
        var usedHolds = Set<EffectTextFormation.Hold>()
        var usedDisperses = Set<EffectTextFormation.Disperse>()

        for effect in Self.effects {
            let profile = EffectTextFormation.explicitProfile(for: effect)
            #expect(profile != nil, "\(effect) must have an explicit text-formation profile")
            if let profile {
                usedShapes.insert(profile.shape)
                usedSpawns.insert(profile.spawn)
                usedHolds.insert(profile.hold)
                usedDisperses.insert(profile.disperse)
            }
        }

        #expect(usedShapes == Set(EffectTextFormation.Shape.allCases))
        #expect(usedSpawns == Set(EffectTextFormation.Spawn.allCases))
        #expect(usedHolds == Set(EffectTextFormation.Hold.allCases))
        #expect(usedDisperses == Set(EffectTextFormation.Disperse.allCases))

        // Spot-check key thematic pairings.
        let blackHole = EffectTextFormation.profile(for: "black_hole")
        #expect(blackHole.spawn == .vortexIn && blackHole.hold == .vortexHum && blackHole.disperse == .implode)
        let glitch = EffectTextFormation.profile(for: "glitch_rain")
        #expect(glitch.shape == .pixel && glitch.spawn == .matrixDrop && glitch.hold == .glitchJitter && glitch.disperse == .glitchOut)
        let freeze = EffectTextFormation.profile(for: "freeze")
        #expect(freeze.shape == .crystal && freeze.spawn == .edgeFreeze && freeze.hold == .freezeLock && freeze.disperse == .shatter)
        let steam = EffectTextFormation.profile(for: "cozy_steam")
        #expect(steam.shape == .wisp && steam.spawn == .bottom && steam.hold == .heatRise && steam.disperse == .steamDissipate)

        // Verify finite coordinates, valid alpha and positive scale across assemble, hold and disperse for every behavior.
        let sampleEffects = [
            "fireworks", "black_hole", "glitch_rain", "freeze", "cozy_steam",
            "high_five", "champagne", "lol", "ocean_wave", "heartbeat",
            "fired_up", "spooky_bats", "snow", "balloons", "butterflies",
        ]
        for effect in sampleEffects {
            let script = EffectScript(effect: effect, seed: 7, size: Self.phone, message: "HALO")
            #expect(!script.textParticles.isEmpty, "\(effect) particles")
            for t in [0.35, 0.75, 1.8, 3.6, 4.2] {
                for particle in script.textParticles {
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

    @Test("core particle motion modes: orbital spirals inward, homing lands on target, bounce never crosses floorY")
    func coreParticleMotionModes() {
        let blackHole = EffectScript(effect: "black_hole", seed: 7, size: Self.phone)
        let orbitalSparks = blackHole.light.filter {
            if case .orbital = $0.motion { return true }
            return false
        }
        #expect(!orbitalSparks.isEmpty)
        for spark in orbitalSparks {
            if case let .orbital(center, startRadius, _, _) = spark.motion {
                let p0 = spark.position(at: 0)
                let pEnd = spark.position(at: spark.life)
                #expect(abs(hypot(p0.x - center.x, p0.y - center.y) - startRadius) < 0.01)
                #expect(hypot(pEnd.x - center.x, pEnd.y - center.y) < startRadius)
            }
        }

        let redThread = EffectScript(effect: "red_thread", seed: 7, size: Self.phone)
        let homingSparks = redThread.light.filter {
            if case .homing = $0.motion { return true }
            return false
        }
        #expect(!homingSparks.isEmpty)
        for spark in homingSparks {
            if case let .homing(target, _) = spark.motion {
                let p0 = spark.position(at: 0)
                let pEnd = spark.position(at: spark.life)
                #expect(hypot(p0.x - spark.origin.x, p0.y - spark.origin.y) < 0.01)
                #expect(hypot(pEnd.x - target.x, pEnd.y - target.y) < 0.01)
            }
        }

        let popcorn = EffectScript(effect: "popcorn_pop", seed: 7, size: Self.phone)
        let bouncingKernels = popcorn.front.filter {
            if case .bounce = $0.motion { return true }
            return false
        }
        #expect(!bouncingKernels.isEmpty)
        for kernel in bouncingKernels {
            if case let .bounce(floorY, _) = kernel.motion {
                for step in 0...20 {
                    let age = kernel.life * Double(step) / 20.0
                    let pos = kernel.position(at: age)
                    #expect(pos.x.isFinite && pos.y.isFinite)
                    #expect(pos.y <= floorY + 0.01)
                }
            }
        }
    }
}
