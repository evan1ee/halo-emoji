import Foundation
@testable import HaloFXCore
@testable import HaloFXArchive
@testable import HaloFXLibrary
import HaloFXTestSupport
import Testing

/// The M2 gate ([RECIPE_COMPATIBILITY](docs/recipes/RECIPE_COMPATIBILITY.md), proof obligation): every shipped recipe
/// compiles to the identical plan read directly as legacy JSON and read through migrate → validate → lower, for seeds
/// {0, 1, 42, 2^63}, every intensity and three stage sizes. The migrated recipes are pinned in
/// `spec/conformance/migration_v4.json` (`npm run check` validates each with the reference validator);
/// `HALO_WRITE_MIGRATION=1` rewrites it.
@Suite("Schema 4 migration (M2 gate)")
struct RecipeMigrationTests {
    static let seeds: [UInt64] = [0, 1, 42, 1 << 63]
    static let sizes = [CGSize(width: 390, height: 844), CGSize(width: 1024, height: 1366), CGSize(width: 320, height: 568)]

    static func legacy() throws -> [[String: Any]] {
        // Release and archived recipes, in the pre-split registry order (so the pinned file stays stable).
        let all = try EffectArchive.recipeFiles.flatMap { data in
            let file = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            return try #require(file["recipes"] as? [[String: Any]])
        }
        let position = Dictionary(uniqueKeysWithValues: EffectArchive.registryOrder.enumerated().map { ($1, $0) })
        return all.sorted { position[$0["id"] as? String ?? "", default: .max] < position[$1["id"] as? String ?? "", default: .max] }
    }

    static func plans(_ recipe: EffectRecipe) -> [String] {
        let library = EffectLibrary(definitions: [.recipe(recipe, as: recipe.id)])
        var out: [String] = []
        for seed in seeds {
            for intensity in EffectIntensity.allCases {
                for size in sizes {
                    out.append(PlanHash.hash(EffectScript(effect: recipe.id, seed: seed, size: size, intensity: intensity, in: library)))
                }
            }
        }
        return out
    }

    @Test("every shipped recipe plays the identical plan after migration")
    func identicalPlans() throws {
        let recipes = try Self.legacy()
        #expect(recipes.count == EffectArchive.allRecipes.count)
        var changed: [String] = []
        for json in recipes {
            let id = json["id"] as? String ?? "?"
            let direct = try JSONDecoder().decode(EffectRecipe.self, from: JSONSerialization.data(withJSONObject: json))
            switch EffectRecipeReader.read(json: json) {
            case let .success(read):
                if Self.plans(direct) != Self.plans(read) { changed.append(id) }
            case let .failure(refusal):
                Issue.record("\(id) was refused after migration: \(refusal)")
            }
        }
        #expect(changed.isEmpty, "plans changed by migration: \(changed)")
    }

    @Test("a migrated recipe reads back to the same compiler input (lower is the inverse of migrate)")
    func roundTrip() throws {
        for json in try Self.legacy() {
            let migrated = try EffectRecipeMigration.migrate(json)
            #expect(RecipeSchemaValidator.v4.problems(migrated).isEmpty, "\(json["id"] ?? "?"): \(RecipeSchemaValidator.v4.problems(migrated))")
            // Migrating a schema 4 recipe is the identity.
            let again = try EffectRecipeMigration.migrate(migrated)
            #expect(CapabilityRegistryTests.difference(again, migrated) == nil)
        }
    }

    /// Reference-validator findings in shipped legacy recipes, carried over faithfully by migration (check-all §9). The
    /// schema 3 checks (`EffectRecipe.problems`) never ran these rules. S12: content runs past 5 s and relies on the
    /// runtime's clamp. S4: a beat and an act share a label; where the beat is not at the act's start, `{at: label}` is
    /// ambiguous and this runtime takes the beat. Fixing either changes the plan, so a release effect can only be fixed
    /// under a new id (AGENTS.md rule 11); see docs/audit/EFFECT_QUALITY_AUDIT.md.
    static let knownFindings = [
        "bee_buzz S12 /",
        "brew_calm S12 /",
        "daydream S12 /",
        "diamond_glory S4 /timeline/beats/shine",
        "firecracker_burst S4 /timeline/beats/finale",
        "freeze_blast S4 /timeline/beats/blast",
        "frost_explosion S12 /",
        "frost_explosion S4 /timeline/beats/shatter",
        "glow_forest S12 /",
        "gratitude_burst S4 /timeline/beats/bow",
        "heart_explosion S4 /timeline/beats/burst",
        "heartbreak S4 /timeline/beats/crack",
        "honey_drip S12 /",
        "impact_explosion S4 /timeline/beats/hit",
        "inferno_burst S4 /timeline/beats/erupt",
        "kite_festival S12 /",
        "laugh_explosion S4 /timeline/beats/burst",
        "laugh_explosion S4 /timeline/beats/giggle",
        "levitation S12 /",
        "lightning_strike S4 /timeline/beats/strike",
        "love_potion S12 /",
        "meteor_impact S4 /timeline/beats/impact",
        "mind_blown S4 /timeline/beats/blast",
        "money_rain S12 /",
        "rage_burst S4 /timeline/beats/blow",
        "rainy_window S12 /",
        "red_envelope_rain S12 /",
        "red_envelope_rain S4 /timeline/beats/open",
        "rocket_launch S4 /timeline/beats/liftoff",
        "rose_gift S12 /",
        "rose_gift S4 /timeline/beats/bloom",
        "royal_crown S12 /",
        "tidal_wave S4 /timeline/beats/crash",
        "tornado_chaos S4 /timeline/beats/fling",
        "waterfall S12 /",
    ]

    @Test("the migrated recipes are the committed ones")
    func committed() throws {
        let migrated = try Self.legacy().map { try EffectRecipeMigration.migrate($0) }
        let url = CapabilityRegistryTests.url("spec/conformance/migration_v4.json")
        let file: [String: Any] = [
            "$comment": "Every shipped legacy recipe (release: packages/ios/Sources/HaloFXLibrary/Resources/EffectRecipes.json; archived: packages/ios/Sources/HaloFXArchive/Resources/ArchivedRecipes.json) migrated to schema 4 by EffectRecipeMigration. Generated by RecipeMigrationTests (HALO_WRITE_MIGRATION=1); npm run check validates each recipe.",
            "format": "halo-fx.migration-golden",
            "recipes": migrated,
            "knownFindings": Self.knownFindings,
        ]
        if ProcessInfo.processInfo.environment["HALO_WRITE_MIGRATION"] == "1" {
            let data = try JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            try (data + Data("\n".utf8)).write(to: url)
            return
        }
        let stored = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        let difference = CapabilityRegistryTests.difference(stored, try JSONSerialization.jsonObject(with: JSONSerialization.data(withJSONObject: file)))
        #expect(difference == nil, "migration output changed at \(difference ?? ""): regenerate with HALO_WRITE_MIGRATION=1 and review")
    }

    @Test("the example schema 4 recipes read and play")
    func examples() throws {
        let dir = CapabilityRegistryTests.url("recipes/examples")
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".v4.json") }
        #expect(!files.isEmpty)
        for file in files {
            let data = try Data(contentsOf: dir.appendingPathComponent(file))
            switch EffectRecipeReader.read(data) {
            case let .success(recipe):
                let script = EffectScript(effect: recipe.id, seed: 1, size: Self.sizes[0], in: EffectLibrary(definitions: [.recipe(recipe, as: recipe.id)]))
                #expect(script.duration > 0, "\(file) plays nothing")
            case let .failure(refusal):
                Issue.record("\(file): \(refusal)")
            }
        }
    }

    // MARK: Refusals (never half a recipe)

    static func minimal() -> [String: Any] {
        [
            "format": "halo-fx.recipe", "schema": 4, "id": "test.minimal", "meta": ["name": "Minimal"],
            "visual": ["layers": [[
                "shape": "spark", "layer": "light", "count": 10, "colors": ["#FFFFFF"],
                "emitter": ["type": "point", "at": [0.5, 0.5]], "velocity": ["speed": [50, 100], "angle": [0, 6.28]],
                "timing": ["delay": 0, "life": 1], "size": 2,
            ]]],
        ]
    }

    @Test("a minimal schema 4 recipe reads")
    func minimalReads() throws {
        let recipe = try EffectRecipeReader.read(json: Self.minimal()).get()
        #expect(recipe.layers.first?.colors.first?.r == 1)
    }

    @Test("an unknown key is refused whole, with the fallback")
    func unknownKey() {
        var json = Self.minimal()
        json["requires"] = ["fallback": "sparkles"]
        var visual = json["visual"] as! [String: Any]
        visual["sparkle"] = true
        json["visual"] = visual
        guard case let .failure(refusal) = EffectRecipeReader.read(json: json) else { Issue.record("read"); return }
        #expect(refusal.fallback == "sparkles")
        #expect(refusal.problems.contains { $0.contains("/visual/sparkle") })
    }

    @Test("newer schemas, runtimes, registries and unplayable capabilities are refused")
    func requirements() {
        var newer = Self.minimal()
        newer["schema"] = 5
        #expect((try? EffectRecipeReader.read(json: newer).get()) == nil)
        for requires: [String: Any] in [["runtime": ">=9.0"], ["registry": 999], ["capabilities": ["render.3d"]]] {
            var json = Self.minimal()
            json["requires"] = requires
            #expect((try? EffectRecipeReader.read(json: json).get()) == nil, "\(requires)")
        }
        var met = Self.minimal()
        met["requires"] = ["runtime": ">=0.1", "registry": 1, "capabilities": ["shape.spark"]]
        #expect((try? EffectRecipeReader.read(json: met).get()) != nil)
    }

    @Test("semantic problems refuse the recipe: a shape not drawn on its layer")
    func semantic() {
        var json = Self.minimal()
        var visual = json["visual"] as! [String: Any]
        var layer = (visual["layers"] as! [[String: Any]])[0]
        layer["shape"] = "balloon"
        visual["layers"] = [layer]
        json["visual"] = visual
        #expect((try? EffectRecipeReader.read(json: json).get()) == nil)
    }

    @Test("a schema 4 recipe whose beat and act share a label is refused (S4)")
    func sharedLabel() {
        var json = Self.minimal()
        json["timeline"] = ["beats": [["id": "pop", "t": 1]], "acts": [["id": "pop", "start": 0, "end": 2]]]
        #expect((try? EffectRecipeReader.read(json: json).get()) == nil)
    }

    @Test("timing.start adds a beat's time to every delay")
    func timingStart() throws {
        var json = Self.minimal()
        json["timeline"] = ["beats": [["id": "pop", "t": 1.5]]]
        var visual = json["visual"] as! [String: Any]
        var layer = (visual["layers"] as! [[String: Any]])[0]
        layer["timing"] = ["start": ["at": "pop"], "delay": 0, "life": 1]
        visual["layers"] = [layer]
        json["visual"] = visual
        let recipe = try EffectRecipeReader.read(json: json).get()
        let script = EffectScript(effect: recipe.id, seed: 1, size: Self.sizes[0], in: EffectLibrary(definitions: [.recipe(recipe, as: recipe.id)]))
        #expect(script.light.allSatisfy { $0.delay == 1.5 })
    }

    @Test("named variants select the legacy sub-shape")
    func variants() throws {
        var json = Self.minimal()
        var visual = json["visual"] as! [String: Any]
        var layer = (visual["layers"] as! [[String: Any]])[0]
        layer["shape"] = "orb.moon"
        visual["layers"] = [layer]
        json["visual"] = visual
        #expect(try EffectRecipeReader.read(json: json).get().layers[0].trail?.low == 0)
        layer["shape"] = "orb.sunCore"
        visual["layers"] = [layer]
        json["visual"] = visual
        #expect(try EffectRecipeReader.read(json: json).get().layers[0].trail?.low == 6)
        layer["shape"] = "orb.nope"
        visual["layers"] = [layer]
        json["visual"] = visual
        #expect((try? EffectRecipeReader.read(json: json).get()) == nil)
    }

    @Test("the runtime's registry revision is the generated file's")
    func registryRevision() throws {
        let registry = try CapabilityRegistryTests.json("spec/capabilities/registry.json")
        #expect(registry["registry"] as? Int == EffectCapabilities.registryRevision)
    }
}
