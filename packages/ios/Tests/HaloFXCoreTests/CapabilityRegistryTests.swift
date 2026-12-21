import Foundation
@testable import HaloFXArchive
@testable import HaloFXCore
import HaloFXTestSupport
import Testing

/// ADR-0005: `spec/capabilities/registry.json` is generated from the runtimes. The iOS side comes from
/// `EffectCapabilities` (the runtime's own tables); the Web column from `spec/capabilities/platforms/web.json` until the
/// Web runtime exports its own (M3); limits only the specification sets from `spec/capabilities/spec-limits.json`.
/// The committed registry must equal the generated one. `HALO_WRITE_REGISTRY=1` (as `TEST_RUNNER_HALO_WRITE_REGISTRY` under
/// xcodebuild) rewrites it and bumps `registry`, the revision; run it on macOS, then review the diff.
@Suite("Capability Registry (generated)")
struct CapabilityRegistryTests {
    static let root = GoldenPlans.url.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static func url(_ path: String) -> URL { root.appendingPathComponent(path) }

    static func json(_ path: String) throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url(path)))
        return try #require(object as? [String: Any])
    }

    /// Recursively merges `b` into `a` (dictionaries merge, everything else is replaced).
    static func merge(_ a: [String: Any], _ b: [String: Any]) -> [String: Any] {
        var out = a
        for (key, value) in b {
            if let left = out[key] as? [String: Any], let right = value as? [String: Any] { out[key] = merge(left, right) } else { out[key] = value }
        }
        return out
    }

    /// The registry body (everything but the revision), generated.
    static func generated() throws -> (body: [String: Any], missingWeb: [String], extraWeb: [String]) {
        let web = try #require(try json("spec/capabilities/platforms/web.json")["capabilities"] as? [String: [String: Any]])
        let specLimits = try #require(try json("spec/capabilities/spec-limits.json")["limits"] as? [String: Any])
        let entries = EffectCapabilities.entries
        var capabilities: [[String: Any]] = []
        for entry in entries {
            let side = web[entry.id] ?? [:]
            var capability: [String: Any] = [
                "id": entry.id, "kind": entry.kind, "summary": entry.summary,
                "platforms": ["ios": entry.ios, "web": side["status"] as? String ?? "planned"],
                "evidence": entry.evidence + (side["evidence"] as? [String] ?? []),
            ]
            var notes: [String] = []
            for (key, value) in entry.extra {
                if key == "notes", let text = value as? String { notes.append(text) } else { capability[key] = value }
            }
            if let text = side["notes"] as? String { notes.append(text) }
            if !notes.isEmpty { capability["notes"] = notes.joined(separator: " ") }
            capabilities.append(capability)
        }
        let ids = Set(entries.map(\.id))
        let body: [String: Any] = [
            "$schema": "./capabilities.schema.json",
            "format": "halo-fx.capabilities",
            "recipeSchema": 5,
            "status": "Generated (ADR-0005): the iOS side from the runtime's capability export "
                + "(packages/ios/Sources/HaloFXCore/EffectCapabilities.swift), the Web column from spec/capabilities/platforms/web.json "
                + "until the Web runtime exports its own (M3), spec-only limits from spec/capabilities/spec-limits.json. "
                + "Regenerate with HALO_WRITE_REGISTRY=1 (packages/ios/Tests/HaloFXCoreTests/CapabilityRegistryTests.swift).",
            "platformStatus": [
                "recipe": "playable from a schema 4 or 5 recipe",
                "engine": "implemented in the engine; not yet addressable from a recipe on this platform",
                "degraded": "plays with reduced fidelity",
                "planned": "designed, not implemented",
                "unsupported": "not available and not planned",
            ],
            "limits": merge(EffectCapabilities.limits, specLimits),
            "capabilities": capabilities,
        ]
        return (body, entries.map(\.id).filter { web[$0] == nil }, web.keys.filter { !ids.contains($0) }.sorted())
    }

    /// The first path at which two JSON values differ, nil when equal. Numbers (and booleans, as 0/1) compare by value
    /// within 1e-12 relative: Foundation's parser on Linux reads `0.03` back as a neighbouring double.
    static func difference(_ a: Any, _ b: Any, at path: String = "") -> String? {
        if let x = a as? [String: Any], let y = b as? [String: Any] {
            for key in Set(x.keys).union(y.keys).sorted() {
                guard let left = x[key], let right = y[key] else { return "\(path)/\(key) (present on one side only)" }
                if let found = difference(left, right, at: "\(path)/\(key)") { return found }
            }
            return nil
        }
        if let x = a as? [Any], let y = b as? [Any] {
            guard x.count == y.count else { return "\(path) (\(x.count) vs \(y.count) items)" }
            for (index, pair) in zip(x, y).enumerated() {
                if let found = difference(pair.0, pair.1, at: "\(path)/\(index)") { return found }
            }
            return nil
        }
        if a is NSNull, b is NSNull { return nil }
        if let x = a as? String, let y = b as? String { return x == y ? nil : "\(path): \(x) vs \(y)" }
        if let x = number(a), let y = number(b) {
            return abs(x - y) <= 1e-12 * max(1, abs(x), abs(y)) ? nil : "\(path): \(x) vs \(y)"
        }
        return "\(path): \(a) vs \(b)"
    }

    static func number(_ value: Any) -> Double? {
        switch value {
        case let v as Bool: v ? 1 : 0
        case let v as Int: Double(v)
        case let v as Double: v
        case let v as NSNumber: v.doubleValue
        default: nil
        }
    }

    @Test("the committed registry is the one the runtimes export")
    func registryIsGenerated() throws {
        let (body, missingWeb, extraWeb) = try Self.generated()
        #expect(missingWeb.isEmpty, "capabilities with no Web status in platforms/web.json: \(missingWeb)")
        #expect(extraWeb.isEmpty, "platforms/web.json lists ids no runtime exports: \(extraWeb)")
        var committed = try Self.json("spec/capabilities/registry.json")
        let revision = committed.removeValue(forKey: "registry") as? Int ?? 0
        // Round-trip the generated body through JSON so both sides hold the same Foundation types.
        let generated = try JSONSerialization.jsonObject(with: JSONSerialization.data(withJSONObject: body))
        let difference = Self.difference(committed, generated)
        let same = difference == nil
        if ProcessInfo.processInfo.environment["HALO_WRITE_REGISTRY"] == "1" {
            var file = body
            file["registry"] = same ? revision : revision + 1
            let data = try JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            try (data + Data("\n".utf8)).write(to: Self.url("spec/capabilities/registry.json"))
            return
        }
        #expect(same, "spec/capabilities/registry.json differs from the runtime export at \(difference ?? ""): regenerate with HALO_WRITE_REGISTRY=1 and review")
    }

    @Test("ids are unique and every iOS evidence path names a source in this repository")
    func evidence() throws {
        let entries = EffectCapabilities.entries
        #expect(Set(entries.map(\.id)).count == entries.count)
        for entry in entries {
            for path in entry.evidence {
                #expect(FileManager.default.fileExists(atPath: Self.url(path).path), "\(entry.id): \(path)")
            }
        }
    }

    @Test("the export covers exactly the names the recipe reader accepts")
    func coversRuntimeVocabulary() {
        let ids = Set(EffectCapabilities.entries.map(\.id))
        let prefixed: [(String, Set<String>)] = [
            ("shape.", Set(EffectRecipe.kinds.keys)),
            ("material.", Set(EffectRecipe.materials.keys)),
            ("audio.space.", Set(EffectRecipe.spaces.keys)),
            ("audio.sound.", Set(EffectRecipe.cueKinds.keys)),
            ("haptic.", Set(EffectRecipe.hapticKinds.keys).union(EffectRecipe.experienceHapticKinds)),
            ("haptic.style.", Set(EffectRecipe.impactStyles.keys)),
            ("interaction.", EffectRecipe.gestures),
            ("variation.profile.", Set(EffectRecipe.VariationSpec.families.keys)),
        ]
        for (prefix, names) in prefixed {
            for name in names { #expect(ids.contains(prefix + name), "the runtime accepts \(prefix)\(name) but does not export it") }
        }
        #expect(EffectCapabilities.gestureOrder.count == EffectRecipe.gestures.count)
        #expect(EffectCapabilities.variationOrder.count == EffectRecipe.VariationSpec.families.count)
        #expect(EffectCapabilities.impactStyleOrder.count == EffectRecipe.impactStyles.count)
        #expect(EffectCapabilities.experienceHapticOrder.count == EffectRecipe.experienceHapticKinds.count)
    }
}
