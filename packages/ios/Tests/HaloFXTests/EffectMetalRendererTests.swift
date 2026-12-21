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

/// GPU plan step 4: the Metal soft-fill rasteriser draws the same frame as the Canvas renderer. Runs wherever Metal exists
/// (the simulator included); device timing is a separate, physical-device gate.
@Suite("Effect Metal renderer")
@MainActor
struct EffectMetalRendererTests {
    static let size = CGSize(width: 390, height: 844)

    /// The Canvas renderer's drawing of the same plan, as premultiplied sRGB RGBA8.
    static func canvasPixels(_ plan: EffectFramePlan, width: Int, height: Int) throws -> [UInt8] {
        let view = Canvas { context, _ in
            EffectSoftShape.draw(plan.below, in: context)
            var scene = context
            scene.translateBy(x: plan.offset.dx, y: plan.offset.dy)
            EffectSoftShape.draw(plan.back, in: scene)
            var light = scene
            light.blendMode = .plusLighter
            EffectSoftShape.draw(plan.light, in: light)
        }
        .frame(width: CGFloat(width), height: CGFloat(height))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { raw in
            let context = try #require(CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                                 bytesPerRow: width * 4, space: space,
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return bytes
    }

    /// Mean absolute error per channel (0…255) and the share of pixels that differ by more than 24 in any channel.
    static func compare(_ a: [UInt8], _ b: [UInt8]) -> (mean: Double, far: Double) {
        var total = 0, far = 0
        for pixel in stride(from: 0, to: a.count, by: 4) {
            var worst = 0
            for channel in 0..<4 {
                let d = abs(Int(a[pixel + channel]) - Int(b[pixel + channel]))
                total += d
                worst = max(worst, d)
            }
            if worst > 24 { far += 1 }
        }
        return (Double(total) / Double(a.count), Double(far) / Double(a.count / 4))
    }

    @Test("the runtime-compiled shaders build on this device without the offline Metal Toolchain")
    func compiles() throws {
        #expect(EffectGPU.shared == nil || EffectMetalRenderer.shared != nil)
    }

    @Test("Metal and Canvas draw the same soft fills: sparks, trails, comets, flashes, glows and smoke puffs",
          arguments: [("fireworks", 0.6), ("fireworks", 1.4), ("comet", 1.0), ("star_shower", 0.8), ("campfire", 1.2),
                     ("rocket_launch", 2.4), ("firecracker_burst", 2.4)])
    func parity(effect: String, time: Double) throws {
        let gpu = try #require(EffectMetalRenderer.shared)
        let script = EffectScript(effect: effect, seed: 42, size: Self.size)
        let plan = EffectFramePlan.build(script, at: time, size: Self.size)
        try #require(!(plan.back + plan.light).isEmpty, "\(effect) has soft fills at \(time)s")
        let width = Int(Self.size.width), height = Int(Self.size.height)
        let metal = try #require(gpu.renderPixels(plan, width: width, height: height, scale: 1))
        let canvas = try Self.canvasPixels(plan, width: width, height: height)
        let (mean, far) = Self.compare(metal, canvas)
        #expect(mean < 1.0, "\(effect) @\(time)s mean error \(mean)")
        #expect(far < 0.004, "\(effect) @\(time)s far pixels \(far)")
    }

    @Test("Metal and Canvas draw the same smoke (plain and billow, both themes) and lens bokeh",
          arguments: [("cozy_steam", 1.0, false), ("dino_stomp", 1.0, false), ("dino_stomp", 1.0, true),
                      ("holiday_lights", 1.5, false), ("jar_of_hearts", 1.5, true)])
    func smokeAndBokehParity(effect: String, time: Double, lightMode: Bool) throws {
        let gpu = try #require(EffectMetalRenderer.shared)
        let script = EffectScript(effect: effect, seed: 42, size: Self.size)
        let plan = EffectFramePlan.build(script, at: time, size: Self.size, lightMode: lightMode)
        let smokeOrBokeh = (plan.back + plan.light).filter {
            if case .puff = $0.fill { return true }
            return $0.fill.profile != nil
        }
        try #require(!smokeOrBokeh.isEmpty, "\(effect) has smoke or bokeh at \(time)s")
        let width = Int(Self.size.width), height = Int(Self.size.height)
        let metal = try #require(gpu.renderPixels(plan, width: width, height: height, scale: 1))
        let canvas = try Self.canvasPixels(plan, width: width, height: height)
        let (mean, far) = Self.compare(metal, canvas)
        #expect(mean < 1.0, "\(effect) @\(time)s mean error \(mean)")
        #expect(far < 0.004, "\(effect) @\(time)s far pixels \(far)")
    }

    @Test("Metal and Canvas draw the same trim-path strokes (glow, line, core and tip), overlaps filled once",
          arguments: [("heartbeat", 0.4), ("heartbeat", 1.2), ("love_letter", 1.0), ("forever_infinity", 1.5), ("fairy_dust", 1.0)])
    func strokeParity(effect: String, time: Double) throws {
        let gpu = try #require(EffectMetalRenderer.shared)
        let script = EffectScript(effect: effect, seed: 42, size: Self.size)
        let plan = EffectFramePlan.build(script, at: time, size: Self.size)
        try #require((plan.back + plan.light).contains { !$0.points.isEmpty }, "\(effect) has strokes at \(time)s")
        let width = Int(Self.size.width), height = Int(Self.size.height)
        let metal = try #require(gpu.renderPixels(plan, width: width, height: height, scale: 1))
        let canvas = try Self.canvasPixels(plan, width: width, height: height)
        let (mean, far) = Self.compare(metal, canvas)
        #expect(mean < 1.0, "\(effect) @\(time)s mean error \(mean)")
        #expect(far < 0.004, "\(effect) @\(time)s far pixels \(far)")
    }

    @Test("Metal and Canvas draw the same twinkle stars (halo, four-point star polygon, core), spinning and swelling",
          arguments: ["star_shower", "dandelion_wishes", "full_moon", "wedding_bells"])
    func starParity(effect: String) throws {
        let gpu = try #require(EffectMetalRenderer.shared)
        let script = EffectScript(effect: effect, seed: 42, size: Self.size)
        // The frame with the most stars on screen.
        let time = try #require(stride(from: 0.0, through: script.duration, by: 0.1).max { a, b in
            EffectFramePlan.build(script, at: a, size: Self.size).light.filter(\.closed).count
                < EffectFramePlan.build(script, at: b, size: Self.size).light.filter(\.closed).count
        })
        let plan = EffectFramePlan.build(script, at: time, size: Self.size)
        try #require(plan.light.contains { $0.closed }, "\(effect) has stars at \(time)s")
        let width = Int(Self.size.width), height = Int(Self.size.height)
        let metal = try #require(gpu.renderPixels(plan, width: width, height: height, scale: 1))
        let canvas = try Self.canvasPixels(plan, width: width, height: height)
        let (mean, far) = Self.compare(metal, canvas)
        #expect(mean < 1.0, "\(effect) @\(time)s mean error \(mean)")
        #expect(far < 0.004, "\(effect) @\(time)s far pixels \(far)")
    }

    @Test("smoke-, bokeh-, stroke-, star- and spark-led effects stack to the single-Canvas frame in both themes",
          arguments: ["cozy_steam", "dino_stomp", "holiday_lights", "rainy_window", "fireworks", "rose_petals", "heartbeat",
                      "love_letter", "sparkles", "star_shower", "dandelion_wishes", "wedding_bells"], [false, true])
    func layeredSoft(effect: String, lightMode: Bool) throws {
        let gpu = try #require(EffectMetalRenderer.shared)
        let script = EffectScript(effect: effect, seed: 42, size: Self.size)
        try #require(EffectFramePlan.coversSoftLayers(of: script), "\(effect) is covered")
        let width = Int(Self.size.width), height = Int(Self.size.height)
        for t in [script.duration * 0.3, script.duration * 0.6] {
            let plan = EffectFramePlan.build(script, at: t, size: Self.size, lightMode: lightMode)
            let metal = try #require(gpu.renderPixels(plan, width: width, height: height, scale: 1))
            let above = try Self.canvasPart(script, at: t, part: .above, width: width, height: height, lightMode: lightMode)
            let stacked = Self.over(above, metal)
            let single = try Self.canvasPart(script, at: t, part: .all, width: width, height: height, lightMode: lightMode)
            let (mean, far) = Self.compare(stacked, single)
            #expect(mean < 1.0 && far < 0.004, "\(effect) \(lightMode ? "Light" : "Dark") @\(t)s stacked mean \(mean), far \(far)")
        }
    }

    @Test("a frame plan is a pure function of script and time, and counts what it leaves to Canvas")
    func plan() {
        let script = EffectScript(effect: "fireworks", seed: 42, size: Self.size)
        let a = EffectFramePlan.build(script, at: 1, size: Self.size), b = EffectFramePlan.build(script, at: 1, size: Self.size)
        #expect(a.light == b.light && a.back == b.back && a.covered == b.covered)
        #expect(a.covered > 0)
        #expect(EffectFramePlan.build(script, at: -1, size: Self.size).covered == 0)
    }

    @Test("rendering returns every borrowed resource to the shared pools")
    func noLeaks() throws {
        let gpu = try #require(EffectGPU().flatMap { EffectMetalRenderer(gpu: $0) })
        let plan = EffectFramePlan.build(EffectScript(effect: "fireworks", seed: 1, size: Self.size), at: 1, size: Self.size)
        for _ in 0..<20 { _ = gpu.renderPixels(plan, width: 195, height: 422, scale: 0.5) }
        #expect(gpu.gpu.buffers.outstanding == 0 && gpu.gpu.textures.outstanding == 0)
    }

    /// How much of each catalogue effect's busiest frame the soft-fill path covers (2026-12-09: 33% mean over 175 effects,
    /// 60 at least half, 38 none). Spark-led effects are the ones this step is for, so they must be nearly all GPU.
    @Test("spark-led effects are almost entirely covered by the soft-fill path")
    func coverage() {
        for id in ["fireworks", "star_shower"] {
            let script = EffectScript(effect: id, seed: 7, size: Self.size)
            let busiest = stride(from: 0.0, through: script.duration, by: 0.1).map { EffectFramePlan.build(script, at: $0, size: Self.size) }
                .max { $0.covered + $0.uncovered < $1.covered + $1.uncovered }
            let share = busiest.map { Double($0.covered) / Double(max(1, $0.covered + $0.uncovered)) } ?? 0
            #expect(share >= 0.9, "\(id) soft-fill share \(share)")
        }
    }

    // MARK: On screen (plan step 3)

    /// A Canvas part as premultiplied sRGB RGBA8.
    static func canvasPart(_ script: EffectScript, at time: Double, part: EffectRenderer.Part, width: Int, height: Int,
                           lightMode: Bool = false) throws -> [UInt8] {
        let view = Canvas { context, size in
            EffectRenderer.draw(script, at: time, in: &context, size: size, lightMode: lightMode, part: part)
        }
        .frame(width: CGFloat(width), height: CGFloat(height))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { raw in
            let context = try #require(CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                                 bytesPerRow: width * 4, space: space,
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return bytes
    }

    /// Premultiplied source-over, as Core Animation composites the stacked layers.
    static func over(_ top: [UInt8], _ bottom: [UInt8]) -> [UInt8] {
        var out = bottom
        for pixel in stride(from: 0, to: top.count, by: 4) {
            let keep = 1 - Double(top[pixel + 3]) / 255
            for channel in 0..<4 {
                out[pixel + channel] = UInt8(min(255, (Double(top[pixel + channel]) + Double(bottom[pixel + channel]) * keep).rounded()))
            }
        }
        return out
    }

    @Test("the Metal layer under Canvas above stacks to the single-Canvas frame, colour and alpha")
    func layered() throws {
        let gpu = try #require(EffectMetalRenderer.shared)
        let candidates = EffectLibrary.complete.ids.map { EffectScript(effect: $0, seed: 42, size: Self.size) }
            .filter { EffectFramePlan.coversSoftLayers(of: $0) && !$0.light.isEmpty }
        try #require(!candidates.isEmpty, "some catalogue effects are fully covered")
        let width = Int(Self.size.width), height = Int(Self.size.height)
        for script in candidates.prefix(3) {
            let t = script.duration * 0.35
            let metal = try #require(gpu.renderPixels(EffectFramePlan.build(script, at: t, size: Self.size), width: width, height: height, scale: 1))
            let above = try Self.canvasPart(script, at: t, part: .above, width: width, height: height)
            let stacked = Self.over(above, metal)
            let single = try Self.canvasPart(script, at: t, part: .all, width: width, height: height)
            let (mean, far) = Self.compare(stacked, single)
            #expect(mean < 1.0 && far < 0.004, "stacked frame mean \(mean), far \(far)")
        }
    }

    @Test("the split draws every part exactly once")
    func parts() throws {
        let script = EffectScript(effect: "fireworks", seed: 42, size: Self.size)
        let width = 120, height = 260
        let small = EffectScript(effect: "fireworks", seed: 42, size: CGSize(width: width, height: height))
        let all = try Self.canvasPart(small, at: 1, part: .all, width: width, height: height)
        let below = try Self.canvasPart(small, at: 1, part: .below, width: width, height: height)
        let above = try Self.canvasPart(small, at: 1, part: .above, width: width, height: height)
        #expect(all != below && all != above, "neither part alone is the whole frame")
        #expect(!EffectFramePlan.build(script, at: 1, size: Self.size).light.isEmpty)
    }

    @Test("the frame gate skips a frame instead of queueing a fourth")
    func gate() {
        var gate = EffectFrameGate()
        #expect(gate.begin() && gate.begin() && gate.begin())
        #expect(!gate.begin() && gate.skipped == 1 && gate.inFlight == EffectFrameGate.limit)
        gate.end()
        #expect(gate.begin() && gate.inFlight == 3)
        for _ in 0..<5 { gate.end() }
        #expect(gate.inFlight == 0)
    }
}
