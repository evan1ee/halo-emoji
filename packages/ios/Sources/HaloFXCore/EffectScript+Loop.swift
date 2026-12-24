#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// A part of the show that plays more than once (`stage.loop`, registry 32, ADR-0051). The plan stays one pass long; what plays is derived from it.
extension EffectScript {
    package struct Loop: Sendable, Equatable {
        package var from: Double
        package var to: Double
        package var times: Int

        package init(from: Double, to: Double, times: Int) { (self.from, self.to, self.times) = (from, to, times) }

        /// The shortest part that can repeat, and the most time repeats can add.
        package static let shortest = 0.5, longest = 10.0

        package var span: Double { to - from }
        /// How much longer the show gets.
        package var extra: Double { span * Double(times - 1) }

        /// When something at `time` in the plan happens, each time it does.
        package func moments(of time: Double) -> [Double] {
            if time < from { return [time] }
            return time < to ? (0..<times).map { time + Double($0) * span } : [time + extra]
        }
    }

    /// How long the show plays, repeats included.
    package var playLength: Double { loop.map { max(duration, $0.to) + $0.extra } ?? duration }

    /// The show with its sounds and touches written out at every moment they play: for what is scheduled ahead, not drawn.
    package var played: EffectScript {
        guard let loop else { return self }
        var out = self
        out.loop = nil
        out.duration = playLength
        /// A curve or an end that reaches past the part goes on past its last repeat.
        func stretched(_ t: Double) -> Double { t >= loop.to ? t + loop.extra : t }
        func moved(_ curve: EffectCurve?, _ move: (Double) -> Double) -> EffectCurve? {
            curve.map { EffectCurve(keys: $0.keys.map { .init(t: move($0.t), value: $0.value, ease: $0.ease) }) }
        }
        out.cues = cues.flatMap { cue -> [Cue] in
            loop.moments(of: cue.time).enumerated().map { pass, time in
                let shift = time - cue.time, last = pass == loop.times - 1
                let move: (Double) -> Double = cue.time < loop.from ? stretched : { $0 + shift }
                var again = cue
                again.time = time
                again.variation = cue.variation &+ UInt64(pass) &* 0x9E37_79B9_7F4A_7C15
                if let until = cue.shape?.loopUntil {
                    // A held sound that starts in the part gives way to its own repeat.
                    let repeats = cue.time >= loop.from && cue.time < loop.to && !last
                    again.shape?.loopUntil = move(repeats ? min(until, loop.to) : until)
                }
                if let changes = cue.changes {
                    again.changes?.gain = moved(changes.gain, move)
                    again.changes?.pan = moved(changes.pan, move)
                    again.changes?.pitch = moved(changes.pitch, move)
                    again.changes?.cutoff = moved(changes.cutoff, move)
                    again.changes?.duck?.times = (changes.duck?.times ?? []).flatMap(loop.moments).sorted()
                }
                return again
            }
        }.sorted { $0.time < $1.time }
        out.haptics = haptics.flatMap { touch in
            loop.moments(of: touch.time).map { time in
                var again = touch
                again.time = time
                again.feel?.intensity = moved(touch.feel?.intensity) { $0 + time - touch.time }
                again.feel?.sharpness = moved(touch.feel?.sharpness) { $0 + time - touch.time }
                return again
            }
        }.sorted { $0.time < $1.time }
        return out
    }

    /// The plan while the part plays for the `pass`th time (from 0): what an earlier pass gave off and still lives goes on living,
    /// so only what follows the clock (characters, curves, passes) has to end where it began.
    fileprivate func inPass(_ pass: Int, of loop: Loop) -> EffectScript {
        guard pass > 0 else { return self }
        /// How long ago, in passes, a thing planned for `time` that plays `life` can have begun.
        func ages(_ time: Double, _ life: Double) -> [Int] {
            if time >= loop.to { return [0] }
            let ages = time < loop.from ? [pass] : Array(0...pass)
            return ages.filter { $0 == 0 || time - Double($0) * loop.span + life > loop.from }
        }
        /// The oldest first, as they were drawn.
        func carried<T>(_ items: [T], _ span: (T) -> (Double, Double), _ copy: (T, Int, Double) -> T) -> [T] {
            var groups: [Int: [T]] = [:]
            for (index, item) in items.enumerated() {
                let (time, life) = span(item)
                for age in ages(time, life) { groups[age, default: []].append(copy(item, index, time - Double(age) * loop.span)) }
            }
            return groups.keys.sorted(by: >).flatMap { groups[$0] ?? [] }
        }
        func particles(_ layer: [Particle]) -> [Particle] {
            carried(layer, { ($0.delay, $0.life) }) { item, index, time in
                var out = item
                out.delay = time
                out.copyOf = item.copyOf ?? index
                return out
            }
        }
        var out = self
        out.back = particles(back)
        out.light = particles(light)
        out.front = particles(front)
        for index in liquids.indices { out.liquids[index].blobs = particles(liquids[index].blobs) }
        out.emojiFragments = carried(emojiFragments, { ($0.delay, $0.life) }) { item, _, time in var out = item; out.delay = time; return out }
        out.flashes = carried(flashes, { ($0.time, $0.life) }) { item, _, time in var out = item; out.time = time; return out }
        out.shakes = carried(shakes, { ($0.time, $0.life) }) { item, _, time in var out = item; out.time = time; return out }
        out.vignettes = carried(vignettes, { ($0.time, $0.life) }) { item, _, time in var out = item; out.time = time; return out }
        return out
    }
}

/// What to draw at each moment a show plays: its plan, through its time remap or its loop. Every host asks this and nothing else.
package struct EffectPlayback: Sendable {
    package let script: EffectScript
    /// The plan in each pass, until passes are alike.
    private let passes: [EffectScript]

    package init(_ script: EffectScript) {
        self.script = script
        guard let loop = script.loop else { passes = [script]; return }
        // Nothing lives longer than a plan, so after that many passes each is like the one before.
        let different = min(loop.times - 1, Int((EffectLimits.maximumDuration / loop.span).rounded(.up)) + 1)
        passes = (0...different).map { script.inPass($0, of: loop) }
    }

    package var length: Double { script.playLength }

    /// The plan, and the time in it, for `play` seconds after the start.
    package func frame(at play: Double) -> (script: EffectScript, time: Double) {
        guard let loop = script.loop else { return (script, script.timeline.scriptTime(at: play)) }
        guard play >= loop.from else { return (script, play) }
        let pass = min(loop.times - 1, Int(((play - loop.from) / loop.span + 1e-9).rounded(.down)))
        return (passes[min(pass, passes.count - 1)], play - Double(pass) * loop.span)
    }
}
