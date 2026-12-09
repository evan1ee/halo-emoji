import CoreGraphics
import SwiftUI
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

/// Advanced effect primitives: closed-form glide/gust motion with the same golden values as the web engine, black-body
/// ember cooling, beam-lit dust, foil vs paper, materials scoped to the effects that opted in, and every strong visual
/// impact carrying an audio accent.
@Suite("Advanced effect primitives")
struct EffectAdvancedTests {
    static let phone = CGSize(width: 390, height: 844)

    @Test("glide and gust evaluate in closed form and match the web golden values")
    func closedFormMotion() {
        let leaf = EffectScript.Particle(kind: .confetti, color: .orange, origin: CGPoint(x: 100, y: 50),
                                         velocity: EffectVector(dx: 6, dy: 74), delay: 0, life: 4, size: 10, phase: 0.4,
                                         motion: .glide(amplitude: 30, rate: 2, lift: 60))
        #expect(leaf.position(at: 0) == CGPoint(x: 100, y: 50))
        let p = leaf.position(at: 1.3)
        #expect(abs(p.x - 100.3510499725365) < 1e-9)
        #expect(abs(p.y - 131.24842616352325) < 1e-9)
        // Descent is fastest through the bottom of the swing (θ = π) and slowest at its end (θ = 1.5π).
        func vy(_ age: Double) -> Double { (leaf.position(at: age + 1e-4).y - leaf.position(at: age - 1e-4).y) / 2e-4 }
        func at(_ theta: Double) -> Double { (theta - 0.4) / 2 }
        #expect(vy(at(.pi)) > vy(at(.pi * 1.5)) + 100)
        #expect(abs(abs(leaf.glideTilt(at: at(.pi))) - 0.85) < 1e-6)

        let flake = EffectScript.Particle(kind: .flake, color: .white, origin: CGPoint(x: 200, y: 10),
                                          velocity: EffectVector(dx: 0, dy: 100), delay: 0, life: 3, size: 4,
                                          motion: .gust(strength: 40, rate: 1.25, lag: 0.006))
        let g = flake.position(at: 1.7)
        #expect(abs(g.x - 220.9060929317884) < 1e-9)
        #expect(abs(g.y - 180) < 1e-9)
        var last = -Double.infinity
        for step in 0...300 {
            let x = flake.position(at: Double(step) * 0.01).x
            #expect(x >= last - 1e-9, "a gust never pushes back against the wind")
            last = x
        }
    }

    @Test("only fluttering wave particles become gliding plates")
    func fallingPlate() {
        let wave = EffectScript.Particle(kind: .confetti, color: .orange, origin: .zero, velocity: EffectVector(dx: 0, dy: 50),
                                         delay: 0, life: 3, size: 10, spin: 2, sway: 20,
                                         motion: .wave(amplitude: 20, frequency: 2))
        let flutter = wave.fallingPlate(flutter: true)
        #expect(flutter.motion == .glide(amplitude: 27, rate: 1.3, lift: 36))
        #expect(wave.fallingPlate(flutter: true, plate: .petal).motion == .glide(amplitude: 16, rate: 2, lift: 20))
        #expect(abs(flutter.spin - 0.24) < 1e-9)
        #expect(wave.fallingPlate(flutter: false).motion == wave.motion)
    }

    @Test("embers cool along a black-body ramp; flicker stays bounded")
    func emberRamp() {
        #expect(EffectAdvanced.emberHeat(0) == 1)
        #expect(EffectAdvanced.emberHeat(1) == 0)
        var lastG = Double.infinity
        for step in 0...20 {
            let c = EffectAdvanced.emberRGB(EffectAdvanced.emberHeat(Double(step) * 0.05))
            #expect(c.1 <= lastG + 1e-9)
            #expect(c.0 >= c.1 && c.1 >= c.2)
            lastG = c.1
        }
        for step in 0..<400 { #expect(abs(EffectAdvanced.harmonicNoise(Double(step) * 0.013, 1.1)) <= 1) }
    }

    @Test("dust is lit only inside a sweeping beam cone")
    func beamIllumination() {
        let cone = EffectScript.LightCone(origin: .zero, angle: .pi / 2, spin: 0.2, spread: 0.25, reach: 800, start: 0, life: 4)
        #expect(EffectAdvanced.beamIllumination([cone], at: CGPoint(x: 0, y: 300), time: 0.5) > 0.3)
        #expect(EffectAdvanced.beamIllumination([cone], at: CGPoint(x: 0, y: 300), time: 2) < 0.05)
        let onRay = CGPoint(x: 300 * cos(.pi / 2 + 0.4), y: 300 * sin(.pi / 2 + 0.4))
        #expect(EffectAdvanced.beamIllumination([cone], at: onRay, time: 2) > 0.6)
        #expect(EffectAdvanced.beamIllumination([cone], at: CGPoint(x: 300, y: 40), time: 2) < 0.01)
        #expect(EffectAdvanced.beamIllumination([cone], at: onRay, time: 5) == 0)
    }

    @Test("foil reads as metal, paper as paper")
    func sheetMaterials() {
        let gold = EffectColor(red: 1, green: 0.84, blue: 0.35)
        #expect(EffectScript.isMetallic(gold))
        #expect(!EffectScript.isMetallic(EffectColor(red: 0.3, green: 0.6, blue: 0.95)))
        #expect(EffectAdvanced.components(EffectAdvanced.flipShade(gold.swiftUI, turn: 1, material: .foil)).b > 0.95)
        #expect(EffectAdvanced.components(EffectAdvanced.flipShade(gold.swiftUI, turn: 0.2, material: .foil)).r < 0.7)
        #expect(EffectScript.isWarmEmber(EffectColor(red: 1, green: 0.64, blue: 0.16)))
        #expect(!EffectScript.isWarmEmber(EffectColor(red: 0.92, green: 0.95, blue: 1)))
    }

    @Test("materials and new motions stay in the effects that opted in")
    func materialScope() {
        let fire: Set<String> = ["campfire", "fired_up", "volcano"]
        let sheets: Set<String> = ["celebration", "champagne", "golden_rain", "victory", "make_it_rain"]
        // iOS-first Wave A effects opt in too (docs/effects/expansion/HALO_EFFECTS_EXPANSION_PLAN.md).
        let beamLit: Set<String> = ["spotlight", "sun_after_rain", "morning_fog", "lighthouse"]
        let allowed: [EffectScript.Particle.Material: Set<String>] = [
            .combustion: fire.union(["blow_candles"]), .ember: fire,
            .billow: ["campfire", "blow_candles", "genie_lamp", "lighthouse"], .dust: beamLit, .defocus: ["snow"],
            .foil: sheets.union(["blow_candles", "puzzle_piece"]), .paper: sheets.union(["blow_candles", "puzzle_piece", "paper_cranes"]),
        ]
        for effect in EffectLibrary.complete.ids {
            let script = EffectScript(effect: effect, seed: 11, size: Self.phone)
            // A recipe opts in by declaring the material, glide or lit beam on one of its layers.
            let recipe = EffectLibrary.complete.recipe(effect)
            let declared = Set(recipe?.layers.compactMap { $0.material.flatMap { EffectRecipe.materials[$0] } } ?? [])
            for particle in script.back + script.light + script.front {
                if let material = particle.material {
                    #expect(allowed[material]?.contains(effect) == true || declared.contains(material), "\(effect) uses \(material)")
                }
                if case .glide = particle.motion {
                    #expect(["autumn_leaves", "cherry_blossom", "paper_cranes"].contains(effect) || recipe?.layers.contains { $0.glide != nil } == true)
                }
                if case .gust = particle.motion { #expect(effect == "snow") }
            }
            if !script.lights.isEmpty { #expect(beamLit.contains(effect) || recipe?.layers.contains { $0.lit == true } == true) }
        }
        let campfire = EffectScript(effect: "campfire", seed: 11, size: Self.phone)
        let stars = campfire.light.filter { $0.kind == .spark && !EffectScript.isWarmEmber($0.color) }
        #expect(!stars.isEmpty)
        #expect(stars.allSatisfy { $0.material == nil })
        #expect(EffectScript(effect: "spotlight", seed: 11, size: Self.phone).lights.count == 2)
        // Low Power thinning drops particles but never strips the material from the ones it keeps.
        let thin = EffectScript(effect: "campfire", seed: 11, size: Self.phone, density: 0.55)
        let embers: (EffectScript) -> Int = { $0.light.filter { $0.material == .ember }.count }
        #expect(embers(thin) > 0 && embers(thin) < embers(campfire))
        #expect(thin.duration == campfire.duration)
    }

    @Test("every strong visual impact has an audio accent, except documented silent anticipation and afterglow")
    func impactsHaveAccents() {
        let silent: Set<String> = ["boom@0.05", "volcano@0.05", "lightning@2.35", "drumroll@0.2"]
        for effect in EffectLibrary.complete.ids {
            let script = EffectScript(effect: effect, seed: 42, size: Self.phone)
            let peaks = script.flashes.filter { $0.strength >= 0.2 }.map(\.time) + script.shakes.filter { $0.amplitude >= 5 }.map(\.time)
            for time in peaks where !silent.contains("\(effect)@\((time * 100).rounded() / 100)") {
                let nearest = script.cues.map { abs($0.time - time) }.min() ?? .infinity
                #expect(nearest <= 0.06, "\(effect) peak at \(time)s has no cue within 60 ms")
            }
        }
    }

    /// Golden values shared verbatim with effectAdvanced.test.ts (seed 42, 390×844). The spark loop must draw its origin
    /// before its colour on both platforms, or every floor dot lands somewhere else.
    @Test("disco_ball dots land at the same seeded positions as the web engine")
    func discoBallParity() {
        let script = EffectScript(effect: "disco_ball", seed: 42, size: Self.phone)
        let sparks = script.light.filter { $0.kind == .spark }
        let shards = script.light.filter { $0.kind == .shard }
        #expect(sparks.count == 92)
        #expect(shards.count == 30)
        guard sparks.count == 92, shards.count == 30 else { return }
        let golden: [(EffectScript.Particle, Double, Double, Double, Double, Double)] = [
            (sparks[0], 62.36505322199884, 272.0912379237432, -60.05607808976799, 13.256210755675163, 0.6195711664811964),
            (sparks[1], 241.20800587889258, 217.9753170532049, 1.7414951218794243, 0.7204787857166473, 1.5800927332193573),
            (sparks[45], 165.4945904059077, 209.19729783911959, -60.91226310846471, -7.9959236769116515, 0.5185997703956361),
            (sparks[91], 45.200013193215824, 563.3895506215705, -54.54851360832316, -1.0223389176968496, 1.3797105264013019),
            (shards[0], 43.40759829585742, 366.2790801336121, 0, 0, 0.5800707424172893),
            (shards[29], 321.85359678048513, 137.56556473077228, 0, 0, 0.3568839079286861),
        ]
        for (p, x, y, dx, dy, delay) in golden {
            #expect(abs(p.origin.x - x) < 1e-9 && abs(p.origin.y - y) < 1e-9, "origin \(p.origin) ≠ (\(x), \(y))")
            #expect(abs(p.velocity.dx - dx) < 1e-9 && abs(p.velocity.dy - dy) < 1e-9)
            #expect(abs(p.delay - delay) < 1e-9)
        }
        let first = EffectAdvanced.components(sparks[0].color.swiftUI), second = EffectAdvanced.components(sparks[1].color.swiftUI)
        #expect(abs(first.r - 1) < 1e-6 && abs(first.g - 1) < 1e-6 && abs(first.b - 1) < 1e-6)
        #expect(abs(second.r - 0.22) < 1e-6 && abs(second.g - 0.88) < 1e-6 && abs(second.b - 1) < 1e-6)
        let moving = sparks[0].position(at: 0.5), late = sparks[91].position(at: 0.9)
        #expect(abs(moving.x - 32.337014177114845) < 1e-9 && abs(moving.y - 278.7193433015808) < 1e-9)
        #expect(abs(late.x - -3.8936490542750235) < 1e-9 && abs(late.y - 562.4694455956434) < 1e-9)
    }

    @Test("soft-disc sprites carry the same radial falloff as the gradient fills they replace")
    func softDiscProfile() throws {
        func alphaProfile(_ mid: Double?) throws -> (Double) -> Double {
            let mask = try #require(EffectAdvanced.softDiscMask(mid: mid))
            let side = mask.width
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let ctx = try #require(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                             space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(mask, in: CGRect(x: 0, y: 0, width: side, height: side))
            let raw = try #require(ctx.data).bindMemory(to: UInt8.self, capacity: side * side * 4)
            let bytes = Array(UnsafeBufferPointer(start: raw, count: side * side * 4))  // copied: the context dies on return
            // Alpha along the centre row at a fraction of the radius.
            return { f in
                let x = min(side - 1, Int((Double(side) / 2) * (1 + f)))
                return Double(bytes[(side / 2 * side + x) * 4 + 3]) / 255
            }
        }
        let linear = try alphaProfile(nil), billow = try alphaProfile(0.5)
        for f in [0.0, 0.25, 0.5, 0.75] {
            #expect(abs(linear(f) - (1 - f)) < 0.03, "linear falloff at \(f)")
        }
        #expect(abs(billow(0) - 1) < 0.03)
        #expect(abs(billow(0.55) - 0.5) < 0.03)
        #expect(abs(billow(0.775) - 0.25) < 0.03)
        #expect(linear(0.99) < 0.03 && billow(0.99) < 0.03)
    }
}
