#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Interactions in which one character takes, becomes, guards or moves another (registry 22): `absorb`, `merge`, `split`,
/// `shield`, `carry`, `throw`. Each turns on one moment, the hand-over, which is the action's `emitsAt` (half way unless it
/// says otherwise), so `.peak` and `emits` mark it: the swallow, the fusion, the break, the block, the pick-up, the release.
extension InteractionActionKind {
    /// Whether the action moves its `target` as well as its actors. Mirrors `MOVES_TARGET` in `tools/spec-check/src/events.mjs`.
    var movesTarget: Bool { [.actionAbsorb, .actionMerge, .actionCarry, .actionThrow].contains(self) }

    var isHandover: Bool { [.actionAbsorb, .actionMerge, .actionSplit, .actionShield, .actionCarry, .actionThrow].contains(self) }

    /// How far through the action its event fires. A hand-over needs some time on both sides of it.
    func phase(_ act: ActionSpec) -> Double {
        let phase = min(max(act.emitsAt ?? 0.5, 0), 1)
        return isHandover ? min(max(phase, 0.1), 0.9) : phase
    }

    /// The cast a hand-over cannot do without, or nil when `act` has it.
    func missingHandoverCast(_ act: ActionSpec) -> String? {
        let pair = act.actor != nil && act.target != nil && act.actor != act.target
        switch self {
        case .actionAbsorb, .actionShield: return pair ? nil : "an `actor` and another character as `target`"
        case .actionCarry, .actionThrow: return pair && act.to?.count == 2 ? nil : "an `actor`, another character as `target`, and a place to take it, `to`"
        case .actionMerge: return act.actors.count >= 2 && act.target.map { !act.actors.contains($0) } == true ? nil : "two or more `actors` and what they become, another character as `target`"
        case .actionSplit: return act.actors.count >= 2 && act.actor.map { !act.actors.contains($0) } == true ? nil : "an `actor` and the two or more other characters it becomes, `actors`"
        default: return nil
        }
    }
}

extension InteractionSolver {
    /// Where a hand-over puts its cast at `t`. A character that another becomes is hidden until then, from the start of the show.
    static func handOver(_ act: ResolvedAction, at t: Double, state: inout [String: SimState]) {
        let s = act.spec, power = s.intensity
        let span = max(act.end - act.start, 1e-6)
        let before = t < act.start, u = min(max((t - act.start) / span, 0), 1)
        if t > act.end, !(s.persist ?? (act.kind != .actionShield)) { return }
        let turn = act.kind.phase(s)
        /// Progress up to the hand-over, and after it.
        let v = min(u / turn, 1), w = max(0, (u - turn) / (1 - turn)), over = !before && u >= turn
        func ease(_ e: CharacterEase, _ x: Double) -> Double { e.evaluate(min(max(x, 0), 1)) }
        func pop(_ c: inout SimState, from small: Double, _ x: Double) {
            let k = small + (1 - small) * ease(.outBack, x)
            c.scaleX *= k
            c.scaleY *= k
        }

        switch act.kind {
        case .actionAbsorb:
            guard !before, let aid = s.actor, let tid = s.target, var a = state[aid], var b = state[tid] else { return }
            // Drawn in on a tightening turn, spinning and shrinking, and gone at the swallow.
            let pull = pow(v, 1.8), angle = pull * .pi * 1.6
            let dx = b.x - a.x, dy = b.y - a.y, left = 1 - pull
            b.x = a.x + (dx * cos(angle) - dy * sin(angle)) * left
            b.y = a.y + (dx * sin(angle) + dy * cos(angle)) * left
            b.rotation += pull * .pi * 3
            b.scaleX *= 1 - 0.85 * pull
            b.scaleY *= 1 - 0.85 * pull
            if over { b.opacity = 0 }
            // The eater leans into it, gulps, and stays a little bigger.
            let gulp = over ? sin(min(w * 1.6, 1) * .pi) * 0.34 + 0.16 * ease(.easeOut, w) : 0.05 * sin(v * .pi * 6) * v
            a.scaleX *= 1 + gulp * power
            a.scaleY *= 1 + (over ? gulp - 0.16 * sin(min(w * 1.6, 1) * .pi) : -gulp) * power
            state[aid] = a
            state[tid] = b

        case .actionMerge:
            guard let tid = s.target, var whole = state[tid] else { return }
            for id in s.actors where !before {
                guard var part = state[id] else { continue }
                let k = pow(v, 2.4)
                part.x += (whole.x - part.x) * k
                part.y += (whole.y - part.y) * k
                // Stretched along the rush, then pressed into each other.
                part.scaleX *= 1 + 0.22 * sin(k * .pi) * power - 0.45 * pow(v, 8)
                part.scaleY *= 1 - 0.14 * sin(k * .pi) * power - 0.25 * pow(v, 8)
                if over { part.opacity = 0 }
                state[id] = part
            }
            if over { pop(&whole, from: 0.25, w * 1.5) } else { whole.opacity = 0 }
            whole.scaleX *= 1 + (over ? 0.12 * exp(-w * 5) * power : 0)
            state[tid] = whole

        case .actionSplit:
            guard let aid = s.actor, var whole = state[aid] else { return }
            let home = whole
            for (i, id) in s.actors.enumerated() {
                guard var part = state[id] else { continue }
                // Hidden, it waits inside the whole, so it comes out of there and not from its own place.
                let k = ease(.easeOut, w), side = part.x >= home.x ? 1.0 : -1.0
                part.x = home.x + (part.x - home.x) * k
                part.y = home.y + (part.y - home.y) * k - sin(k * .pi) * 0.07 * power
                part.rotation += side * (1 - k) * .pi * 2 * (i % 2 == 0 ? 1 : 0.7)
                pop(&part, from: 0.4, w * 1.4)
                if !over { part.opacity = 0 }
                state[id] = part
            }
            guard !before else { return }
            // Shakes harder and harder until it gives.
            let strain = v * v * power
            whole.x += sin(u * span * 70) * 0.014 * strain
            whole.rotation += sin(u * span * 83) * 0.10 * strain
            whole.scaleX *= 1 + 0.24 * strain
            whole.scaleY *= 1 - 0.06 * strain
            if over { whole.opacity = 0 }
            state[aid] = whole

        case .actionShield:
            guard !before, let aid = s.actor, let tid = s.target, var a = state[aid], let b = state[tid] else { return }
            let stand = shieldStand(a, guarding: b, from: s.from.flatMap { state[$0] }, reach: s.distance)
            let stays = s.persist ?? false
            let there = over && !stays ? 1 - ease(.easeInOut, (w - 0.45) / 0.55) : ease(.easeOut, v * 1.5)
            a.x += (stand.x - a.x) * there
            a.y += (stand.y - a.y) * there
            // Arms out; the blow arrives at the hand-over and drives it back.
            let blow = over ? exp(-w * 7) : 0, brace = there * power
            a.scaleX *= 1 + (0.16 + 0.22 * blow) * brace
            a.scaleY *= 1 - (0.06 + 0.16 * blow) * brace
            a.x -= stand.dx * 0.05 * blow * power
            a.y -= stand.dy * 0.05 * blow * power
            state[aid] = a

        case .actionCarry:
            guard !before, let aid = s.actor, let tid = s.target, let to = s.to, to.count == 2, var a = state[aid], var b = state[tid] else { return }
            let near = 0.11
            let fetchSide = a.x <= b.x ? -1.0 : 1.0, goSide = to[0] >= b.x ? -1.0 : 1.0
            let pick = (x: b.x + fetchSide * near, y: b.y), drop = (x: to[0] + goSide * near, y: to[1])
            let go = ease(.easeInOut, v), travel = ease(.easeInOut, (w - 0.15) / 0.7)
            let from = (x: a.x + (pick.x - a.x) * go, y: a.y + (pick.y - a.y) * go)
            a.x = over ? pick.x + (drop.x - pick.x) * travel : from.x
            a.y = over ? pick.y + (drop.y - pick.y) * travel : from.y
            // Steps: short hops on the way there, heavier ones under the load.
            let stride = over ? abs(sin(travel * .pi * 4)) * 0.016 : abs(sin(go * .pi * 3)) * 0.022
            a.y -= stride * power
            if over {
                // Up onto the head, along, and down again at the far end.
                let held = min(ease(.easeOut, w / 0.15), 1 - ease(.easeIn, (w - 0.85) / 0.15))
                let ground = w < 0.5 ? (x: b.x, y: b.y) : (x: to[0], y: to[1])
                b.x = ground.x + (a.x - ground.x) * held
                b.y = ground.y + (a.y - 0.085 * max(a.scaleY, 0.5) / 1.5 - ground.y) * held
                b.rotation += sin(travel * .pi * 8) * 0.10 * held * power
                a.scaleY *= 1 - 0.10 * held * power
                a.scaleX *= 1 + 0.07 * held * power
            }
            state[aid] = a
            state[tid] = b

        case .actionThrow:
            guard !before, let aid = s.actor, let tid = s.target, let to = s.to, to.count == 2, var a = state[aid], var b = state[tid] else { return }
            let dir = to[0] >= a.x ? 1.0 : -1.0
            let hand = (x: a.x - dir * 0.09, y: a.y - 0.045)
            if over {
                // A high, spinning arc that lands as the action ends.
                let arc = (s.distance ?? 0.2) * 4 * w * (1 - w)
                let x = hand.x - dir * 0.02
                b.x = x + (to[0] - x) * w
                b.y = hand.y + (to[1] - hand.y) * w - arc
                b.rotation += dir * (w * .pi * 4 - 0.5 * (1 - w)) * power
                let squash = t > act.end ? 0 : max(0, (w - 0.94) / 0.06) * 0.18 * power
                b.scaleX *= 1 + squash
                b.scaleY *= 1 - squash
                // The swing: from leaning back to following through, then upright again.
                let swing = ease(.easeOut, w / 0.14), back = 1 - swing, follow = swing * exp(-w * 4)
                a.x += dir * (0.05 * follow - 0.035 * back) * power
                a.rotation += dir * (0.48 * follow - 0.38 * back) * power
                a.scaleX *= 1 + 0.10 * back * power
                a.scaleY *= 1 - 0.10 * back * power
            } else {
                // Grabs it, then leans back with it.
                let grab = ease(.easeInOut, v * 2), wind = ease(.easeIn, (v - 0.4) / 0.6)
                b.x += (hand.x - dir * 0.02 * wind - b.x) * grab
                b.y += (hand.y - b.y) * grab
                b.rotation -= dir * 0.5 * wind * power
                a.x -= dir * 0.035 * wind * power
                a.rotation -= dir * 0.38 * wind * power
                a.scaleX *= 1 + 0.10 * wind * power
                a.scaleY *= 1 - 0.10 * wind * power
            }
            state[aid] = a
            state[tid] = b

        default: break
        }
    }

    /// Where a shield stands, and which way it faces: between what it guards and the threat, or the side it came from.
    private static func shieldStand(_ a: SimState, guarding b: SimState, from threat: SimState?, reach: Double?) -> (x: Double, y: Double, dx: Double, dy: Double) {
        let other = threat ?? a
        let dx = other.x - b.x, dy = other.y - b.y, length = max(hypot(dx, dy), 1e-6)
        let gap = min(reach ?? 0.17, length)
        return (b.x + dx / length * gap, b.y + dy / length * gap, dx / length, dy / length)
    }
}

extension EffectRecipeV5 {
    /// The light of each hand-over: what flies in, bursts, or is turned away. Drawn from the action's own seed, so it moves no
    /// other particle.
    func compileHandoverFX(into stage: inout EffectStage, events: [String: InteractionEvent], timeline: EffectTimeline) {
        let s = stage.scale
        for (index, act) in actions.enumerated() {
            guard let kind = InteractionActionKind(rawValue: act.kind), kind.isHandover, kind.missingHandoverCast(act) == nil,
                  let start = act.start.resolve(events: events, timeline: timeline) else { continue }
            let end = min(start + act.duration, EffectLimits.maximumDuration)
            let peak = start + (end - start) * kind.phase(act)
            var rng = SplitMix(seed: EffectNoise.derive(stage.seed, 0xA500_0000 ^ UInt64(index)))
            func unit() -> Double { Double(rng.next() >> 11) / Double(UInt64(1) << 53) }
            let characters = stage.script.characters, width = stage.width, height = stage.height
            func place(_ id: String?, _ t: Double) -> CGPoint? {
                guard let track = characters.first(where: { $0.id == id }), let p = track.pose(at: min(max(t, track.start), track.end)) else { return nil }
                return CGPoint(x: p.x * width, y: p.y * height)
            }
            let warm = EffectColor(red: 1, green: 0.90, blue: 0.62), cool = EffectColor(red: 0.62, green: 0.86, blue: 1)

            func burst(_ at: CGPoint, _ count: Double, speed: Double, color: EffectColor, up: Double = 0) {
                for _ in 0..<max(4, stage.count(count * act.intensity)) {
                    let angle = unit() * .pi * 2, pace = speed * (0.45 + 0.8 * unit()) * s
                    let size = (3 + 3.5 * unit()) * s, life = 0.32 + 0.3 * unit()
                    stage.light(.init(kind: .spark, color: color, origin: at,
                                      velocity: EffectVector(dx: cos(angle) * pace, dy: sin(angle) * pace - up * s),
                                      gravity: 240 * s, drag: 2.2, delay: peak, life: life, size: size, twinkle: true))
                }
            }
            func flash(_ at: CGPoint, _ size: Double, _ color: EffectColor) {
                stage.light(.init(kind: .flash, color: color, origin: at, velocity: .zero, delay: peak, life: 0.16, size: size * s * act.intensity))
            }

            switch kind {
            case .actionAbsorb:
                guard let mouth = place(act.actor, peak) else { continue }
                // Specks of the swallowed one, streaming in ahead of it.
                for _ in 0..<max(6, stage.count(16 * act.intensity)) {
                    let t = start + (peak - start) * (0.15 + 0.7 * unit())
                    guard let from = place(act.target, t) else { continue }
                    let life = max(0.12, (peak - t) * (0.6 + 0.4 * unit())), size = (2.5 + 2.5 * unit()) * s
                    var speck = EffectScript.Particle(kind: .spark, color: cool, origin: from, velocity: .zero, delay: t, life: life, size: size, twinkle: true)
                    speck.motion = .homing(target: mouth, arcHeight: (unit() - 0.5) * 60 * s)
                    stage.light(speck)
                }
                flash(mouth, 60, cool)
            case .actionMerge:
                guard let at = place(act.target, peak) else { continue }
                flash(at, 130, warm)
                burst(at, 22, speed: 260, color: warm)
            case .actionSplit:
                guard let at = place(act.actor, peak) else { continue }
                flash(at, 90, warm)
                burst(at, 16, speed: 220, color: warm, up: 60)
            case .actionShield:
                guard let at = place(act.actor, peak) else { continue }
                stage.light(.init(kind: .ring, color: cool, origin: at, velocity: .zero, delay: peak, life: 0.45, size: 120 * s * act.intensity))
                burst(at, 10, speed: 200, color: cool)
            case .actionThrow:
                guard let at = place(act.target, end) else { continue }
                let landed = CGPoint(x: at.x, y: at.y + 26 * s)
                for side in [-1.0, 1.0] {
                    for _ in 0..<max(2, stage.count(4 * act.intensity)) {
                        let pace = (50 + 70 * unit()) * s, lift = (20 + 40 * unit()) * s, size = (4 + 4 * unit()) * s, life = 0.3 + 0.2 * unit()
                        stage.light(.init(kind: .spark, color: warm, origin: landed, velocity: EffectVector(dx: side * pace, dy: -lift),
                                          gravity: 160 * s, drag: 3, delay: end, life: life, size: size))
                    }
                }
            default: break
            }
        }
    }
}
