import Foundation
@testable import HaloFXCore
import HaloFXLibrary
import HaloFXTestSupport
import Testing

/// The colours of passes, which the golden plans and plan vectors cannot see (`PlanHash.hash(_:colors:)`). One hash for each
/// effect that has passes, over every configuration of the golden plans, in `spec/conformance/golden_pass_colors_v1.json`:
/// an addition, so no recorded V1 hash changes. `HALO_WRITE_PASS_COLORS=1` records it, for a reviewed change only.
@Suite("Golden pass colours")
struct PassColorTests {
    static let url = GoldenPlans.url.deletingLastPathComponent().appendingPathComponent("golden_pass_colors_v1.json")
    struct File: Codable { var comment: String; var effects: [String: String]
        enum CodingKeys: String, CodingKey { case comment = "$comment", effects } }

    /// Kinds and colours only: places and times are in the golden plans, and differ in the last bits between platforms.
    static func colors(_ scripts: [EffectScript]) -> String? {
        let passes = scripts.map { $0.passes.map { [PlanHash.hash("\($0.kind)"), PlanHash.hash($0.colorA, colors: true), PlanHash.hash($0.colorB, colors: true)] } }
        return passes.allSatisfy(\.isEmpty) ? nil : PlanHash.hash(passes)
    }

    static func computed() -> [String: String] {
        var out: [String: String] = [:]
        for effect in EffectLibrary.complete.ids { out[effect] = colors(GoldenPlans.configurations(effect, glyphs: nil).map { $0.1() }) }
        for effect in EffectLibrary.haloEmoji.ids { out["v5/\(effect)"] = colors(PlanVectors.configurations(effect, in: .haloEmoji).map { $0.1() }) }
        return out
    }

    @Test("every pass keeps its colours")
    func golden() throws {
        let computed = Self.computed()
        if ProcessInfo.processInfo.environment["HALO_WRITE_PASS_COLORS"] == "1" {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            let file = File(comment: "Recorded by PassColorTests (HALO_WRITE_PASS_COLORS=1); do not edit. The colours of passes, which golden_plans_v2.json and the plan vectors cannot see.", effects: computed)
            try (encoder.encode(file) + Data("\n".utf8)).write(to: Self.url)
            return
        }
        let recorded = try JSONDecoder().decode(File.self, from: Data(contentsOf: Self.url)).effects
        let changed = Set(recorded.keys).union(computed.keys).filter { recorded[$0] != computed[$0] }.sorted()
        #expect(changed.isEmpty, "pass colours changed: \(changed)")
    }

    @Test("a changed colour changes the hash, and only with `colors`")
    func sensitivity() {
        var pass = EffectPass(kind: .tint, target: .effect, center: .zero, radius: .constant(1), strength: .constant(1), start: 0, end: 1)
        let plain = PlanHash.hash(pass), full = PlanHash.hash(pass, colors: true), color = Self.colors([Self.script(pass)])
        pass.colorB = [0, 0, 0, 0.001]
        #expect(PlanHash.hash(pass) == plain, "what the recorded files were made with must not move")
        #expect(PlanHash.hash(pass, colors: true) != full)
        #expect(Self.colors([Self.script(pass)]) != color)
    }

    private static func script(_ pass: EffectPass) -> EffectScript {
        var script = EffectScript()
        script.passes = [pass]
        return script
    }
}
