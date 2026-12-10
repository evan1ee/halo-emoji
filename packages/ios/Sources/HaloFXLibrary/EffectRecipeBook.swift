import Foundation
import HaloFXCore

/// A book of shipped recipes, read from a JSON resource (`{"recipes": [...]}`), in file order.
package struct RecipeBook: Sendable {
    package struct File: Decodable { package let recipes: [EffectRecipe] }

    /// The file's bytes, nil if the resource is missing.
    package let data: Data?
    /// Everything in the file, or why it couldn't be read (tests fail on either a load error or a recipe with problems).
    package let loaded: Result<[EffectRecipe], any Error>
    /// The recipes that play: a recipe with problems is left out rather than played half-broken.
    package let recipes: [EffectRecipe]
    private let byID: [String: EffectRecipe]

    package init(data: Data?) {
        self.data = data
        loaded = Result {
            guard let data else { throw CocoaError(.fileNoSuchFile) }
            return try JSONDecoder().decode(File.self, from: data).recipes
        }
        recipes = ((try? loaded.get()) ?? []).filter(\.problems.isEmpty)
        byID = Dictionary(uniqueKeysWithValues: recipes.map { ($0.id, $0) })
    }

    package init(resource: String, in bundle: Bundle) {
        self.init(data: bundle.url(forResource: resource, withExtension: "json").flatMap { try? Data(contentsOf: $0) })
    }

    package func recipe(_ id: String) -> EffectRecipe? { byID[id] }

    package var definitions: [EffectDefinition] { recipes.map { .recipe($0, as: $0.id) } }
}

/// The release recipes, `Resources/EffectRecipes.json`, in catalogue order (ADR-0027).
package enum EffectRecipeBook {
    package static let book = RecipeBook(resource: "EffectRecipes", in: .module)
    package static var data: Data? { book.data }
    package static var loaded: Result<[EffectRecipe], any Error> { book.loaded }
    package static var recipes: [EffectRecipe] { book.recipes }
    package static func recipe(_ id: String) -> EffectRecipe? { book.recipe(id) }
    /// Release effects are recipes that each name their variation family (`variation.profile`), so they need no table.
    package static var definitions: [EffectDefinition] { book.definitions }
}
