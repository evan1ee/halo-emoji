import Foundation
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// The eight representative multimodal experiences (Unified Experience Engine, Phase 8), read from the shipped catalogue
/// (`Resources/EffectRecipes.json`, one source for the app and the tests): schema 3 recipes that use
/// the cinematic engines, sound and touch on one timeline, interaction where it means something, and procedural variation.
/// Not every experience uses every modality: Fire & Smoke is picture and sound only. Energy Shield and Tidal Wave are the v1.0
/// catalogue's redefinitions of those ids (ADR-0027).
enum ExperienceBook {
    struct Entry {
        let id: String
        let audio: Bool
        let haptics: Bool
        let interactive: Bool
        var json: String { ExperienceBook.json(id) }
    }

    static let entries: [Entry] = [
        Entry(id: "event_horizon", audio: true, haptics: true, interactive: false),
        Entry(id: "rift", audio: true, haptics: true, interactive: true),
        Entry(id: "explosion", audio: true, haptics: true, interactive: false),
        Entry(id: "fire_and_smoke", audio: true, haptics: false, interactive: false),
        Entry(id: "energy_shield", audio: true, haptics: true, interactive: true),
        Entry(id: "disintegrate", audio: true, haptics: true, interactive: false),
        Entry(id: "grand_finale", audio: true, haptics: true, interactive: true),
        Entry(id: "tidal_wave", audio: true, haptics: true, interactive: true),
    ]

    static var blackHole: String { json("event_horizon") }
    static var portal: String { json("rift") }
    static var explosion: String { json("explosion") }
    static var fireSmoke: String { json("fire_and_smoke") }
    static var energyShield: String { json("energy_shield") }
    static var disintegration: String { json("disintegrate") }
    static var fireworks: String { json("grand_finale") }
    static var oceanWave: String { json("tidal_wave") }

    /// The shipped recipe file, read once (bytes are Sendable; each caller parses its own copy).
    static let shippedData: [Data] = EffectArchive.recipeFiles

    /// The shipped recipe `id` (release or archived) as a JSON object.
    static func shipped(_ id: String) -> [String: Any] {
        for data in shippedData {
            let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let recipes = root?["recipes"] as? [[String: Any]] ?? []
            if let found = recipes.first(where: { $0["id"] as? String == id }) { return found }
        }
        return [:]
    }

    static func json(_ id: String) -> String { patched(id) { _ in } }

    /// The shipped recipe `id` with `edit` applied to its JSON tree (for tests that break one rule at a time).
    static func patched(_ id: String, _ edit: (inout [String: Any]) -> Void) -> String {
        var recipe = shipped(id)
        edit(&recipe)
        let data = (try? JSONSerialization.data(withJSONObject: recipe, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    /// Every dictionary in the tree, through `transform` (depth first, children before parents).
    static func mapDicts(_ node: Any, _ transform: ([String: Any]) -> [String: Any]) -> Any {
        if let dict = node as? [String: Any] { return transform(dict.mapValues { mapDicts($0, transform) }) }
        if let array = node as? [Any] { return array.map { mapDicts($0, transform) } }
        return node
    }

    /// Sets `key` to `new` wherever it currently equals `old`.
    static func swap(_ recipe: inout [String: Any], key: String, from old: Any, to new: Any) {
        recipe = mapDicts(recipe) { dict in
            var copy = dict
            if let value = dict[key], (value as AnyObject).isEqual(old) { copy[key] = new }
            return copy
        } as? [String: Any] ?? recipe
    }
}
