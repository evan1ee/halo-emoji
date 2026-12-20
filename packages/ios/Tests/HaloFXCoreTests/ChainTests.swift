import Foundation
@testable import HaloFXCore
import Testing

/// `visual.chains`: jointed bodies (registry 25, ADR-0038).
@Suite("Jointed bodies")
struct ChainTests {
    static let top = CGPoint(x: 200, y: 100)

    static func solver(links: Int = 12, length: Double = 200, angle: Double? = nil, gravity: Double = 700, drag: Double = 0, stiffness: Double = 0,
                       for seconds: Double = 3, held: @escaping (Double) -> CGPoint = { _ in top }) -> ChainSolver {
        ChainSolver(links: links, length: .constant(length), angle: angle, gravity: gravity, drag: drag, stiffness: stiffness,
                    start: 0, end: seconds, held: { .init(held($0)) })
    }

    static func row(_ path: ChainSolver.Path, _ t: Double) -> ArraySlice<SIMD2<Double>> {
        let k = Int((t / ChainSolver.step).rounded())
        return path.points[(k * path.joints)..<((k + 1) * path.joints)]
    }

    static func far(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double { hypot(a.x - b.x, a.y - b.y) }

    /// The most any link is longer or shorter than it should be, as a share.
    static func stretch(_ path: ChainSolver.Path, length: Double) -> Double {
        let rest = length / Double(path.joints - 1)
        return stride(from: 0, to: path.points.count, by: path.joints).map { s in
            (1..<path.joints).map { abs(far(path.points[s + $0], path.points[s + $0 - 1]) / rest - 1) }.max() ?? 0
        }.max() ?? 0
    }

    @Test(arguments: [(links: 2, length: 150.0, gravity: 700.0), (12, 200, 700), (32, 300, 1200)])
    func `A pendulum keeps the time a pendulum keeps`(_ p: (links: Int, length: Double, gravity: Double)) {
        var s = Self.solver(links: p.links, length: p.length, angle: .pi / 2 - 0.12, gravity: p.gravity, for: 8)
        s.load = { _ in 0 }
        let x = s.solve().load.map { $0.x - Self.top.x }
        let crossings = x.indices.dropFirst().filter { x[$0 - 1] < 0 && x[$0] >= 0 || x[$0 - 1] > 0 && x[$0] <= 0 }.map { k in
            (Double(k) - x[k] / (x[k] - x[k - 1])) * ChainSolver.step
        }
        let period = 2 * (crossings[crossings.count - 1] - crossings[0]) / Double(crossings.count - 1)
        #expect(abs(period / (2 * .pi * (p.length / p.gravity).squareRoot()) - 1) < 0.03)
        // It neither dies down nor gains.
        let swing = (x.suffix(120).map(abs).max() ?? 0) / (p.length * 0.12)
        #expect(swing > 0.85 && swing < 1.05)
    }

    @Test func `No link stretches, however it is thrown about`() {
        var s = Self.solver(links: 24, length: 240, drag: 0.3, held: { t in CGPoint(x: 200 + 130 * sin(5 * t), y: 200 + 80 * sin(8 * t)) })
        s.load = { _ in 40 }
        s.pushes = [.init(time: 1, speed: EffectVector(dx: 1200, dy: -900))]
        #expect(Self.stretch(s.solve(), length: 240) < 0.02)
    }

    @Test func `At rest it hangs, and a thing lighter than air rises`() {
        for gravity in [700.0, -700] {
            let path = Self.solver(gravity: gravity).solve()
            for t in [0.0, 1.5, 3] { #expect(Self.far(Self.row(path, t).last!, SIMD2(200, 100 + (gravity > 0 ? 200 : -200))) < 0.5) }
        }
    }

    @Test func `Held at both ends it sags alike on both sides`() {
        var s = Self.solver(links: 16, length: 260)
        s.far = { _ in CGPoint(x: 400, y: 100) }
        let line = Array(Self.row(s.solve(), 0))
        #expect(line[8].y > 160)
        for i in 0...8 { #expect(abs(line[i].y - line[16 - i].y) < 1.5) }
        // Pulled further apart than it is long, it is a straight line between the two.
        s.far = { _ in CGPoint(x: 600, y: 100) }
        #expect(Array(Self.row(s.solve(), 1)).allSatisfy { abs($0.y - 100) < 12 })
    }

    @Test func `A loose one between two points has come to rest in a smooth curve`() {
        var s = Self.solver(links: 14, length: 420)
        s.far = { _ in CGPoint(x: 434, y: 184) }
        let path = s.solve(), first = Array(Self.row(path, 0)), later = Array(Self.row(path, 2))
        #expect(zip(first, later).allSatisfy { Self.far($0, $1) < 4 })
        // It turns the same way all along.
        for i in 1..<14 {
            let a = first[i] - first[i - 1], b = first[i + 1] - first[i]
            #expect(a.x * b.y - a.y * b.x < 0, "joint \(i)")
        }
    }

    @Test func `It lies on a collider, not in it`() throws {
        let json = """
        "colliders": [ { "id": "ball", "kind": "circle", "at": [0.5, 0.5], "radius": 60 } ],
        "chains": [ { "look": "rope", "at": [0.4, 0.2], "length": 420, "links": 30, "angle": 0, "collides": ["ball"], "width": 8 } ]
        """
        let chain = try #require(try SceneAnchorTests.script(json).back.first { $0.kind == .chain }?.chain), middle = CGPoint(x: 195, y: 422)
        var nearest = Double.infinity
        for k in 0...180 { for p in chain.line(at: Double(k) / 60) { nearest = min(nearest, hypot(p.x - middle.x, p.y - middle.y)) } }
        #expect(nearest > 63 && nearest < 66)
    }

    @Test func `A stiff chain stands out, and beats with its tip last`() {
        let still = Self.row(Self.solver(angle: 0, gravity: 100, stiffness: 0.9).solve(), 1)
        #expect(still.last!.x > 390)
        var s = Self.solver(links: 12, angle: 0, gravity: 0, drag: 0.6, stiffness: 0.6, for: 6)
        s.wag = (0.8, 1)
        let path = s.solve()
        /// How far a joint is behind the beat, in turns, over four whole ones.
        func behind(_ joint: Int) -> Double {
            var along = 0.0, across = 0.0
            for k in 120..<360 {
                let y = path.points[k * 13 + joint].y - 100, turn = 2 * .pi * Double(k) / 60
                along += y * sin(turn)
                across += y * cos(turn)
            }
            return atan2(-across, along) / (2 * .pi)
        }
        func reach(_ joint: Int) -> Double { (120..<360).map { abs(path.points[$0 * 13 + joint].y - 100) }.max() ?? 0 }
        #expect(reach(12) > 40 && reach(12) > reach(4) * 2)
        let late = (behind(12) - behind(4)).truncatingRemainder(dividingBy: 1), lag = late < 0 ? late + 1 : late
        #expect(lag > 0.03 && lag < 0.5, "\(behind(4)) \(behind(8)) \(behind(12))")
    }

    @Test(arguments: [2, 12, 32], [0.0, 40]) func `A blow gives the speed it says`(_ links: Int, _ body: Double) {
        var s = Self.solver(links: links, length: 200, for: 1)
        s.load = { _ in body }
        s.pushes = [.init(time: 0.5, speed: EffectVector(dx: 300, dy: 0))]
        let x = s.solve().load.map { $0.x - Self.top.x }, long = 200 + body
        #expect(abs(x[30]) < 2)
        // As far as a pendulum of that length gets in a quarter of a second.
        let pace = (700 / long).squareRoot(), free = long * sin(300 / pace / long * sin(pace * 0.25))
        #expect(abs(x[45] / free - 1) < 0.08, "\(x[45]) \(free)")
    }

    @Test func `No blow falls between two steps`() {
        for k in 1..<240 {
            var s = Self.solver(links: 2, for: 1.1)
            s.pushes = [.init(time: Double(k) / 240, speed: EffectVector(dx: 300, dy: 0))]
            let path = s.solve(), x = Self.row(path, (Double(k) / 240 * 60).rounded(.up) / 60 + 1.0 / 30).last!.x - 200
            #expect(x > 8 && x < 18, "at \(k) / 240: \(x)")
        }
    }

    // MARK: In a scene

    static let hung = """
    "forceFields": [ { "id": "wind", "wind": [60, 0] } ],
    "chains": [ { "look": "string", "at": { "character": "hero", "offset": [0.08, 0] }, "carries": { "character": "friend", "offset": [0, 0.04] },
                  "length": 160, "gravity": -700, "forceField": "wind", "release": { "on": "boom" }, "pushes": [ { "t": 1, "angle": 0, "speed": 300 } ] } ]
    """

    @Test func `Both ends stay where they are held, at every moment`() throws {
        let script = try SceneAnchorTests.script(Self.hung), p = try #require(script.back.first { $0.kind == .chain }), chain = try #require(p.chain)
        let friend = try #require(script.characters.first { $0.id == "friend" })
        for k in stride(from: 0.0, to: 2.99, by: 1.0 / 97) {
            let line = chain.line(at: k), pose = try #require(friend.pose(at: k)), hero = try SceneAnchorTests.hero(script, k)
            // The string meets the balloon where it is held: 0.04 of the stage below its middle, turned and grown with it.
            let reach = 0.04 * 844 * pose.scaleY
            let hand = CGPoint(x: pose.x * 390 - sin(pose.rotation) * reach, y: pose.y * 844 + cos(pose.rotation) * reach)
            #expect(hypot(line[line.count - 1].x - hand.x, line[line.count - 1].y - hand.y) < 1, "\(k) \(line[line.count - 1]) \(hand) \(pose.rotation)")
            // Until it is let go at 2.2, when the celebration starts, it is in the other's hand.
            if k < 2.18 { #expect(hypot(line[0].x - hero.x - 31.2, line[0].y - hero.y) < 1.5) }
        }
        let free = chain.line(at: 2.9)[0], hero = try SceneAnchorTests.hero(script, 2.9)
        #expect(hypot(free.x - hero.x, free.y - hero.y) > 60)
    }

    @Test func `The same chain every time, whatever the seed, at any size`() throws {
        // Nothing in it is drawn by lot, so another performance has the same string unless the wind is turbulent.
        func chain(_ seed: UInt64, _ size: CGSize) throws -> EffectScript.Particle.Chain {
            var stage = EffectStage(seed: seed, size: size)
            try SceneAnchorTests.read(Self.hung).get().compile(into: &stage)
            return try #require(stage.script.back.first { $0.kind == .chain }?.chain)
        }
        #expect(try chain(1, SceneAnchorTests.size) == chain(99, SceneAnchorTests.size))
        let small = try chain(1, SceneAnchorTests.size).line(at: 0), large = try chain(1, CGSize(width: 780, height: 1688)).line(at: 0)
        #expect(abs((large[12].y - large[0].y) / (small[12].y - small[0].y) - 2) < 0.02)
    }

    @Test func `A blow lands when the event says`() throws {
        func end(_ speed: Int) throws -> [Double] {
            let script = try SceneAnchorTests.script("""
            "chains": [ { "look": "rope", "at": [0.5, 0.1], "length": 200, "carries": { "character": "friend" }, "pushes": [ { "t": { "on": "boom" }, "angle": 0, "speed": \(speed) } ] } ]
            """)
            let friend = try #require(script.characters.first { $0.id == "friend" })
            return [2.1, 2.5].map { friend.pose(at: $0)!.x * 390 }
        }
        let hit = try end(600), grazed = try end(1)
        #expect(abs(hit[0] - grazed[0]) < 0.5 && hit[1] - grazed[1] > 40)
    }

    @Test func `What hangs below something that hangs is carried too`() throws {
        let script = try SceneAnchorTests.script("""
        "chains": [ { "look": "string", "at": { "character": "friend" }, "length": 90 },
                    { "look": "rope", "at": [0.5, 0.1], "length": 120, "angle": 0.6, "carries": { "character": "friend", "offset": [0, -0.03] } } ]
        """)
        let lower = try #require(script.back.compactMap(\.chain).first), friend = try #require(script.characters.first { $0.id == "friend" })
        for t in [0.5, 1.2, 2.1] {
            let pose = try #require(friend.pose(at: t)), top = lower.line(at: t)[0]
            #expect(hypot(top.x - pose.x * 390, top.y - pose.y * 844) < 1)
        }
    }

    @Test func `The finest chain is still quick to work out`() {
        var s = Self.solver(links: 32, length: 400, angle: 0, for: 8)
        s.load = { _ in 40 }
        let clock = ContinuousClock(), took = clock.measure { _ = s.solve() }
        // A debug build takes many times longer than a release one; this only catches a blow-up.
        #expect(took < .seconds(8))
    }
}
