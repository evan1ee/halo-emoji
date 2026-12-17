import CoreGraphics
import Foundation
import HaloFX
@testable import HaloFXCore
import HaloFXLibrary
@_spi(Profiling) @testable import HaloFXUI
import HaloFXVisual
import Testing

#if canImport(Metal)
/// Whichever backend plays a show, the reader sees the same show: every shape is drawn as itself, a show with a shape the
/// compositor lacks goes to Canvas, and Canvas draws the cinematic features too.
@Suite("Backends draw the same show")
@MainActor
struct EffectBackendTests {
    private static let size = CGSize(width: 390, height: 844)
    private static let center = CGPoint(x: 195, y: 422)
    private static let red = EffectColor(red: 0.95, green: 0.15, blue: 0.2)

    private func script(_ build: (inout EffectStage) -> Void) -> EffectScript {
        var stage = EffectStage(seed: 5, size: Self.size)
        build(&stage)
        return stage.script
    }

    private func particle(_ kind: EffectScript.Particle.Kind, size: Double = 120) -> EffectScript.Particle {
        .init(kind: kind, color: Self.red, origin: Self.center, velocity: .zero, delay: 0, life: 2, size: size)
    }

    /// RGBA over black, one pixel per point.
    private func pixels(_ script: EffectScript, _ backend: EffectBackend, at time: Double = 0.8) throws -> [UInt8] {
        let image = try #require(EffectFrameImage.render(script, at: time, size: Self.size, scale: 1, lightMode: false, backend: backend))
        var out = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: &out, width: image.width, height: image.height, bitsPerComponent: 8,
                                             bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return out
    }

    private func energy(_ px: [UInt8]) -> Int { stride(from: 0, to: px.count, by: 4).reduce(0) { $0 + Int(px[$1]) + Int(px[$1 + 1]) + Int(px[$1 + 2]) } }

    /// Pixels clearly lit, as a mask.
    private func mask(_ px: [UInt8], above: Int = 110) -> [Bool] {
        stride(from: 0, to: px.count, by: 4).map { Int(px[$0]) + Int(px[$0 + 1]) + Int(px[$0 + 2]) > above }
    }

    /// Centre of light, in points.
    private func centroid(_ px: [UInt8]) -> CGPoint {
        let width = Int(Self.size.width)
        var x = 0.0, y = 0.0, sum = 0.0
        for i in 0..<(px.count / 4) {
            let v = Double(px[i * 4]) + Double(px[i * 4 + 1]) + Double(px[i * 4 + 2])
            x += v * Double(i % width); y += v * Double(i / width); sum += v
        }
        return CGPoint(x: x / max(sum, 1), y: y / max(sum, 1))
    }

    // MARK: Shapes and routing

    @Test("the compositor draws each figure with its own outline, the one Canvas draws", arguments: [
        EffectScript.Particle.Kind.heart, .flake, .burst, .hex, .shard, .bubble, .confetti, .pixel,
    ])
    func figuresMatchCanvas(kind: EffectScript.Particle.Kind) throws {
        let show = script { $0.front(particle(kind)) }
        let gpu = mask(try pixels(show, .compositor)), canvas = mask(try pixels(show, .canvas))
        let both = zip(gpu, canvas).count { $0 && $1 }, either = zip(gpu, canvas).count { $0 || $1 }
        #expect(either > 100, "\(kind) is visible")
        #expect(Double(both) / Double(max(either, 1)) > 0.6, "\(kind): \(both) of \(either) lit pixels agree")
    }

    @Test("a show with a shape the compositor lacks plays on Canvas, never as another shape", arguments: [
        EffectScript.Particle.Kind.orb, .ray, .ribbon, .beam, .arc, .butterfly, .balloon, .note, .glyph, .emblem,
    ])
    func uncoveredKindsUseCanvas(kind: EffectScript.Particle.Kind) {
        let show = script { $0.front(particle(.heart)); $0.front(particle(kind)) }
        let pick = { (metal: Bool) in
            EffectBackend.pick(show, passes: [], allowsMetal: metal, compositorAvailable: true, softFillAvailable: false)
        }
        #expect(pick(true) == .canvas && pick(false) == .canvas)
    }

    @Test("every Halo Emoji release recipe is drawn whole by the compositor, and the profiler says so")
    func releaseUsesCompositor() {
        for id in HaloEmojiCatalogueBook.orderedIDs {
            let script = EffectScript(effect: id, seed: 42, size: Self.size, in: .haloEmoji)
            #expect(EffectFrameImage.playerBackend(script) == .compositor, "\(id)")
            #expect(HaloFXProfiler.backend(id, library: .haloEmoji) == "compositor", "\(id)")
        }
    }

    // MARK: Canvas draws the cinematic features

    @Test("the camera moves the Canvas picture as it moves the compositor's")
    func camera() throws {
        var show = script { $0.front(particle(.heart, size: 60)) }
        let still = centroid(try pixels(show, .canvas))
        show.camera = .init(zoom: .constant(1.4), panX: .constant(0.15), panY: .constant(-0.05), roll: .constant(0.3),
                            chromaticAberration: .constant(0))
        let canvas = centroid(try pixels(show, .canvas)), gpu = centroid(try pixels(show, .compositor))
        #expect(hypot(canvas.x - still.x, canvas.y - still.y) > 50, "the picture moved")
        #expect(hypot(canvas.x - gpu.x, canvas.y - gpu.y) < 4, "canvas \(canvas), compositor \(gpu)")
    }

    @Test("dynamic lights, fragments, life curves, stretch and elemental materials all show on Canvas")
    func cinematicFeatures() throws {
        func canvas(_ show: EffectScript) throws -> [UInt8] { try pixels(show, .canvas) }

        var lit = script { $0.front(particle(.heart)) }
        let unlit = try canvas(lit)
        lit.pointLights = [.init(position: Self.center, color: .white, intensity: .constant(2), radius: .constant(300), start: 0, end: 2)]
        #expect(energy(try canvas(lit)) > energy(unlit) * 105 / 100, "a light brightens what it reaches")

        var fragment = script { _ in }
        fragment.emojiFragments = [.init(emoji: "💎", uvMin: SIMD2(0, 0), uvMax: SIMD2(1, 1), origin: Self.center, velocity: .zero,
                                         gravity: 0, drag: 0, delay: 0, life: 2, size: 90, spin: 0, rotation: 0)]
        #expect(energy(try canvas(fragment)) > 20_000, "fragments are drawn")

        var shrunk = particle(.heart)
        shrunk.sizeCurve = [.init(t: 0, value: 0.3), .init(t: 1, value: 0.3)]
        #expect(energy(try canvas(script { $0.front(shrunk) })) < energy(unlit) / 3, "the size curve applies")
        var faded = particle(.heart)
        faded.opacityCurve = [.init(t: 0, value: 0), .init(t: 1, value: 0)]
        #expect(energy(try canvas(script { $0.front(faded) })) < energy(unlit) / 20, "the opacity curve applies")

        for material in [EffectScript.Particle.Material.volumetricFire, .plasmaRing, .causticWater, .iceCrystal, .lightShaft] {
            var p = particle(.flame)
            p.material = material
            #expect(energy(try canvas(script { $0.light(p) })) > 20_000, "\(material) is drawn")
        }

        var spark = EffectScript.Particle(kind: .spark, color: Self.red, origin: CGPoint(x: 60, y: 422), velocity: EffectVector(dx: 200, dy: 0),
                                          delay: 0, life: 2, size: 8)
        let round = try canvas(script { $0.light(spark) })
        spark.stretch = 6
        #expect(energy(try canvas(script { $0.light(spark) })) != energy(round), "stretch changes the picture")
    }

    // MARK: Tone mapping

    @Test("a very bright core stays bright: no channel drops to black as light piles up")
    func brightCore() throws {
        func core(_ count: Int) throws -> [UInt8] {
            let show = script { stage in for _ in 0..<count { stage.light(particle(.flash, size: 160)) } }
            let px = try pixels(show, .compositor, at: 0.2)
            let i = (422 * 390 + 195) * 4
            return Array(px[i..<(i + 3)])
        }
        let few = try core(3), many = try core(400)
        for c in 0..<3 { #expect(Int(many[c]) >= Int(few[c]) - 4, "channel \(c): \(few) with 3 flashes, \(many) with 400") }
    }
}
#endif
