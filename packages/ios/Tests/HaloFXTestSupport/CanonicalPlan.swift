import Foundation
import HaloFXArchive
import HaloFXCore
import HaloFXLibrary
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// The cross-platform form of an execution plan (CROSS_PLATFORM_VALIDATION, level 2): canonical JSON with every float
/// quantised to an integer number of quanta, hashed with SHA-256. Swift and TypeScript produce it independently; equal
/// text means equal plans, whatever each platform's libm did in the last bits.
///
/// - Objects: stored property names (Swift labels), keys sorted; arrays in order; no whitespace.
/// - Floats (`Double`, `Float`, `CGFloat`): `round(v × 4096)`, half away from zero, as a JSON integer.
/// - `Int` family: JSON integers. `UInt64` and `UInt`: decimal strings (JavaScript numbers can't hold them).
/// - Enums: a case without payload is its name as a string; a case with payload is `{"<case>": payload}`.
/// - Optionals: `null` when empty, except the fields named in `PlanHash.omittedWhenNil`, which are left out when empty.
///   Tuples: arrays. Dictionaries: objects keyed by the key's description. Sets: sorted.
package enum CanonicalPlan {
    package static let quantum = 4096.0

    package static func text(_ value: Any) -> String { encode(value, depth: 0) }

    package static func sha256(_ value: Any) -> String { SHA256.hex(Array(text(value).utf8)) }

    private static func number(_ v: Double) -> String {
        precondition(v.isFinite, "CanonicalPlan: a plan holds a non-finite number")
        return String(Int64((v * quantum).rounded()))
    }

    private static func string(_ s: String) -> String {
        var out = "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case _ where scalar.value < 0x20: out += String(format: "\\u%04x", scalar.value)
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }

    private static func object(_ entries: [(String, String)]) -> String {
        "{" + entries.sorted { Array($0.0.utf16).lexicographicallyPrecedes(Array($1.0.utf16)) }
            .map { "\(string($0.0)):\($0.1)" }.joined(separator: ",") + "}"
    }

    private static func encode(_ value: Any, depth: Int) -> String {
        precondition(depth < 64, "CanonicalPlan: value nested too deeply")
        switch value {
        case let v as Double: return number(v)
        case let v as Float: return number(Double(v))
        case let v as CGFloat: return number(Double(v))
        case let v as Bool: return v ? "true" : "false"
        case let v as String: return string(v)
        case let v as Int: return String(v)
        case let v as Int64: return String(v)
        case let v as Int32: return String(v)
        case let v as UInt32: return String(v)
        case let v as UInt8: return String(v)
        case let v as UInt64: return string(String(v))
        case let v as UInt: return string(String(v))
        default: break
        }
        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
        case .optional:
            guard let child = mirror.children.first else { return "null" }
            return encode(child.value, depth: depth + 1)
        case .enum:
            guard let child = mirror.children.first, let label = child.label else { return string("\(value)") }
            return object([(label, encode(child.value, depth: depth + 1))])
        case .tuple:
            return "[" + mirror.children.map { encode($0.value, depth: depth + 1) }.joined(separator: ",") + "]"
        case .collection:
            return "[" + mirror.children.map { encode($0.value, depth: depth + 1) }.joined(separator: ",") + "]"
        case .set:
            return "[" + mirror.children.map { encode($0.value, depth: depth + 1) }.sorted().joined(separator: ",") + "]"
        case .dictionary:
            return object(mirror.children.map { entry in
                let pair = Array(Mirror(reflecting: entry.value).children)
                return ("\(pair[0].value)", encode(pair[1].value, depth: depth + 1))
            })
        default:
            // An optional added after the baseline and left empty is not written (`PlanHash.omittedWhenNil`).
            return object(mirror.children.enumerated()
                .filter { !PlanHash.isOmitted(label: $1.label, value: $1.value) }
                .map { ($1.label ?? "_\($0)", encode($1.value, depth: depth + 1)) })
        }
    }
}

// MARK: The plan conformance set

/// The configurations every recipe is compiled for (CROSS_PLATFORM_VALIDATION, seed set). Names are part of the
/// vector file: never rename one, only add.
package enum PlanVectors {
    package static let seeds: [UInt64] = [0, 1, 42, 4_294_967_295]
    package static let stages: [(String, CGSize)] = [("390x844", CGSize(width: 390, height: 844)),
                                                     ("1024x768", CGSize(width: 1024, height: 768))]
    package static let tiers: [EffectTier] = [.mobile, .high]

    package static var releaseIDs: [String] { ((try? EffectRecipeBook.loaded.get()) ?? []).filter(\.problems.isEmpty).map(\.id) }

    /// Every shipped recipe: the release book, then the archive's, each in file order.
    package static var recipeIDs: [String] {
        let release = releaseIDs
        let archived = ((try? EffectArchive.recipes.loaded.get()) ?? []).filter(\.problems.isEmpty).map(\.id)
        return release + archived
    }

    package static func configurations(_ effect: String, in library: EffectLibrary = .complete) -> [(String, () -> EffectScript)] {
        var out: [(String, () -> EffectScript)] = []
        for seed in seeds {
            for intensity in EffectIntensity.allCases {
                for (stageName, size) in stages {
                    for tier in tiers {
                        out.append(("seed\(seed)-\(intensity)-\(stageName)-\(tier)", {
                            EffectScript(effect: effect, seed: seed, size: size, intensity: intensity, tier: tier,
                                         in: library)
                        }))
                    }
                }
            }
        }
        return out
    }

    /// The configuration whose whole canonical plan the vector file carries, so a mismatch can name its first field.
    package static let sampleConfiguration = "seed1-normal-390x844-high"

    package static var url: URL {
        GoldenPlans.url.deletingLastPathComponent().appendingPathComponent("plan_vectors_v1.json")
    }

    package static var samplesURL: URL {
        GoldenPlans.url.deletingLastPathComponent().appendingPathComponent("plan_samples_v1.json")
    }
}

// MARK: The Halo Emoji v1.0 catalogue (Schema 5)

/// The 30 shipped Schema 5 recipes (`EffectLibrary.haloEmoji`, `spec/catalogue/v1.json`), compiled for the same seed set
/// and configuration names as `PlanVectors`, in `spec/conformance/plan_vectors_halo_emoji_v1.json`. A separate file, so
/// the `plan_vectors_v1.json` contract (the Schema 3 books) is unchanged. A v5 plan sets `customTextProfile` from
/// `visual.text`, so that field is in every canonical plan here (`PlanHash.omittedWhenNil` drops it only while `nil`).
package enum HaloEmojiPlanVectors {
    /// Catalogue order (`HaloEmojiCatalogueBook.orderedIDs`).
    package static var recipeIDs: [String] { HaloEmojiCatalogueBook.orderedIDs }

    package static func configurations(_ effect: String) -> [(String, () -> EffectScript)] {
        PlanVectors.configurations(effect, in: .haloEmoji)
    }

    package static var url: URL {
        GoldenPlans.url.deletingLastPathComponent().appendingPathComponent("plan_vectors_halo_emoji_v1.json")
    }
}

// MARK: SHA-256 (FIPS 180-4), dependency-free for Linux

package enum SHA256 {
    private static let k: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ]

    private static func rotr(_ x: UInt32, _ n: UInt32) -> UInt32 { (x >> n) | (x << (32 - n)) }

    package static func hex(_ message: [UInt8]) -> String {
        var h: [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
        var data = message
        let bitLength = UInt64(message.count) &* 8
        data.append(0x80)
        while data.count % 64 != 56 { data.append(0) }
        for shift in stride(from: 56, through: 0, by: -8) { data.append(UInt8(truncatingIfNeeded: bitLength >> UInt64(shift))) }
        var w = [UInt32](repeating: 0, count: 64)
        for chunk in stride(from: 0, to: data.count, by: 64) {
            for i in 0..<16 {
                let b = chunk + i * 4
                w[i] = UInt32(data[b]) << 24 | UInt32(data[b + 1]) << 16 | UInt32(data[b + 2]) << 8 | UInt32(data[b + 3])
            }
            for i in 16..<64 {
                let s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3)
                let s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10)
                w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
            }
            var a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7]
            for i in 0..<64 {
                let s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)
                let ch = (e & f) ^ (~e & g)
                let t1 = hh &+ s1 &+ ch &+ k[i] &+ w[i]
                let s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)
                let maj = (a & b) ^ (a & c) ^ (b & c)
                let t2 = s0 &+ maj
                hh = g; g = f; f = e; e = d &+ t1; d = c; c = b; b = a; a = t1 &+ t2
            }
            h[0] &+= a; h[1] &+= b; h[2] &+= c; h[3] &+= d; h[4] &+= e; h[5] &+= f; h[6] &+= g; h[7] &+= hh
        }
        return h.map { let s = String($0, radix: 16); return String(repeating: "0", count: 8 - s.count) + s }.joined()
    }
}
