#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import HaloFXCore
import HaloFXLibrary
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// The expressive conformance probes (ADR-0033): `spec/conformance/expressive/probes.json`, written by
/// `tools/spec-check/bin/build-catalog.mjs`, each a pair of minimal Schema 5 recipes that differ in one field or capability.
package enum ExpressiveProbes {
    package static let directory = GoldenPlans.url.deletingLastPathComponent().appendingPathComponent("expressive")
    package static let size = CGSize(width: 390, height: 844)

    package struct Probe {
        package let id: String
        package let section: String
        package let raw: [String: Any]
        package var group: String? { raw["group"] as? String }
        /// Built as a varied send: what one seed leaves out another may show, so these are measured over several.
        package var varies: Bool { raw["context"] as? String == "vary" }
        package var key: String { "\(section)/\(id)" }
    }

    /// A message rasterised as a solid block: enough to place text particles on any platform.
    struct BlockGlyphs: GlyphRasterizer {
        func rasterize(_ text: String, width: Int, height: Int, maxLines: Int) -> [UInt8]? {
            let rows: Range<Int> = (height / 3)..<(height * 2 / 3), columns: Range<Int> = (width / 5)..<(width * 4 / 5)
            return (0..<(width * height)).map { (i: Int) -> UInt8 in
                rows.contains(i / width) && columns.contains(i % width) ? 255 : 0
            }
        }
    }

    package struct Refused: Error, CustomStringConvertible { package let description: String }

    package struct Book {
        let contexts: [String: [String: Any]]
        package let probes: [Probe]

        package init() throws {
            let data = try Data(contentsOf: directory.appendingPathComponent("probes.json"))
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let contexts = root["contexts"] as? [String: [String: Any]] else { throw Refused(description: "probes.json is not a probe book") }
            self.contexts = contexts
            probes = ["fields", "times", "eases", "params", "casting", "capabilities"].flatMap { section in
                (root[section] as? [[String: Any]] ?? []).map { Probe(id: $0["id"] as? String ?? "?", section: section, raw: $0) }
            }
        }

        /// The finished plan of one side (`a` or `b`), built as a first send with `seed` would be.
        package func script(_ probe: Probe, _ side: String, seed: UInt64 = 7) throws -> EffectScript {
            try script(probe, path: probe.raw["path"] as? String ?? "", value: probe.raw[side] ?? NSNull(), name: side, seed: seed)
        }

        /// The plan without the block named by the probe's `without` pointer; nil when it names none.
        package func script(without probe: Probe, seed: UInt64) throws -> EffectScript? {
            guard let path = probe.raw["without"] as? String else { return nil }
            return try? script(probe, path: path, value: NSNull(), name: "without", seed: seed)
        }

        private func script(_ probe: Probe, path: String, value: Any, name side: String, seed: UInt64) throws -> EffectScript {
            var recipe: Any = contexts[probe.raw["context"] as? String ?? ""] ?? [:]
            var options: [String: Any] = [:]
            func put(_ path: String, _ value: Any) {
                if path.hasPrefix("@") { options[String(path.dropFirst())] = value; return }
                recipe = Self.setting(recipe, path.split(separator: "/").map(String.init)[...], value)
            }
            // Shorter pointers first, so a block is set before the keys inside it.
            for (path, value) in (probe.raw["set"] as? [String: Any] ?? [:]).sorted(by: { ($0.key.count, $0.key) < ($1.key.count, $1.key) }) { put(path, value) }
            put(path, value)

            let definition: EffectDefinition
            switch EffectRecipeReader.readAny(try JSONSerialization.data(withJSONObject: recipe)) {
            case let .failure(refusal): throw Refused(description: "\(probe.key) (\(side)): \(refusal.problems.joined(separator: "; "))")
            case let .success(value): definition = value
            }
            var library = EffectLibrary.empty
            do { try library.register(definition) } catch { throw Refused(description: "\(probe.key) (\(side)): \(error.problems)") }
            let intensity: EffectIntensity = options["intensity"] as? String == "epic" ? .epic : .normal
            let tier: EffectTier = options["tier"] as? String == "mobile" ? .mobile : .high
            return EffectScript(effect: definition.id, seed: seed, size: size, intensity: intensity, message: options["message"] as? String,
                                glyphs: BlockGlyphs(), tier: tier, shadersAvailable: options["shaders"] as? Bool ?? true,
                                variation: probe.varies ? .resolve(effect: definition.id, seed: seed, library: library) : .neutral, in: library)
        }

        private static func setting(_ node: Any, _ keys: ArraySlice<String>, _ value: Any) -> Any {
            guard let key = keys.first else { return value }
            let remove = keys.count == 1 && value is NSNull
            if var array = node as? [Any], let index = Int(key) {
                if remove { if index < array.count { array.remove(at: index) } } else if index < array.count {
                    array[index] = setting(array[index], keys.dropFirst(), value)
                } else { array.append(setting([String: Any](), keys.dropFirst(), value)) }
                return array
            }
            var object = node as? [String: Any] ?? [:]
            if remove { object.removeValue(forKey: key) } else { object[key] = setting(object[key] ?? [String: Any](), keys.dropFirst(), value) }
            return object
        }
    }

    /// Bookkeeping that no engine plays: differences only here do not count as an effect.
    private static let notPlayed: Set<String> = ["timeline", "seed", "customTextProfile", "events", "tier", "variation"]

    /// Each played part of a plan (`light`, `cues`, `characters`, …) with its canonical hash.
    package static func parts(_ script: EffectScript) -> [String: String] {
        var out: [String: String] = [:]
        for child in Mirror(reflecting: script).children {
            guard let label = child.label, !notPlayed.contains(label) else { continue }
            out[label] = PlanHash.hash(child.value, colors: true)
        }
        // Flicker is added while drawing, from the plan's variation.
        out["flicker"] = PlanHash.hash([script.variation.flicker, script.variation.flicker == 0 ? 0 : script.variation.flickerRate])
        return out
    }

    /// The played parts that differ between two plans, sorted.
    package static func changes(_ a: EffectScript, _ b: EffectScript) -> [String] {
        let x = parts(a), y = parts(b)
        return x.keys.filter { x[$0] != y[$0] }.sorted()
    }
}
