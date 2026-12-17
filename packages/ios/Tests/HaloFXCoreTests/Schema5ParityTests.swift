import Foundation
import HaloFXCore
import Testing

@Suite("Schema 5 ↔ v4 Engine Parity & Parameterized FX (Phase 1)")
struct Schema5ParityTests {
    @Test("Schema 5 compiles stage, timeline, fields, shapes, environment, passes, depth, variation, interaction, and unified timeRefs")
    func fullSchema5Parity() throws {
        let jsonString = #"""
        {
          "format": "halo-emoji.recipe",
          "schema": 5,
          "id": "ai.phase1_parity_test",
          "meta": { "name": "Phase 1 Parity Test", "origin": "ai" },
          "stage": {
            "space": "cathedral",
            "backdrop": { "opacity": 0.45, "color": "#101828", "holdEnd": 1.6 }
          },
          "timeline": {
            "acts": [
              { "id": "charge", "start": 0.0, "end": 0.6 },
              { "id": "impact", "start": 0.6, "end": 1.8 }
            ],
            "beats": [
              { "id": "strike", "t": 0.65 }
            ]
          },
          "characters": [
            { "id": "hero", "emoji": "⚡", "at": [0.5, 0.55], "scale": 1.2, "start": 0, "duration": 2.2 }
          ],
          "actions": [
            { "id": "leap", "kind": "interaction.move.jump", "actor": "hero", "start": { "at": "charge", "offset": 0.1 }, "duration": 0.4, "intensity": 0.8, "emits": "hit" }
          ],
          "expressions": [
            { "character": "hero", "expression": "expression.happy.excited", "start": { "act": "impact", "u": 0.1 }, "duration": 0.8 }
          ],
          "fx": [
            {
              "fx": "fx.energy.lightning",
              "at": [0.5, 0.08],
              "target": { "character": "hero" },
              "start": { "at": "strike", "offset": 0.0 },
              "duration": 0.7,
              "intensity": 0.9,
              "layer": "light",
              "params": { "generations": 2, "kinks": 8, "flicker": 2, "sparks": 8 }
            },
            {
              "fx": "fx.impact.explosion",
              "at": { "event": "hit" },
              "start": { "on": "hit", "offset": 0.02 },
              "duration": 0.9,
              "intensity": 0.85,
              "params": { "shockwave": true, "smokeCount": 3, "paperCount": 4, "flameCount": 8, "sparkCount": 10 }
            }
          ],
          "visual": {
            "layers": [
              {
                "shape": "spark",
                "layer": "light",
                "count": 12,
                "fixedCount": true,
                "colors": ["#ffe066", "#ff8833"],
                "emitter": { "type": "point", "at": [0.5, 0.5] },
                "velocity": { "speed": [60, 140], "angle": [0, 6.28] },
                "timing": { "start": { "on": "hit", "offset": 0.05 }, "delay": [0, 0.04], "life": [0.3, 0.6] },
                "size": [3, 6],
                "modifiers": { "depth": [0.2, 0.9] }
              }
            ],
            "fields": [
              {
                "layer": {
                  "shape": "smoke",
                  "layer": "back",
                  "count": 6,
                  "fixedCount": true,
                  "colors": ["#667788"],
                  "emitter": { "type": "point", "at": [0.5, 0.55] },
                  "velocity": { "speed": [10, 30], "angle": [0, 6.28] },
                  "timing": { "start": { "at": "strike" }, "delay": 0, "life": 0.8 },
                  "size": [24, 36]
                },
                "curl": { "scale": 120, "strength": 60 },
                "vortices": [{ "at": [0.5, 0.5], "strength": 80, "radius": 120 }]
              }
            ],
            "shapes": [
              {
                "shape": "branch",
                "from": [0.2, 0.1],
                "to": [0.5, 0.5],
                "generations": 2,
                "kinks": 6,
                "colors": ["#88eeff"],
                "delay": { "at": "strike" },
                "life": 0.5
              }
            ],
            "environment": [
              {
                "kind": "sky",
                "colors": ["#0b1020", "#1e2a4a"],
                "strength": 0.6,
                "delay": 0,
                "life": 1.8
              }
            ],
            "passes": [
              {
                "kind": "shockwave",
                "target": "effect",
                "at": [0.5, 0.55],
                "radius": { "curve": [[{ "at": "strike" }, 0], [{ "act": "impact", "u": 0.5 }, 180, "easeOut"]] },
                "strength": 18,
                "start": { "at": "strike" },
                "end": { "act": "impact", "u": 0.6 }
              },
              {
                "kind": "bloom",
                "target": "effect",
                "strength": 0.9,
                "radius": 18,
                "start": { "on": "hit" },
                "end": 1.8
              }
            ],
            "washes": {
              "flashes": [
                { "t": { "on": "hit", "offset": 0.01 }, "color": "#fff4d6", "strength": 0.5, "life": 0.14 }
              ],
              "shakes": [
                { "t": { "at": "strike" }, "amplitude": 8, "life": 0.25 }
              ]
            }
          },
          "variation": {
            "profile": "fire",
            "hue": 12
          },
          "interaction": [
            {
              "on": "tap",
              "sound": "pop",
              "haptic": 0.5
            }
          ],
          "audio": {
            "cues": [
              { "t": { "at": "strike" }, "sound": "thunder", "intensity": 0.9 }
            ]
          },
          "haptics": {
            "beats": [
              { "t": { "at": "strike" }, "kind": "thud", "intensity": 0.85 }
            ]
          }
        }
        """#

        let data = try #require(jsonString.data(using: .utf8))
        let result = EffectRecipeReader.readAny(data)
        guard case let .success(definition) = result else {
            Issue.record("Expected valid Schema 5 recipe, got: \(result)")
            return
        }

        // Verify variation profile wired on EffectDefinition.recipeV5
        let variation = try #require(definition.recipeV5?.variation?.profile(default: EffectVariationProfile.Family.standard.profile))
        #expect(abs(variation.hue - 12) < 1e-6)

        // Compile deterministically twice and compare
        let size = CGSize(width: 390, height: 844)
        var stageA = EffectStage(seed: 42, size: size)
        definition.compose(&stageA)
        var stageB = EffectStage(seed: 42, size: size)
        definition.compose(&stageB)

        let script = stageA.script
        #expect(script.acousticSpace == EffectScript.AcousticSpace.cathedral)
        #expect(abs(script.backdrop - 0.45) < 1e-6)
        #expect(script.backdropHoldEnd == 1.6)
        #expect(script.timeline.acts.count == 2)
        #expect(script.timeline.beats["strike"] == 0.65)
        #expect(script.timeline.events["hit"] != nil)

        // FlowFieldModule produced baked particle tracks
        #expect(script.back.contains { if case .track = $0.motion { return true }; return false })
        // ShapeGrowthModule + fx.energy.lightning produced multi-generation bolts
        let boltCount = script.light.filter { $0.kind == .bolt }.count
        #expect(boltCount >= 14) // 2 pulses * 7 branches (gen 0..2) + shape.branch 7 branches
        // fx.impact.explosion no longer uses comic `.burst` polygon
        #expect(!script.light.contains { $0.kind == .burst })
        #expect(!script.front.contains { $0.kind == .burst })
        // fx.impact.explosion produced flash, ring, flame, spark, plus pyro smoke & paper confetti
        #expect(script.light.contains { $0.kind == .flash })
        #expect(script.light.contains { $0.kind == .ring })
        #expect(script.front.contains { $0.kind == .flame })
        #expect(script.front.contains { $0.kind == .confetti && $0.material == .paper })
        // EnvironmentModule (sky) + LightSurfaceModule (shockwave + bloom) produced passes
        #expect(script.passes.contains { $0.kind == .sky })
        #expect(script.passes.contains { $0.kind == .shockwave })
        #expect(script.passes.contains { $0.kind == .bloom })
        // Event-synced washes and shakes resolved
        #expect(script.flashes.count == 1)
        #expect(script.flashes[0].time > 0.2)
        #expect(script.shakes.count == 1)
        #expect(abs(script.shakes[0].time - 0.65) < 1e-6)
        // Touch interaction wired
        #expect(script.interactions.count == 1)
        // Audio & haptics resolved on timeline beat
        #expect(script.cues.count == 1)
        #expect(abs(script.cues[0].time - 0.65) < 1e-6)
        #expect(script.haptics.count == 1)
        #expect(abs(script.haptics[0].time - 0.65) < 1e-6)
        // Determinism
        #expect(stageA.script.back.count == stageB.script.back.count)
        #expect(stageA.script.light.count == stageB.script.light.count)
        #expect(stageA.script.front.count == stageB.script.front.count)
        #expect(stageA.script.passes.count == stageB.script.passes.count)
    }

    @Test("fx[].layer override routes FX particles to requested drawable layer")
    func fxLayerOverride() {
        let size = CGSize(width: 390, height: 844)
        var stageFront = EffectStage(seed: 7, size: size)
        FXLibrary.compile(FXCue(kind: .magicSparkles, at: .point(x: 0.5, y: 0.5), start: 0, duration: 1.0, layer: .front, seed: 7), into: &stageFront)
        #expect(!stageFront.script.front.isEmpty)
        #expect(stageFront.script.light.isEmpty)

        var stageLight = EffectStage(seed: 7, size: size)
        FXLibrary.compile(FXCue(kind: .magicSparkles, at: .point(x: 0.5, y: 0.5), start: 0, duration: 1.0, layer: .light, seed: 7), into: &stageLight)
        #expect(!stageLight.script.light.isEmpty)
        #expect(stageLight.script.front.isEmpty)
    }
}
