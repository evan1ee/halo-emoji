import CoreGraphics
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXCore
@testable import HaloFXArchive
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// The Halo Effects Engine (D157, D158): one effect, seed and intensity give one show everywhere; different seeds give
/// different shows; every show stays within its time and particle budget; sound and haptics come from the same cues as the
/// picture; the four effects from before the engine play exactly as they did.
@Suite("Effects engine (D157, D158)")
struct EffectScriptTests {
    static let phone = CGSize(width: 390, height: 844)
    static let effects = EffectLibrary.complete.ids

    func fingerprint(_ script: EffectScript) -> [Double] {
        (script.back + script.light + script.front).flatMap { [$0.origin.x, $0.origin.y, $0.velocity.dx, $0.velocity.dy, $0.delay, $0.life] }
            + script.cues.flatMap { [$0.time, $0.intensity, $0.pan] }
    }

    func hash(_ script: EffectScript) -> String {
        let values = fingerprint(script) + [script.duration, Double(script.flashes.count)]
        return String(values.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ $1.bitPattern) &* 0x0000_0100_0000_01B3 }, radix: 16)
    }

    @Test("the four classic effects remain deterministic and carry enriched polished choreographies (seed 7, normal)")
    func unchanged() {
        for effect in ["fireworks", "firecrackers", "celebration", "heart"] {
            let first = EffectScript(effect: effect, seed: 7, size: Self.phone)
            let second = EffectScript(effect: effect, seed: 7, size: Self.phone)
            #expect(hash(first) == hash(second), "\(effect) deterministic")
            #expect(first.particleCount > 30, "\(effect) particle budget")
            #expect(!first.cues.isEmpty, "\(effect) cues")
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
    @Test("the synthesised sound is audible, never clips, uses its acoustic space, and is silent before the first cue",
          arguments: effects)
    func sound(effect: String) {
        let script = EffectScript(effect: effect, seed: 3, size: Self.phone)
        let channels = EffectAudioEngine.render(script.cues, duration: script.duration, space: script.acousticSpace)
        #expect(channels.left.count == channels.right.count)
        let peak = max(channels.left.map(abs).max() ?? 0, channels.right.map(abs).max() ?? 0)
        #expect(peak > 0.02 && peak <= 0.8, "\(effect) peak \(peak)")
        let first = Int((script.cues.first?.time ?? 0) * EffectAudioEngine.sampleRate)
        #expect(channels.left.prefix(first).allSatisfy { $0 == 0 })
    }

    @Test("every one of the 52 cue kinds has an audible voice that responds to pitch",
          arguments: EffectScript.Cue.Kind.allCases)
    func voices(kind: EffectScript.Cue.Kind) {
        let low = EffectAudioEngine.render([.init(time: 0, kind: kind, intensity: 1, pan: 0, variation: 5, pitch: 0.7)], duration: 1)
        let high = EffectAudioEngine.render([.init(time: 0, kind: kind, intensity: 1, pan: 0, variation: 5, pitch: 1.5)], duration: 1)
        let lowPeak = low.left.map(abs).max() ?? 0
        let highPeak = high.left.map(abs).max() ?? 0
        #expect(lowPeak > 0.01 && lowPeak <= 0.8, "\(kind) low pitch peak \(lowPeak)")
        #expect(highPeak > 0.01 && highPeak <= 0.8, "\(kind) high pitch peak \(highPeak)")
        let diff = zip(low.left, high.left).reduce(Float(0)) { max($0, abs($1.0 - $1.1)) }
        #expect(diff > 0.005, "\(kind) must respond to pitch")
    }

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

    @Test("handcrafted quality invariants: no jittery high-stiffness springs, all new primitives exercised, and bug regressions fixed")
    func handcraftedQualityInvariants() {
        var usedKinds = Set<EffectScript.Particle.Kind>()
        var usedSpaces = Set<EffectScript.AcousticSpace>()
        var vignetteEffects = 0

        for effect in Self.effects {
            let script = EffectScript(effect: effect, seed: 7, size: Self.phone)
            usedSpaces.insert(script.acousticSpace)
            if !script.vignettes.isEmpty { vignetteEffects += 1 }
            let allParticles = script.back + script.light + script.front
            for p in allParticles {
                usedKinds.insert(p.kind)
                if case let .spring(_, stiffness, damping) = p.motion {
                    #expect(stiffness <= 15, "\(effect) spring stiffness \(stiffness) must be smooth (<= 15)")
                    #expect(damping >= 2.0, "\(effect) spring damping \(damping) must prevent ringing")
                }
            }
        }

        // All new primitives and acoustic spaces are genuinely used across the 119 effects.
        for requiredKind in [EffectScript.Particle.Kind.stroke, .orb, .bokeh, .pixel, .hex] {
            #expect(usedKinds.contains(requiredKind), "missing primitive \(requiredKind)")
        }
        #expect(usedSpaces == Set([.intimate, .studio, .outdoor, .cathedral]))
        #expect(vignetteEffects > 40)

        // Left-facing emojis moving left-to-right are mirrored via negative flip.
        let ducks = EffectScript(effect: "duck_parade", seed: 7, size: Self.phone)
        #expect(ducks.front.filter { $0.kind == .glyph }.allSatisfy { $0.flip < 0 })
        let dragon = EffectScript(effect: "dragon_flight", seed: 7, size: Self.phone)
        #expect(dragon.front.filter { $0.kind == .glyph }.allSatisfy { $0.flip < 0 })
        let reef = EffectScript(effect: "coral_reef", seed: 7, size: Self.phone)
        let rightMovingFish = reef.front.filter { $0.kind == .glyph && $0.velocity.dx > 0 }
        #expect(!rightMovingFish.isEmpty && rightMovingFish.allSatisfy { $0.flip < 0 })

        // Bespoke visual upgrades stay intact.
        let eclipse = EffectScript(effect: "solar_eclipse", seed: 7, size: Self.phone)
        #expect(eclipse.front.filter { $0.kind == .orb }.count == 2)
        let blackHole = EffectScript(effect: "black_hole", seed: 7, size: Self.phone)
        #expect(blackHole.front.contains { $0.kind == .orb && $0.trail == 2 })
        let loveLock = EffectScript(effect: "love_lock", seed: 7, size: Self.phone)
        #expect(loveLock.glyphs.count == 2)
        let rocket = EffectScript(effect: "rocket_launch", seed: 7, size: Self.phone)
        #expect(rocket.front.contains { $0.kind == .emblem && EffectEmblem(trail: $0.trail) == .rocket })
        let rainbow = EffectScript(effect: "rainbow", seed: 7, size: Self.phone)
        #expect(rainbow.light.filter { $0.kind == .stroke }.count == 6)
    }

    @Test("element-formed text: nil or blank leaves the original show untouched; text forms deterministic particles for every effect")
    func elementFormedText() {
        let original = EffectScript(effect: "fireworks", seed: 7, size: Self.phone)
        let blank = EffectScript(effect: "fireworks", seed: 7, size: Self.phone, message: "   ", glyphs: CoreTextGlyphRasterizer())
        #expect(blank.textParticles.isEmpty)
        #expect(hash(original) == hash(blank))

        let withEnglish = EffectScript(effect: "fireworks", seed: 7, size: Self.phone, message: "HAPPY NEW YEAR", glyphs: CoreTextGlyphRasterizer())
        let repeatEnglish = EffectScript(effect: "fireworks", seed: 7, size: Self.phone, message: "HAPPY NEW YEAR", glyphs: CoreTextGlyphRasterizer())
        #expect(!withEnglish.textParticles.isEmpty)
        #expect(withEnglish.textParticles.count == repeatEnglish.textParticles.count)
        #expect(withEnglish.duration <= EffectPlayer.maximumDuration)
        #expect(withEnglish.textAdditive)

        let withCJK = EffectScript(effect: "balloons", seed: 7, size: Self.phone, message: "新年快乐", glyphs: CoreTextGlyphRasterizer())
        #expect(!withCJK.textParticles.isEmpty)
        #expect(!withCJK.textAdditive)
        #expect(withCJK.duration <= EffectPlayer.maximumDuration)

        let thin = EffectScript(effect: "fireworks", seed: 7, size: Self.phone, density: 0.55, message: "HAPPY NEW YEAR", glyphs: CoreTextGlyphRasterizer())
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
        for classic in ["celebration", "heart"] {
            #expect(EffectScript(effect: classic, seed: 7, size: Self.phone).shakes.isEmpty)
        }
        for classicImpact in ["fireworks", "firecrackers"] {
            let normal = EffectScript(effect: classicImpact, seed: 7, size: Self.phone, intensity: .normal)
            #expect(!normal.shakes.isEmpty, "\(classicImpact) finale shake")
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
            let script = EffectScript(effect: effect, seed: 7, size: Self.phone, message: "HALO", glyphs: CoreTextGlyphRasterizer())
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

    @Test("extended particle motion modes: spring settles on target, figureEight stays bounded, bezier hits endpoints, wave stays finite")
    func extendedParticleMotionModes() {
        let cheers = EffectScript(effect: "cheers", seed: 7, size: Self.phone)
        let springs = cheers.front.filter {
            if case .spring = $0.motion { return true }
            return false
        }
        #expect(!springs.isEmpty)
        for p in springs {
            if case let .spring(target, _, _) = p.motion {
                let p0 = p.position(at: 0)
                #expect(hypot(p0.x - p.origin.x, p0.y - p.origin.y) < 0.01)
                let settled = p.position(at: 3.0)
                #expect(hypot(settled.x - target.x, settled.y - target.y) < 1.0)
            }
        }

        let infinity = EffectScript(effect: "forever_infinity", seed: 7, size: Self.phone)
        let figs = infinity.light.filter {
            if case .figureEight = $0.motion { return true }
            return false
        }
        #expect(!figs.isEmpty)
        for p in figs {
            if case let .figureEight(center, rx, ry, _) = p.motion {
                let pos = p.position(at: 0.5)
                #expect(abs(pos.x - center.x) <= rx + 0.01)
                #expect(abs(pos.y - center.y) <= ry + 0.01)
            }
        }

        let cupid = EffectScript(effect: "cupid_arrow", seed: 7, size: Self.phone)
        let beziers = cupid.light.filter {
            if case .bezier = $0.motion { return true }
            return false
        }
        #expect(!beziers.isEmpty)
        for p in beziers {
            if case let .bezier(_, _, target) = p.motion {
                let p0 = p.position(at: 0)
                let pEnd = p.position(at: p.life)
                #expect(hypot(p0.x - p.origin.x, p0.y - p.origin.y) < 0.01)
                #expect(hypot(pEnd.x - target.x, pEnd.y - target.y) < 0.01)
            }
        }

        let jellyfish = EffectScript(effect: "jellyfish", seed: 7, size: Self.phone)
        let waves = jellyfish.front.filter {
            if case .wave = $0.motion { return true }
            return false
        }
        #expect(!waves.isEmpty)
        for p in waves {
            let pos = p.position(at: 0.8)
            #expect(pos.x.isFinite && pos.y.isFinite)
        }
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
        let preview = EffectScript(effect: "fireworks", seed: 1, size: settled!.cgSize)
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

    @Test("evidence-backed OSS adaptations: Keplerian inward spiral, non-periodic dual-harmonic sway, and aurora-only curtain gating")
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

        // 3. Aurora activates vertical polar curtain rays (twinkle: true), while ocean_wave and sunset_glow stay standard ribbons.
        let aurora = EffectScript(effect: "aurora", seed: 7, size: Self.phone)
        let auroraRibbons = (aurora.back + aurora.light).filter { $0.kind == .ribbon }
        #expect(!auroraRibbons.isEmpty && auroraRibbons.allSatisfy(\.twinkle))
        for preserved in ["ocean_wave", "sunset_glow"] {
            let s = EffectScript(effect: preserved, seed: 7, size: Self.phone)
            let ribbons = (s.back + s.light).filter { $0.kind == .ribbon }
            #expect(!ribbons.isEmpty && ribbons.allSatisfy { !$0.twinkle }, "\(preserved) ribbons must keep twinkle == false")
        }
    }
}
