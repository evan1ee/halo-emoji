#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// The one way a recipe enters the runtime ([RECIPE_VALIDATION](docs/recipes/RECIPE_VALIDATION.md)): a recipe is never
/// trusted because of where it came from (AGENTS.md rule 5), and is either read whole or refused whole with every reason
/// and its declared fallback (rule 4).
///
/// V0 size → JSON → V1 version (schema 5 only) → V2 structure (the embedded JSON Schema) →
/// `requires` (runtime, registry revision, capabilities) → parse → semantic checks (`EffectRecipeV5.problems`).
package enum EffectRecipeReader {
    /// Recipes are capped at 256 KB (docs/security/SECURITY_MODEL.md).
    package static let maximumBytes = 256 * 1024

    /// How deep a recipe's lists and objects may nest.
    package static let maximumDepth = 32

    /// How deep `data` nests, counted on the bytes, before anything walks it.
    private static func nesting(of data: Data) -> Int {
        var depth = 0, deepest = 0, quoted = false, escaped = false
        for byte in data {
            if escaped { escaped = false; continue }
            switch byte {
            case UInt8(ascii: "\\"): escaped = quoted
            case UInt8(ascii: "\""): quoted.toggle()
            case UInt8(ascii: "["), UInt8(ascii: "{"): if !quoted { depth += 1; deepest = max(deepest, depth) }
            case UInt8(ascii: "]"), UInt8(ascii: "}"): if !quoted { depth -= 1 }
            default: break
            }
        }
        return deepest
    }

    package struct Refusal: Error, Sendable, Equatable, CustomStringConvertible {
        /// Every reason, most fundamental first.
        package let problems: [String]
        /// `requires.fallback`, when the recipe could be read far enough to name one.
        package let fallback: String?
        package var description: String { problems.joined(separator: "; ") }

        package init(problems: [String], fallback: String?) { (self.problems, self.fallback) = (problems, fallback) }
    }

    /// Reads a Halo Emoji (schema 5) recipe into a playable `EffectDefinition`.
    package static func readAny(_ data: Data) -> Result<EffectDefinition, Refusal> {
        guard data.count <= maximumBytes else {
            return .failure(Refusal(problems: ["the recipe is \(data.count) bytes; the limit is \(maximumBytes)"], fallback: nil))
        }
        guard nesting(of: data) <= maximumDepth else {
            return .failure(Refusal(problems: ["the recipe nests deeper than \(maximumDepth)"], fallback: nil))
        }
        guard let object = try? JSONSerialization.jsonObject(with: data), let json = object as? [String: Any] else {
            return .failure(Refusal(problems: ["not a JSON object"], fallback: nil))
        }
        return readAny(json: json)
    }

    package static func readAny(json: [String: Any]) -> Result<EffectDefinition, Refusal> {
        let format = json["format"] as? String
        let schema = (json["schema"] as? NSNumber)?.intValue
        guard format == "halo-emoji.recipe" || schema == 5 else {
            let fallback = (json["requires"] as? [String: Any])?["fallback"] as? String
            return .failure(Refusal(
                problems: ["schema \(schema.map(String.init) ?? "missing") is not supported; this runtime reads schema 5 (halo-emoji.recipe) only"],
                fallback: fallback
            ))
        }
        return readV5(json: json).map { recipe in
            var definition = EffectDefinition.recipeV5(recipe, as: recipe.id)
            definition.minimumTier = ((json["quality"] as? [String: Any])?["minimumTier"] as? String).flatMap(EffectTier.init(named:))
            definition.fallback = (json["requires"] as? [String: Any])?["fallback"] as? String
            return definition
        }
    }

    package static func readV5(json: [String: Any]) -> Result<EffectRecipeV5, Refusal> {
        let fallback = (json["requires"] as? [String: Any])?["fallback"] as? String
        func refuse(_ problems: [String]) -> Result<EffectRecipeV5, Refusal> { .failure(Refusal(problems: problems, fallback: fallback)) }

        let structural = RecipeSchemaValidator.v5.problems(json)
        if !structural.isEmpty { return refuse(structural.map(\.description)) }

        if let requires = json["requires"] as? [String: Any] {
            var unmet: [String] = []
            if let runtime = requires["runtime"] as? String, !HaloFXVersion.satisfies(runtime) {
                unmet.append("needs runtime \(runtime); this is \(HaloFXVersion.current)")
            }
            if let registry = (requires["registry"] as? NSNumber)?.intValue, registry > EffectCapabilities.registryRevision {
                unmet.append("/requires/registry: needs registry revision \(registry); this runtime has \(EffectCapabilities.registryRevision) (S14)")
            }
            for id in requires["capabilities"] as? [String] ?? [] {
                if id == "shape.emblem" || id.hasPrefix("shape.emblem.") {
                    unmet.append("/requires/capabilities: deprecated `\(id)` is forbidden (S18)")
                } else if !EffectCapabilities.playable.contains(id) {
                    unmet.append("/requires/capabilities: needs capability \(id), which this runtime cannot play from a recipe (\(EffectCapabilities.known.contains(id) ? "S6" : "S1"))")
                }
            }
            if !unmet.isEmpty { return refuse(unmet) }
        }

        let parsed = EffectRecipeV5.parse(json: json)
        let problems = parsed.problems
        return problems.isEmpty ? .success(parsed) : refuse(problems)
    }
}

/// This runtime's version, for `requires.runtime` (`>=0.4`). Bumped with each release (docs/integration/RELEASE_PROCESS.md).
package enum HaloFXVersion {
    package static let current = "0.6.0"

    static func parts(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0) ?? 0 } + [0, 0, 0]
    }

    /// Whether this runtime meets `>=x.y(.z)`.
    package static func satisfies(_ requirement: String) -> Bool {
        guard requirement.hasPrefix(">=") else { return false }
        let need = parts(String(requirement.dropFirst(2))), have = parts(current)
        for index in 0..<3 where need[index] != have[index] { return have[index] > need[index] }
        return true
    }
}

extension EffectCapabilities {
    /// The Capability Registry revision this runtime's export corresponds to (`registry` in the generated file; the
    /// registry test checks they agree).
    package static let registryRevision = 28

    /// Every capability id of the registry, whatever its status here.
    package static let known: Set<String> = Set(entries.map(\.id))

    /// Capability ids a recipe may require here: those with iOS status `recipe` or `degraded`.
    package static let playable: Set<String> = Set(entries.filter { $0.ios == "recipe" || $0.ios == "degraded" }.map(\.id))
}
