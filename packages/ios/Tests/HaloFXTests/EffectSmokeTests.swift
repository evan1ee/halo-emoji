import CoreGraphics
import Foundation
import HaloFXCore
import HaloFXDraw
import Testing
@testable import HaloFXVisual

/// ADR-0048: smoke rolls and wears away over its life, and laps around a character's feet.
@Suite("Smoke")
struct EffectSmokeTests {
    private static let size = CGSize(width: 390, height: 844)

    /// A character no smoke comes near.
    private static let away = #"[ { "id": "a", "emoji": "😀", "at": [0.1, 0.05], "scale": 0.2, "start": 0, "duration": 3 } ]"#

    private func script(_ character: String = Self.away, smokeAt: String = "[0.5, 0.5]") throws -> EffectScript {
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.smoke", "meta": { "name": "Smoke", "origin": "ai" }, "characters": \(character),
          "visual": { "layers": [ { "shape": "smoke", "material": "billow", "layer": "back", "count": 3, "colors": ["#cccccc"], "emitter": { "type": "point", "at": \(smokeAt) },
            "velocity": { "speed": 0, "angle": 0 }, "timing": { "delay": 0, "life": 3 }, "size": 60 } ] } }
        """
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        var stage = EffectStage(seed: 9, size: Self.size)
        try EffectRecipeReader.readV5(json: object).get().compile(into: &stage)
        return stage.script
    }

    private func list(_ script: EffectScript, at time: Double) -> FrameList {
        FrameList(script, at: time, size: Self.size, viewport: SIMD2(780, 1688), scale: 2)
    }

    @Test("a puff tells the shader how old it is, and the same moment is the same puff")
    func wear() throws {
        let show = try script()
        let young = list(show, at: 0.3).back.filter { $0.kind == 5 }, old = list(show, at: 2.4).back.filter { $0.kind == 5 }
        #expect(!young.isEmpty && !old.isEmpty)
        #expect(young.allSatisfy { abs($0.mid.z - 0.1) < 0.01 } && old.allSatisfy { abs($0.mid.z - 0.8) < 0.01 })
        #expect(list(show, at: 2.4).back.map(\.mid) == list(show, at: 2.4).back.map(\.mid))
    }

    @Test("smoke behind a character is drawn again around its feet, and only there")
    func laps() throws {
        let here = #"[ { "id": "a", "emoji": "😀", "at": [0.5, 0.5], "start": 0, "duration": 3, "enter": { "style": "none" } } ]"#
        let near = try script(here, smokeAt: "[0.5, 0.55]"), frame = list(near, at: 1)
        let copies = frame.front.filter { $0.kind == 5 }
        #expect(!copies.isEmpty && copies.count <= 24 && copies.allSatisfy { $0.extra.w > 0 && $0.extra.y > 0 })
        let foot = try #require(near.characters.first?.pose(at: 1)).reach(to: .feet, on: Self.size)
        #expect(copies.allSatisfy { abs(Double($0.pad.y) - (422 + foot.y) * 2) < 1 })
        #expect(frame.back.allSatisfy { $0.extra.w == 0 }, "the smoke itself is whole")
        #expect(list(try script(here, smokeAt: "[0.5, 0.05]"), at: 1).front.isEmpty, "far from the feet there is nothing to add")
        #expect(list(try script(), at: 1).front.isEmpty)
    }

    @Test("old smoke breaks up: its rim is less even than a young puff's")
    @MainActor func erodes() throws {
        guard let compositor = EffectMetalCompositor.shared else { return }
        let show = try script()
        /// How unlike each other the distances are at which the cover falls to half its middle, all around the puff.
        func raggedness(_ time: Double) throws -> Double {
            let px = try #require(compositor.renderPixels(show, at: time, width: 390, height: 844, scale: 1, lightMode: false, optionalPasses: true))
            func cover(_ x: Double, _ y: Double) -> Double { Double(px[(Int(y) * 390 + Int(x)) * 4 + 3]) }
            let half = (cover(195, 422) + cover(185, 415) + cover(205, 429)) / 6
            var reach: [Double] = []
            for i in 0..<48 {
                let a = Double(i) / 48 * 2 * .pi
                var r = 4.0
                while r < 180, cover(195 + cos(a) * r, 422 + sin(a) * r) > half { r += 1 }
                reach.append(r)
            }
            let mean = reach.reduce(0, +) / 48
            var spread = 0.0
            for r in reach { spread += (r - mean) * (r - mean) }
            return (spread / 48).squareRoot() / mean
        }
        let young = try raggedness(0.4), old = try raggedness(2.2)
        #expect(old > young * 1.3, "\(young) to \(old)")
    }

    @Test("without optional passes, smoke drops finer noise and lapping copies")
    @MainActor func adaptiveDetail() throws {
        let here = #"[ { "id": "a", "emoji": "😀", "at": [0.5, 0.5], "start": 0, "duration": 3, "enter": { "style": "none" } } ]"#
        let near = try script(here, smokeAt: "[0.5, 0.55]")
        let full = FrameList(near, at: 1, size: Self.size, viewport: SIMD2(780, 1688), scale: 2, optionalPasses: true)
        let fast = FrameList(near, at: 1, size: Self.size, viewport: SIMD2(780, 1688), scale: 2, optionalPasses: false)
        #expect(full.back.filter { $0.kind == 5 }.allSatisfy { $0.extra.z == 0 })
        #expect(!full.front.filter { $0.kind == 5 }.isEmpty)
        #expect(fast.back.filter { $0.kind == 5 }.allSatisfy { $0.extra.z == 1 })
        #expect(fast.front.filter { $0.kind == 5 }.isEmpty)

        if let compositor = EffectMetalCompositor.shared {
            let show = try script()
            let fullPx = try #require(compositor.renderPixels(show, at: 1.0, width: 390, height: 844, scale: 1, lightMode: false, optionalPasses: true))
            let fastPx = try #require(compositor.renderPixels(show, at: 1.0, width: 390, height: 844, scale: 1, lightMode: false, optionalPasses: false))
            #expect(fullPx != fastPx)
        }
    }
}
