import CoreGraphics
import Foundation
import HaloFXCore
import HaloFXVisual
import Testing

#if canImport(Metal)
/// The drawing half of `SceneCapabilityTests` (ADR-0037): masks, depth, liquid, reassembly and cast shadows as the player's
/// backend shows them, alone and together.
@Suite("Scene capabilities: pixels", .serialized, .enabled(if: EffectMetalCompositor.shared != nil, "needs a GPU"))
struct SceneCapabilityPixelTests {
    typealias Base = RuntimeIntegrityPixelTests
    typealias Frame = Base.Frame

    static let dark = ##""stage": {"backdrop": {"opacity": 1, "color": "#081018"}}"##

    static func difference(_ a: Frame, _ b: Frame, where here: (Double, Double) -> Bool) -> Int {
        var most = 0
        for y in 0..<Base.height { for x in 0..<Base.width where here(Double(x), Double(y)) {
            for k in 0..<3 { let i = (y * Base.width + x) * 4 + k; most = max(most, abs(Int(a.rgba[i]) - Int(b.rgba[i]))) }
        } }
        return most
    }

    /// A full field of things of every family that has its own shader: shapes, glows, blades and emoji.
    static func field(_ mask: String, _ layerMask: String) -> String {
        ##"""
        \##(dark), "characters": [{"id": "a", "emoji": "🗿", "at": [0.5, 0.5], "scale": 3.5, "start": 0, "duration": 2, "enter": {"style": "none"} \##(layerMask)}],
        "visual": {\##(mask)"shapes": [{"shape": "bloom", "at": [0.5, 0.25], "radius": 120, "colors": ["#ff80a0"], "open": 1, "stagger": 0, "life": 2 \##(layerMask)}],
          "chains": [{"look": "rope", "at": [0.1, 0.35], "to": [0.9, 0.6], "length": 420, "width": 30 \##(layerMask)}],
          "layers": [{"shape": "star", "layer": "front", "count": 60, "fixedCount": true, "colors": ["#ffffff"], "emitter": {"type": "area", "x": [0, 1], "y": [0.1, 0.9]}, "timing": {"delay": 0, "life": 2}, "size": 24, "velocity": {"y": 0} \##(layerMask)},
                     {"shape": "glow", "layer": "light", "count": 20, "fixedCount": true, "colors": ["#4060ff"], "emitter": {"type": "area", "x": [0, 1], "y": [0.1, 0.9]}, "timing": {"delay": 0, "life": 2}, "size": 60, "velocity": {"y": 0} \##(layerMask)}]}
        """##
    }

    @Test("a mask leaves what is inside untouched and shows nothing outside, for every kind of drawing", arguments: [
        #""kind": "circle", "at": [0.5, 0.45], "radius": 110"#, #""kind": "edge", "at": [0.5, 0.5], "radius": 10, "angle": 0.7"#,
        #""kind": "ring", "at": [0.5, 0.5], "radius": 120, "width": 60"#, #""kind": "path", "at": [0.5, 0.45], "radius": 150, "angle": 0.3, "points": [[0, -1], [1, 1], [0, 0.3], [-1, 1]]"#,
        #""kind": "circle", "at": [0.5, 0.5], "radius": 90, "keep": "outside""#,
    ])
    func masks(mask: String) throws {
        let full = try Base.frame(Self.field("", ""), at: 1), nothing = try Base.frame(Self.dark + #", "characters": [{"id": "x", "emoji": "🗿", "at": [0.5, 3], "start": 0, "duration": 2}]"#, at: 1)
        let body = Self.field(#""masks": [{"id": "m", "soft": 1, \#(mask)}], "#, #", "mask": "m""#), cut = try Base.frame(body, at: 1)
        let shape = try #require(try SceneMaskSource.script(body).masks.first?.cut(at: 1))
        let sign: Double = shape.outside ? -1 : 1
        #expect(Self.difference(cut, full) { sign * shape.distance(CGPoint(x: $0 + 0.5, y: $1 + 0.5)) < -2 } <= 1, "changed where it should show everything")
        #expect(Self.difference(cut, nothing) { sign * shape.distance(CGPoint(x: $0 + 0.5, y: $1 + 0.5)) > 2 } <= 1, "leaks where it should show nothing")
        #expect(Self.difference(full, nothing) { sign * shape.distance(CGPoint(x: $0 + 0.5, y: $1 + 0.5)) > 2 } > 100, "there was something to hide")
    }

    @Test("a chain is one body: no seam, gap or double edge between its pieces, and both renderers draw the same outline", arguments: ["string", "rope", "ribbon", "links", "tail"])
    @MainActor func chains(look: String) throws {
        let body = ##"""
        \##(Self.dark), "characters": [{"id": "ghost", "emoji": "👻", "at": [0.2, -0.5], "opacity": 0.5, "start": 0, "duration": 2, "enter": {"style": "none"}}],
        "visual": {"chains": [{"look": "\##(look)", "at": {"character": "ghost", "offset": [0, 0.7]}, "to": [0.8, 0.3], "length": 420, "links": 14, "width": 24, "taper": 1, "colors": ["#ffffff"]}]}
        """##
        let script = try SceneMaskSource.script(body), p = try #require(script.back.first { $0.kind == .chain }), chain = try #require(p.chain)
        let gpu = try Base.frame(body, at: 1), line = chain.curve(at: 1, parts: 24)
        if look == "string" {
            // Half there all along: a piece drawn over its neighbour would be brighter, a gap darker.
            let light = line.dropFirst(24).dropLast(24).map { gpu.light($0.x, $0.y) }
            #expect((light.max() ?? 0) - (light.min() ?? 0) < 12 && (light.min() ?? 0) > 60, "\(light.min() ?? 0)...\(light.max() ?? 0)")
        }
        let image = try #require(EffectFrameImage.render(script, at: 1, size: CGSize(width: Base.width, height: Base.height), scale: 1, lightMode: false, backend: .canvas))
        var rgba = [UInt8](repeating: 0, count: Base.width * Base.height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: &rgba, width: Base.width, height: Base.height, bitsPerComponent: 8, bytesPerRow: Base.width * 4,
                                             space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: Base.width, height: Base.height))
        let canvas = Frame(rgba: rgba)
        var both = 0, either = 0
        for y in 0..<Base.height { for x in 0..<Base.width {
            let a = gpu.light(Double(x), Double(y)) > 45, b = canvas.light(Double(x), Double(y)) > 45
            both += a && b ? 1 : 0
            either += a || b ? 1 : 0
        } }
        // Canvas fills a link of metal; the shader leaves its hole open.
        #expect(either > 4000 && Double(both) / Double(either) > (look == "links" ? 0.4 : 0.9), "\(both) of \(either)")
    }

    @Test("depth moves a picture and changes nothing else in it: a near bubble is whole, not cut where it used to be")
    func depth() throws {
        func bubble(_ camera: String, _ depth: Double) throws -> Frame {
            try Base.frame(##""stage": {"camera": {"zoom": 1.5 \##(camera)}, "backdrop": {"opacity": 1, "color": "#101820"}}, "visual": {"layers": [{"shape": "bubble", "layer": "front", "count": 1, "fixedCount": true, "colors": ["#ffffff"], "emitter": {"type": "point", "at": [0.55, 0.53]}, "timing": {"delay": 0, "life": 2}, "size": 26, "modifiers": {"depth": \##(depth)}}]}"##, at: 1)
        }
        /// Bright pixels left, right, above and below their middle.
        func balance(_ f: Frame) -> (count: Int, skew: Double) {
            var points: [(Double, Double)] = []
            for y in 0..<Base.height { for x in 0..<Base.width where f.light(Double(x), Double(y)) > 50 { points.append((Double(x), Double(y))) } }
            let xs = points.map(\.0), ys = points.map(\.1)
            guard let l = xs.min(), let r = xs.max(), let t = ys.min(), let b = ys.max() else { return (0, 1) }
            return (points.count, abs((r - l) / max(b - t, 1) - 1))
        }
        let flat = balance(try bubble("", 1)), near = balance(try bubble(#", "depth": 1"#, 1))
        #expect(flat.count > 100 && near.count > flat.count, "a near one grows more than the plane: \(near.count), \(flat.count)")
        #expect(near.skew < 0.06 && flat.skew < 0.06, "still round")
        // Whatever stands on the stage's own plane is drawn exactly as without depth.
        let here = ##"{"id": "a", "emoji": "🗿", "at": [0.6, 0.5], "scale": 2, "start": 0, "duration": 2}"##
        let plain = try Base.frame(#""stage": {"camera": {"zoom": 1.5, "panX": 0.05}}, "characters": [\#(here)]"#, at: 1)
        let deep = try Base.frame(#""stage": {"camera": {"zoom": 1.5, "panX": 0.05, "depth": 1}}, "characters": [\#(here)]"#, at: 1)
        #expect(Self.difference(plain, deep) { _, _ in true } <= 2)
    }

    @Test("liquid fills below its level and nowhere else, bends what is in it, and joins drops that are near")
    func liquid() throws {
        func pool(_ refraction: Double, _ blobs: String = "") throws -> Frame {
            try Base.frame(##"\##(Self.dark), "characters": [{"id": "a", "emoji": "🏁", "at": [0.5, 0.75], "scale": 3, "start": 0, "duration": 2, "enter": {"style": "none"}}], "visual": {"liquids": [{"colors": ["#2080ff"], "opacity": 0.5, "refraction": \##(refraction), "surface": {"level": 0.6, "amplitude": 0} \##(blobs)}]}"##, at: 1)
        }
        let dry = try Base.frame(Self.dark + #", "characters": [{"id": "a", "emoji": "🏁", "at": [0.5, 0.75], "scale": 3, "start": 0, "duration": 2, "enter": {"style": "none"}}]"#, at: 1)
        let wet = try pool(0)
        #expect(Self.difference(dry, wet) { _, y in y < 503 } <= 1)
        for x in [20, 200, 370] { #expect(wet.rgb(x, 560).z > dry.rgb(x, 560).z + 25) }
        #expect(Self.difference(wet, try pool(1)) { _, y in y > 520 } > 30)
        // Two drops 16 points apart meet in the middle when thick, and stay two when thin.
        func middle(_ thickness: Double) throws -> Double {
            var script = try SceneMaskSource.script(##"\##(Self.dark), "visual": {"liquids": [{"colors": ["#2080ff"], "thickness": \##(thickness), "blobs": {"count": 2, "at": [0.5, 0.3], "size": 30, "speed": 0, "gravity": 0, "spread": 0, "life": 2}}]}"##)
            for i in 0..<2 { script.liquids[0].blobs[i].origin = CGPoint(x: 195 + (i == 0 ? -34.0 : 34), y: 300); script.liquids[0].blobs[i].delay = 0 }
            let px = try #require(EffectMetalCompositor.shared?.renderPixels(script, at: 1, width: Base.width, height: Base.height, scale: 1))
            return Frame(rgba: px).rgb(195, 300).z
        }
        #expect(try middle(1) > 90)
        #expect(try middle(0) < 45)
    }

    @Test("the last frame of a reassembly is the character itself, whole")
    func reassembly() throws {
        func show(_ actions: String) throws -> Frame {
            try Base.frame(Self.dark + #", "characters": [{"id": "a", "emoji": "🗿", "at": [0.5, 0.5], "scale": 2.5, "start": 0, "duration": 3, "enter": {"style": "none"}}] \#(actions)"#, at: 2)
        }
        let made = try show(#", "actions": [{"kind": "interaction.fx.assemble", "actor": "a", "start": 0.3, "duration": 1}]"#)
        #expect(made.rgba == (try show("")).rgba)
    }

    @Test("a light throws each shadow away from itself, and only when it `casts`")
    func shadows() throws {
        func lit(_ x: Double, _ casts: String) throws -> Frame {
            try Base.frame(##""stage": {"backdrop": {"opacity": 1, "color": "#b0a898"}}, "characters": [{"id": "a", "emoji": "🗿", "at": [0.5, 0.5], "scale": 1.6, "start": 0, "duration": 2, "enter": {"style": "none"}}], "visual": {"lights": [{"at": [\##(x), 0.4], "color": "#ffffff", "intensity": 1, "radius": 500, "start": 0, "end": 2 \##(casts)}]}"##, at: 1)
        }
        func dark(_ x: Double) throws -> (left: Double, right: Double) {
            let with = try lit(x, #", "casts": true"#), without = try lit(x, "")
            var sides = (0.0, 0.0)
            for py in 482..<600 { for px in 0..<Base.width {
                // A shadow is dark over nothing: it is in the alpha, which the reader's own backdrop shows through.
                let i = (py * Base.width + px) * 4 + 3, d = Double(max(0, Int(with.rgba[i]) - Int(without.rgba[i])))
                if px < 195 { sides.0 += d } else { sides.1 += d }
            } }
            return sides
        }
        let fromLeft = try dark(0.2), fromRight = try dark(0.8)
        #expect(fromLeft.right > 10_000 && fromLeft.right > fromLeft.left * 2)
        #expect(fromRight.left > 10_000 && fromRight.left > fromRight.right * 2)
    }

    @Test("every combined scene is the same in any order of frames, on both renderers", arguments: ["splash", "rain", "rebirth", "portal", "flyin", "campfire", "lagoon"])
    func anyOrder(scene: String) throws {
        let script = try SceneMaskSource.concept(scene), gpu = try #require(EffectMetalCompositor.shared)
        func frame(_ t: Double) throws -> [UInt8] { try #require(gpu.renderPixels(script, at: t, width: 195, height: 422, scale: 0.5)) }
        let times = [0.4, 0.8, 1.3, 1.9, 2.4], forward = try times.map(frame)
        for (t, f) in zip(times, forward).reversed() { #expect(try frame(t) == f, "\(t) s") }
        #expect(Set(forward.map { $0.hashValue }).count == times.count)
    }

    @Test("without the optional passes (a hot phone, the mobile tier) liquid is still there, only it does not bend what is in it")
    func withoutPasses() throws {
        let script = try SceneMaskSource.concept("splash"), gpu = try #require(EffectMetalCompositor.shared)
        var dry = script
        dry.liquids = []
        func frame(_ s: EffectScript) throws -> Frame {
            Frame(rgba: try #require(gpu.renderPixels(s, at: 1.2, width: Base.width, height: Base.height, scale: 1, optionalPasses: false)))
        }
        let wet = try frame(script), without = try frame(dry)
        for x in [30, 200, 360] { #expect(wet.rgb(x, 640).z > without.rgb(x, 640).z + 25) }
        #expect(Self.difference(wet, without) { _, y in y > 640 } > 30)
    }

    @Test("a liquid inside a mask, over a moving camera, stays inside it")
    func together() throws {
        let script = try SceneMaskSource.concept("lagoon"), gpu = try #require(EffectMetalCompositor.shared)
        var dry = script
        dry.liquids = []
        for t in [0.6, 1.4, 2.2] {
            let size = (Base.width, Base.height)
            let wet = Frame(rgba: try #require(gpu.renderPixels(script, at: t, width: size.0, height: size.1, scale: 1)))
            let without = Frame(rgba: try #require(gpu.renderPixels(dry, at: t, width: size.0, height: size.1, scale: 1)))
            let hole = try #require(script.masks[0].cut(at: t)), zoom = script.camera?.zoom.value(at: t) ?? 1
            /// Where a pixel was before the camera moved the whole picture.
            func stage(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: 195 + (x + 0.5 - 195) / zoom, y: 422 + (y + 0.5 - 422) / zoom) }
            #expect(Self.difference(wet, without) { hole.distance(stage($0, $1)) > 8 } <= 2)
            #expect(Self.difference(wet, without) { hole.distance(stage($0, $1)) < -8 } > 60)
        }
    }
}

enum SceneMaskSource {
    static func script(_ body: String) throws -> EffectScript {
        try compose(Data(#"{"format": "halo-emoji.recipe", "schema": 5, "id": "probe.pixels", "meta": {"name": "Probe", "origin": "ai"}, \#(body)}"#.utf8))
    }

    static func concept(_ name: String) throws -> EffectScript {
        try compose(Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../spec/conformance/expressive/concepts/\(name).json").standardized))
    }

    private static func compose(_ data: Data) throws -> EffectScript {
        var stage = EffectStage(seed: 7, size: CGSize(width: 390, height: 844))
        try EffectRecipeReader.readAny(data).get().compose(&stage)
        return stage.script
    }
}
#endif
