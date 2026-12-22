#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Layer and color lowering helpers for Schema 5 visual/interaction blocks into `EffectRecipe.Layer` compiler inputs.
package enum EffectRecipeMigration {
    package struct Failure: Error, Sendable, Equatable, CustomStringConvertible {
        package let path: String
        package let message: String
        package var description: String { "\(path): \(message)" }
    }

    typealias Object = [String: Any]

    static func lower(nested block: Object, at path: String, timeline: Object) throws(Failure) -> Object {
        var block = colors(block) as? Object ?? block
        if let layer = block["layer"] as? Object { block["layer"] = try lower(layer: layer, at: path + "/layer", timeline: timeline) }
        return block
    }

    static func lower(layer: Object, at path: String, timeline: Object) throws(Failure) -> Object {
        var out: Object = [:]
        let shape = (layer["shape"] as? String) ?? ""
        let parts = shape.split(separator: ".", maxSplits: 1).map(String.init)
        let kind = parts.first ?? ""
        out["kind"] = kind
        let modifiers = layer["modifiers"] as? Object ?? [:]
        if parts.count == 2 {
            let variant = parts[1]
            if kind == "emblem" {
                out["emblem"] = variant
            } else if let trail = EffectShapeVariants.legacyTrail(kind: kind, variant: variant) {
                guard modifiers["trail"] == nil else {
                    throw Failure(path: path + "/modifiers/trail", message: "a named variant (\(shape)) sets the sub-shape; drop `trail`")
                }
                out["trail"] = trail
            } else {
                throw Failure(path: path + "/shape", message: "no variant \(variant) of \(kind)")
            }
        }
        out["layer"] = layer["layer"]
        out["count"] = layer["count"]
        out["fixed"] = layer["fixedCount"]
        out["colors"] = (layer["colors"] as? [Any])?.map(color)
        out["material"] = layer["material"]
        out["entrance"] = layer["entrance"]

        let emitter = layer["emitter"] as? Object ?? [:]
        switch emitter["type"] as? String {
        case "area":
            out["x"] = emitter["x"]
            out["y"] = emitter["y"]
        case "point":
            out["at"] = emitter["at"]
            out["x"] = emitter["offsetX"]
            out["y"] = emitter["offsetY"]
        case "touch":
            out["x"] = emitter["offsetX"]
            out["y"] = emitter["offsetY"]
        default:
            throw Failure(path: path + "/emitter", message: "unknown emitter")
        }
        let velocity = layer["velocity"] as? Object ?? [:]
        out["vx"] = velocity["x"]
        out["vy"] = velocity["y"]
        out["speed"] = velocity["speed"]
        out["angle"] = velocity["angle"]

        let timing = layer["timing"] as? Object ?? [:]
        out["delay"] = timing["delay"]
        out["life"] = timing["life"]
        if let start = timing["start"] {
            // `timing.start` shifts the whole delay range: resolved here against the timeline, so the plan type (and with
            // it every legacy plan) is unchanged.
            guard let offset = resolve(start, in: timeline) else {
                throw Failure(path: path + "/timing/start", message: "names a label the timeline does not define")
            }
            switch timing["delay"] {
            case let pair as [NSNumber] where pair.count == 2: out["delay"] = [pair[0].doubleValue + offset, pair[1].doubleValue + offset]
            case let single as NSNumber: out["delay"] = single.doubleValue + offset
            default: out["delay"] = offset
            }
        }
        out["size"] = layer["size"]
        let forces = layer["forces"] as? Object ?? [:]
        out["gravity"] = forces["gravity"]
        out["drag"] = forces["drag"]

        if let motion = layer["motion"] as? Object {
            switch motion["type"] as? String {
            case "spring":
                var spring = motion
                spring.removeValue(forKey: "type")
                out["spring"] = spring
            case "orbit":
                out["orbit"] = true
                out["radius"] = motion["radius"]
                out["spinRate"] = motion["spinRate"]
            case "wave":
                let amplitude = motion["amplitude"] as? [Any] ?? []
                let frequency = motion["frequency"] as? [Any] ?? []
                out["wave"] = amplitude + frequency
                out["glide"] = motion["glide"]
            case "homing":
                var homing = motion
                homing.removeValue(forKey: "type")
                out["homing"] = homing
            case "bounce":
                var bounce = motion
                bounce.removeValue(forKey: "type")
                out["bounce"] = bounce
            case "figureEight":
                var fig = motion
                fig.removeValue(forKey: "type")
                out["figureEight"] = fig
            case "bezier":
                var bezier = motion
                bezier.removeValue(forKey: "type")
                out["bezier"] = bezier
            case "gust":
                var gust = motion
                gust.removeValue(forKey: "type")
                out["gust"] = gust
            default:
                break  // ballistic
            }
        }
        for (key, value) in modifiers where out[key] == nil { out[key] = value }
        if let beam = layer["beam"] as? Object {
            out["reach"] = beam["reach"]
            out["lit"] = beam["lit"]
        }
        if let stroke = layer["stroke"] as? Object {
            out["points"] = stroke["points"]
            out["segment"] = stroke["segment"]
            out["solid"] = stroke["solid"]
        }
        return out
    }

    /// Seconds for a schema 4 time reference (`EffectTimeline.resolve`): a number, `{at, offset}` (a beat, else an act's
    /// start) or `{act, u}`. Nil for a label the timeline does not define.
    static func resolve(_ ref: Any, in timeline: Object) -> Double? {
        if let seconds = ref as? NSNumber { return seconds.doubleValue }
        guard let ref = ref as? Object else { return nil }
        let beats = timeline["beats"] as? [Object] ?? []
        let acts = timeline["acts"] as? [Object] ?? []
        func act(_ id: String) -> Object? { acts.first { $0["id"] as? String == id } }
        func number(_ value: Any?) -> Double { (value as? NSNumber)?.doubleValue ?? 0 }
        if let label = ref["at"] as? String {
            let base = beats.first { $0["id"] as? String == label }.map { number($0["t"]) } ?? act(label).map { number($0["start"]) }
            return base.map { $0 + number(ref["offset"]) }
        }
        if let label = ref["act"] as? String, let act = act(label) {
            let start = number(act["start"]), end = number(act["end"])
            return start + (end - start) * number(ref["u"])
        }
        return nil
    }

    /// `#RRGGBB(AA)` as `[r, g, b(, a)]`; arrays pass through.
    static func color(_ value: Any) -> Any {
        guard let text = value as? String, text.hasPrefix("#"), let bits = UInt64(text.dropFirst(), radix: 16) else { return value }
        let digits = text.count - 1
        let channels = digits == 8 ? 4 : 3
        return (0..<channels).map { index -> Double in
            let shift = UInt64((channels - 1 - index) * 8)
            return Double((bits >> shift) & 0xFF) / 255
        }
    }

    /// `color` and `colors` values anywhere in a block, converted by `color(_:)`.
    static func colors(_ value: Any) -> Any {
        guard var object = value as? Object else { return value }
        if let single = object["color"] { object["color"] = color(single) }
        if let many = object["colors"] as? [Any] { object["colors"] = many.map(color) }
        return object
    }
}

