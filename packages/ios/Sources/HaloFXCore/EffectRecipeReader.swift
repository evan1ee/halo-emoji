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
                unmet.append("needs registry revision \(registry); this runtime has \(EffectCapabilities.registryRevision)")
            }
            for id in requires["capabilities"] as? [String] ?? [] where !EffectCapabilities.playable.contains(id) {
                unmet.append("needs capability \(id), which this runtime cannot play from a recipe")
            }
            if !unmet.isEmpty { return refuse(unmet) }
        }

        let touchDepth = (json["interaction"] as? [[String: Any]] ?? []).enumerated()
            .filter { (($0.element["layer"] as? [String: Any])?["modifiers"] as? [String: Any])?["depth"] != nil }
            .map { "/interaction/\($0.offset)/layer/modifiers/depth: depth is for stage layers, not interaction layers (S5)" }
        if !touchDepth.isEmpty { return refuse(touchDepth) }

        let parsed = EffectRecipeV5.parse(json: json)
        let problems = parsed.problems
        return problems.isEmpty ? .success(parsed) : refuse(problems)
    }
}

/// This runtime's version, for `requires.runtime` (`>=0.4`). Bumped with each release (docs/integration/RELEASE_PROCESS.md).
package enum HaloFXVersion {
    package static let current = "0.5.0"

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
    package static let registryRevision = 27

    /// Capability ids a recipe may require here: those with iOS status `recipe` or `degraded`.
    package static let playable: Set<String> = Set(entries.filter { $0.ios == "recipe" || $0.ios == "degraded" }.map(\.id))
}
