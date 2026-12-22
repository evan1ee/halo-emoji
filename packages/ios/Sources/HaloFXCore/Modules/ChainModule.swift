#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// A row of joints a fixed distance apart (`visual.chains`, ADR-0038): a rope, a tail, a balloon string, a pendulum. Like a
/// particle among colliders, it is worked out once at a fixed step while the show is built, and kept as places over time, so a
/// frame stays a pure function of time.
package struct ChainSolver {
    package struct Push: Sendable {
        package var time: Double
        package var speed: EffectVector
    }

    /// Where an end is held, and how far what holds it has turned from how it was drawn.
    package struct Hold: Sendable {
        package var point: CGPoint
        package var turn = 0.0
        package var mirrored = false

        package init(_ point: CGPoint, turn: Double = 0, mirrored: Bool = false) { (self.point, self.turn, self.mirrored) = (point, turn, mirrored) }
    }

    package var links: Int
    /// Stage points over show time.
    package var length: EffectCurve
    package var angle: Double?
    package var gravity: Double
    package var drag: Double
    package var stiffness: Double
    package var wag: (amplitude: Double, rate: Double)?
    package var pushes: [Push] = []
    package var release: Double?
    package var start: Double
    package var end: Double
    /// Half the drawn width, so it lies on a collider rather than in it.
    package var thickness = 0.0
    package var world: CollisionWorld?
    package var wind: ((CGPoint, Double) -> (flow: EffectVector, pull: EffectVector, coupling: Double))?
    package var held: (Double) -> Hold
    package var far: ((Double) -> CGPoint)?
    /// What hangs on the free end: how far its middle is from where it is held (0: held by the middle).
    package var load: ((Double) -> Double)?

    /// Samples kept, and steps between two of them.
    package static let step = 1.0 / 60
    static let substeps = 4
    /// What it carries weighs this many times the whole chain.
    private static let loadWeight = 12.0

    package struct Path: Sendable {
        /// `joints` places a sample, from the held end.
        package var points: [SIMD2<Double>]
        package var joints: Int
        /// The middle of what it carries, a sample each.
        package var load: [SIMD2<Double>]
    }

    package func solve() -> Path {
        let n = links, h = Self.step / Double(Self.substeps)
        // A thing held off its middle is one more link, stiff and heavy at its end, so it swings as a body does.
        let body = load.map { $0(start) > 0.5 } ?? false
        let count = n + 1 + (body ? 1 : 0), segments = count - 1
        var mass = [Double](repeating: 1, count: count) // Inverse: 0 cannot be moved.
        mass[0] = 0
        if far != nil { mass[n] = 0 }
        if load != nil { mass[count - 1] = 1 / (Self.loadWeight * Double(n)) }

        func vector(_ p: CGPoint) -> SIMD2<Double> { SIMD2(p.x, p.y) }
        func long(_ v: SIMD2<Double>) -> Double { (v * v).sum().squareRoot() }
        func rests(_ t: Double) -> [Double] {
            var all = max(8, length.value(at: t))
            // Further apart than it is long, it stretches: there is no shape it could take instead.
            if let far, release.map({ t < $0 }) ?? true { all = max(all, long(vector(far(t)) - vector(held(t).point)) * 1.0005) }
            return [Double](repeating: all / Double(n), count: n) + (body ? [max(0.5, load?(t) ?? 0)] : [])
        }
        func heading(_ hold: Hold) -> Double {
            let a = angle ?? (gravity < 0 ? -Double.pi / 2 : .pi / 2)
            return (hold.mirrored ? .pi - a : a) + hold.turn
        }

        var p = [SIMD2<Double>](repeating: .zero, count: count)
        let first = held(start), home = vector(first.point), rest = rests(start)
        if let far {
            let away = vector(far(start)) - home, d = long(away), all = rest.reduce(0, +)
            let sag = (max(0, all * all - d * d) * 0.1875).squareRoot() * (gravity < 0 ? -1 : 1)
            for i in 0..<count { let u = Double(i) / Double(n); p[i] = home + away * u + SIMD2(0, sag * 4 * u * (1 - u)) }
        } else {
            let a = heading(first), way = SIMD2(cos(a), sin(a))
            var along = 0.0
            for i in 0..<count { p[i] = home + way * along; if i < segments { along += rest[i] } }
        }
        var v = [SIMD2<Double>](repeating: .zero, count: count)
        var lambda = [Double](repeating: 0, count: segments), upper = lambda, normals = v

        func place(_ i: Int, beside j: Int, _ rest: Double) {
            let d = p[i] - p[j], l = long(d)
            p[i] = p[j] + (l > 1e-9 ? d * (rest / l) : SIMD2(0, rest))
        }

        /// Puts every pair of joints its own distance apart again, all at once: the rows of one tridiagonal system.
        func join(_ rest: [Double]) {
            for _ in 0..<8 {
                var worst = 0.0
                for i in 0..<segments {
                    let d = p[i + 1] - p[i], l = long(d)
                    normals[i] = l > 1e-9 ? d / l : SIMD2(0, 1)
                    worst = max(worst, abs(l - rest[i]) / rest[i])
                    let before = i > 0 ? -mass[i] * (normals[i - 1] * normals[i]).sum() : 0
                    let pivot = mass[i] + mass[i + 1] + 1e-4 - (i > 0 ? before * upper[i - 1] : 0)
                    // The next normal is not known yet, so it is worked out here.
                    if i + 1 < segments {
                        let e = p[i + 2] - p[i + 1], m = long(e), next = m > 1e-9 ? e / m : SIMD2(0, 1)
                        upper[i] = -mass[i + 1] * (normals[i] * next).sum() / pivot
                    }
                    lambda[i] = (l - rest[i] - (i > 0 ? before * lambda[i - 1] : 0)) / pivot
                }
                if worst < 1e-3 { return }
                for i in stride(from: segments - 2, through: 0, by: -1) { lambda[i] -= upper[i] * lambda[i + 1] }
                for i in 0..<count {
                    var move = SIMD2<Double>.zero
                    if i < segments { move += normals[i] * lambda[i] }
                    if i > 0 { move -= normals[i - 1] * lambda[i - 1] }
                    p[i] += move * mass[i]
                }
            }
            // Thrown about so hard that it folds up within one step, the joint solution overshoots. Then each joint is put back
            // beside its neighbour, from one end and from the other.
            for _ in 0..<12 {
                if mass[count - 1] == 0 || load != nil {
                    for i in stride(from: count - 2, through: 1, by: -1) { place(i, beside: i + 1, rest[i]) }
                }
                for i in 1..<count where mass[i] > 0 { place(i, beside: i - 1, rest[i - 1]) }
                if load == nil, mass[count - 1] > 0 { return }
                if (0..<segments).allSatisfy({ abs(long(p[$0 + 1] - p[$0]) - rest[$0]) < 1e-3 * rest[$0] }) { return }
            }
        }

        /// Enough to stop the slowest swing a chain this long has, without making it creep.
        let calm = max(1.5, 2 * (abs(gravity) / max(8, length.value(at: start))).squareRoot())
        var waiting = pushes.sorted { $0.time < $1.time }[...]

        func advance(to t: Double, settling: Bool, beat: Double? = nil) {
            let old = p, hold = held(t), rest = rests(t)
            if !settling, let release, t >= release, mass[0] == 0 { mass[0] = 1 }
            // Each blow lands once, at the first step that reaches it.
            var blow = SIMD2<Double>.zero
            while !settling, let next = waiting.first, next.time <= t + h / 2 {
                blow += SIMD2(next.speed.dx, next.speed.dy)
                waiting.removeFirst()
            }
            let keep = exp(-(settling && wag == nil ? calm : drag) * h)
            for i in 0..<count where mass[i] > 0 {
                if !settling {
                    let u = min(1, Double(i) / Double(n))
                    v[i] += blow * (far == nil ? (mass[0] > 0 ? 1 : u) : sin(.pi * u))
                    if let wind {
                        let air = wind(CGPoint(x: p[i].x, y: p[i].y), t), relax = 1 - exp(-air.coupling * h)
                        v[i] += (SIMD2(air.flow.dx, air.flow.dy) - v[i]) * relax + SIMD2(air.pull.dx, air.pull.dy) * h
                    }
                }
                v[i].y += gravity * h
                v[i] *= keep
                p[i] += v[i] * h
            }
            if mass[0] == 0 { p[0] = vector(hold.point) }
            if let far { p[n] = vector(far(t)) }
            if stiffness > 0, mass[0] == 0 {
                // Each link is drawn toward the line of the one before it, the first toward the heading it is held at.
                let pull = 1 - exp(-(3 + 900 * stiffness * stiffness * stiffness) * stiffness * h)
                var way = heading(hold), target = 0.0
                for i in 1..<count {
                    if let wag {
                        let u = Double(min(i, n)) / Double(n), goal = wag.amplitude * (0.3 + 0.7 * u) * sin(2 * .pi * wag.rate * ((beat ?? t) - start) - 2.4 * u)
                        (way, target) = (way + goal - target, goal)
                    }
                    p[i] += (p[i - 1] + SIMD2(cos(way), sin(way)) * rest[i - 1] - p[i]) * pull
                    let d = p[i] - p[i - 1]
                    if long(d) > 1e-9 { way = atan2(d.y, d.x) }
                }
            }
            if let world {
                for _ in 0..<3 {
                    join(rest)
                    for c in world.colliders where t >= c.start && t <= c.end {
                        for i in 0...n where mass[i] > 0 {
                            let near = c.surface(CGPoint(x: p[i].x, y: p[i].y), t), deep = near.distance - thickness
                            guard deep < 0 else { continue }
                            let out = SIMD2(near.normal.dx, near.normal.dy)
                            p[i] -= out * deep
                            let w = c.speed(near.normal, near.along, t, h), slid = p[i] - old[i] - SIMD2(w.dx, w.dy) * h
                            p[i] -= (slid - out * (slid * out).sum()) * c.friction
                        }
                    }
                }
            } else { join(rest) }
            for i in 0..<count { v[i] = (p[i] - old[i]) / h }
        }

        if angle == nil || stiffness > 0 {
            // At rest when it is first seen, or in the middle of its beat.
            let most = wag == nil ? 1440 : 480
            for k in 1...most {
                advance(to: start, settling: true, beat: start + Double(k - most) * h)
                if wag == nil, k > 60, v.allSatisfy({ long($0) < 1 }) { break }
            }
            if wag == nil { v = [SIMD2<Double>](repeating: .zero, count: count) }
        }
        let samples = max(1, Int(((end - start) / Self.step).rounded(.up)))
        var path = Path(points: [], joints: n + 1, load: [])
        path.points.reserveCapacity((samples + 1) * (n + 1))
        for k in 0...samples {
            if k > 0 { for s in 1...Self.substeps { advance(to: start + Double(k - 1) * Self.step + Double(s) * h, settling: false) } }
            path.points += p[0...n]
            if load != nil { path.load.append(p[count - 1]) }
        }
        return path
    }
}
