import Foundation
@testable import HaloFXCore
import HaloFXLibrary
import HaloFXTestSupport
import Testing

/// ADR-0031: one send = one seed = one performance. A send draws a fresh seed; the message carries it with its variation
/// version; every device and every replay rebuilds exactly the same show from those; different sends are different takes
/// of the same effect, never different effects.
///
/// `spec/conformance/send_seed_v1.json` holds the cross-platform vectors (Halo's `express.effect` data, event-id fallback,
/// version 2 performance draws); `@halo-fx/core` checks the same file. Regenerate only after a deliberate, versioned change:
/// `HALO_WRITE_SEND_SEED_VECTORS=1 swift test --filter PerSendSeedTests`.
@Suite("Per-send seed variation (ADR-0031)")
struct PerSendSeedTests {
    static let phone = GoldenPlans.phone
    static var ids: [String] { HaloEmojiPlanVectors.recipeIDs }

    /// The show a device builds for a message: exactly what `ExperienceSession.run` builds, minus the glyph rasterizer.
    static func show(_ message: HaloEmojiMessageEffect) -> EffectScript {
        let variation = EffectVariation.resolve(effect: message.effect, seed: message.seed.value, version: message.variation,
                                                library: .haloEmoji)
        return EffectScript(effect: message.effect, seed: message.seed.value, size: phone, intensity: message.intensity,
                            variation: variation, in: .haloEmoji)
    }

    static func message(_ id: String, _ seed: UInt64, variation: Int = HaloEmojiMessageEffect.currentVariation) -> HaloEmojiMessageEffect {
        HaloEmojiMessageEffect(effect: id, seed: EffectSeed(seed), variation: variation)
    }

    /// What arrives on another device: the message through its JSON wire form.
    static func overTheWire(_ message: HaloEmojiMessageEffect) throws -> HaloEmojiMessageEffect {
        try #require(HaloEmojiMessageEffect(json: message.jsonData()))
    }

    // MARK: 1. Unique seed per send

    @Test("every send draws a new seed, even for the same emoji sent again and again")
    func freshSeedPerSend() {
        var generator = SplitMix(seed: 0x5E4D)
        let sends = (0..<2000).map { _ in HaloEmojiMessageEffect.send("heart_explosion", using: &generator) }
        #expect(Set(sends.map(\.seed)).count == sends.count, "a seed repeated across sends")
        #expect(sends.allSatisfy { $0.variation == EffectVariation.currentVersion && $0.effect == "heart_explosion" })
    }

    @Test("the seed is stored in Halo's express.effect data, as a 32-bit number every client reads exactly")
    func seedInEffectData() throws {
        let message = HaloEmojiMessageEffect(effect: "heart_explosion", seed: EffectSeed(0xFFFF_FFF1), intensity: .epic)
        let content = message.content
        #expect(content["seed"] as? UInt64 == 0xFFFF_FFF1)
        #expect(content["variation"] as? Int == 2)
        #expect(String(decoding: message.jsonData(), as: UTF8.self)
            == #"{"effect":"heart_explosion","intensity":3,"seed":4294967281,"variation":2}"#)
        #expect(try Self.overTheWire(message) == message)
        #expect(Self.message("heart_explosion", 9).content["intensity"] == nil, "normal is left out, as Halo writes it")
    }

    @Test("a fresh seed is 32 bits, the width every Halo client decodes")
    func seedWidth() {
        var generator = SplitMix(seed: 1)
        for _ in 0..<1000 { #expect(EffectSeed.fresh(using: &generator).value <= EffectSeed.maximumWire) }
    }

    @Test("writing effect data keeps the app's own keys")
    func writeKeepsOtherKeys() {
        var content: [String: Any] = ["recipeHash": "abc", "fallback": "heart_explosion", "text": "old"]
        Self.message("heart_explosion", 9).write(into: &content)
        #expect(content["recipeHash"] as? String == "abc" && content["fallback"] as? String == "heart_explosion")
        #expect(content["text"] == nil, "a message without text clears the old text")
        #expect(HaloEmojiMessageEffect(content: content) == Self.message("heart_explosion", 9))
    }

    // MARK: 2 + 5. Deterministic playback, cross-device consistency

    @Test("replaying a message rebuilds exactly the same show, also after the wire, for every catalogue effect")
    func replayIsIdentical() throws {
        for id in Self.ids {
            for seed: UInt64 in [1, 0xC0FFEE, 0xFFFF_FFFF] {
                let message = Self.message(id, seed)
                let first = CanonicalPlan.sha256(Self.show(message))
                #expect(CanonicalPlan.sha256(Self.show(message)) == first, "\(id) seed \(seed): a replay differs")
                #expect(CanonicalPlan.sha256(Self.show(try Self.overTheWire(message))) == first, "\(id) seed \(seed): the wire changed it")
            }
        }
    }

    @Test("a message without a usable seed still plays the same everywhere: the seed comes from its event id")
    func eventIDFallback() {
        let eventID = "$Qx7b2KfT9mLwZ0aR:example.org"
        let derived = EffectSeed.derived(fromEventID: eventID)
        #expect(derived == EffectSeed.derived(fromEventID: eventID))
        #expect(derived != EffectSeed.derived(fromEventID: eventID + "x"))
        let cases: [[String: Any]] = [
            ["effect": "heart_explosion"],
            ["effect": "heart_explosion", "seed": "nope"],
            ["effect": "heart_explosion", "seed": true],
            ["effect": "heart_explosion", "seed": 4_294_967_296],  // beyond 32 bits: no Halo client reads it
            ["effect": "heart_explosion", "seed": -4],
        ]
        for content in cases {
            #expect(HaloEmojiMessageEffect(content: content, eventID: eventID)?.seed == derived, "\(content)")
            #expect(HaloEmojiMessageEffect(content: content) == nil, "no seed and no event id: \(content)")
        }
        #expect(HaloEmojiMessageEffect(content: ["seed": 42], eventID: eventID) == nil, "no effect id")
    }

    @Test("a legacy express.effect v1 root (numeric seed, no variation) plays as it always did")
    func legacyRoot() throws {
        let legacy = try #require(HaloEmojiMessageEffect(json: Data(#"{"effect":"heart_explosion","seed":12345,"intensity":3,"text":"hi"}"#.utf8)))
        #expect(legacy.seed == EffectSeed(12345) && legacy.variation == 1 && legacy.intensity == .epic && legacy.text == "hi")
        let v1 = EffectVariation.resolve(effect: "heart_explosion", seed: 12345, version: legacy.variation, library: .haloEmoji)
        #expect(v1.version == 1 && v1.performance == nil)
    }

    // MARK: 3 + 4. Subtle variation that preserves identity

    @Test("sends of the same effect are visibly different performances")
    func sendsDiffer() {
        for id in Self.ids {
            let seeds: [UInt64] = [1, 2, 3, 4, 0xABCDEF]
            let hashes = Set(seeds.map { CanonicalPlan.sha256(Self.show(Self.message(id, $0))) })
            #expect(hashes.count == seeds.count, "\(id): two sends built the same show")
            // Version 2 adds a performance on top of version 1's variation: the same seed moves visibly further.
            for seed in seeds {
                #expect(CanonicalPlan.sha256(Self.show(Self.message(id, seed)))
                    != CanonicalPlan.sha256(Self.show(Self.message(id, seed, variation: 1))), "\(id) seed \(seed): no performance")
            }
        }
    }

    @Test("every send keeps the effect's identity: characters, emoji, events, timing, sound and touch stay; motion varies within bounds")
    func identityPreserved() {
        let ceilings = EffectVariationProfile.Performance.ceilings
        for id in Self.ids {
            let bare = EffectScript(effect: id, seed: 0, size: Self.phone, in: .haloEmoji)
            for seed: UInt64 in [1, 7, 42, 99, 0xBEEF, 0xC0FFEE, 0xDEAD_BEEF, .max] {
                let base = Self.show(Self.message(id, seed, variation: 1))
                let take = Self.show(Self.message(id, seed))
                // The choreography: who is on stage, which emoji, where and when.
                #expect(take.characters.map(\.id) == base.characters.map(\.id), "\(id)")
                #expect(take.characters.map(\.id) == bare.characters.map(\.id), "\(id)")
                #expect(take.timeline.events == base.timeline.events, "\(id): event times moved")
                for (a, b) in zip(take.characters, base.characters) {
                    #expect(a.keyframes.map(\.emoji) == b.keyframes.map(\.emoji), "\(id) \(a.id): emoji changed")
                    #expect(a.keyframes.map(\.time) == b.keyframes.map(\.time), "\(id) \(a.id): keyframe timing changed")
                    #expect(a.keyframes.map(\.x) == b.keyframes.map(\.x) && a.keyframes.map(\.y) == b.keyframes.map(\.y), "\(id) \(a.id): path moved")
                    #expect(a.start == b.start && a.end == b.end, "\(id) \(a.id)")
                    for (ka, kb) in zip(a.keyframes, b.keyframes) {
                        // Upright stays upright (readability); rocks change by at most the ceiling.
                        if kb.rotation == 0 { #expect(ka.rotation == 0, "\(id) \(a.id): the rest pose tilted") }
                        #expect(abs(abs(ka.rotation) - abs(kb.rotation)) <= abs(kb.rotation) * ceilings.rock + 1e-12, "\(id) \(a.id)")
                        #expect(abs(ka.scaleX / kb.scaleX - 1) <= ceilings.scale + 1e-12, "\(id) \(a.id): size")
                        #expect(abs(ka.scaleY / kb.scaleY - 1) <= ceilings.scale + 1e-12, "\(id) \(a.id): size")
                    }
                    if take.characters.count > 1 {
                        for (ka, kb) in zip(a.keyframes, b.keyframes) {
                            #expect(ka.rotation * kb.rotation >= 0, "\(id) \(a.id): a shared stage never mirrors")
                        }
                    }
                }
                // Sound and touch: the same voices at the same moments (only their energy varies, as in version 1).
                #expect(take.cues.map(\.kind) == base.cues.map(\.kind) && take.cues.map(\.time) == base.cues.map(\.time), "\(id)")
                #expect(take.haptics.map(\.kind) == base.haptics.map(\.kind) && take.haptics.map(\.time) == base.haptics.map(\.time), "\(id)")
                #expect(take.flashes.map(\.time) == base.flashes.map(\.time) && take.passes.count == base.passes.count, "\(id)")
                // Counts: at most the thinning ceiling of each layer, and never more.
                for (a, b) in [(take.back, base.back), (take.light, base.light), (take.front, base.front)] {
                    #expect(a.count <= b.count && Double(a.count) >= Double(b.count) * (1 - ceilings.thin) - 1, "\(id): \(b.count) → \(a.count)")
                    #expect(Set(a.map { "\($0.kind)" }) == Set(b.map { "\($0.kind)" }), "\(id): a kind of particle disappeared")
                }
                #expect(abs(take.duration - base.duration) <= 0.25, "\(id): \(base.duration) → \(take.duration)")
                #expect(EffectCost.measure(take, screen: Self.phone).peakParticles <= EffectCost.measure(base, screen: Self.phone).peakParticles,
                        "\(id): the performance must never cost more")
            }
        }
    }

    @Test("performances stay inside their bounds and spread across them")
    func bounds() {
        for family in EffectVariationProfile.Family.allCases where family != .neutral {
            let q = family.profile.performance
            var mirrors = 0, reversed = 0
            let n = 600
            for k in 0..<n {
                let v = EffectVariation.make(seed: UInt64(k) &* 0x9E37_79B9_7F4A_7C15, profile: family.profile)
                guard let p = v.performance else { Issue.record("\(family): no performance"); return }
                #expect(abs(p.turn) <= q.turn && abs(p.spinScale - 1) <= q.spinJitter + 1e-12 && abs(p.tempo - 1) <= q.tempo + 1e-12)
                #expect(p.thin >= 0 && p.thin <= q.thin)
                for index in 0..<4 {
                    let c = p.character(index)
                    #expect(abs(c.rock - 1) <= q.rock + 1e-12 && abs(c.scale - 1) <= q.scale + 1e-12)
                }
                if p.mirror { mirrors += 1 }
                if p.spinSign < 0 { reversed += 1 }
            }
            #expect((n * 2 / 5...n * 3 / 5).contains(mirrors), "\(family): \(mirrors) of \(n) mirrored")
            #expect((n * 2 / 5...n * 3 / 5).contains(reversed), "\(family): \(reversed) of \(n) reversed spin")
        }
        #expect(EffectVariation.make(seed: 5, profile: .neutral).performance == nil)
    }

    // MARK: Compatibility

    @Test("version 1 never moves: no performance, the same values, and unknown versions clamp")
    func versionOneUnchanged() {
        for family in EffectVariationProfile.Family.allCases {
            let v1 = EffectVariation.make(seed: 77, profile: family.profile, version: 1)
            var v2 = EffectVariation.make(seed: 77, profile: family.profile, version: 2)
            #expect(v1.performance == nil && v1.version == 1)
            v2.performance = nil
            v2.version = 1
            #expect(v1 == v2, "\(family): version 2 moved a version 1 value")
        }
        #expect(EffectVariation.make(seed: 1, profile: .standard, version: 0).version == 1)
        #expect(EffectVariation.make(seed: 1, profile: .standard, version: 99).version == EffectVariation.currentVersion)
        #expect(EffectVariation.neutral.version == 1 && EffectVariation.neutral.isNeutral)
    }

    @Test("a stored variation decodes across versions, and one that doesn't match the message is re-derived")
    func storedVariations() throws {
        let v2 = EffectVariation.make(seed: 3, profile: .celebration)
        #expect(try JSONDecoder().decode(EffectVariation.self, from: JSONEncoder().encode(v2)) == v2)
        let v1 = EffectVariation.make(seed: 3, profile: .celebration, version: 1)
        let v1JSON = try JSONEncoder().encode(v1)
        #expect(!String(decoding: v1JSON, as: UTF8.self).contains("performance"))
        #expect(try JSONDecoder().decode(EffectVariation.self, from: v1JSON) == v1)
        let resolved = EffectVariation.resolve(effect: "heart_explosion", seed: 3, version: 2, stored: v1, library: .haloEmoji)
        #expect(resolved.version == 2 && resolved.performance != nil, "a version 1 store is not mixed into a version 2 message")
    }

    @Test("a recipe narrows the performance or turns it off, within the hard ceilings")
    func recipeOverrides() throws {
        func spec(_ json: String) throws -> EffectRecipe.VariationSpec { try JSONDecoder().decode(EffectRecipe.VariationSpec.self, from: Data(json.utf8)) }
        let narrowed = try spec(#"{"performance":{"turn":99,"thin":0,"mirror":false,"rock":0.05}}"#).profile(default: .standard)
        #expect(narrowed.performance.turn == EffectVariationProfile.Performance.ceilings.turn)
        #expect(narrowed.performance.thin == 0 && !narrowed.performance.mirror && narrowed.performance.rock == 0.05)
        let off = try spec(#"{"invariant":["performance"]}"#).profile(default: .standard)
        #expect(EffectVariation.make(seed: 9, profile: off).performance == nil)
        #expect(EffectVariation.make(seed: 9, profile: off).energy == EffectVariation.make(seed: 9, profile: .standard).energy)
    }

    // MARK: Cross-platform vectors

    static var vectorsURL: URL { GoldenPlans.url.deletingLastPathComponent().appendingPathComponent("send_seed_v1.json") }

    static func vectors() throws -> [String: Any] {
        func hex(_ v: UInt64) -> String { String(v, radix: 16) }
        func decoded(_ m: HaloEmojiMessageEffect?) -> Any {
            guard let m else { return NSNull() }
            var out: [String: Any] = ["effect": m.effect, "seed": hex(m.seed.value), "variation": m.variation,
                                      "intensity": HaloEmojiMessageEffect.wireIntensity(m.intensity)]
            if let text = m.text { out["text"] = text }
            return out
        }
        let eventIDs: [[String: Any]] = ["$Qx7b2KfT9mLwZ0aR:example.org", "$a:b", "", "$ünïcødé-é:example.org"].map {
            ["eventId": $0, "seed": hex(EffectSeed.derived(fromEventID: $0).value)]
        }
        let contents: [(String, String?)] = [
            (#"{"effect":"heart_explosion","seed":2718281828,"variation":2,"intensity":3,"text":"Halo"}"#, nil),
            (#"{"effect":"heart_explosion","seed":12345,"intensity":1}"#, nil),
            (#"{"effect":"heart_explosion","seed":12345,"variation":7,"intensity":9}"#, nil),
            (#"{"effect":"heart_explosion","seed":12345,"intensity":"epic","variation":2.5}"#, nil),
            (#"{"effect":"heart_explosion","seed":true}"#, "$Qx7b2KfT9mLwZ0aR:example.org"),
            (#"{"effect":"heart_explosion","seed":9007199254740993}"#, "$Qx7b2KfT9mLwZ0aR:example.org"),
            (#"{"effect":"heart_explosion","seed":4294967296}"#, "$a:b"),
            (#"{"effect":"heart_explosion","seed":4294967295.0}"#, "$a:b"),
            (#"{"effect":"heart_explosion","seed":"2a","variation":"2"}"#, "$a:b"),
            (#"{"effect":"heart_explosion","seed":-1}"#, "$a:b"),
            (#"{"effect":"heart_explosion"}"#, nil),
            (#"{"seed":42}"#, "$a:b"),
            (#"{"effect":"warm_hug","seed":42,"variation":2,"recipe":"{}"}"#, nil),
        ]
        let messages: [[String: Any]] = contents.map { json, eventID in
            var row: [String: Any] = ["json": json, "decoded": decoded(HaloEmojiMessageEffect(json: Data(json.utf8), eventID: eventID))]
            if let eventID { row["eventId"] = eventID }
            return row
        }
        let encoded: [[String: Any]] = [
            HaloEmojiMessageEffect(effect: "heart_explosion", seed: EffectSeed(2_718_281_828), intensity: .epic, text: "Halo ✨ \"hi\""),
            HaloEmojiMessageEffect(effect: "warm_hug", seed: EffectSeed(0xFFFF_FFFF), variation: 1, intensity: .subtle),
            HaloEmojiMessageEffect(effect: "laugh_explosion", seed: EffectSeed(0)),
        ].map { ["message": decoded($0), "json": String(decoding: $0.jsonData(), as: UTF8.self)] }
        let families: [(String, EffectVariationProfile)] = [("standard", .standard), ("fire", .fire), ("symbolic", .symbolic)]
        var performance: [[String: Any]] = []
        for (name, profile) in families {
            for seed: UInt64 in [1, 42, 0xC0FFEE, .max] {
                let p = try #require(EffectVariation.make(seed: seed, profile: profile).performance)
                performance.append([
                    "profile": name, "seed": hex(seed), "turn": p.turn, "spinSign": p.spinSign, "spinScale": p.spinScale,
                    "tempo": p.tempo, "thin": p.thin, "mirror": p.mirror, "rock": p.rock, "characterScale": p.characterScale,
                    "performanceSeed": hex(p.seed),
                    "characters": (0..<3).map { let c = p.character($0); return [c.rock, c.scale] },
                    "keeps": (0..<40).map { p.keepsParticle(layer: 3, index: $0) },
                ])
            }
        }
        var plans: [[String: Any]] = []
        for (characters, seed) in [(1, UInt64(1)), (1, 0xC0FFEE), (1, 0xDEAD_BEEF), (2, 42), (2, .max)] {
            let input = Self.samplePlan(characters: characters)
            var output = input
            output.applyPerformance(EffectVariation.make(seed: seed, profile: .standard))
            plans.append(["profile": "standard", "seed": hex(seed), "input": Self.planJSON(input), "output": Self.planJSON(output)])
        }
        return ["format": "halo-emoji.send-seed-vectors", "version": 1, "variationVersion": EffectVariation.currentVersion,
                "adr": "docs/decisions/ADR-0031-per-send-seed-and-performance-variation.md",
                "eventIds": eventIDs, "messages": messages, "encoded": encoded, "performance": performance,
                "plans": plans]
    }

    /// A small plan that touches every rule of the performance step: drifting and non-drifting kinds, free and targeted
    /// motions, fine kinds above and below the thinning minimum, bounced parents, rocking and resting characters, a flip.
    static func samplePlan(characters: Int) -> EffectScript {
        var rng = SplitMix(seed: 0x5A3F)
        func u() -> Double { EffectStreams.unit(&rng) }
        let kinds: [EffectScript.Particle.Kind] = [.spark, .confetti, .flake, .glow, .smoke, .heart, .glyph, .bolt, .star, .pixel]
        let motions: [EffectScript.Particle.Motion] = [
            .ballistic, .ballistic, .glide(amplitude: 12, rate: 2, lift: 0.3), .gust(strength: 20, rate: 1, lag: 0.2),
            .wave(amplitude: 8, frequency: 2), .bounce(floorY: 600, restitution: 0.4), .homing(target: CGPoint(x: 195, y: 400), arcHeight: 40),
        ]
        func particle(_ kind: EffectScript.Particle.Kind) -> EffectScript.Particle {
            var p = EffectScript.Particle(kind: kind, color: EffectColor(red: 1, green: 0.5, blue: 0.2), origin: CGPoint(x: u() * 390, y: u() * 844),
                                          velocity: EffectVector(dx: (u() - 0.5) * 400, dy: (u() - 0.5) * 400), delay: u(), life: 1, size: 6)
            p.motion = motions[Int(u() * Double(motions.count))]
            p.spin = (u() - 0.5) * 8
            p.swayRate = u() * 3
            p.flip = u() * 2
            return p
        }
        var plan = EffectScript()
        plan.back = (0..<12).map { _ in particle([.smoke, .glow, .bokeh][Int(u() * 3)]) }
        plan.light = (0..<30).map { _ in particle(.spark) } + (0..<6).map { _ in particle(.star) }
        plan.front = (0..<60).map { _ in particle(kinds[Int(u() * Double(kinds.count))]) }
        plan.characters = (0..<characters).map { index in
            CharacterTrack(id: "c\(index)", keyframes: (0..<6).map { k in
                CharacterKeyframe(time: Double(k) * 0.3, x: 0.5, y: 0.5, scaleX: 1 + u() * 0.2, scaleY: 1 + u() * 0.2,
                                  rotation: k == 0 || k == 5 ? 0 : (u() - 0.5) * 0.6, emoji: "😀")
            })
        }
        return plan
    }

    static func planJSON(_ plan: EffectScript) -> [String: Any] {
        func motion(_ m: EffectScript.Particle.Motion) -> String { String("\(m)".prefix { $0 != "(" }) }
        func layer(_ ps: [EffectScript.Particle]) -> [[String: Any]] {
            ps.map { ["kind": "\($0.kind)", "motion": motion($0.motion), "vx": $0.velocity.dx, "vy": $0.velocity.dy,
                      "spin": $0.spin, "swayRate": $0.swayRate, "flip": $0.flip] }
        }
        return ["back": layer(plan.back), "light": layer(plan.light), "front": layer(plan.front),
                "characters": plan.characters.map { track in
                    ["keyframes": track.keyframes.map { ["rotation": $0.rotation, "scaleX": $0.scaleX, "scaleY": $0.scaleY, "flipX": $0.flipX] }]
                }]
    }

    @Test("the seed codec and the version 2 performance match the committed cross-platform vectors")
    func conformance() throws {
        let options: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let computed = try JSONSerialization.data(withJSONObject: try Self.vectors(), options: options)
        if ProcessInfo.processInfo.environment["HALO_WRITE_SEND_SEED_VECTORS"] == "1" {
            try (computed + Data("\n".utf8)).write(to: Self.vectorsURL)
            return
        }
        let stored = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.vectorsURL))
        let fresh = try JSONSerialization.jsonObject(with: computed)
        let difference = CapabilityRegistryTests.difference(stored, fresh)
        #expect(difference == nil, "send_seed_v1.json differs from the runtime at \(difference ?? "")")
    }
}
