import Foundation
import HaloFXCore
import Testing

/// `module.shapes.bloom` and `.unfold`: filled blades that open (registry 23).
@Suite("Filled growth")
struct BladeTests {
    typealias Blade = EffectScript.Particle.Blade

    static func blades(_ fields: String) throws -> [EffectScript.Particle] {
        try SceneAnchorTests.script(#""shapes": [ { \#(fields) } ]"#).back.filter { $0.kind == .blade }
    }

    /// Mean distance of the tips from their hinge.
    static func reach(_ blades: [EffectScript.Particle], _ t: Double) -> Double {
        blades.compactMap { p in p.blade.map { let q = $0.pose(at: t, age: t - p.delay).tip; return hypot(q.x, q.y) } }.reduce(0, +) / Double(max(blades.count, 1))
    }

    @Test("a bloom opens along its curve, and closes again")
    func opens() throws {
        let b = try Self.blades(#""shape": "bloom", "count": 20, "stagger": 0, "open": {"curve": [[0, 0], [1, 1], [2, 0]]}, "life": 3"#)
        #expect(b.count == 20)
        let sizes = [0.4, 0.6, 0.8, 1.0].map { Self.reach(b, $0) }
        #expect(zip(sizes, sizes.dropFirst()).allSatisfy { $0 < $1 })
        #expect(abs(Self.reach(b, 0.5) - Self.reach(b, 1.5)) < 1e-6, "the same openness is the same flower")
        #expect(Self.reach(b, 2.2) < sizes[0])
    }

    @Test("`whorls` sets even rings, and the spiral never repeats a direction")
    func arrangement() throws {
        func around(_ p: EffectScript.Particle) -> Double { if case let .bloom(a, _, _)? = p.blade?.hinge { a } else { .nan } }
        let star = try Self.blades(#""shape": "bloom", "blade": "crystal", "whorls": 1, "count": 6, "life": 2"#).map(around).sorted()
        for (a, b) in zip(star, star.dropFirst()) { #expect(abs(b - a - .pi / 3) < 1e-9) }
        #expect(Set(try Self.blades(#""shape": "bloom", "count": 34, "life": 2"#).map { (around($0) * 1000).rounded() }).count == 34)
    }

    @Test("a mirrored unfold is the same on both sides at every moment, beating or not")
    func mirror() throws {
        let b = try Self.blades(#""shape": "unfold", "mirror": true, "count": 9, "flap": 0.4, "life": 3"#)
        #expect(b.count == 18)
        for t in stride(from: 0.05, to: 3, by: 0.05) {
            for k in stride(from: 0, to: b.count, by: 2) {
                let l = try #require(b[k].blade).pose(at: t, age: t).tip, r = try #require(b[k + 1].blade).pose(at: t, age: t).tip
                #expect(abs(l.x + r.x) < 1e-6 && abs(l.y - r.y) < 1e-6)
            }
        }
    }

    @Test("the angles are the ones asked for: from `angle`, over `spread`")
    func angles() throws {
        let b = try Self.blades(#""shape": "unfold", "blade": "panel", "count": 5, "angle": -2, "spread": 1, "open": 1, "life": 2"#)
        let headings = try b.map { p in let q = try #require(p.blade).pose(at: 1, age: 1).tip; return atan2(q.y, q.x) }.sorted()
        for (h, want) in zip(headings, [-2, -1.75, -1.5, -1.25, -1]) { #expect(abs(h - want) < 1e-9) }
    }

    @Test("wings stay within a point of the character they are on")
    func follows() throws {
        let script = try SceneAnchorTests.script(#""shapes": [ { "shape": "unfold", "at": { "character": "hero" }, "mirror": true, "delay": 0.2, "life": 2.6 } ]"#)
        let p = try #require(script.back.first { $0.kind == .blade })
        for k in 0...400 {
            let t = 0.2 + 2.6 * Double(k) / 400
            #expect(SceneAnchorTests.gap(p.position(at: t - 0.2), try SceneAnchorTests.hero(script, t)) < 1)
        }
    }

    @Test("no pose is ever broken, and nothing jumps between frames", arguments: ["bloom", "unfold"])
    func smooth(_ shape: String) throws {
        for blade in Blade.Form.allCases {
            let b = try Self.blades(#""shape": "\#(shape)", "blade": "\#(blade.rawValue)", "flap": 0.3, "life": 3"#)
            for p in b {
                let form = try #require(p.blade)
                var last: CGPoint?
                for k in 0...720 {
                    let pose = form.pose(at: Double(k) / 240, age: Double(k) / 240)
                    #expect(pose.tip.x.isFinite && pose.tip.y.isFinite && pose.halfBreadth.isFinite && pose.halfBreadth >= 0)
                    if let last { #expect(hypot(pose.tip.x - last.x, pose.tip.y - last.y) < form.length * 0.12) }
                    last = pose.tip
                }
            }
        }
    }

    @Test("one seed makes one flower; low power and a variation keep every petal")
    func steady() throws {
        let fields = #""shape": "bloom", "count": 30, "life": 2"#
        #expect(try Self.blades(fields).map(\.blade) == Self.blades(fields).map(\.blade))
        #expect((0..<64).allSatisfy { EffectScript.keeps(.blade, index: $0, density: 0.1) })
        #expect(!EffectScript.thinnable.contains(.blade))
    }

    @Test("fields the shape would ignore are refused, as in the JavaScript validator")
    func refused() throws {
        #expect(try SceneAnchorTests.problems(#""shapes": [ { "shape": "bloom", "mirror": true, "life": 1 } ]"#).contains { $0.contains("/visual/shapes/0/mirror") && $0.contains("S5") })
        #expect(try SceneAnchorTests.problems(#""shapes": [ { "shape": "unfold", "tilt": 1, "life": 1 } ]"#).contains { $0.contains("/visual/shapes/0/tilt") })
        #expect(try SceneAnchorTests.problems(##""shapes": [ { "shape": "bloom", "colors": ["#ff0000", "#00ff00", "#0000ff"], "life": 1 } ]"##).contains { $0.contains("/visual/shapes/0/colors") })
        #expect(try SceneAnchorTests.problems(#""shapes": [ { "shape": "bloom", "open": {"ref": "nothing"}, "life": 1 } ]"#).contains { $0.contains("/visual/shapes/0/open") })
    }
}
