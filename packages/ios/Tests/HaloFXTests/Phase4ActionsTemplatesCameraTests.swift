import Foundation
import Testing
import HaloFXCore
import HaloFXVisual

@Suite("Phase 4: Physical Actions, Recipe Templates & 2D Camera Rig")
struct Phase4ActionsTemplatesCameraTests {
    @Test("Movement actions persist their end transform and honor configurable emitsAt phase")
    func movementPersistsAndConfigurableEmitsAt() {
        let track = CharacterTrack(
            id: "rocket", role: "hero", zIndex: 0, anchorX: 0.5, anchorY: 0.5,
            start: 0, end: 2.0, enterStyle: .none, enterDuration: 0, exitStyle: .none, exitDuration: 0,
            keyframes: [
                CharacterKeyframe(time: 0, x: 0.2, y: 0.8, scaleX: 1, scaleY: 1, rotation: 0, opacity: 1, flipX: false, emoji: "🚀", ease: .linear)
            ]
        )
        let action = ActionSpec(
            id: "launch", kind: InteractionActionKind.moveLaunch.rawValue,
            actor: "rocket", to: [0.8, 0.2], start: .seconds(0.2), duration: 0.6,
            intensity: 1.0, emits: "liftoff", emitsAt: 0.25, persist: true
        )
        let solved = InteractionSolver.solve(tracks: [track], actions: [action])
        let ev = solved.events["liftoff"]
        #expect(ev != nil)
        #expect(abs((ev?.time ?? 0) - 0.35) < 0.01, "emitsAt: 0.25 on [0.2, 0.8] should emit at 0.35s")

        let afterPose = solved.tracks[0].pose(at: 1.5)
        #expect(afterPose != nil)
        #expect(abs((afterPose?.x ?? 0) - 0.8) < 0.03, "Launched character must persist at x=0.8 instead of snapping back to 0.2")
        #expect(abs((afterPose?.y ?? 0) - 0.2) < 0.03, "Launched character must persist at y=0.2 instead of snapping back to 0.8")
    }

    @Test("Physical actions shatter, dissolve, ignite, freeze, and force.impulse compile and render on Metal")
    func physicalElementalActionsWorkEndToEnd() throws {
        let json = """
        {
          "format": "halo-emoji.recipe",
          "schema": 5,
          "id": "ai.phase4_physical_actions",
          "meta": { "name": "Phase 4 Actions", "origin": "ai" },
          "characters": [
            { "id": "ice", "emoji": "🧊", "at": [0.35, 0.5], "scale": 1.2, "start": 0, "duration": 2.0 },
            { "id": "bomb", "emoji": "💣", "at": [0.65, 0.5], "scale": 1.2, "start": 0, "duration": 2.0 }
          ],
          "actions": [
            { "id": "burn", "kind": "interaction.fx.ignite", "actor": "bomb", "start": 0.0, "duration": 0.5, "intensity": 0.9 },
            { "id": "chill", "kind": "interaction.fx.freeze", "actor": "ice", "start": 0.0, "duration": 0.4, "intensity": 0.85 },
            { "id": "blast", "kind": "interaction.force.impulse", "actors": ["ice", "bomb"], "to": [0.5, 0.5], "start": 0.3, "duration": 0.3, "intensity": 0.9, "distance": 0.12 },
            { "id": "break", "kind": "interaction.fx.shatter", "actor": "ice", "start": 0.45, "duration": 0.9, "intensity": 1.0, "params": { "grid": 4 } },
            { "id": "fade", "kind": "interaction.fx.dissolve", "actor": "bomb", "start": 0.5, "duration": 0.8, "intensity": 0.9 }
          ]
        }
        """
        let data = try #require(json.data(using: .utf8))
        guard case let .success(def) = EffectRecipeReader.readAny(data) else {
            Issue.record("Failed to parse Phase 4 physical action recipe")
            return
        }
        var stage = EffectStage(seed: 12, size: CGSize(width: 390, height: 844))
        def.compose(&stage)

        #expect(stage.script.emojiFragments.count == 16, "4x4 Voronoi/cell shatter should produce 16 UV-clipped emoji fragments")
        #expect(stage.script.pointLights.count == 2, "ignite + freeze should emit 2 dynamic point lights")
        #expect(stage.script.light.contains { $0.material == .volumetricFire })
        #expect(stage.script.front.contains { $0.material == .iceCrystal })

        #if canImport(Metal)
        let compositor = try #require(EffectMetalCompositor.shared)
        let px = try #require(compositor.renderPixels(stage.script, at: 0.72, width: 195, height: 422, scale: 0.5))
        let visible = stride(from: 3, to: px.count, by: 4).filter { px[$0] > 15 }.count
        #expect(visible > 500, "Shattered UV-clipped emoji fragments should render visibly in Metal")
        #endif
    }

    @Test("Recipe-local templates + instances expand compact multi-stage sequences cleanly")
    func templatesAndInstancesExpandDeterministically() throws {
        let json = """
        {
          "format": "halo-emoji.recipe",
          "schema": 5,
          "id": "ai.phase4_templates",
          "meta": { "name": "Phase 4 Templates", "origin": "ai" },
          "characters": [
            { "id": "lead", "emoji": "🧨", "at": [0.5, 0.5], "scale": 1.2, "start": 0, "duration": 2.4 }
          ],
          "templates": {
            "pop": {
              "fx": [
                { "fx": "fx.impact.explosion", "at": [0.5, 0.5], "start": 0.0, "duration": 0.5, "intensity": 0.8, "params": { "flameCount": 4, "sparkCount": 8, "paperCount": 4 } }
              ],
              "washes": {
                "flashes": [{ "t": 0.0, "color": "#fff2cc", "strength": 0.35, "life": 0.09 }],
                "shakes": [{ "t": 0.0, "amplitude": 6, "life": 0.14 }]
              },
              "audio": [{ "t": 0.0, "sound": "pop", "gain": 0.8 }],
              "haptics": [{ "t": 0.0, "kind": "impact", "intensity": 0.7 }]
            }
          },
          "instances": [
            { "template": "pop", "start": 0.3, "at": [0.42, 0.68], "scale": 0.9 },
            { "template": "pop", "start": 0.5, "at": [0.58, 0.58], "scale": 0.95 },
            { "template": "pop", "start": 0.7, "at": [0.45, 0.48], "scale": 1.0 },
            { "template": "pop", "start": 0.9, "at": [0.55, 0.38], "scale": 1.05 },
            { "template": "pop", "start": 1.1, "at": [0.50, 0.30], "scale": 1.2 }
          ]
        }
        """
        let data = try #require(json.data(using: .utf8))
        #expect(data.count < 2048, "5-stage firecracker chain via templates should be <2 KB")
        guard case let .success(def) = EffectRecipeReader.readAny(data) else {
            Issue.record("Failed to parse template recipe")
            return
        }
        var stage = EffectStage(seed: 55, size: CGSize(width: 390, height: 844))
        def.compose(&stage)

        #expect(stage.script.flashes.count == 5)
        #expect(stage.script.shakes.count == 5)
        #expect(stage.script.cues.count == 5)
        #expect(stage.script.haptics.count == 5)
    }

    #if canImport(Metal)
    @Test("2D stage.camera rig (zoom, roll, chromaticAberration) visibly transforms Metal compositor output")
    func cameraRigTransformsMetalOutput() throws {
        let compositor = try #require(EffectMetalCompositor.shared)
        func render(withCamera: Bool) throws -> [UInt8] {
            let camJSON = withCamera ? """
            "camera": {
              "zoom": { "curve": [[0.0, 1.0], [0.4, 1.28, "easeOut"]] },
              "roll": 0.12,
              "chromaticAberration": 0.9
            },
            """ : ""
            let json = """
            {
              "format": "halo-emoji.recipe",
              "schema": 5,
              "id": "ai.phase4_camera",
              "meta": { "name": "Camera Test", "origin": "ai" },
              "stage": {
                \(camJSON)
                "backdrop": { "opacity": 0.3, "color": "#090d1a" }
              },
              "characters": [
                { "id": "hero", "emoji": "💥", "at": [0.5, 0.5], "scale": 1.3, "start": 0, "duration": 1.5 }
              ]
            }
            """
            let data = try #require(json.data(using: .utf8))
            guard case let .success(def) = EffectRecipeReader.readAny(data) else {
                Issue.record("Failed to parse camera recipe")
                throw CancellationError()
            }
            var stage = EffectStage(seed: 1, size: CGSize(width: 390, height: 844))
            def.compose(&stage)
            return try #require(compositor.renderPixels(stage.script, at: 0.4, width: 195, height: 422, scale: 0.5))
        }
        let withCam = try render(withCamera: true)
        let plain = try render(withCamera: false)
        #expect(withCam != plain, "2D camera zoom/roll/chromatic aberration must visibly transform output")
    }
    #endif
}
