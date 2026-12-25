import HaloFXCore
#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(SwiftUI)
import SwiftUI
#endif

/// A canonical hash of a whole execution plan, for golden tests (ROADMAP M1: identical plans before and after every
/// refactor). It walks the value by reflection, so every stored field is covered, including fields added later.
///
/// Stable across refactors by construction: it feeds field labels and leaf values only, never type names; doubles by
/// their exact bit pattern; dictionary and set entries in sorted order (Swift's hashing order changes per process).
/// A SwiftUI `Color` goes through `colorToken` (its description and resolved components); since D1 plan colours are
/// `EffectColor`, a plain struct hashed field by field.
package enum PlanHash {
    /// FNV-1a, 64 bit: portable and dependency-free (no CryptoKit on Linux).
    package struct FNV {
        private(set) var value: UInt64 = 0xcbf2_9ce4_8422_2325
        mutating func feed(_ text: String) {
            for byte in text.utf8 { value = (value ^ UInt64(byte)) &* 0x0000_0100_0000_01B3 }
            value = (value ^ 0xff) &* 0x0000_0100_0000_01B3  // token separator
        }
        var hex: String { let s = String(value, radix: 16); return String(repeating: "0", count: 16 - s.count) + s }
    }

    /// `colors` also reads the colours of passes (`SIMD4<Float>`). Without it they are opaque, as they were when
    /// `golden_plans_v2.json` and the plan vectors were recorded; `PassColorTests` pins them in a file of their own.
    package static func hash(_ value: Any, colors: Bool = false) -> String {
        var fnv = FNV()
        walk(value, label: "root", into: &fnv, depth: 0, colors: colors)
        return fnv.hex
    }

    /// The canonical text of a value (used for sorting dictionary and set entries).
    package static func text(_ value: Any, colors: Bool = false) -> String {
        var fnv = FNV()
        walk(value, label: "", into: &fnv, depth: 0, colors: colors)
        return fnv.hex
    }

    /// Optional plan fields that are left out of the hash while empty (`nil`), so that adding one does not change the
    /// hash of a plan that does not use it. A set value is still hashed. `CanonicalPlan` applies the same rule, so both
    /// conformance files agree. Every entry was added by `15a5ab9`:
    /// - `customTextProfile` (`EffectScript`): Schema 5 `visual.text`; a compile-time input whose result is already
    ///   hashed as `textParticles`.
    /// - `homing`, `bounce`, `figureEight`, `bezier`, `gust` (`EffectRecipe.Layer`, held by `interactions[].layer`):
    ///   recipe-addressable motions; `nil` means the layer keeps the motion it had before they existed.
    /// Walked as `nil`, they changed every golden plan and plan vector without any particle, time, colour or cue changing.
    /// - `performance` (`EffectVariation`, ADR-0031): variation version 2's per-send performance; `nil` in version 1 and in
    ///   a plan built without a variation, which therefore hash exactly as before version 2.
    package static let omittedWhenNil: Set<String> = [
        "customTextProfile", "homing", "bounce", "figureEight", "bezier", "gust",
        "camera", "events", "pointLights", "emojiFragments", "stretch", "sizeCurve", "opacityCurve", "colorCurve",
        "performance", "layerExtras", "glyphTable", "centerPath", "captured", "blade", "chain",
        "hits", "maskIndex", "planeDepth", "masks", "liquids", "assembly", "casts", "parallax", "changes", "feel",
        "flexes", "sway", "anchorPart", "part", "focus", "loop", "copyOf", "acting", "press",
    ]

    /// Extra leaf types a caller can teach the hasher (the RGBA colour type after D1 registers itself here).
    nonisolated(unsafe) package static var customLeaf: (Any) -> String? = { _ in nil }

    static func leaf(_ value: Any) -> String? {
        if let custom = customLeaf(value) { return custom }
        switch value {
        case let v as Double: return "d\(String(v.bitPattern, radix: 16))"
        case let v as Float: return "f\(String(v.bitPattern, radix: 16))"
        case let v as CGFloat: return "d\(String(Double(v).bitPattern, radix: 16))"
        // A vector has no children to walk.
        case let v as SIMD2<Float>: return "f\(String(v.x.bitPattern, radix: 16)),\(String(v.y.bitPattern, radix: 16))"
        case let v as Bool: return v ? "T" : "F"
        case let v as String: return "s\(v.utf8.count):\(v)"
        case let v as Int: return "i\(v)"
        case let v as Int64: return "i\(v)"
        case let v as Int32: return "i\(v)"
        case let v as UInt64: return "u\(v)"
        case let v as UInt32: return "u\(v)"
        case let v as UInt8: return "u\(v)"
        case let v as UInt: return "u\(v)"
        default: break
        }
        #if canImport(SwiftUI)
        if let color = value as? Color { return colorToken(color) }
        #endif
        return nil
    }

    #if canImport(SwiftUI)
    /// A SwiftUI colour as it draws: its description and its components resolved in a default (light) environment.
    static func colorToken(_ color: Color) -> String {
        let r = color.resolve(in: EnvironmentValues())
        let parts = [r.red, r.green, r.blue, r.opacity].map { String($0.bitPattern, radix: 16) }
        return "c\(color.description)|\(parts.joined(separator: ","))"
    }
    #endif

    /// True for an `omittedWhenNil` field holding `nil`, an empty collection/dictionary, or default `0.0` (`stretch`).
    package static func isOmitted(label: String?, value: Any) -> Bool {
        guard let label, omittedWhenNil.contains(label) else { return false }
        if label == "stretch", let d = value as? Double { return d == 0 }
        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
        case .optional, .collection, .dictionary, .set:
            return mirror.children.isEmpty
        default:
            return false
        }
    }

    private static func walk(_ value: Any, label: String, into fnv: inout FNV, depth: Int, colors: Bool) {
        fnv.feed(label)
        if colors, let v = value as? SIMD4<Float> {
            fnv.feed("f" + (0..<4).map { String(v[$0].bitPattern, radix: 16) }.joined(separator: ","))
            return
        }
        if let token = leaf(value) { fnv.feed(token); return }
        precondition(depth < 64, "PlanHash: value nested too deeply (a cycle?) at \(label)")
        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
        case .optional:
            if let child = mirror.children.first { walk(child.value, label: "?", into: &fnv, depth: depth + 1, colors: colors) }
            else { fnv.feed("nil") }
        case .enum:
            if mirror.children.isEmpty { fnv.feed("e:\(value)") }
            for child in mirror.children { walk(child.value, label: "e:\(child.label ?? "_")", into: &fnv, depth: depth + 1, colors: colors) }
        case .dictionary, .set:
            let entries = mirror.children.map { text($0.value, colors: colors) }.sorted()
            fnv.feed("n\(entries.count)")
            for entry in entries { fnv.feed(entry) }
        case .collection:
            fnv.feed("n\(mirror.children.count)")
            for child in mirror.children { walk(child.value, label: "", into: &fnv, depth: depth + 1, colors: colors) }
        default:
            if mirror.children.isEmpty { fnv.feed("v") }  // opaque leaf (a closure, an empty struct): no type names
            for child in mirror.children where !isOmitted(label: child.label, value: child.value) {
                walk(child.value, label: child.label ?? "_", into: &fnv, depth: depth + 1, colors: colors)
            }
        }
    }
}
