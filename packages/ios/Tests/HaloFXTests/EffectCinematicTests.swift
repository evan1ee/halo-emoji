import CoreGraphics
import Foundation
import Metal
import SwiftUI
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// The cinematic engines (Multi-Engine Architecture §2.6): Choreography, quality tiers, Light & Surface pass fitting,
/// Shape & Growth, Environment, and a test-only reference book (portal, explosion, black hole, disintegration).
@Suite("Effect cinematic engines")
struct EffectCinematicTests {
    static let phone = CGSize(width: 390, height: 844)

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    // MARK: Choreography

    static let line: EffectTimeline = {
        var line = EffectTimeline()
        line.acts = [.init(id: "open", start: 0, end: 1), .init(id: "hold", start: 1, end: 3)]
        line.beats = ["flare": 2]
        return line
    }()

    @Test("time references resolve against acts and beats; unknown labels are reported")
    func timeRefs() throws {
        #expect(Self.line.resolve(.seconds(0.4)) == 0.4)
        #expect(Self.line.resolve(.beat("flare", offset: 0.25)) == 2.25)
        #expect(Self.line.resolve(.beat("hold", offset: 0)) == 1, "a beat label may name an act's start")
        #expect(Self.line.resolve(.act("hold", u: 0.5)) == 2)
        #expect(Self.line.unknownLabels(in: .beat("nope", offset: 0)) == ["nope"])
        #expect(Self.line.unknownLabels(in: .act("flare", u: 0)) == ["flare"], "a beat is not an act")
        #expect(try Self.decode(EffectTimeRef.self, "1.5") == .seconds(1.5))
        #expect(try Self.decode(EffectTimeRef.self, #"{"at": "flare", "offset": -0.1}"#) == .beat("flare", offset: -0.1))
        #expect(try Self.decode(EffectTimeRef.self, #"{"act": "open", "u": 1}"#) == .act("open", u: 1))
    }

    @Test("a time remap is piecewise linear, holds its ends, and sets the show's length")
    func remap() {
        var line = EffectTimeline()
        #expect(line.scriptTime(at: 1.7) == 1.7, "no remap is the identity")
        // Half speed for the first two seconds of show time, then normal.
        line.remap = [(show: 0, script: 0), (show: 2, script: 1), (show: 3, script: 2)]
        #expect(abs(line.scriptTime(at: 1) - 0.5) < 1e-9)
        #expect(abs(line.scriptTime(at: 2.5) - 1.5) < 1e-9)
        #expect(line.scriptTime(at: 9) == 2)
        #expect(line.remappedDuration == 3)
    }

    @Test("curves hit their keys, hold outside them, and ease between")
    func curves() {
        let curve = EffectCurve(keys: [.init(t: 1, value: 0), .init(t: 2, value: 10, ease: .easeInOut), .init(t: 3, value: 10, ease: .hold)])
        #expect(curve.value(at: 0) == 0)
        #expect(curve.value(at: 1) == 0)
        #expect(abs(curve.value(at: 1.5) - 5) < 1e-9, "easeInOut is symmetric")
        #expect(curve.value(at: 1.25) < 2.5, "easeInOut starts slow")
        #expect(curve.value(at: 5) == 10)
        #expect(curve.end == 3)
        #expect(curve.scaled(2).value(at: 2) == 20)
        for ease in [EffectCurve.Ease.linear, .easeIn, .easeOut, .easeInOut, .outBack] {
            #expect(abs(ease.apply(0)) < 1e-9 && abs(ease.apply(1) - 1) < 1e-9, "\(ease) runs 0 → 1")
        }
    }

    @Test("parameters decode as numbers, curves on the timeline, or refs to a named curve")
    func params() throws {
        let number = try Self.decode(EffectParam.self, "3")
        #expect(number.resolve(Self.line, named: [:], unit: 2).value(at: 7) == 6)
        let curve = try Self.decode(EffectParam.self, #"{"curve": [[{"act": "open"}, 0], [{"at": "flare"}, 100, "easeOut"]]}"#)
        let resolved = curve.resolve(Self.line, named: [:])
        #expect(resolved.value(at: 0) == 0 && resolved.value(at: 2) == 100)
        let ref = try Self.decode(EffectParam.self, #"{"ref": "portal", "scale": 0.5}"#)
        #expect(ref.resolve(Self.line, named: ["portal": resolved]).value(at: 2) == 50)
        #expect(ref.problems(Self.line, named: []) == ["portal"])
        #expect(curve.problems(Self.line, named: []).isEmpty)
    }

    // MARK: Quality

    @Test("the tier follows the GPU family, Low Power and heat; critical heat plays nothing")
    func tiers() {
        func tier(_ family: Int, _ thermal: Int = 0, _ lowPower: Bool = false) -> EffectTier? {
            EffectQuality.tier(for: EffectDeviceFacts(gpuFamily: family, thermal: thermal, lowPower: lowPower))
        }
        #expect(tier(6) == .mobile)
        #expect(tier(7) == .high)
        #expect(tier(9) == .experimental)
        #expect(tier(9, 1) == .high, "fair heat drops one tier")
        #expect(tier(9, 2) == .mobile)
        #expect(tier(9, 0, true) == .mobile)
        #expect(tier(9, 3) == nil)
        #expect(EffectTier.mobile.budget.peakParticles < EffectTier.high.budget.peakParticles)
        #expect(EffectTier.high.budget.peakParticles == EffectBudget.standard.peakParticles)
        #expect(!EffectTier.mobile.allowsHostHook && EffectTier.high.allowsHostHook)
    }

    @Test("derived seeds are stable and independent")
    func noise() {
        #expect(EffectNoise.derive(7, 1) == EffectNoise.derive(7, 1))
        #expect(EffectNoise.derive(7, 1) != EffectNoise.derive(7, 2))
        #expect(EffectNoise.derive(7, 1) != EffectNoise.derive(8, 1))
        for k in 0..<50 {
            let v = EffectNoise.fbm(Double(k) * 0.37, Double(k) * 0.11, 0.5, 3)
            #expect(v >= -1.01 && v <= 1.01)
        }
    }

    // MARK: Light & Surface

    static func passes(_ specs: [String]) throws -> EffectScript {
        var stage = EffectStage(seed: 1, size: Self.phone)
        for (index, json) in specs.enumerated() { stage.pass(try Self.decode(EffectPassSpec.self, json), index: index) }
        return stage.script
    }

    @Test("passes fit the tier: identity first, timeline targets only where the host hook is allowed")
    func fitPasses() throws {
        let specs = [#"{"pass": "shimmer"}"#, #"{"pass": "lens", "target": "timeline", "radius": 80}"#,
                     #"{"pass": "ring", "radius": 60, "identity": true, "substitute": "rings"}"#]
        var high = try Self.passes(specs)
        high.fitPasses(to: .high, shadersAvailable: true)
        #expect(high.passes.map(\.kind) == [.shimmer, .ring], "two slots: the identity ring and the first other pass")
        var mobile = try Self.passes(specs)
        mobile.fitPasses(to: .mobile, shadersAvailable: true)
        #expect(mobile.passes.map(\.kind) == [.ring])
        var experimental = try Self.passes(specs)
        experimental.fitPasses(to: .experimental, shadersAvailable: true)
        #expect(experimental.passes.contains { $0.kind == .lens && $0.target == .timeline })
        var retargeted = try Self.passes([#"{"pass": "lens", "target": "timeline"}"#])
        retargeted.fitPasses(to: .mobile, shadersAvailable: true)
        #expect(retargeted.passes.first?.target == .effect)
    }

    @Test("without shaders every pass drops and a ring substitute is drawn instead")
    func passSubstitutes() throws {
        var script = try Self.passes([#"{"pass": "shimmer"}"#, #"{"pass": "ring", "radius": 60, "substitute": "rings"}"#])
        script.fitPasses(to: .experimental, shadersAvailable: false)
        #expect(script.passes.isEmpty)
        #expect(script.light.filter { $0.kind == .ring }.count == 3)
    }

    // MARK: Shape & Growth

    static func shape(_ json: String, seed: UInt64 = 3) throws -> EffectStage {
        var stage = EffectStage(seed: seed, size: Self.phone)
        #expect(stage.compose(ShapeGrowthModule.self, try Self.decode(ShapeGrowthModule.Block.self, json)).isEmpty)
        return stage
    }

    @Test("a branch forks into 2^(g+1) − 1 paths and is deterministic per seed")
    func branch() throws {
        let json = #"{"shape": "branch", "from": [0.5, 0], "to": [0.5, 0.6], "generations": 3}"#
        let a = try Self.shape(json), b = try Self.shape(json), c = try Self.shape(json, seed: 4)
        #expect(a.script.light.count == 15)
        #expect(a.script.light.allSatisfy { $0.kind == .bolt })
        #expect(a.script.light.map { "\($0.points)" } == b.script.light.map { "\($0.points)" })
        #expect(a.script.light.map { "\($0.points)" } != c.script.light.map { "\($0.points)" })
    }

    @Test("fragments release along the sweep and fly on baked tracks")
    func fragments() throws {
        let stage = try Self.shape(#"""
        {"shape": "fragments", "at": [0.5, 0.5], "radius": 80, "cells": 40, "sweep": [1, 0], "release": 0.5, "releaseSpan": 1,
         "life": 1.5, "then": {"wind": [0, 40]}}
        """#)
        let shards = stage.script.light
        #expect(shards.count == 40 && shards.allSatisfy { $0.kind == .shard })
        let ordered = shards.sorted { $0.origin.x < $1.origin.x }
        let (left, right) = (try #require(ordered.first), try #require(ordered.last))
        #expect(left.delay < right.delay, "the left edge goes first")
        #expect(shards.allSatisfy { $0.delay >= 0.5 && $0.delay <= 1.5 })
        #expect(shards.allSatisfy { if case .track = $0.motion { true } else { false } })
    }

    @Test("a morph stroke carries a target of the same length; a helix draws two strands and rungs")
    func morphAndHelix() throws {
        let morph = try Self.shape(#"{"shape": "morph", "points": [[0.2, 0.5], [0.8, 0.5]], "target": [[0.5, 0.2], [0.6, 0.5], [0.5, 0.8]]}"#)
        let stroke = try #require(morph.script.light.first)
        #expect(stroke.kind == .stroke && stroke.points.count == stroke.morphTarget.count && !stroke.points.isEmpty)
        let helix = try Self.shape(#"{"shape": "helix", "turns": 2}"#)
        #expect(helix.script.light.count == 2 + 8)
    }

    @Test("a ring shape becomes a ring pass with a rings substitute and a named radius")
    func ringShape() throws {
        let stage = try Self.shape(#"{"shape": "ring", "size": {"curve": [[0, 0], [1, 100]]}, "name": "portal"}"#)
        let pass = try #require(stage.script.passes.first)
        #expect(pass.kind == .ring && pass.substitute == .rings)
        #expect(abs(pass.radius.value(at: 1) - 100 * stage.scale) < 1e-9)
        #expect(stage.namedCurves["portal"] != nil)
    }

    // MARK: Environment

    @Test("accumulated particles come to rest on the ground")
    func accumulate() throws {
        let block = try Self.decode(EnvironmentModule.Block.self, #"""
        {"kind": "accumulate", "ground": 0.9, "then": {"wind": [0, 400]},
         "layer": {"kind": "spark", "layer": "light", "count": 30, "fixed": true, "colors": [[1, 1, 1]], "x": [0.1, 0.9],
                   "y": [0.5, 0.6], "delay": 0, "life": 3, "size": 4}}
        """#)
        var stage = EffectStage(seed: 2, size: Self.phone)
        #expect(stage.compose(EnvironmentModule.self, block).isEmpty)
        #expect(stage.script.light.count == 30)
        let ground = Self.phone.height * 0.9
        for particle in stage.script.light {
            let end = particle.position(at: particle.life)
            #expect(end.y <= ground + 0.01 && end.y >= ground - particle.size, "rests at \(end.y)")
        }
    }

    // MARK: Reference book (test only)

    static let spark = #"""
    {"kind": "spark", "layer": "light", "count": 40, "colors": [[0.6, 0.5, 1]], "x": [0.35, 0.65], "y": [0.35, 0.55],
     "delay": [0.6, 1.2], "life": [1.2, 1.8], "size": [1.5, 3]}
    """#

    static let book: [String] = [
        // Portal: a ring that opens, holds and closes; a swirl tied to its radius; sparks on a vortex.
        #"""
        {"id": "ref_portal", "space": "cathedral", "text": "fireworks", "schema": 2, "layers": [],
         "cues": [{"t": 1.6, "kind": "chime", "intensity": 0.8, "x": 0.5}], "haptics": [{"t": 1.6, "kind": "thud", "intensity": 0.7}],
         "timeline": {"acts": [{"id": "open", "start": 0, "end": 0.8}, {"id": "hold", "start": 0.8, "end": 2.4},
                               {"id": "close", "start": 2.4, "end": 3.2}], "beats": [{"id": "flare", "t": 1.6}]},
         "shapes": [{"shape": "ring", "at": [0.5, 0.45], "width": 8, "colors": [[0.5, 0.3, 1], [0.2, 0.9, 1]], "name": "portal",
                     "identity": true,
                     "size": {"curve": [[{"act": "open"}, 0], [{"act": "open", "u": 1}, 120, "outBack"], [{"act": "close"}, 120],
                                        [{"act": "close", "u": 1}, 0, "easeIn"]]}}],
         "fields": [{"layer": \#(spark), "vortices": [{"at": [0.5, 0.45], "strength": 120, "radius": 160}]}],
         "passes": [{"pass": "swirl", "at": [0.5, 0.45], "radius": {"ref": "portal", "scale": 1.4},
                     "strength": {"curve": [[0, 0], [{"at": "flare"}, 2.5, "easeIn"], [{"act": "close", "u": 1}, 0]]},
                     "end": {"act": "close", "u": 1}}]}
        """#,
        // Explosion: silence on the fuse, then a shockwave and fragments at the blast beat.
        #"""
        {"id": "ref_explosion", "space": "outdoor", "text": "fireworks", "schema": 2, "layers": [],
         "cues": [{"t": 0.4, "kind": "bang", "intensity": 0.95, "x": 0.5}], "haptics": [{"t": 0.4, "kind": "thud", "intensity": 1}],
         "timeline": {"acts": [{"id": "fuse", "start": 0, "end": 0.4}, {"id": "burn", "start": 0.4, "end": 1.8}],
                      "beats": [{"id": "blast", "t": 0.4}]},
         "shapes": [{"shape": "fragments", "at": [0.5, 0.5], "radius": 70, "cells": 60, "release": {"at": "blast"},
                     "releaseSpan": 0.1, "life": 1.6, "colors": [[1, 0.6, 0.2], [1, 0.9, 0.5]],
                     "then": {"wind": [0, 60], "curl": {"scale": 80, "strength": 40}}}],
         "passes": [{"pass": "shockwave", "start": {"at": "blast"}, "end": {"at": "blast", "offset": 0.7}, "identity": true,
                     "substitute": "rings",
                     "radius": {"curve": [[{"at": "blast"}, 0], [{"at": "blast", "offset": 0.7}, 320, "easeOut"]]},
                     "strength": {"curve": [[{"at": "blast"}, 1], [{"at": "blast", "offset": 0.7}, 0]]}}]}
        """#,
        // Black hole: a growing lens; matter spirals in on a strong vortex and attractor.
        #"""
        {"id": "ref_black_hole", "space": "cathedral", "text": "fireworks", "schema": 2, "layers": [],
         "cues": [{"t": 0, "kind": "shimmer", "intensity": 0.5, "x": 0.5, "pitch": 0.5}], "haptics": [{"t": 3.6, "kind": "swell", "intensity": 0.6, "duration": 0.4}],
         "timeline": {"acts": [{"id": "grow", "start": 0, "end": 3.6}], "beats": [{"id": "collapse", "t": 3.6}]},
         "fields": [{"layer": \#(spark), "vortices": [{"at": [0.5, 0.45], "strength": 160, "radius": 220}],
                     "attractors": [{"at": [0.5, 0.45], "strength": 90, "radius": 120}]}],
         "passes": [{"pass": "lens", "at": [0.5, 0.45], "identity": true, "substitute": "rings",
                     "radius": {"curve": [[{"act": "grow"}, 10], [{"at": "collapse"}, 140, "easeIn"], [4, 0, "easeIn"]]}, "end": 4}]}
        """#,
        // Disintegration: the dissolve sweeps left to right while fragments drift up, released in the same order.
        #"""
        {"id": "ref_disintegration", "space": "studio", "text": "fireworks", "schema": 2, "layers": [],
         "cues": [{"t": 0.3, "kind": "fizz", "intensity": 0.5, "x": 0.3}], "haptics": [{"t": 0.3, "kind": "flutter", "intensity": 0.4, "duration": 1}],
         "timeline": {"acts": [{"id": "sweep", "start": 0.3, "end": 2.3}]},
         "shapes": [{"shape": "fragments", "at": [0.5, 0.5], "radius": 90, "cells": 120, "sweep": [1, 0], "release": {"act": "sweep"},
                     "releaseSpan": 2, "life": 1.2, "colors": [[0.9, 0.85, 0.8]], "then": {"wind": [20, -50], "curl": {"scale": 60, "strength": 30}}}],
         "passes": [{"pass": "dissolve", "identity": true, "strength": {"curve": [[{"act": "sweep"}, 0], [{"act": "sweep", "u": 1}, 1]]},
                     "start": {"act": "sweep"}, "end": 3}]}
        """#,
    ]

    static func compose(_ json: String, tier: EffectTier = .high) throws -> (EffectRecipe, EffectScript) {
        let recipe = try Self.decode(EffectRecipe.self, json)
        var stage = EffectStage(seed: 11, size: Self.phone, tier: tier)
        stage.perform(recipe)
        return (recipe, EffectScript(composed: stage.script, effect: recipe.id, seed: 11, size: Self.phone, tier: tier))
    }

    @Test("the reference book validates, fits every tier's budget and the show cap, and keeps its identity")
    func referenceBook() throws {
        for json in Self.book {
            for tier in [EffectTier.mobile, .high, .experimental] {
                let (recipe, script) = try Self.compose(json, tier: tier)
                #expect(recipe.problems.isEmpty, "\(recipe.id): \(recipe.problems)")
                let cost = EffectCost.measure(script, screen: Self.phone)
                #expect(tier.budget.violations(of: cost).isEmpty, "\(recipe.id) @\(tier): \(tier.budget.violations(of: cost))")
                #expect(script.duration > 0 && script.duration <= EffectPlayer.maximumDuration)
                // With shaders the identity pass survives; without them the effect still draws something.
                #expect(!(script.back + script.light + script.front).isEmpty || !script.passes.isEmpty, "\(recipe.id) draws nothing")
                var withShaders = EffectStage(seed: 11, size: Self.phone, tier: tier)
                withShaders.perform(recipe)
                withShaders.script.fitPasses(to: tier, shadersAvailable: true)
                #expect(withShaders.script.passes.contains { $0.identity }, "\(recipe.id) @\(tier) lost its identity pass")
            }
        }
    }

    @Test("the compiled pass library ships with every pass shader")
    func shaderLibrary() throws {
        #expect(EffectShaders.isAvailable, "default.metallib is in the design system bundle")
        let gpu = try #require(EffectGPU.shared)
        let library = try gpu.device.makeDefaultLibrary(bundle: EffectShaders.bundle)
        #expect(Set(library.functionNames).isSuperset(of: ["haloDistort", "haloGenerate", "haloColor"]), "\(library.functionNames)")
    }

    @MainActor
    @Test("a real dissolve pass changes the picture; with no active pass the layer is the content alone")
    func dissolveRuns() async throws {
        let json = try #require(Self.book.first { $0.contains("ref_disintegration") })
        let (_, script) = try Self.compose(json, tier: .high)
        let pass = try #require(script.passes.first { $0.kind == .dissolve })
        // As a session does before its clock starts: otherwise the first render can run before the shader is compiled.
        await EffectShaders.precompile([pass], size: CGSize(width: 64, height: 64))
        func render(at time: Double) throws -> [UInt8] {
            let view = EffectPassLayer(passes: [pass], time: time, size: CGSize(width: 64, height: 64)) {
                Rectangle().fill(Color(red: 0.9, green: 0.2, blue: 0.1))
            }
            .frame(width: 64, height: 64)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            var bytes = [UInt8](repeating: 0, count: 64 * 64 * 4)
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            try bytes.withUnsafeMutableBytes { raw in
                let context = try #require(CGContext(data: raw.baseAddress, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 256,
                                                     space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image, in: CGRect(x: 0, y: 0, width: 64, height: 64))
            }
            return bytes
        }
        let before = try render(at: 0), late = try render(at: pass.end - 0.05)
        #expect(Set(stride(from: 3, to: before.count, by: 4).map { before[$0] }) == [255], "no pass yet: the solid content")
        #expect(late != before, "the dissolve shader ran and changed pixels")
    }

    @Test("the portal's swirl follows the ring's radius through the timeline")
    func portalLinked() throws {
        var stage = EffectStage(seed: 11, size: Self.phone)
        stage.perform(try Self.decode(EffectRecipe.self, Self.book[0]))
        let ring = try #require(stage.script.passes.first { $0.kind == .ring })
        let swirl = try #require(stage.script.passes.first { $0.kind == .swirl })
        for t in [0.4, 1.0, 2.8] { #expect(abs(swirl.radius.value(at: t) - ring.radius.value(at: t) * 1.4) < 1e-6) }
        #expect(ring.radius.value(at: 3.2) < 1e-6, "closed at the end of the close act")
    }

    @Test("bad cinematic recipes are refused")
    func refused() throws {
        let portal = Self.book[0]
        let checks: [(String, String)] = [
            (portal.replacingOccurrences(of: #""schema": 2"#, with: #""schema": 1"#), "cinematic keys need schema 2"),
            (portal.replacingOccurrences(of: #""schema": 2"#, with: #""schema": 4"#), "newer"),
            (portal.replacingOccurrences(of: #"{"at": "flare"}"#, with: #"{"at": "flair"}"#), "flair"),
            (portal.replacingOccurrences(of: #""ref": "portal""#, with: #""ref": "portl""#), "portl"),
        ]
        for (json, expected) in checks {
            let recipe = try Self.decode(EffectRecipe.self, json)
            #expect(recipe.problems.contains { $0.contains(expected) }, "expected '\(expected)' in \(recipe.problems)")
        }
        let morph = try Self.decode(EffectRecipe.self, #"""
        {"id": "m", "space": "studio", "text": "fireworks", "schema": 2, "layers": [], "cues": [], "haptics": [],
         "shapes": [{"shape": "morph", "points": [[0, 0]]}], "environment": [{"kind": "accumulate"}]}
        """#)
        #expect(morph.problems.contains { $0.contains("morph needs") })
        #expect(morph.problems.contains { $0.contains("accumulate needs a layer") })
    }

    @Test("cinematic blocks never shift the layers' random draws")
    func layersUnshifted() throws {
        let layer = #"{"kind": "spark", "layer": "light", "count": 20, "fixed": true, "colors": [[1, 1, 1]], "x": [0, 1], "y": [0, 1], "delay": 0, "life": 1, "size": 2}"#
        let plain = #"{"id": "p", "space": "studio", "text": "fireworks", "layers": [\#(layer)], "cues": [], "haptics": []}"#
        let rich = #"""
        {"id": "p", "space": "studio", "text": "fireworks", "schema": 2, "layers": [\#(layer)], "cues": [], "haptics": [],
         "shapes": [{"shape": "branch", "generations": 2}], "passes": [{"pass": "shimmer"}]}
        """#
        func origins(_ json: String) throws -> [String] {
            var stage = EffectStage(seed: 5, size: Self.phone)
            stage.perform(try Self.decode(EffectRecipe.self, json))
            return stage.script.light.prefix(20).map { "\($0.origin) \($0.velocity)" }
        }
        let before = try origins(plain), after = try origins(rich)
        #expect(before == after)
    }
}
