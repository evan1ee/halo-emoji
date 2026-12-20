import Foundation
import HaloFXCore
import Testing

/// `visual.capture`: attractors that consume what reaches them (registry 22).
@Suite("Fields that consume particles")
struct CaptureTests {
    static func compile(_ visual: String, seed: UInt64 = 4) throws -> EffectScript {
        var stage = EffectStage(seed: seed, size: SceneAnchorTests.size)
        try SceneAnchorTests.read(visual).get().compile(into: &stage)
        return stage.script
    }

    static func layer(_ extra: String = "", count: Int = 60) -> String {
        """
        { "shape": "spark", "layer": "light", "count": \(count), "fixedCount": true, "colors": ["#ffd040"],
          "emitter": { "type": "area", "x": [0.1, 0.9], "y": [0.2, 0.8] }, "timing": { "delay": [0, 0.5], "life": [2, 2.4] }, "size": [4, 6] \(extra) }
        """
    }

    static func field(_ capture: String, anchor: String = "", strength: String = "1") -> String {
        #""forceFields": [ { "id": "hole", \#(anchor) "strength": \#(strength), "attractors": [ { "at": [0.5, 0.5], "strength": 1600, "radius": 200 \#(capture) } ] } ]"#
    }

    @Test("nothing captured is drawn inside the radius, at any moment, around a fixed or a moving centre", arguments: [false, true])
    func nothingInside(moving: Bool) throws {
        let anchor = moving ? #""anchor": { "character": "hero" },"# : ""
        let script = try Self.compile(#""layers": [ \#(Self.layer(#", "forceField": "hole""#)) ], \#(Self.field(#", "capture": 40"#, anchor: anchor))"#)
        let taken = script.light.filter { $0.captured != nil }
        #expect(taken.count > 20)
        for p in script.light {
            for k in 0...400 {
                let age = p.life * Double(k) / 400, at = p.position(at: age)
                let centre = moving ? try SceneAnchorTests.hero(script, p.delay + age) : CGPoint(x: 195, y: 422)
                #expect(SceneAnchorTests.gap(at, centre) > 39.9)
            }
        }
        for p in taken {
            let end = p.delay + p.life
            let centre = moving ? try SceneAnchorTests.hero(script, end) : CGPoint(x: 195, y: 422)
            #expect(abs(SceneAnchorTests.gap(p.position(at: p.life), centre) - 40) < 0.5, "a life ends at the edge, not short of it")
        }
    }

    @Test("up to its capture a particle flies exactly as it would have")
    func samePath() throws {
        let free = try Self.compile(#""layers": [ \#(Self.layer(#", "forceField": "hole""#)) ], \#(Self.field(""))"#)
        let eaten = try Self.compile(#""layers": [ \#(Self.layer(#", "forceField": "hole""#)) ], \#(Self.field(#", "capture": 1"#))"#)
        for p in eaten.light {
            let twin = try #require(free.light.first { $0.origin == p.origin && $0.delay == p.delay })
            for k in 0...50 { #expect(SceneAnchorTests.gap(p.position(at: p.life * Double(k) / 50), twin.position(at: p.life * Double(k) / 50)) < 1e-3) }
        }
    }

    @Test("a field whose strength is 0 takes nothing, and what is born inside is never seen")
    func edges() throws {
        let off = try Self.compile(#""layers": [ \#(Self.layer(#", "forceField": "hole""#)) ], \#(Self.field(#", "capture": 60"#, strength: "0"))"#)
        #expect(off.light.count == 60 && off.light.allSatisfy { $0.captured == nil })
        let all = try Self.compile(#""layers": [ \#(Self.layer(#", "forceField": "hole""#)) ], \#(Self.field(#", "capture": 900"#))"#)
        #expect(all.light.isEmpty)
    }

    @Test("only a captured particle leaves `onCapture` children, born where and when it was taken")
    func children() throws {
        let sub = #", "forceField": "hole", "subEmitters": [ { "trigger": "onCapture", "count": 2, "shape": "star", "layer": "front" } ]"#
        let script = try Self.compile(#""layers": [ \#(Self.layer(sub)) ], \#(Self.field(#", "capture": 40"#))"#)
        let taken = script.light.filter { $0.captured != nil }
        #expect(!taken.isEmpty && taken.count < script.light.count + 1)
        #expect(script.front.count == taken.count * 2)
        for child in script.front {
            #expect(taken.contains { abs($0.delay + $0.life - child.delay) < 1e-9 && SceneAnchorTests.gap($0.position(at: $0.life), child.origin) < 1e-6 })
        }
        guard case let .failure(refusal) = try SceneAnchorTests.read(#""layers": [ \#(Self.layer(sub)) ], \#(Self.field(""))"#) else { Issue.record("not refused"); return }
        #expect(refusal.problems.contains { $0.contains("onCapture") })
    }

    @Test("`visual.fields` consumes too")
    func fieldsBlock() throws {
        let script = try Self.compile(#""fields": [ { "layer": \#(Self.layer()), "attractors": [ { "at": [0.5, 0.5], "strength": 1600, "radius": 200, "capture": 40 } ] } ]"#)
        #expect(script.light.contains { $0.captured?.attractor == 0 })
    }
}
