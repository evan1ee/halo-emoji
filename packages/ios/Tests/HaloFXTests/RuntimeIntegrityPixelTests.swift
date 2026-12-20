import Foundation
import HaloFXCore
import HaloFXLibrary
import HaloFXVisual
import Testing

#if canImport(Metal)
/// The drawing half of `RuntimeIntegrityTests`: what the plan carries is what the player's backend shows (ADR-0033).
@Suite("Runtime integrity: pixels", .serialized, .enabled(if: EffectMetalCompositor.shared != nil, "needs a GPU"))
struct RuntimeIntegrityPixelTests {
    static let width = 390, height = 844

    /// One frame as luminance (and the raw RGBA), one pixel per design point.
    struct Frame {
        let rgba: [UInt8]
        func rgb(_ x: Int, _ y: Int) -> SIMD3<Double> { let i = (y * RuntimeIntegrityPixelTests.width + x) * 4; return SIMD3(Double(rgba[i]), Double(rgba[i + 1]), Double(rgba[i + 2])) }
        func light(_ x: Double, _ y: Double) -> Double { let c = rgb(Int(x.rounded()), Int(y.rounded())); return (c.x + c.y + c.z) / 3 }
        func sum(_ channel: Int) -> Int { stride(from: channel, to: rgba.count, by: 4).reduce(0) { $0 + Int(rgba[$1]) } }
    }

    static func frame(_ body: String, at time: Double) throws -> Frame {
        let json = #"{"format": "halo-emoji.recipe", "schema": 5, "id": "probe.pixels", "meta": {"name": "Probe", "origin": "ai"}, \#(body)}"#
        let definition = try EffectRecipeReader.readAny(Data(json.utf8)).get()
        var stage = EffectStage(seed: 7, size: CGSize(width: width, height: height))
        definition.compose(&stage)
        let compositor = try #require(EffectMetalCompositor.shared)
        return Frame(rgba: try #require(compositor.renderPixels(stage.script, at: time, width: width, height: height, scale: 1)))
    }

    static func one(_ shape: String, size: Int, _ more: String = "") -> String {
        #""visual": {"layers": [{"shape": "\#(shape)", "layer": "light", "count": 1, "fixedCount": true, "colors": ["\u00234060ff"], "emitter": {"type": "point", "at": [0.5, 0.5]}, "timing": {"delay": 0, "life": 1}, "size": \#(size) \#(more)}]}"#
    }

    @Test("a light's `rim` brightens the outline of an emoji, and the default looks as before")
    func rim() throws {
        func lit(_ rim: String) throws -> Frame {
            try Self.frame(#""characters": [{"id": "a", "emoji": "🗿", "at": [0.5, 0.5], "scale": 2.5, "start": 0, "duration": 2}], "visual": {"lights": [{"at": [0.5, 0.5], "color": "\u0023ff4020", "intensity": 1.5, "radius": 220, "start": 0, "end": 2 \#(rim)}]}"#, at: 1)
        }
        let off = try lit(#", "rim": 0"#), plain = try lit(""), default65 = try lit(#", "rim": 0.65"#), full = try lit(#", "rim": 1"#)
        #expect(plain.rgba == default65.rgba)
        #expect(off.sum(0) + 1000 < plain.sum(0) && plain.sum(0) + 1000 < full.sum(0))
    }

    @Test("a flat ring's glow is round: as bright beside the ring as it is diagonally from it")
    func ringGlow() throws {
        let ring = try Self.frame(Self.one("ring", size: 120), at: 0.3)
        let cx = 195.0, cy = 422.0
        let row = (60...190).map { ring.light(cx + Double($0), cy) }
        let radius = 60 + Double(try #require(row.indices.max { row[$0] < row[$1] }))
        var glow = 0.0
        for away in stride(from: 6.0, through: 40, by: 2) {
            let beside = ring.light(cx + radius + away, cy), diagonal = ring.light(cx + (radius + away) * 0.5.squareRoot(), cy + (radius + away) * 0.5.squareRoot())
            glow = max(glow, diagonal)
            #expect(abs(beside - diagonal) < 9, "\(away) points out: \(beside) beside, \(diagonal) diagonally")
        }
        #expect(glow > 12, "the ring has no glow to clip")
    }

    @Test("a tilted ring is as bright at its joints as between them")
    func tiltedRing() throws {
        let ring = try Self.frame(Self.one("ring", size: 120, #", "modifiers": {"flip": 3}"#), at: 0.3)
        // The long sides run nearly straight down the stage: follow the left one, row by row, through its joints.
        let ridge = (330...514).map { y in (80..<195).map { ring.light(Double($0), Double(y)) } }
        let peak = ridge.map { $0.max() ?? 0 }, spread = ridge.map { $0.reduce(0, +) }
        #expect((peak.min() ?? 0) > 100)
        // Beads made the stroke as wide as its glow for a few rows; a gap would leave it dark.
        let typical = spread.sorted()[spread.count / 2]
        #expect((spread.max() ?? 0) < typical * 1.15 && (spread.min() ?? 0) > typical * 0.85, "\(spread.min() ?? 0)...\(spread.max() ?? 0) around \(typical)")
    }

    @Test("a symmetric ring has no specks where its ends meet, on the stage's centre line", arguments: [("mind_blown", 2.2), ("firework_burst", 1.2), ("firework_burst", 1.5)])
    func ringSeam(effect: String, time: Double) throws {
        // At half size the centre line runs through the middle of a column of pixels, so the joint's tie lands on all of them.
        let size = CGSize(width: Self.width, height: Self.height), w = 195, h = 422
        let script = EffectScript(effect: effect, seed: 42, size: size, variation: .resolve(effect: effect, seed: 42, library: .haloEmoji), in: .haloEmoji)
        let compositor = try #require(EffectMetalCompositor.shared)
        let px = try #require(compositor.renderPixels(script, at: time, width: w, height: h, scale: 0.5))
        func sum(_ x: Int, _ y: Int) -> Int { let i = (y * w + x) * 4; return Int(px[i]) + Int(px[i + 1]) + Int(px[i + 2]) }
        let specks = (2..<(h - 2)).filter { y in
            let sides = [sum(95, y), sum(96, y), sum(98, y), sum(99, y)]
            return sum(97, y) > sides.max()! + 60 || sum(97, y) < sides.min()! - 60
        }
        // A slanted edge crosses the line within two rows; a broken joint follows it for three or more.
        let seams = specks.filter { specks.contains($0 + 1) && specks.contains($0 + 2) }
        #expect(seams.isEmpty, "rows \(specks)")
    }

    @Test("`fx.impact.sparks` shows its colours, and a `bolt` layer draws")
    func coloursAndBolts() throws {
        func sparks(_ color: String) throws -> Frame {
            try Self.frame(#""fx": [{"fx": "fx.impact.sparks", "at": [0.5, 0.5], "start": 0, "duration": 1, "colors": ["\#(color)"]}]"#, at: 0.3)
        }
        let red = try sparks("#ff2010"), blue = try sparks("#1030ff")
        #expect(red.sum(0) > red.sum(2) * 3 / 2)
        #expect(blue.sum(2) > blue.sum(0) * 3 / 2)
        #expect(try Self.frame(Self.one("bolt", size: 160), at: 0.2).sum(2) > 20_000)
    }

    @Test("a followed layer is drawn around the character wherever it is, and in any order of time")
    func layerAnchors() throws {
        func body(_ emitter: String) -> String {
            #"""
            "characters": [{"id": "a", "emoji": "🦊", "at": [0.2, 0.7], "scale": 1, "start": 0, "duration": 3, "enter": {"style": "none"},
                            "keyframes": [{"t": 0, "at": [0.2, 0.7]}, {"t": 2, "at": [0.8, 0.3], "ease": "linear"}]}],
            "visual": {"layers": [{"shape": "spark", "layer": "light", "count": 30, "fixedCount": true, "colors": ["#4060ff"],
                                   "emitter": {"type": "point", \#(emitter)}, "timing": {"delay": [0, 0.1], "life": 2.4}, "size": 9,
                                   "motion": {"type": "orbit", "radius": [60, 80], "spinRate": 3}}]}
            """#
        }
        let attached = body(#""at": {"character": "a"}, "follow": true"#), fixed = body(#""at": [0.2, 0.7]"#)
        /// Blue light within 100 points of where the character is.
        func near(_ frame: Frame, _ t: Double) -> Double {
            let cx = (0.2 + 0.3 * t) * 390, cy = (0.7 - 0.2 * t) * 844
            var sum = 0.0
            for y in 0..<Self.height { for x in 0..<Self.width where hypot(Double(x) - cx, Double(y) - cy) < 100 {
                let c = frame.rgb(x, y)
                sum += max(0, c.z - c.x)
            } }
            return sum
        }
        let times = [0.3, 1, 1.8], frames = try times.map { try Self.frame(attached, at: $0) }
        // The fox starts near the left edge, so part of its ring is off the stage until it has moved in.
        let middle = near(frames[1], 1)
        #expect(middle > 20_000)
        for (frame, t) in zip(frames, times) { #expect(near(frame, t) > middle * 0.5, "the ring is not around the fox at \(t) s") }
        let left = try Self.frame(fixed, at: 1.8)
        #expect(near(left, 1.8) < middle * 0.1, "the same layer at a fixed place stays behind")
        for (frame, t) in zip(frames, times).reversed() {
            let again = try Self.frame(attached, at: t)
            #expect(again.rgba == frame.rgba)
        }
    }

    @Test("a ring attached to a character is drawn around it wherever it is, and in any order of time")
    func sceneAnchors() throws {
        func body(_ at: String) -> String {
            #"""
            "characters": [{"id": "a", "emoji": "🦊", "at": [0.3, 0.7], "scale": 1, "start": 0, "duration": 3, "enter": {"style": "none"},
                            "keyframes": [{"t": 0, "at": [0.3, 0.7]}, {"t": 2, "at": [0.7, 0.3], "ease": "linear"}]}],
            "visual": {"passes": [{"kind": "ring", "at": \#(at), "radius": 80, "width": 6, "strength": 1, "colors": ["\u0023ffffff", "\u0023ffffff"], "start": 0, "end": 3}]}
            """#
        }
        /// Mean light on the circle of radius 80 around where the fox is.
        func onRing(_ frame: Frame, _ t: Double) -> Double {
            let cx = (0.3 + 0.2 * t) * 390, cy = (0.7 - 0.2 * t) * 844
            return (0..<24).map { let a = Double($0) / 24 * 2 * .pi; return frame.light(cx + cos(a) * 80, cy + sin(a) * 80) }.reduce(0, +) / 24
        }
        let times = [0.4, 1, 1.7], attached = body(#"{"character": "a"}"#), frames = try times.map { try Self.frame(attached, at: $0) }
        for (frame, t) in zip(frames, times) { #expect(onRing(frame, t) > 120, "the ring is not around the fox at \(t) s") }
        #expect(onRing(try Self.frame(body("[0.3, 0.7]"), at: 1.7), 1.7) < 40, "the same ring at a fixed place stays behind")
        for (frame, t) in zip(frames, times).reversed() { #expect(try Self.frame(attached, at: t).rgba == frame.rgba) }
    }

    @Test("no swallowed particle is drawn, and the same field without `capture` still shows them")
    func capture() throws {
        func body(_ capture: String) -> String {
            #"""
            "visual": {"forceFields": [{"id": "well", "anchor": [0.5, 0.5], "strength": 1, "attractors": [{"at": [0.5, 0.5], "strength": 900, "radius": 300\#(capture)}]}],
                       "layers": [{"shape": "spark", "layer": "light", "count": 60, "fixedCount": true, "colors": ["\u0023ffffff"], "emitter": {"type": "area", "x": [0.3, 0.7], "y": [0.4, 0.6]},
                                   "timing": {"delay": 0, "life": 3}, "size": 5, "velocity": {"x": [0, 0], "y": [0, 0]}, "forceField": "well"}]}
            """#
        }
        let times = [0.8, 1.4, 2.2]
        func inside(_ body: String) throws -> Double {
            try times.map { t in
                let frame = try Self.frame(body, at: t)
                var sum = 0.0
                for y in -20...20 { for x in -20...20 where x * x + y * y < 400 { sum += frame.light(195 + Double(x), 422 + Double(y)) } }
                return sum
            }.reduce(0, +)
        }
        let open = try inside(body("")), swallowed = try inside(body(#", "capture": 40"#))
        #expect(open > 20_000)
        #expect(swallowed == 0)
    }

    @Test("a child of a child is drawn")
    func generations() throws {
        func body(_ grandchildren: String) -> String {
            #"""
            "visual": {"layers": [{"shape": "spark", "layer": "light", "count": 1, "fixedCount": true, "colors": ["\u0023ffffff"], "emitter": {"type": "point", "at": [0.5, 0.5]},
              "timing": {"delay": 0, "life": 0.4}, "size": 6, "velocity": {"speed": 0, "angle": 0}, "subEmitters": [{"trigger": "onDeath", "count": 8, "shape": "spark", "life": 0.4, "size": 5, "speed": 120\#(grandchildren)}]}]}
            """#
        }
        let more = try Self.frame(body(#", "subEmitters": [{"trigger": "onDeath", "count": 4, "shape": "spark", "life": 0.5, "size": 5, "speed": 60}]"#), at: 1)
        #expect(more.sum(0) > 2000)
        #expect(try Self.frame(body(""), at: 1).sum(0) == 0)
    }

    @Test("merge and split draw one side of the hand-over and then the other")
    func handover() throws {
        func count(_ action: String, _ t: Double) throws -> [Bool] {
            let cast = [("a", 0.2), ("b", 0.8), ("c", 0.5)].map { #"{"id": "\#($0.0)", "emoji": "🟥", "at": [\#($0.1), 0.5], "scale": 0.8, "start": 0, "duration": 4, "enter": {"style": "none"}}"# }.joined(separator: ",")
            let frame = try Self.frame(#""characters": [\#(cast)], "actions": [{"start": 0.5, "duration": 1, \#(action)}]"#, at: t)
            return [0.2, 0.8, 0.5].map { let c = frame.rgb(Int($0 * 390), 422); return c.x > c.z + 60 }
        }
        let merge = #""kind": "interaction.action.merge", "actors": ["a", "b"], "target": "c""#, split = #""kind": "interaction.action.split", "actor": "c", "actors": ["a", "b"]"#
        #expect(try count(merge, 0.3) == [true, true, false] && count(merge, 2) == [false, false, true])
        #expect(try count(split, 0.3) == [false, false, true] && count(split, 2) == [true, true, false])
    }

    @Test("a bloom is filled: a flower covers its disc without holes, and the same frame comes back")
    func filledGrowth() throws {
        let body = #""stage": {"backdrop": {"opacity": 1, "color": "\u0023000000"}}, "visual": {"shapes": [{"shape": "bloom", "at": [0.5, 0.5], "radius": 110, "count": 26, "stagger": 0, "open": {"curve": [[0, 0], [0.5, 0], [1.5, 1]]}, "colors": ["\u0023d81e62", "\u0023ffb3cf"], "life": 3}]}"#
        let late = try Self.frame(body, at: 2), early = try Self.frame(body, at: 0.4)
        #expect(try Self.frame(body, at: 2).rgba == late.rgba)
        func covered(_ f: Frame, _ radius: Double) -> Double {
            var hit = 0, all = 0
            for x in stride(from: -radius, through: radius, by: 4) {
                for y in stride(from: -radius, through: radius, by: 4) where hypot(x, y) <= radius { all += 1; hit += f.light(195 + x, 422 + y) > 40 ? 1 : 0 }
            }
            return Double(hit) / Double(all)
        }
        #expect(covered(late, 80) > 0.97, "no holes between petals")
        #expect(covered(early, 80) < 0.4, "a bud first")
        #expect(late.light(195 + 130, 422) < 8)
    }

    @Test("`combustion` is the layered flame, not the plain one")
    func combustion() throws {
        let plain = try Self.frame(Self.one("flame", size: 60), at: 0.4), layered = try Self.frame(Self.one("flame", size: 60, #", "material": "combustion""#), at: 0.4)
        #expect(layered.sum(0) > 20_000)
        #expect(zip(plain.rgba, layered.rgba).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) } > 200_000)
    }
}
#endif
