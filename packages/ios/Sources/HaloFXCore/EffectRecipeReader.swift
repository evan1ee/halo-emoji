import Foundation

/// The one way a recipe enters the runtime ([RECIPE_VALIDATION](docs/recipes/RECIPE_VALIDATION.md)): a recipe is never
/// trusted because of where it came from (AGENTS.md rule 5), and is either read whole or refused whole with every reason
/// and its declared fallback (rule 4).
///
/// V0 size → JSON → V1 version (schemas 1–3 migrate to 4; newer refused) → V2 structure (the embedded JSON Schema) →
/// `requires` (runtime, registry revision, capabilities) → lowering → semantic checks (`EffectRecipe.problems`).
package enum EffectRecipeReader {
    /// Recipes are capped at 256 KB (docs/security/SECURITY_MODEL.md).
    package static let maximumBytes = 256 * 1024

    package struct Refusal: Error, Sendable, Equatable, CustomStringConvertible {
        /// Every reason, most fundamental first.
        package let problems: [String]
        /// `requires.fallback`, when the recipe could be read far enough to name one.
        package let fallback: String?
        package var description: String { problems.joined(separator: "; ") }
    }

    /// Reads either a Halo FX (schema 1–4) or Halo Emoji (schema 5) recipe into a playable `EffectDefinition`.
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
        let definition = format == "halo-emoji.recipe" || schema == 5
            ? readV5(json: json).map { EffectDefinition.recipeV5($0, as: $0.id) }
            : read(json: json).map { EffectDefinition.recipe($0, as: $0.id) }
        return definition.map {
            var definition = $0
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

        let parsed = EffectRecipeV5.parse(json: json)
        let problems = parsed.problems
        return problems.isEmpty ? .success(parsed) : refuse(problems)
    }

    package static func read(_ data: Data) -> Result<EffectRecipe, Refusal> {
        guard data.count <= maximumBytes else {
            return .failure(Refusal(problems: ["the recipe is \(data.count) bytes; the limit is \(maximumBytes)"], fallback: nil))
        }
        guard let object = try? JSONSerialization.jsonObject(with: data), let json = object as? [String: Any] else {
            return .failure(Refusal(problems: ["not a JSON object"], fallback: nil))
        }
        return read(json: json)
    }

    package static func read(json: [String: Any]) -> Result<EffectRecipe, Refusal> {
        let fallback = (json["requires"] as? [String: Any])?["fallback"] as? String
        func refuse(_ problems: [String]) -> Result<EffectRecipe, Refusal> { .failure(Refusal(problems: problems, fallback: fallback)) }

        // V1: version.
        let format = json["format"] as? String
        let schema = (json["schema"] as? NSNumber)?.intValue
        if let format, format != "halo-fx.recipe" { return refuse(["format \(format) is not a Halo FX recipe"]) }
        if format == nil, let schema, schema > 3 { return refuse(["schema \(schema) needs `format: \"halo-fx.recipe\"`"]) }
        if format != nil, schema != 4 {
            return refuse(["schema \(schema.map(String.init) ?? "missing") is not supported; this runtime reads 1–4"])
        }
        let recipe: [String: Any]
        do { recipe = try EffectRecipeMigration.migrate(json) } catch { return refuse(["migration: \(error)"]) }

        // V2: structure.
        let structural = RecipeSchemaValidator.v4.problems(recipe)
        if !structural.isEmpty { return refuse(structural.map(\.description)) }

        // S4 for recipes written as schema 4 (legacy recipes keep their pinned findings; see RecipeMigrationTests).
        if format != nil, let timeline = recipe["timeline"] as? [String: Any] {
            let acts = Set((timeline["acts"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String })
            let shared = (timeline["beats"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }.filter(acts.contains)
            if !shared.isEmpty { return refuse(shared.map { "/timeline/beats/\($0): beat and act share the label `\($0)` (S4)" }) }
        }

        // Requirements.
        if let requires = recipe["requires"] as? [String: Any] {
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

        // Lowering and semantics.
        let lowered: [String: Any]
        do { lowered = try EffectRecipeMigration.lower(recipe) } catch { return refuse(["\(error)"]) }
        var decoded: EffectRecipe
        do {
            decoded = try JSONDecoder().decode(EffectRecipe.self, from: JSONSerialization.data(withJSONObject: lowered))
            decoded.layerDepths = try depths(lowered)
        } catch {
            return refuse(["\(error)"])
        }
        let touchDepth = (lowered["interaction"] as? [[String: Any]] ?? []).enumerated()
            .filter { ($0.element["layer"] as? [String: Any])?["depth"] != nil }
            .map { "/interaction/\($0.offset)/layer/modifiers/depth: depth is for stage layers, not interaction layers" }
        if !touchDepth.isEmpty { return refuse(touchDepth) }
        let problems = decoded.problems
        return problems.isEmpty ? .success(decoded) : refuse(problems)
    }
}

/// Each lowered layer's `depth` span, or nil; nil when no layer uses depth (see `EffectRecipe.layerDepths`).
private func depths(_ lowered: [String: Any]) throws -> [EffectRecipe.Span?]? {
    let layers = lowered["layers"] as? [[String: Any]] ?? []
    guard layers.contains(where: { $0["depth"] != nil }) else { return nil }
    return try layers.map { layer in
        try layer["depth"].map {
            try JSONDecoder().decode(EffectRecipe.Span.self, from: JSONSerialization.data(withJSONObject: $0, options: .fragmentsAllowed))
        }
    }
}

/// This runtime's version, for `requires.runtime` (`>=0.4`). Bumped with each release (docs/integration/RELEASE_PROCESS.md).
package enum HaloFXVersion {
    package static let current = "0.4.0"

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
    package static let registryRevision = 25

    /// Capability ids a recipe may require here: those with iOS status `recipe` or `degraded`.
    package static let playable: Set<String> = Set(entries.filter { $0.ios == "recipe" || $0.ios == "degraded" }.map(\.id))
}
