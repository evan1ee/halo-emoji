import CoreGraphics
import Foundation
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

/// The recipe interpreter (`EffectRecipe.swift`) and the shipped recipe file: every recipe loads and resolves, and the
/// interpreter keeps its contract with the future web port (fixed draws per particle, positions in screen fractions).
@Suite("Effect recipes")
struct EffectRecipeTests {
    static let phone = CGSize(width: 390, height: 844)

    static func recipe(_ json: String) throws -> EffectRecipe {
        try JSONDecoder().decode(EffectRecipe.self, from: Data(json.utf8))
    }

    @Test("the recipe file loads, every recipe resolves, and recipe IDs are unique and new")
    func fileLoads() throws {
        let all = try EffectRecipeBook.loaded.get() + EffectArchive.recipes.loaded.get()
        #expect(!all.isEmpty)
        for recipe in all { #expect(recipe.problems.isEmpty, "\(recipe.id): \(recipe.problems)") }
        #expect(EffectArchive.allRecipes.count == all.count)
        #expect(Set(all.map(\.id)).count == all.count, "recipe IDs are unique")
        #expect(Set(EffectLibrary.complete.ids).count == EffectLibrary.complete.ids.count, "no recipe reuses a hand-written ID")
        for recipe in all {
            #expect(EffectLibrary.complete.recipe(recipe.text) == nil, "\(recipe.id) borrows text from a hand-written effect")
            #expect(EffectTextFormation.explicitProfile(for: recipe.text) != nil, "\(recipe.id) text \(recipe.text) has a profile")
        }
    }

    @Test("every recipe particle draws exactly the documented number of random values")
    func drawsPerParticle() throws {
        let layer = try Self.recipe("""
        {"id":"t","space":"studio","text":"heart","cues":[],"haptics":[],
         "layers":[{"kind":"spark","layer":"light","count":1,"colors":[[1,1,1]],"delay":0,"life":1,"size":1}]}
        """).layers[0]
        var sampled = EffectStage(seed: 99, size: Self.phone)
        _ = sampled.sample(layer)
        var counted = EffectStage(seed: 99, size: Self.phone)
        for _ in 0..<EffectStage.drawsPerParticle { _ = counted.random.next() }
        #expect(sampled.random.next() == counted.random.next())
    }

    @Test("a broken recipe reports its problems instead of playing half a show")
    func problemsAreReported() throws {
        let broken = try Self.recipe("""
        {"id":"t","space":"hall","text":"heart","cues":[{"t":0,"kind":"kazoo","intensity":1,"x":0.5}],
         "haptics":[{"t":0,"kind":"buzz","intensity":1}],
         "layers":[{"kind":"sparkle","layer":"middle","count":1,"colors":[],"delay":0,"life":1,"size":1,"material":"glass"},
                   {"spawn":"burst","kind":"spark","layer":"light","count":1,"colors":[[1,1,1]],"delay":0,"life":1,"size":1},
                   {"kind":"drop","layer":"back","count":1,"colors":[[1,1,1]],"delay":0,"life":1,"size":1}]}
        """)
        let problems = broken.problems.joined(separator: " | ")
        for word in ["space hall", "kind sparkle", "layer middle", "material glass", "no colours", "needs `at`", "drop not drawn on back", "cue kazoo",
                     "haptic buzz"] {
            #expect(problems.contains(word), "reports \(word)")
        }
    }

    @Test("the interpreter places, aims and decorates particles as the recipe says")
    func interpreter() throws {
        let recipe = try Self.recipe("""
        {"id":"t","space":"cathedral","text":"heart","glyphs":["🙂"],
         "backdrop":{"opacity":0.4,"color":[0,0,0]},
         "layers":[
          {"spawn":"burst","kind":"spark","layer":"light","count":5,"fixed":true,"colors":[[1,0,0]],"at":[0.5,0.25],
           "speed":100,"angle":0,"delay":0.1,"life":1,"size":2},
          {"kind":"beam","layer":"back","count":1,"fixed":true,"colors":[[1,1,1]],"at":[0.2,0],"angle":1.2,"spin":0.1,
           "trail":0.2,"reach":0.9,"delay":0.3,"life":2,"size":1,"lit":true},
          {"kind":"stroke","layer":"front","count":1,"fixed":true,"colors":[[1,1,1]],"points":[[0,0.5],[1,0.5]],"solid":true,
           "delay":0,"life":2,"size":3},
          {"kind":"glyph","layer":"front","count":1,"fixed":true,"colors":[[1,1,1]],"x":0.1,"y":0.5,"vx":80,
           "delay":0,"life":2,"size":40,"facing":true},
          {"kind":"spark","layer":"light","count":1,"fixed":true,"colors":[[1,1,1]],"at":[0.5,0.5],"orbit":true,
           "radius":30,"speed":10,"spinRate":2,"delay":0,"life":2,"size":2}],
         "cues":[{"t":0.2,"kind":"chime","intensity":0.5,"x":0.25}],
         "haptics":[{"t":0.2,"kind":"tap","intensity":0.5}]}
        """)
        #expect(recipe.problems.isEmpty)
        var stage = EffectStage(seed: 1, size: Self.phone)
        stage.perform(recipe)
        let script = stage.script
        #expect(script.acousticSpace == .cathedral && script.backdrop == 0.4 && script.glyphs == ["🙂"])
        let burst = script.light.prefix(5)
        #expect(burst.allSatisfy { $0.origin == CGPoint(x: 195, y: 211) && abs($0.velocity.dx - 100) < 1e-9 && $0.delay == 0.1 })
        let beam = try #require(script.back.first)
        #expect(beam.kind == .beam && beam.phase == 1.2 && abs(beam.size - 844 * 0.9) < 1e-9)
        #expect(script.lights.count == 1 && script.lights[0].angle == 1.2 && script.lights[0].spread == 0.2)
        let stroke = try #require(script.front.first { $0.kind == .stroke })
        #expect(stroke.points.count == 40 && stroke.points.first == CGPoint(x: 0, y: 422))
        let glyph = try #require(script.front.first { $0.kind == .glyph })
        #expect(glyph.origin == CGPoint(x: 39, y: 422) && glyph.flip == -1, "moving right, mirrored to face right")
        let orbiter = try #require(script.light.last)
        guard case let .orbital(center, radius, _, angular) = orbiter.motion else { Issue.record("orbit"); return }
        #expect(center == CGPoint(x: 195, y: 422) && radius == 30 && angular == 2)
        #expect(script.cues.count == 1 && abs(script.cues[0].pan - -0.5) < 1e-9)
        #expect(script.haptics.count == 1)
    }
}
