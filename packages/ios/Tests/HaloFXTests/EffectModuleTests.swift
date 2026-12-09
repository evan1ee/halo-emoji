import CoreGraphics
import Foundation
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

/// Capability modules (Multi-Engine Architecture §2): baked tracks replay smoothly and exactly, Field & Flow is
/// deterministic and physically sensible, the cost budget holds for the whole catalogue and refuses an over-budget block.
@Suite("Effect capability modules")
struct EffectModuleTests {
    static let phone = CGSize(width: 390, height: 844)

    static func block(_ json: String) throws -> FlowFieldModule.Block {
        try JSONDecoder().decode(FlowFieldModule.Block.self, from: Data(json.utf8))
    }

    static let ash = """
    {"layer": {"kind": "spark", "layer": "light", "count": 40, "colors": [[1, 0.6, 0.2]], "x": [0.3, 0.7], "y": [0.6, 0.8],
               "delay": [0, 0.4], "life": [2.5, 3.5], "size": [1.5, 3]},
     "curl": {"scale": 90, "strength": 60}, "vortices": [{"at": [0.5, 0.45], "strength": 80, "radius": 60}],
     "wind": [0, -30]}
    """

    @Test("a track passes through its samples and holds its ends")
    func trackReplay() {
        let points = (0...10).map { CGPoint(x: Double($0) * 10, y: sin(Double($0)) * 20) }
        let track = ParticleTrack(step: 0.1, points: points)
        for (k, p) in points.enumerated() {
            let q = track.point(at: Double(k) * 0.1)
            #expect(abs(q.x - p.x) < 1e-3 && abs(q.y - p.y) < 1e-3)
        }
        #expect(track.point(at: -1) == track.point(at: 0))
        #expect(abs(track.point(at: 9).x - 100) < 1e-3)
        // Between samples a straight run stays straight.
        #expect(abs(track.point(at: 0.25).x - 25) < 1e-3)
    }

    @Test("Field & Flow is deterministic per seed and replaces closed-form motion with tracks")
    func flowDeterministic() throws {
        func build(_ seed: UInt64) throws -> [EffectScript.Particle] {
            var stage = EffectStage(seed: seed, size: Self.phone)
            #expect(stage.compose(FlowFieldModule.self, try Self.block(Self.ash)).isEmpty)
            return stage.script.light
        }
        let a = try build(3), b = try build(3), c = try build(4)
        #expect(a.count == 40)
        #expect(a.map { "\($0.motion)" } == b.map { "\($0.motion)" })
        #expect(a.map { "\($0.motion)" } != c.map { "\($0.motion)" })
        for particle in a {
            guard case let .track(track) = particle.motion else { Issue.record("not baked"); continue }
            #expect(track.duration >= particle.life - 1e-9)
            // Tracks store Float: the start matches the origin to float precision.
            let start = particle.position(at: 0)
            #expect(abs(start.x - particle.origin.x) < 1e-3 && abs(start.y - particle.origin.y) < 1e-3)
        }
    }

    @Test("a vortex turns particles clockwise around its centre")
    func vortexCirculates() throws {
        let json = """
        {"layer": {"kind": "spark", "layer": "light", "count": 12, "fixed": true, "colors": [[1, 1, 1]], "x": [0.5, 0.5],
                   "y": [0.3, 0.3], "delay": 0, "life": 1, "size": 2},
         "vortices": [{"at": [0.5, 0.5], "strength": 120, "radius": 400}], "coupling": 50}
        """
        var stage = EffectStage(seed: 1, size: Self.phone)
        stage.compose(FlowFieldModule.self, try Self.block(json))
        let centre = CGPoint(x: Self.phone.width / 2, y: Self.phone.height / 2)
        for particle in stage.script.light {
            func angle(_ t: Double) -> Double {
                let p = particle.position(at: t)
                return atan2(p.y - centre.y, p.x - centre.x)
            }
            // Above the centre on a y-down screen, clockwise means moving right: the angle increases.
            #expect(angle(0.5) > angle(0) + 0.1)
        }
    }

    @Test("curl noise is divergence-free")
    func curlDivergenceFree() throws {
        let stage = EffectStage(seed: 9, size: Self.phone)
        let field = FlowFieldModule.Field(try Self.block(Self.ash), stage: stage, seed: 42)
        let h = 0.05
        for k in 0..<40 {
            let p = CGPoint(x: 20 + Double(k) * 9.1, y: 100 + Double(k * 7 % 31) * 19)
            func v(_ q: CGPoint) -> EffectVector { field.velocity(at: q, time: 1.3) }
            // The vortex part is divergence-free only off its core edge; test curl alone by removing the rest.
            var curlOnly = field
            curlOnly.vortices = []
            curlOnly.wind = .zero
            func c(_ q: CGPoint) -> EffectVector { curlOnly.velocity(at: q, time: 1.3) }
            let div = (c(CGPoint(x: p.x + h, y: p.y)).dx - c(CGPoint(x: p.x - h, y: p.y)).dx
                + c(CGPoint(x: p.x, y: p.y + h)).dy - c(CGPoint(x: p.x, y: p.y - h)).dy) / (2 * h)
            let speed = hypot(c(p).dx, c(p).dy)
            #expect(abs(div) < 0.05 * max(1, speed), "divergence \(div) at \(p)")
            _ = v(p)
        }
    }

    @Test("every shipped effect fits the standard budget")
    func catalogueWithinBudget() {
        var worst = EffectCost()
        for id in EffectLibrary.complete.ids {
            let script = EffectScript(effect: id, seed: 7, size: Self.phone)
            let cost = EffectCost.measure(script, screen: Self.phone)
            #expect(EffectBudget.standard.violations(of: cost).isEmpty, "\(id): \(EffectBudget.standard.violations(of: cost))")
            worst.peakParticles = max(worst.peakParticles, cost.peakParticles)
            worst.peakSoftFill = max(worst.peakSoftFill, cost.peakSoftFill)
        }
        // Headroom: the standard budget sits above today's worst so a regression shows as a failure, not noise.
        #expect(worst.peakParticles <= EffectBudget.standard.peakParticles)
        #expect(worst.peakSoftFill > 0.5, "the soft-fill measure sees the catalogue's smoke and glows")
    }

    @Test("an over-budget block is refused and adds nothing")
    func overBudgetRefused() throws {
        let heavy = try Self.block(Self.ash.replacingOccurrences(of: "\"count\": 40", with: "\"count\": 900, \"fixed\": true"))
        var stage = EffectStage(seed: 1, size: Self.phone)
        let violations = stage.compose(FlowFieldModule.self, heavy)
        #expect(violations.contains { if case .particles = $0 { true } else { false } })
        #expect(stage.script.light.isEmpty)
    }

    @Test("a recipe with a field block validates, composes and measures its tracks")
    func recipeFields() throws {
        let json = """
        {"id": "test_flow", "space": "outdoor", "text": "fireworks", "layers": [], "cues": [], "haptics": [],
         "fields": [\(Self.ash)]}
        """
        let recipe = try JSONDecoder().decode(EffectRecipe.self, from: Data(json.utf8))
        #expect(recipe.problems.isEmpty, "\(recipe.problems)")
        var stage = EffectStage(seed: 5, size: Self.phone)
        stage.perform(recipe)
        let cost = EffectCost.measure(stage.script, screen: Self.phone)
        #expect(stage.script.light.count == 40)
        #expect(cost.trackSamples > 40 * 60)
        let broken = try JSONDecoder().decode(EffectRecipe.self, from: Data(json.replacingOccurrences(of: "\"spark\"", with: "\"beam\"").utf8))
        #expect(!broken.problems.isEmpty)
    }
}
