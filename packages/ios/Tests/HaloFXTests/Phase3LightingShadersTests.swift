import Foundation
import Testing
import HaloFXCore
import HaloFXVisual

#if canImport(Metal)
@Suite("Phase 3: 2D Dynamic Lighting, Procedural Elemental Shaders & Sub-Emitters")
struct Phase3LightingShadersTests {
    @Test("2D dynamic point lights illuminate normal-mapped smoke and native emoji characters")
    func dynamicPointLightsIlluminateScene() throws {
        let compositor = try #require(EffectMetalCompositor.shared)
        func render(withLight: Bool) throws -> [UInt8] {
            let lightJSON = withLight ? """
            "lights": [
              { "id": "blast", "at": [0.5, 0.5], "color": "#ff8822", "intensity": 2.4, "radius": 260, "start": 0.0, "end": 1.5, "falloff": 1.4, "rim": 0.9 }
            ],
            """ : ""
            let json = """
            {
              "format": "halo-emoji.recipe",
              "schema": 5,
              "id": "ai.phase3_lights_test",
              "meta": { "name": "Phase 3 Lights", "origin": "ai" },
              "characters": [
                { "id": "hero", "emoji": "💣", "at": [0.5, 0.5], "scale": 1.3, "start": 0, "duration": 2.0 }
              ],
              "visual": {
                \(lightJSON)
                "layers": [
                  {
                    "shape": "smoke",
                    "layer": "back",
                    "count": 8,
                    "fixedCount": true,
                    "colors": ["#30343a"],
                    "material": "billow",
                    "emitter": { "type": "point", "at": [0.5, 0.5] },
                    "velocity": { "speed": [10, 30], "angle": [0, 6.28] },
                    "timing": { "delay": 0, "life": 1.4 },
                    "size": [55, 75]
                  }
                ]
              }
            }
            """
            let data = try #require(json.data(using: .utf8))
            guard case let .success(def) = EffectRecipeReader.readAny(data) else {
                Issue.record("Failed to parse Phase 3 light recipe")
                throw CancellationError()
            }
            var stage = EffectStage(seed: 7, size: CGSize(width: 390, height: 844))
            def.compose(&stage)
            if withLight { #expect(stage.script.pointLights.count == 1) }
            return try #require(compositor.renderPixels(stage.script, at: 0.3, width: 195, height: 422, scale: 0.5))
        }

        let lit = try render(withLight: true)
        let unlit = try render(withLight: false)
        let sumRed: ([UInt8]) -> Int64 = { px in
            stride(from: 0, to: px.count, by: 4).reduce(0) { $0 + Int64(px[$1]) }
        }
        #expect(sumRed(lit) > sumRed(unlit) + 10_000, "Warm 2D point light should measurably illuminate smoke & emoji")
    }

    @Test("All 5 stateless procedural elemental GPU shaders render non-empty deterministic frames",
          arguments: ["volumetricFire", "plasmaRing", "causticWater", "iceCrystal", "lightShaft"])
    func proceduralElementalShadersRenderDeterministically(material: String) throws {
        let compositor = try #require(EffectMetalCompositor.shared)
        let json = """
        {
          "format": "halo-emoji.recipe",
          "schema": 5,
          "id": "ai.phase3_shader_\(material.lowercased())",
          "meta": { "name": "Shader \(material)", "origin": "ai" },
          "characters": [
            { "id": "c", "emoji": "✨", "at": [0.5, 0.5], "scale": 0.8, "start": 0, "duration": 1.5 }
          ],
          "visual": {
            "layers": [
              {
                "shape": "glow",
                "layer": "light",
                "count": 3,
                "fixedCount": true,
                "colors": ["#ffaa44", "#55ccff"],
                "material": "\(material)",
                "emitter": { "type": "point", "at": [0.5, 0.5] },
                "velocity": { "speed": [0, 10], "angle": [0, 6.28] },
                "timing": { "delay": 0, "life": 1.2 },
                "size": [75, 95]
              }
            ]
          }
        }
        """
        let data = try #require(json.data(using: .utf8))
        guard case let .success(def) = EffectRecipeReader.readAny(data) else {
            Issue.record("Failed to parse recipe for material \(material)")
            return
        }
        var stage = EffectStage(seed: 19, size: CGSize(width: 390, height: 844))
        def.compose(&stage)

        let pxA = try #require(compositor.renderPixels(stage.script, at: 0.4, width: 195, height: 422, scale: 0.5))
        let pxB = try #require(compositor.renderPixels(stage.script, at: 0.4, width: 195, height: 422, scale: 0.5))
        #expect(pxA == pxB, "Procedural shader \(material) must be bit-exact deterministic")
        let litPixels = stride(from: 3, to: pxA.count, by: 4).filter { pxA[$0] > 20 }.count
        #expect(litPixels > 1000, "Procedural shader \(material) should render visible pixels")
    }

    @Test("Curves, velocity stretch, shared forceFields, and compile-time sub-emitters bake deterministically")
    func curvesStretchForceFieldsAndSubEmitters() throws {
        let json = """
        {
          "format": "halo-emoji.recipe",
          "schema": 5,
          "id": "ai.phase3_subemitters",
          "meta": { "name": "Phase 3 SubEmitters", "origin": "ai" },
          "characters": [
            { "id": "fuse", "emoji": "🧨", "at": [0.5, 0.5], "scale": 1.1, "start": 0, "duration": 2.0 }
          ],
          "visual": {
            "forceFields": [
              {
                "id": "swirlField",
                "anchor": { "character": "fuse" },
                "strength": 1.2,
                "curl": { "scale": 90, "strength": 50 },
                "vortices": [{ "at": [0.5, 0.5], "strength": 75, "radius": 130 }]
              }
            ],
            "layers": [
              {
                "shape": "stroke",
                "layer": "light",
                "count": 1,
                "fixedCount": true,
                "colors": ["#ffcc55"],
                "emitter": { "type": "point", "at": [0.5, 0.5] },
                "timing": { "delay": 0.0, "life": 0.6 },
                "size": 3,
                "stroke": { "points": [[0.5, 0.7], [0.52, 0.55], [0.5, 0.45]], "segment": 0.25 },
                "subEmitters": [
                  {
                    "trigger": "pathHead",
                    "count": 12,
                    "shape": "spark",
                    "layer": "light",
                    "colors": ["#fff5aa", "#ff7722"],
                    "speed": [80, 180],
                    "life": [0.18, 0.35],
                    "size": [2, 4],
                    "stretch": 2.5
                  }
                ]
              },
              {
                "shape": "spark",
                "layer": "light",
                "count": 6,
                "fixedCount": true,
                "colors": ["#ffaa33"],
                "emitter": { "type": "point", "at": [0.5, 0.45] },
                "velocity": { "speed": [90, 160], "angle": [0, 6.28] },
                "timing": { "delay": [0.0, 0.2], "life": 0.4 },
                "size": [4, 6],
                "stretch": 2.0,
                "forceField": "swirlField",
                "curves": {
                  "sizeOverLife": [[0.0, 0.5], [0.3, 1.4], [1.0, 0.1]],
                  "opacityOverLife": [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]],
                  "colorOverLife": [[0.0, "#ffffff"], [0.5, "#ff8822"], [1.0, "#441100"]],
                  "emissionRate": [[0.0, 0.2], [1.0, 2.0]]
                },
                "subEmitters": [
                  {
                    "trigger": "onDeath",
                    "count": 3,
                    "shape": "star",
                    "layer": "light",
                    "speed": [40, 90],
                    "life": [0.2, 0.3],
                    "size": [3, 5]
                  }
                ]
              }
            ]
          }
        }
        """
        let data = try #require(json.data(using: .utf8))
        guard case let .success(def) = EffectRecipeReader.readAny(data) else {
            Issue.record("Failed to parse Phase 3 sub-emitter recipe")
            return
        }
        var stageA = EffectStage(seed: 99, size: CGSize(width: 390, height: 844))
        def.compose(&stageA)
        var stageB = EffectStage(seed: 99, size: CGSize(width: 390, height: 844))
        def.compose(&stageB)

        // 1 stroke + 12 pathHead sparks + 6 parent sparks + 18 onDeath stars = 37 light particles
        #expect(stageA.script.light.count == 37)
        #expect(stageA.script.light.count == stageB.script.light.count)
        // Parent sparks have baked forceField tracks, stretch, and analytical curves
        let bakedParents = stageA.script.light.filter {
            if case .track = $0.motion { return true }
            return false
        }
        #expect(bakedParents.count == 6)
        #expect(bakedParents.allSatisfy { $0.stretch == 2.0 && !$0.sizeCurve.isEmpty && !$0.colorCurve.isEmpty })
        // Sub-emitter stars were spawned onDeath
        #expect(stageA.script.light.filter { $0.kind == .star }.count == 18)
    }
}
#endif
