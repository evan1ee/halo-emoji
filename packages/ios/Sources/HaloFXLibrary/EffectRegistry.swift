import Foundation
import HaloFXCore

extension EffectLibrary {
    /// The release catalogue (ADR-0027): the v1.0 recipes in `Resources/EffectRecipes.json`, in catalogue order. Archived
    /// effects are not here; an app that wants them adds the `HaloFXArchive` product (`EffectLibrary.complete`). A value,
    /// so registering into a copy never changes it.
    public static let standard = EffectLibrary(definitions: EffectRecipeBook.definitions)
}

/// The release ids, for code written before `EffectLibrary` (Halo's catalog test). New code uses `EffectLibrary.standard`
/// or its own library.
///
/// Adding a release effect: author a recipe (`tools/catalogue/author_v1.py` writes `Resources/EffectRecipes.json`), add it
/// to `spec/catalogue/v1.json`, and pass the acceptance tests (docs/quality/EFFECT_ACCEPTANCE.md). Hand-written
/// choreographies are archived (`HaloFXArchive`); new effects are recipes (ADR-0014).
public enum EffectRegistry {
    /// The IDs the engine can play, in registry order.
    public static var ids: [String] { EffectLibrary.standard.ids }

    public static func contains(_ id: String) -> Bool { EffectLibrary.standard.contains(id) }

    package static func definition(_ id: String) -> EffectDefinition? { EffectLibrary.standard.definition(id) }
}
