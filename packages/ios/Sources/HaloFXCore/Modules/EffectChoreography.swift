#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Choreography: a show's acts and beats by name, parameter curves over time, and a time remap, so a cinematic sequence
/// (open → hold → close) is authored as labels rather than literal delays scattered through a choreography, and slow motion,
/// freeze and reversal are data. See `docs/effects/cinematic/HALO_CINEMATIC_RECIPE_SPECIFICATION.md` §3.
package struct EffectTimeline: Sendable, Equatable {
    package struct Act: Sendable, Equatable {
        package var id: String
        package var start: Double
        package var end: Double
    }

    package var acts: [Act] = []
    package var beats: [String: Double] = [:]
    /// Resolved Schema 5 interaction events (`id -> seconds`), populated during compilation.
    package var events: [String: Double] = [:]
    /// Piecewise-linear `show time → script time` pairs, sorted by show time; empty is the identity.
    package var remap: [(show: Double, script: Double)] = []

    package static func == (a: Self, b: Self) -> Bool {
        a.acts == b.acts && a.beats == b.beats && a.events == b.events && a.remap.map(\.show) == b.remap.map(\.show)
            && a.remap.map(\.script) == b.remap.map(\.script)
    }

    package func act(_ id: String) -> Act? { acts.first { $0.id == id } }

    /// Seconds for a time reference; an unknown label resolves to 0 (the validator reports it).
    package func resolve(_ ref: EffectTimeRef) -> Double {
        switch ref {
        case let .seconds(t): t
        case let .beat(id, offset): (beats[id] ?? act(id)?.start ?? 0) + offset
        case let .act(id, u): act(id).map { $0.start + ($0.end - $0.start) * u } ?? 0
        case let .event(id, offset): max(0, (events[id] ?? 0) + offset)
        }
    }

    /// Labels a reference names that this timeline doesn't define.
    package func unknownLabels(in ref: EffectTimeRef) -> [String] {
        switch ref {
        case .seconds: []
        case let .beat(id, _): beats[id] == nil && act(id) == nil ? [id] : []
        case let .act(id, _): act(id) == nil ? [id] : []
        case let .event(id, _): events[id] == nil ? [id] : []
        }
    }

    /// The script time to draw at `show` seconds after the show started. Holds the ends outside the remap.
    package func scriptTime(at show: Double) -> Double {
        guard let first = remap.first else { return show }
        if show <= first.show { return first.script }
        for (a, b) in zip(remap, remap.dropFirst()) where show <= b.show {
            let span = b.show - a.show
            return span <= 0 ? b.script : a.script + (b.script - a.script) * (show - a.show) / span
        }
        return remap.last?.script ?? show
    }

    /// How long the show runs in show time when remapped (`nil` when not remapped).
    package var remappedDuration: Double? { remap.last?.show }
}

/// A time: seconds, a position relative to a labelled beat or act, or a Schema 5 interaction event.
package enum EffectTimeRef: Sendable, Equatable, Decodable {
    case seconds(Double)
    /// A beat's time (or an act's start) plus `offset` seconds.
    case beat(String, offset: Double)
    /// A fraction `u` (0…1) of the way through an act.
    case act(String, u: Double)
    /// A Schema 5 interaction event (`{"on": eventId, "offset": s}`).
    case event(String, offset: Double)

    private enum Keys: String, CodingKey { case at, offset, act, u, on }

    package init(from decoder: any Decoder) throws {
        if let seconds = try? decoder.singleValueContainer().decode(Double.self) { self = .seconds(seconds); return }
        let c = try decoder.container(keyedBy: Keys.self)
        if let beat = try c.decodeIfPresent(String.self, forKey: .at) {
            self = .beat(beat, offset: try c.decodeIfPresent(Double.self, forKey: .offset) ?? 0)
        } else if let event = try c.decodeIfPresent(String.self, forKey: .on) {
            self = .event(event, offset: try c.decodeIfPresent(Double.self, forKey: .offset) ?? 0)
        } else {
            self = .act(try c.decode(String.self, forKey: .act), u: try c.decodeIfPresent(Double.self, forKey: .u) ?? 0)
        }
    }
}

/// A value over time: keyframes with an ease into each. Resolved (times in seconds) so a frame evaluates it with no lookups.
package struct EffectCurve: Sendable, Equatable {
    package enum Ease: String, Sendable, Decodable {
        case linear, easeIn, easeOut, easeInOut, outBack, hold
        /// Registry revision 21: the rest of the schema's eases, with the characters' own formulas.
        case elastic, bounce, anticipate, outExpo, inOutBack

        package func apply(_ u: Double) -> Double {
            switch self {
            case .linear: u
            case .easeIn: u * u * u
            case .easeOut: 1 - pow(1 - u, 3)
            case .easeInOut: u < 0.5 ? 4 * u * u * u : 1 - pow(-2 * u + 2, 3) / 2
            case .outBack: 1 + 2.70158 * pow(u - 1, 3) + 1.70158 * pow(u - 1, 2)
            case .hold: u < 1 ? 0 : 1
            case .elastic: CharacterEase.elastic.evaluate(u)
            case .bounce: CharacterEase.bounce.evaluate(u)
            case .anticipate: CharacterEase.anticipate.evaluate(u)
            case .outExpo: CharacterEase.outExpo.evaluate(u)
            case .inOutBack: CharacterEase.inOutBack.evaluate(u)
            }
        }
    }

    package struct Key: Sendable, Equatable {
        package var t: Double
        package var value: Double
        package var ease: Ease = .linear
    }

    package var keys: [Key]

    package static func constant(_ value: Double) -> Self { Self(keys: [Key(t: 0, value: value)]) }

    package func value(at t: Double) -> Double {
        guard let first = keys.first else { return 0 }
        if t <= first.t { return first.value }
        for (a, b) in zip(keys, keys.dropFirst()) where t <= b.t {
            let span = b.t - a.t
            guard span > 0 else { return b.value }
            return a.value + (b.value - a.value) * b.ease.apply((t - a.t) / span)
        }
        return keys.last?.value ?? 0
    }

    package func scaled(_ k: Double) -> Self { Self(keys: keys.map { Key(t: $0.t, value: $0.value * k, ease: $0.ease) }) }

    /// When the curve's last key lands.
    package var end: Double { keys.last?.t ?? 0 }
}

/// A parameter in a recipe: a number, `{"curve": [[time, value, "ease"?], …]}`, or `{"ref": name, "scale": k}` reusing a
/// curve another block registered (a warp that follows its ring).
package enum EffectParam: Sendable, Decodable {
    case number(Double)
    case curve([(EffectTimeRef, Double, EffectCurve.Ease)])
    case ref(String, scale: Double)

    private enum Keys: String, CodingKey { case curve, ref, scale }

    package init(from decoder: any Decoder) throws {
        if let value = try? decoder.singleValueContainer().decode(Double.self) { self = .number(value); return }
        let c = try decoder.container(keyedBy: Keys.self)
        if let name = try c.decodeIfPresent(String.self, forKey: .ref) {
            self = .ref(name, scale: try c.decodeIfPresent(Double.self, forKey: .scale) ?? 1)
            return
        }
        var rows = try c.nestedUnkeyedContainer(forKey: .curve)
        var keys: [(EffectTimeRef, Double, EffectCurve.Ease)] = []
        while !rows.isAtEnd {
            var row = try rows.nestedUnkeyedContainer()
            let t = try row.decode(EffectTimeRef.self)
            let v = try row.decode(Double.self)
            let ease = row.isAtEnd ? .linear : try row.decode(EffectCurve.Ease.self)
            keys.append((t, v, ease))
        }
        self = .curve(keys)
    }

    /// The curve in seconds, with `unit` applied to its values (design points × scale, say). Refs return already-scaled
    /// curves from `named`, so `unit` applies only to numbers and literal curves.
    package func resolve(_ timeline: EffectTimeline, named: [String: EffectCurve], unit: Double = 1) -> EffectCurve {
        switch self {
        case let .number(v): .constant(v * unit)
        case let .curve(keys):
            EffectCurve(keys: keys.map { EffectCurve.Key(t: timeline.resolve($0.0), value: $0.1 * unit, ease: $0.2) }
                .sorted { $0.t < $1.t })
        case let .ref(name, scale): (named[name] ?? .constant(0)).scaled(scale)
        }
    }

    /// Labels and refs this parameter names that are not defined.
    package func problems(_ timeline: EffectTimeline, named: Set<String>) -> [String] {
        switch self {
        case .number: []
        case let .curve(keys): keys.flatMap { timeline.unknownLabels(in: $0.0) }
        case let .ref(name, _): named.contains(name) ? [] : [name]
        }
    }
}

/// The recipe form of a timeline.
package struct EffectTimelineSpec: Sendable, Decodable {
    package struct Act: Sendable, Decodable {
        package let id: String
        package let start: Double
        package let end: Double
    }

    package struct Beat: Sendable, Decodable {
        package let id: String
        package let t: Double
    }

    package var acts: [Act]?
    package var beats: [Beat]?
    /// `[[showTime, scriptTime], …]`.
    package var remap: [[Double]]?

    package var timeline: EffectTimeline {
        var timeline = EffectTimeline()
        timeline.acts = (acts ?? []).map { .init(id: $0.id, start: $0.start, end: max($0.start, $0.end)) }
        for beat in beats ?? [] { timeline.beats[beat.id] = beat.t }
        timeline.remap = (remap ?? []).filter { $0.count == 2 }.map { (show: $0[0], script: $0[1]) }.sorted { $0.show < $1.show }
        return timeline
    }
}

extension EffectStage {
    /// Swift choreographies: name an act or a beat so later blocks, cues and passes can refer to it.
    package mutating func act(_ id: String, _ start: Double, _ end: Double) {
        script.timeline.acts.append(.init(id: id, start: start, end: max(start, end)))
    }

    package mutating func beat(_ id: String, at t: Double) { script.timeline.beats[id] = t }

    package func time(_ ref: EffectTimeRef) -> Double { script.timeline.resolve(ref) }
}
