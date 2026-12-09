import Foundation
import HaloFXCore

/// The recipes shipped in `Resources/EffectRecipes.json`, in file order (which is their registry order).
package enum EffectRecipeBook {
    package struct File: Decodable { package let recipes: [EffectRecipe] }

    /// Everything in the file, or why it couldn't be read (tests fail on either a load error or a recipe with problems).
    package static let loaded: Result<[EffectRecipe], Error> = Result {
        guard let data else { throw CocoaError(.fileNoSuchFile) }
        return try JSONDecoder().decode(File.self, from: data).recipes
    }

    /// The file's bytes, nil if the resource is missing.
    package static let data: Data? = Bundle.module.url(forResource: "EffectRecipes", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }

    /// The recipes that play: a recipe with problems is left out rather than played half-broken.
    package static let recipes: [EffectRecipe] = ((try? loaded.get()) ?? []).filter(\.problems.isEmpty)

    private static let byID = Dictionary(uniqueKeysWithValues: recipes.map { ($0.id, $0) })

    package static func recipe(_ id: String) -> EffectRecipe? { byID[id] }

    package static var definitions: [EffectDefinition] { recipes.map { .recipe($0, as: $0.id) } }
}
