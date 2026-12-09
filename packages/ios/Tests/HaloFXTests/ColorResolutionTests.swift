import Foundation
import SwiftUI
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// How Apple platforms resolve the colours the engine uses. Before D1, plan decisions (`isMetallic`, `isWarmEmber`, the
/// variation tint) read these resolved values; since D1 the plan reads `EffectColor` components as written, and the
/// golden plans were re-pinned once for the difference (MIGRATION_PLAN §4.1). The fixture still pins two facts: Apple's
/// resolution has not moved, and `EffectColor`'s system colours carry Apple's light-appearance values.
///
/// `HALO_WRITE_COLOR_RESOLUTION=1` (as `TEST_RUNNER_HALO_WRITE_COLOR_RESOLUTION`) records the fixture.
@Suite("Colour resolution (D1 reference)")
struct ColorResolutionTests {
    static let named: [(String, Color)] = [
        ("white", .white), ("black", .black), ("clear", .clear), ("orange", .orange), ("yellow", .yellow), ("red", .red),
        ("green", .green), ("pink", .pink), ("purple", .purple), ("blue", .blue), ("mint", .mint), ("indigo", .indigo),
        ("brown", .brown), ("gray", .gray), ("cyan", .cyan), ("teal", .teal),
    ]
    /// Component values at and around the thresholds plan decisions use (0.45, 0.5, 0.6, 0.65, 0.72, 0.85, 0.9, 0.12).
    static let probes: [Double] = [0, 0.02, 0.03, 0.1, 0.12, 0.3, 0.45, 0.5, 0.55, 0.6, 0.65, 0.7, 0.72, 0.75, 0.8, 0.85,
                                   0.88, 0.9, 0.92, 0.95, 0.98, 1, 1.05, -0.05]

    static func entry(_ color: Color) -> [String: Any] {
        let c = EffectAdvanced.components(color)
        let r = color.resolve(in: EnvironmentValues())
        func hex(_ d: Double) -> String { String(d.bitPattern, radix: 16) }
        return [
            "components": [c.r, c.g, c.b], "componentBits": [hex(c.r), hex(c.g), hex(c.b)],
            "resolved": [Double(r.red), Double(r.green), Double(r.blue), Double(r.opacity)],
            "description": color.description,
        ]
    }

    static func table() -> [String: Any] {
        var named: [String: Any] = [:]
        for (name, color) in Self.named { named[name] = entry(color) }
        var rgb: [String: Any] = [:]
        for v in probes { rgb[String(v)] = entry(Color(red: v, green: v, blue: v)) }
        var white: [String: Any] = [:]
        for v in probes { white[String(v)] = entry(Color(white: v)) }
        let opacity = entry(Color.orange.opacity(0.5))
        return ["named": named, "rgbGrey": rgb, "white": white, "orangeOpacity0.5": opacity]
    }

    static var fixtureURL: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "spec/conformance/apple_color_resolution.json")
    }

    @Test("colour resolution matches the recorded Apple reference")
    func resolution() throws {
        let data = try JSONSerialization.data(withJSONObject: Self.table(), options: [.prettyPrinted, .sortedKeys])
        if ProcessInfo.processInfo.environment["HALO_WRITE_COLOR_RESOLUTION"] == "1" {
            try data.write(to: Self.fixtureURL)
            return
        }
        let stored = try Data(contentsOf: Self.fixtureURL)
        #expect(stored == data, "Apple colour resolution changed: re-record and check EffectColor's system colours against it")
    }

    @Test("EffectColor's system colours are Apple's light-appearance sRGB values")
    func systemColors() throws {
        let stored = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.fixtureURL)) as? [String: Any]
        let named = try #require(stored?["named"] as? [String: [String: Any]])
        for system in EffectColor.System.allCases {
            let resolved = try #require(named[system.rawValue]?["resolved"] as? [Double], "\(system) is recorded")
            let color = try #require(EffectColor.named(system))
            #expect(color.system == system)
            for (mine, apple) in zip([color.red, color.green, color.blue, color.opacity], resolved) {
                #expect(abs(mine - apple) < 1e-6, "\(system): \(mine) vs Apple \(apple)")
            }
        }
    }
}
