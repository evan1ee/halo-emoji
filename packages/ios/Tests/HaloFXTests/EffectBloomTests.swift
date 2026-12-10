#if canImport(UIKit)
import SwiftUI
import Testing
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXLibrary
@testable import HaloFXVisual

/// Bloom (`pass.bloom`, capability C2 of docs/catalogue/V1_REDESIGN_BRIEFS.md): the light layer spreads into a halo.
@Suite("Bloom pass")
@MainActor
struct EffectBloomTests {
    static let phone = CGSize(width: 390, height: 844)

    static func recipe(bloom: Bool, shader: Bool = false) -> String {
        var passes: [String] = []
        if shader { passes.append(#"{"pass": "shockwave", "radius": 200, "strength": 0.5, "end": 2}"#) }
        if bloom { passes.append(#"{"pass": "bloom", "radius": 14, "strength": 1.6, "end": 3}"#) }
        return #"""
        {"id": "ref_bloom", "space": "outdoor", "text": "fireworks", "schema": 2,
         "layers": [{"kind": "spark", "layer": "light", "count": 60, "colors": [[1, 0.8, 0.4]], "x": [0.3, 0.7], "y": [0.3, 0.6],
                     "delay": [0, 0.1], "life": [2.5, 3], "size": [2, 3]}],
         "cues": [{"t": 0, "kind": "chime", "intensity": 0.6, "x": 0.5}], "haptics": [{"t": 0, "kind": "thud", "intensity": 0.5}],
         "passes": [\#(passes.joined(separator: ", "))]}
        """#
    }

    static func compose(_ json: String, tier: EffectTier = .high, shadersAvailable: Bool = true) throws -> (EffectRecipe, EffectScript) {
        let recipe = try JSONDecoder().decode(EffectRecipe.self, from: Data(json.utf8))
        var stage = EffectStage(seed: 11, size: phone, tier: tier)
        stage.perform(recipe)
        var script = EffectScript(composed: stage.script, effect: recipe.id, seed: 11, size: phone, tier: tier)
        script.fitPasses(to: tier, shadersAvailable: shadersAvailable)
        return (recipe, script)
    }

    /// Share of the stage lit above the background, at `time`.
    static func litShare(_ script: EffectScript, at time: Double, optionalPasses: Bool = true) throws -> Double {
        let view = Canvas { context, size in
            EffectRenderer.draw(script, at: time, in: &context, size: size, optionalPasses: optionalPasses)
        }
        .frame(width: phone.width, height: phone.height)
        .background(Color.black)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        let w = 98, h = 211
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let context = try #require(CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var lit = 0
        for i in 0..<(w * h) {
            let y = 0.2126 * Double(px[i * 4]) + 0.7152 * Double(px[i * 4 + 1]) + 0.0722 * Double(px[i * 4 + 2])
            if y > 24 { lit += 1 }
        }
        return Double(lit) / Double(w * h)
    }

    @Test("a recipe with bloom validates and names the pass in its plan")
    func recipe() throws {
        let (recipe, script) = try Self.compose(Self.recipe(bloom: true))
        #expect(recipe.problems.isEmpty, "\(recipe.problems)")
        #expect(script.passes.map(\.kind) == [.bloom])
        #expect(EffectPass.Kind.bloom.stage == .light)
    }

    @Test("bloom needs no shaders and takes no shader slot")
    func fitting() throws {
        let (_, bare) = try Self.compose(Self.recipe(bloom: true, shader: true), tier: .mobile, shadersAvailable: false)
        #expect(bare.passes.map(\.kind) == [.bloom], "without shaders only bloom survives")
        let (_, mobile) = try Self.compose(Self.recipe(bloom: true, shader: true), tier: .mobile)
        #expect(Set(mobile.passes.map(\.kind)) == [.shockwave, .bloom], "the mobile tier's one shader slot stays for the shockwave")
    }

    @Test("a show with bloom stays on Canvas, which draws it")
    func metalPath() throws {
        let (_, plain) = try Self.compose(Self.recipe(bloom: false))
        let (_, bloomed) = try Self.compose(Self.recipe(bloom: true))
        #expect(EffectFramePlan.coversSoftLayers(of: plain))
        #expect(!EffectFramePlan.coversSoftLayers(of: bloomed))
        #expect(!EffectPassLayer<EmptyView>.wrapsContent(bloomed.passes), "bloom never wraps the content in a shader effect")
    }

    @Test("bloom spreads the light, and the governor can drop it")
    func spreads() throws {
        let (_, plain) = try Self.compose(Self.recipe(bloom: false))
        let (_, bloomed) = try Self.compose(Self.recipe(bloom: true))
        let without = try Self.litShare(plain, at: 1)
        let with = try Self.litShare(bloomed, at: 1)
        let dropped = try Self.litShare(bloomed, at: 1, optionalPasses: false)
        #expect(with > without * 1.5, "lit share \(without) → \(with)")
        #expect(abs(dropped - without) < 0.002, "dropped bloom draws as no bloom: \(dropped) vs \(without)")
    }

    /// Visual evidence, not an assertion: release effects with and without an added bloom, side by side, when
    /// `HALO_BLOOM_SHEET` names a PNG file (`TEST_RUNNER_HALO_BLOOM_SHEET` under xcodebuild).
    @Test("write a with-and-without sheet when asked")
    func sheet() throws {
        guard let path = ProcessInfo.processInfo.environment["HALO_BLOOM_SHEET"], !path.isEmpty else { return }
        let cases: [(String, Double)] = [("firework_burst", 1.2), ("lightning_strike", 1.0), ("heart_explosion", 1.3)]
        let view = VStack(spacing: 4) {
            ForEach(cases, id: \.0) { effect, time in
                let plain = EffectScript(effect: effect, seed: 42, size: Self.phone)
                let bloomed: EffectScript = {
                    var script = plain
                    script.passes.append(EffectPass(kind: .bloom, center: .zero, radius: .constant(12),
                                                    strength: .constant(1.5), start: 0, end: 5))
                    return script
                }()
                HStack(spacing: 4) {
                    ForEach([plain, bloomed].indices, id: \.self) { i in
                        Canvas { context, size in
                            EffectRenderer.draw(i == 0 ? plain : bloomed, at: time, in: &context, size: size)
                        }
                        .frame(width: Self.phone.width, height: Self.phone.height)
                        .background(Color.black)
                    }
                }
            }
        }
        .background(Color.gray)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.uiImage)
        try #require(image.pngData()).write(to: URL(fileURLWithPath: path))
    }
}
#endif
