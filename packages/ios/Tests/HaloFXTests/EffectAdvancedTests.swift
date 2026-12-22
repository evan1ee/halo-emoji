import CoreGraphics
import SwiftUI
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXCore
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual
import HaloFXDraw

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
        #expect(EffectAdvanced.components(EffectAdvanced.flipShade(gold, turn: 1, material: .foil)).b > 0.95)
        #expect(EffectAdvanced.components(EffectAdvanced.flipShade(gold, turn: 0.2, material: .foil)).r < 0.7)
        #expect(EffectScript.isWarmEmber(EffectColor(red: 1, green: 0.64, blue: 0.16)))
        #expect(!EffectScript.isWarmEmber(EffectColor(red: 0.92, green: 0.95, blue: 1)))
    }

    @Test("Low Power thinning keeps the material on the particles it keeps, and never lengthens the show")
    func thinningKeepsMaterials() {
        var materialShows = 0
        for effect in EffectLibrary.standard.ids {
            let full = EffectScript(effect: effect, seed: 11, size: Self.phone)
            let thin = EffectScript(effect: effect, seed: 11, size: Self.phone, density: 0.55)
            let materials: (EffectScript) -> Set<String> = { script in
                Set((script.back + script.light + script.front).compactMap { $0.material.map { "\($0)" } })
            }
            if !materials(full).isEmpty { materialShows += 1 }
            #expect(materials(thin).isSubset(of: materials(full)), "\(effect)")
            #expect(materials(full).isEmpty == materials(thin).isEmpty, "\(effect) keeps its material")
            #expect(thin.duration <= full.duration, "\(effect)")  // a dropped particle may have been the last
        }
        #expect(materialShows > 0)
    }

    @Test("every strong visual impact has an audio accent, except documented silent anticipation and afterglow")
    func impactsHaveAccents() {
        let silent: Set<String> = ["boom@0.05", "volcano@0.05", "lightning@2.35", "drumroll@0.2"]
        for effect in EffectLibrary.standard.ids {
            let script = EffectScript(effect: effect, seed: 42, size: Self.phone)
            let peaks = script.flashes.filter { $0.strength >= 0.2 }.map(\.time) + script.shakes.filter { $0.amplitude >= 5 }.map(\.time)
            for time in peaks where !silent.contains("\(effect)@\((time * 100).rounded() / 100)") {
                let nearest = script.cues.map { abs($0.time - time) }.min() ?? .infinity
                #expect(nearest <= 0.06, "\(effect) peak at \(time)s has no cue within 60 ms")
            }
        }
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
