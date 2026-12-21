import Foundation
import HaloFXAudio
import HaloFXCore
import HaloFXTestSupport
import Testing

/// Colliders, reassembly, masks, depth, liquid, moving sound and touch curves (registry 24, ADR-0037): each rule on its own,
/// and then together. Positions are read from the plan, so nothing here depends on how it is drawn.
@Suite("Scene capabilities")
struct SceneCapabilityTests {
    static let size = CGSize(width: 390, height: 844)

    static func script(_ body: String, seed: UInt64 = 9) throws -> EffectScript {
        let json = #"{"format": "halo-emoji.recipe", "schema": 5, "id": "probe.scene", "meta": {"name": "Probe", "origin": "ai"}, \#(body)}"#
        var stage = EffectStage(seed: seed, size: size)
        try EffectRecipeReader.readAny(Data(json.utf8)).get().compose(&stage)
        return stage.script
    }

    static func particles(_ s: EffectScript) -> [EffectScript.Particle] { s.back + s.light + s.front }

    static func rain(_ collider: String, more: String = "", characters: String = "") -> String {
        #"""
        \#(characters)"visual": {"colliders": [\#(collider)], "layers": [{"shape": "drop", "layer": "front", "colors": ["\#u{23}a0d0ff"], "count": 60, "fixedCount": true, "emitter": {"type": "area", "x": [0.2, 0.8], "y": [0.1, 0.2]},
          "timing": {"delay": [0, 0.6], "life": 1.8}, "size": 6, "velocity": {"y": [200, 300]}, "forces": {"gravity": 700}, "collides": ["wall"] \#(more)}]}
        """#
    }

    static let walker = #""characters": [{"id": "hero", "emoji": "🦊", "at": [0.2, 0.6], "start": 0, "duration": 2.8, "keyframes": [{"t": 0}, {"t": 2.4, "at": [0.8, 0.6], "ease": "linear"}]}], "#

    // MARK: Colliders

    @Test("nothing passes into a circle, a capsule or a slope", arguments: [
        #"{"id": "wall", "kind": "circle", "at": [0.5, 0.6], "radius": 70}"#,
        #"{"id": "wall", "kind": "capsule", "at": [0.2, 0.55], "to": [0.7, 0.7], "radius": 18, "bounce": 0.9}"#,
        #"{"id": "wall", "kind": "slope", "at": [0.5, 0.6], "angle": 0.4, "bounce": 0}"#,
    ])
    func solid(collider: String) throws {
        let drops = Self.particles(try Self.script(Self.rain(collider)))
        #expect(drops.count == 60)
        var struck = 0
        for p in drops {
            if !p.hits.isEmpty { struck += 1 }
            for k in 0...180 where Double(k) / 100 < p.life {
                let q = p.position(at: Double(k) / 100)
                let inside: Double = if collider.contains("circle") {
                    70 - hypot(q.x - 195, q.y - 506.4)
                } else if collider.contains("slope") {
                    (q.y - 506.4) * cos(0.4) - (q.x - 195) * sin(0.4)
                } else {
                    18 - Self.gap(q, CGPoint(x: 78, y: 464.2), CGPoint(x: 273, y: 590.8))
                }
                #expect(inside < 2.5, "\(inside) points inside at \(k)")
            }
        }
        #expect(struck > 12)
    }

    static func gap(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Double {
        let ex = b.x - a.x, ey = b.y - a.y, h = min(max(((p.x - a.x) * ex + (p.y - a.y) * ey) / (ex * ex + ey * ey), 0), 1)
        return hypot(p.x - a.x - ex * h, p.y - a.y - ey * h)
    }

    @Test("a collider on a character goes with it, and only while it is there")
    func following() throws {
        let body = { (more: String) in Self.rain(#"{"id": "wall", "kind": "circle", "at": {"character": "hero"}, "radius": 60 \#(more)}"#, characters: Self.walker) }
        let script = try Self.script(body("")), drops = Self.particles(script)
        let hero = try #require(script.characters.first)
        for p in drops { for k in 0...170 {
            let age = Double(k) / 100, t = p.delay + age
            guard age < p.life, t < 2.3, let pose = hero.pose(at: t) else { continue }
            let q = p.position(at: age)
            #expect(hypot(q.x - pose.x * 390, q.y - pose.y * 844) > 56.5)
        } }
        func hits(_ s: EffectScript) -> [Double] { Self.particles(s).flatMap { p in p.hits.map { p.delay + $0.age } } }
        #expect(!hits(script).isEmpty)
        let late = try hits(Self.script(body(#", "start": 1.2"#)))
        #expect(!late.isEmpty && late.allSatisfy { $0 >= 1.2 - 1e-6 })
    }

    @Test("`absorb` ends a particle on the surface")
    func absorb() throws {
        for p in Self.particles(try Self.script(Self.rain(#"{"id": "wall", "kind": "slope", "at": [0.5, 0.6], "absorb": true}"#))) {
            let end = p.position(at: p.life)
            #expect(abs(end.y - 506.4) < 3 && p.life < 1.8)
        }
    }

    @Test("a bounce throws children where it landed, and the first one sets its event off")
    func landings() throws {
        let body = Self.rain(#"{"id": "wall", "kind": "slope", "at": [0.5, 0.6], "emits": "hit"}"#, more: #", "subEmitters": [{"trigger": "onBounce", "count": 3, "shape": "star", "layer": "front", "size": 4, "speed": [10, 20], "life": 0.3}]"#)
            + #", "audio": {"tracks": [{"events": [{"t": {"on": "hit"}, "sound": "pop"}]}]}"#
        let s = try Self.script(body), all = Self.particles(s), stars = all.filter { $0.kind == .star }
        #expect(!stars.isEmpty)
        for star in stars { #expect(abs(star.position(at: 0).y - 506.4) < 5) }
        let first = try #require(all.filter { $0.kind == .drop }.compactMap { p in p.hits.first.map { p.delay + $0.age } }.min())
        #expect(abs(try #require(s.cues.first).time - first) < 0.02)
    }

    // MARK: Reassembly

    static func assemble(_ extra: String = "") -> String {
        #""characters": [{"id": "a", "emoji": "🐉", "at": [0.3, 0.4], "scale": 2, "start": 0, "duration": 2.8, "enter": {"style": "none"}}, {"id": "b", "emoji": "🥚", "at": [0.6, 0.5], "scale": 2, "start": 0, "duration": 2.8, "enter": {"style": "none"}}], "actions": [{"id": "build", "kind": "interaction.fx.assemble", "actor": "b", "start": 0.6, "duration": 1 \#(extra)}]"#
    }

    @Test("pieces arrive on the character exactly when it appears, and there is never both or neither")
    func reassembly() throws {
        for extra in ["", #", "from": "a""#] {
            let s = try Self.script(Self.assemble(extra))
            let b = try #require(s.characters.first { $0.id == "b" })
            let arriving = s.emojiFragments.filter { $0.assembly?.leave == false }
            #expect(!arriving.isEmpty)
            #expect((b.pose(at: 1)?.opacity ?? 0) < 0.01, "hidden while it is in pieces")
            #expect((b.pose(at: 1.7)?.opacity ?? 0) > 0.99)
            for f in arriving {
                let a = try #require(f.assembly), end = f.state(at: a.arrive), start = f.state(at: 0)
                #expect(hypot(end.center.x - f.position(at: 0).x, end.center.y - f.position(at: 0).y) < 1e-9)
                #expect(abs(end.rotation - f.rotation) < 1e-9 && end.opacity > 0.999)
                #expect(extra.isEmpty ? start.opacity < 0.01 : start.opacity <= 1)
                #expect(abs(f.delay + a.arrive - 1.6) < 0.35)
            }
            if !extra.isEmpty {
                let leaving = s.emojiFragments.filter { $0.assembly?.leave == true }
                #expect(leaving.count > 3 && leaving.allSatisfy { $0.emoji == "🐉" })
                for f in leaving { #expect(hypot(f.state(at: 0).center.x - 117, f.state(at: 0).center.y - 337.6) < 140, "starts on the dragon") }
                #expect((s.characters.first { $0.id == "a" }?.pose(at: 1.2)?.opacity ?? 0) < 0.01)
            }
        }
    }

    @Test("what `shatter` breaks, `assemble` makes whole again")
    func healed() throws {
        let s = try Self.script(#""characters": [{"id": "a", "emoji": "🏺", "at": [0.5, 0.5], "start": 0, "duration": 2.8, "enter": {"style": "none"}}], "actions": [{"kind": "interaction.fx.shatter", "actor": "a", "start": 0.4, "duration": 0.6}, {"kind": "interaction.fx.assemble", "actor": "a", "start": 1.2, "duration": 0.8}]"#)
        let a = try #require(s.characters.first)
        #expect([0.2, 2.2].allSatisfy { (a.pose(at: $0)?.opacity ?? 0) > 0.99 })
        #expect([0.8, 1.1, 1.6].allSatisfy { (a.pose(at: $0)?.opacity ?? 0) < 0.01 })
    }

    // MARK: Masks and depth

    @Test("each mask keeps the side it should, softly, only while it lasts, and where its character is")
    func masks() throws {
        func mask(_ fields: String) throws -> EffectScript.Mask {
            try #require(try Self.script(Self.walker + #""visual": {"masks": [{"id": "m", \#(fields)}], "layers": [{"shape": "spark", "layer": "light", "colors": ["\#u{23}a0d0ff"], "count": 2, "emitter": {"type": "point", "at": [0.5, 0.5]}, "timing": {"delay": 0, "life": 1}, "size": 4, "mask": "m"}]}"#).masks.first)
        }
        func left(_ m: EffectScript.Mask, _ x: Double, _ y: Double, _ t: Double = 0.5) -> Double { m.cut(at: t)?.coverage(CGPoint(x: x, y: y)) ?? 1 }
        let circle = try mask(#""kind": "circle", "at": [0.5, 0.5], "radius": 50, "soft": 20, "start": 0.2, "end": 1"#)
        #expect(left(circle, 195, 422) == 1 && left(circle, 260, 422) == 0 && abs(left(circle, 245, 422) - 0.5) < 1e-9)
        #expect(circle.cut(at: 0.1) == nil && circle.cut(at: 1.1) == nil)
        let outside = try mask(#""kind": "circle", "at": [0.5, 0.5], "radius": 50, "keep": "outside""#)
        #expect(left(outside, 195, 422) == 0 && left(outside, 260, 422) == 1)
        let ring = try mask(#""kind": "ring", "at": [0.5, 0.5], "radius": 50, "width": 20"#)
        #expect(left(ring, 195, 422) == 0 && left(ring, 245, 422) == 1 && left(ring, 262, 422) == 0)
        let wipe = try mask(#""kind": "edge", "at": [0, 0.5], "radius": {"curve": [[0, 0], [1, 390]]}"#)
        #expect(left(wipe, 100, 100, 0.2) == 1 && left(wipe, 60, 100, 0.2) == 0 && left(wipe, 100, 100, 0.5) == 0)
        let path = try mask(#""kind": "path", "at": [0.5, 0.5], "radius": 100, "points": [[0, -1], [1, 1], [0, 0.2], [-1, 1]]"#)
        #expect(left(path, 195, 400) == 1 && left(path, 195, 490) == 0, "a path may be concave")
        let carried = try mask(#""kind": "circle", "at": {"character": "hero"}, "radius": 40"#)
        for t in [0.3, 1.2, 2.2] { #expect(left(carried, (0.2 + 0.25 * t) * 390, 506.4, t) == 1 && left(carried, (0.2 + 0.25 * t) * 390 + 60, 506.4, t) == 0) }
    }

    @Test("the camera moves near things more than far ones, and the stage plane exactly as before")
    func depth() throws {
        let s = try Self.script(#""stage": {"camera": {"zoom": 1.5, "panX": 0.1, "depth": 1}}, "characters": [{"id": "a", "emoji": "🦌", "at": [0.5, 0.5], "start": 0, "duration": 2, "depth": 0.9}]"#)
        let p = try #require(EffectScript.Parallax(s.camera, at: 1, size: Self.size))
        #expect(s.characters.first?.planeDepth == 0.9)
        let plane = p.place(0.5)
        #expect(abs(plane.scale - 1) < 1e-12 && hypot(plane.offset.dx, plane.offset.dy) < 1e-9)
        let scales = [0, 0.25, 0.5, 0.75, 1].map { p.place($0).scale }
        #expect(zip(scales, scales.dropFirst()).allSatisfy { $0 < $1 })
        let flat = try Self.script(#""stage": {"camera": {"zoom": 1.5}}, "characters": [{"id": "a", "emoji": "🦌", "at": [0.5, 0.5], "start": 0, "duration": 2}]"#)
        #expect(EffectScript.Parallax(flat.camera, at: 1, size: Self.size) == nil && flat.characters.first?.planeDepth == nil)
    }

    // MARK: Liquid

    static func pool(_ more: String = "", _ before: String = "") -> String {
        #"\#(before)"liquids": [{"colors": ["\#u{23}1060d0"], "surface": {"level": 0.7}, "blobs": {"count": 20, "at": [0.5, 0.3], "speed": [0, 60], "size": [6, 10], "start": 0.1, "over": 0.5} \#(more)}]"#
    }

    @Test("drops that fall in end at the surface and strike waves there, which calm down")
    func liquid() throws {
        let l = try #require(try Self.script(#""visual": {\#(Self.pool())}"#).liquids.first)
        #expect(l.blobs.count == 20 && !l.ripples.isEmpty)
        for i in l.blobs.indices {
            // It goes under for 0.14 s and is gone.
            let p = l.blobs[i], entry = p.position(at: p.life - 0.14)
            let top = try #require(l.top(at: entry.x, p.delay + p.life - 0.14))
            #expect(abs(entry.y - top) < 12 && p.life < 1.5, "ends at the water: \(entry.y), \(top)")
            #expect(l.drop(i, at: p.delay + p.life + 0.01) == nil)
        }
        let hit = try #require(l.ripples.map(\.time).max())
        func swing(_ t: Double) -> Double { stride(from: 0.0, through: 390, by: 3).map { abs(l.wave(at: $0, t)) }.max() ?? 0 }
        #expect(swing(hit + 0.15) > swing(hit + 2) && swing(hit + 3.9) < 5)
    }

    @Test("a show of nothing but liquid lasts as long as its drops, or until it is told to end")
    func length() throws {
        func show(_ more: String) throws -> EffectScript {
            let json = #"{"format": "halo-emoji.recipe", "schema": 5, "id": "probe.wet", "meta": {"name": "Probe", "origin": "ai"}, "visual": {\#(Self.pool(more))}}"#
            let library = EffectLibrary(definitions: [try EffectRecipeReader.readAny(Data(json.utf8)).get()])
            return EffectScript(effect: "probe.wet", seed: 4, size: Self.size, in: library)
        }
        let s = try show("")
        #expect(abs(s.duration - (s.liquids[0].blobs.map { $0.delay + $0.life }.max() ?? 0)) < 1e-9 && s.duration > 0.8)
        #expect(try show(#", "end": 2.2"#).duration == 2.2)
    }

    @Test("a wave starts where it is struck and goes outward both ways at one speed")
    func ripples() throws {
        func calm(_ impacts: String) throws -> EffectScript.Liquid {
            try #require(try Self.script(#""visual": {"liquids": [{"colors": ["\#u{23}1060d0"], "surface": {"level": 0.7, "amplitude": 0} \#(impacts)}]}, "characters": [{"id": "a", "emoji": "🦆", "at": [0.5, 0.5], "start": 0, "duration": 2.8}]"#).liquids.first)
        }
        let still = try calm(""), struck = try calm(#", "impacts": [{"t": 0.5, "at": [0.5, 0.7], "strength": 30}]"#)
        for x in stride(from: 0.0, through: 390, by: 10) { #expect(still.wave(at: x, 1) == 0 && struck.wave(at: x, 0.5) == 0) }
        #expect(abs(struck.wave(at: 195, 0.6)) > 3 && struck.wave(at: 380, 0.6) == 0)
        for d in [20.0, 60, 100] { #expect(abs(struck.wave(at: 195 + d, 1) - struck.wave(at: 195 - d, 1)) < 1e-9) }
        #expect(abs(struck.wave(at: 380, 1.6)) > 0.01)
    }

    // MARK: Sound and touch

    static func humming(_ curves: String, _ more: String = "", track: String = "") -> String {
        #""characters": [{"id": "hero", "emoji": "🚀", "at": [0, 0.5], "start": 0, "duration": 2.4, "enter": {"style": "none"}, "keyframes": [{"t": 0}, {"t": 2, "at": [1, 0.5], "ease": "linear"}]}], "audio": {\#(more)"tracks": [{"role": "ambient", "events": [{"t": 0.1, "sound": "fire", "gain": 0.6, "loop": {"until": 2} \#(curves)}]} \#(track)]}"#
    }

    static func loudness(_ c: [Float], _ from: Double, _ to: Double) -> Double {
        let part = c[Int(from * EffectSynth.sampleRate)..<Int(to * EffectSynth.sampleRate)]
        return (part.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(part.count)).squareRoot()
    }

    static func render(_ s: EffectScript) -> EffectSynth.Channels { EffectSynth.render(s.cues, duration: 2.5, space: s.acousticSpace) }

    @Test("a sound crosses with its character, swells by its curve, and darkens under a low cutoff")
    func motion() throws {
        let pass = Self.render(try Self.script(Self.humming(#", "at": {"character": "hero"}"#)))
        #expect(Self.loudness(pass.left, 0.2, 0.5) > Self.loudness(pass.right, 0.2, 0.5) * 1.8)
        #expect(Self.loudness(pass.right, 1.6, 1.9) > Self.loudness(pass.left, 1.6, 1.9) * 1.8)
        let swell = Self.render(try Self.script(Self.humming(#", "curves": {"gain": {"curve": [[0.1, 0.1], [2, 1]]}}"#)))
        let even = Self.render(try Self.script(Self.humming("")))
        func rise(_ c: EffectSynth.Channels) -> Double { Self.loudness(c.left, 1.6, 1.9) / Self.loudness(c.left, 0.2, 0.5) }
        #expect(rise(swell) > rise(even) * 2.5)
        /// Change from sample to sample against loudness: brighter sound, larger share.
        func brightness(_ s: EffectScript) -> Double {
            let l = Self.render(s).left
            return Self.loudness(zip(l, l.dropFirst()).map { $1 - $0 }, 0.5, 1.8) / Self.loudness(l, 0.5, 1.8)
        }
        let open = brightness(try Self.script(Self.humming(#", "curves": {"cutoff": 12000}"#))), dark = brightness(try Self.script(Self.humming(#", "curves": {"cutoff": 300}"#)))
        #expect(dark < open * 0.5)
    }

    @Test("a looped sound lasts as long at any pitch, and no curve clicks")
    func pitch() throws {
        for curve in ["0.5", "2", #"{"curve": [[0.1, 2], [1, 0.5]]}"#] {
            let c = Self.render(try Self.script(Self.humming(#", "curves": {"pitch": \#(curve)}"#))).left
            #expect(Self.loudness(c, 1.7, 1.95) > 0.002 && Self.loudness(c, 1.7, 1.95) < 1, "silent before its end at \(curve)")
        }
        let plain = Self.render(try Self.script(Self.humming(""))).left
        let moved = Self.render(try Self.script(Self.humming(#", "curves": {"gain": {"curve": [[0.1, 0], [0.5, 1], [0.6, 0], [1.5, 1]]}, "pan": {"curve": [[0.1, 0], [2, 1]]}}"#))).left
        func jump(_ c: [Float]) -> Float { zip(c, c.dropFirst()).map { abs($1 - $0) }.max() ?? 0 }
        #expect(jump(moved) <= jump(plain) * 1.6)
    }

    @Test("impacts push the rest of the mix down, never themselves, and it comes back")
    func ducking() throws {
        let blow = #", {"role": "impact", "events": [{"t": 1, "sound": "boom"}]}"#
        let s = try Self.script(Self.humming("", #""duck": {"amount": 0.8, "release": 0.4}, "#, track: blow))
        let duck = try #require(s.cues.first { $0.kind == .fire }?.changes?.duck)
        #expect(s.cues.first { $0.kind == .boom }?.changes == nil)
        #expect(abs(duck.gain(at: 1.05) - 0.2) < 1e-9 && duck.gain(at: 0.5) == 1 && duck.gain(at: 1.6) == 1)
        #expect(duck.gain(at: 1.2) > 0.2 && duck.gain(at: 1.2) < 1)
        #expect(try Self.script(Self.humming("", track: blow)).cues.allSatisfy { $0.changes == nil }, "without `duck` nothing moves aside")
    }

    @Test("touch follows its curve in lists Core Haptics can take, joined end to end")
    func touch() throws {
        let s = try Self.script(#""characters": [{"id": "a", "emoji": "🐱", "at": [0.5, 0.5], "start": 0, "duration": 2}], "haptics": {"tracks": [{"events": [{"t": 0.4, "kind": "rumble", "intensity": 0.8, "duration": 1.2, "curves": {"intensity": {"curve": [[0.4, 0.1], [1, 1], [1.6, 0.2]]}}}]}]}"#)
        let touch = try #require(s.haptics.first), curve = try #require(touch.feel?.intensity)
        #expect(touch.feel?.sharpness == nil)
        let pieces = EffectScript.Haptic.Feel.pieces(curve, start: touch.time, duration: touch.duration)
        #expect(pieces.allSatisfy { (2...EffectScript.Haptic.Feel.pointsPerCurve).contains($0.count) })
        for (a, b) in zip(pieces, pieces.dropFirst()) { #expect(a.last?.t == b.first?.t && a.last?.value == b.first?.value) }
        #expect(pieces.first?.first?.t == 0 && abs((pieces.last?.last?.t ?? 0) - touch.duration) < 1e-9)
        for p in pieces.joined() { #expect(abs(p.value - curve.value(at: 0.4 + p.t)) < 1e-9 && (0...1).contains(p.value)) }
    }

    // MARK: Together

    @Test("liquid poured over a moving character runs off it, into the pool below")
    func pouredOver() throws {
        let s = try Self.script(Self.walker + #""visual": {\#(Self.pool(#", "collides": ["shell"]"#, #""colliders": [{"id": "shell", "kind": "circle", "at": {"character": "hero"}, "radius": 45}], "#))}"#.replacingOccurrences(of: "[0.5, 0.3]", with: "[0.4, 0.3]"))
        let l = try #require(s.liquids.first), hero = try #require(s.characters.first)
        var near = 0
        for p in l.blobs {
            near += (!p.hits.isEmpty) ? 1 : 0
            for k in stride(from: 0.0, to: p.life, by: 0.01) where p.delay + k < 2.3 {
                let q = p.position(at: k), pose = try #require(hero.pose(at: p.delay + k))
                #expect(hypot(q.x - pose.x * 390, q.y - pose.y * 844) > 42)
            }
        }
        #expect(near > 4)
        #expect(!l.ripples.isEmpty)
    }

    @Test("pieces, shadows and effects are cut and placed like the character they came from")
    func cutTogether() throws {
        let s = try Self.script(#""stage": {"camera": {"zoom": 1.4, "depth": 1}}, "characters": [{"id": "a", "emoji": "🐉", "at": [0.5, 0.5], "start": 0, "duration": 2.5, "depth": 0.8, "mask": "m"}], "visual": {"masks": [{"id": "m", "kind": "circle", "at": {"character": "a"}, "radius": 60}]}, "actions": [{"kind": "interaction.fx.shatter", "actor": "a", "start": 0.4, "duration": 0.5}, {"kind": "interaction.fx.assemble", "actor": "a", "start": 1, "duration": 0.8}]"#)
        #expect(s.characters.first?.maskIndex == 0 && s.masks.first?.planeDepth == 0.8)
        #expect(!s.emojiFragments.isEmpty && s.emojiFragments.allSatisfy { $0.maskIndex == 0 && $0.planeDepth == 0.8 })
    }

    @Test("a sound that follows a character also makes room for impacts, and touch keeps step with it")
    func sensesTogether() throws {
        let curve = #"{"curve": [[0.1, 0.1], [1, 1], [2, 0.1]]}"#
        let body = Self.humming(#", "at": {"character": "hero"}, "curves": {"gain": \#(curve)}"#, #""duck": {}, "#, track: #", {"role": "impact", "events": [{"t": 1.4, "sound": "boom"}]}"#)
            + #", "haptics": {"tracks": [{"events": [{"t": 0.1, "kind": "rumble", "intensity": 0.5, "duration": 1.9, "curves": {"intensity": \#(curve)}}]}]}"#
        let s = try Self.script(body), changes = try #require(s.cues.first { $0.kind == .fire }?.changes), feel = try #require(s.haptics.first?.feel)
        #expect(changes.pan != nil && changes.duck?.times == [1.4])
        for t in stride(from: 0.1, through: 2, by: 0.1) { #expect(abs((changes.gain?.value(at: t) ?? 0) - (feel.intensity?.value(at: t) ?? -1)) < 1e-9) }
        let hero = try #require(s.characters.first)
        for t in stride(from: 0.2, through: 1.9, by: 0.1) { #expect(abs((changes.pan?.value(at: t) ?? 9) - ((hero.pose(at: t)?.x ?? 9) * 2 - 1)) < 0.03) }
    }

    @Test("a template carries curves to its own time")
    func templates() throws {
        let s = try Self.script(#""characters": [{"id": "a", "emoji": "🐱", "at": [0.5, 0.5], "start": 0, "duration": 2.5}], "templates": {"purr": {"haptics": [{"t": 0, "kind": "rumble", "intensity": 0.4, "duration": 0.6, "curves": {"intensity": {"curve": [[0, 0], [0.6, 1]]}}}]}}, "instances": [{"template": "purr", "start": 0.2}, {"template": "purr", "start": 1.5}]"#)
        let starts = s.haptics.map(\.time)
        #expect(starts == [0.2, 1.5])
        for h in s.haptics { #expect(abs((h.feel?.intensity?.value(at: h.time + 0.3) ?? -1) - 0.5) < 0.02) }
    }

    @Test("every combined scene gives the same plan again, another one for another seed, and finite paths", arguments: ["splash", "rain", "rebirth", "portal", "flyin", "campfire", "flyby", "lagoon"])
    func deterministic(scene: String) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../spec/conformance/expressive/concepts/\(scene).json").standardized
        let recipe = try EffectRecipeReader.readAny(Data(contentsOf: root)).get()
        func plan(_ seed: UInt64) -> EffectScript { var stage = EffectStage(seed: seed, size: Self.size); recipe.compose(&stage); return stage.script }
        let a = plan(5)
        #expect(PlanHash.hash(a) == PlanHash.hash(plan(5)))
        if scene != "campfire" { #expect(PlanHash.hash(a) != PlanHash.hash(plan(6))) }
        for p in Self.particles(a) + a.liquids.flatMap(\.blobs) { for u in [0, 0.3, 0.7, 1] {
            let q = p.position(at: p.life * u)
            #expect(q.x.isFinite && q.y.isFinite)
        } }
    }
}
