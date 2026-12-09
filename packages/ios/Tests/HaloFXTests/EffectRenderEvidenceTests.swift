#if canImport(UIKit)
import SwiftUI
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXCore
@testable import HaloFXArchive
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// Visual evidence, not an assertion: renders real `EffectRenderer` frames of the effects touched by the advanced-effects
/// work into PNG contact sheets so they can be compared with the web lab. Runs only when `HALO_EFFECT_RENDER_DIR` is set
/// (pass `TEST_RUNNER_HALO_EFFECT_RENDER_DIR=<dir>` to xcodebuild); otherwise it is a no-op. Optional overrides, so the
/// same sheets can be rendered from any commit and lined up with the web lab: `HALO_EFFECT_RENDER_EFFECTS` (comma list),
/// `HALO_EFFECT_RENDER_THEMES` (`dark,light`) and `HALO_EFFECT_RENDER_TIMES` (seconds, comma list).
@Suite("Effect render evidence")
@MainActor
struct EffectRenderEvidenceTests {
    @Test("render contact sheets when asked")
    func renderContactSheets() throws {
        guard let dir = ProcessInfo.processInfo.environment["HALO_EFFECT_RENDER_DIR"], !dir.isEmpty else { return }
        let env = ProcessInfo.processInfo.environment
        func list(_ key: String, _ fallback: String) -> [String] {
            (env[key].flatMap { $0.isEmpty ? nil : $0 } ?? fallback).split(separator: ",").map { String($0) }
        }
        let size = CGSize(width: 390, height: 844)
        let effects = list("HALO_EFFECT_RENDER_EFFECTS", "campfire,fired_up,volcano,snow,autumn_leaves,cherry_blossom,spotlight,champagne")
        let times = list("HALO_EFFECT_RENDER_TIMES", "0.8,1.6,2.4").compactMap(Double.init)
        let themes = list("HALO_EFFECT_RENDER_THEMES", "dark,light").map { $0 == "light" }
        for light in themes {
            for effect in effects {
                let script = EffectScript(effect: effect, seed: 42, size: size)
                let sheet = HStack(spacing: 6) {
                    ForEach(times, id: \.self) { time in
                        Canvas { context, canvasSize in
                            EffectRenderer.draw(script, at: time, in: &context, size: canvasSize, lightMode: light)
                        }
                        .frame(width: size.width, height: size.height)
                        .clipped()
                        .background(light ? Color.white : Color.black)
                    }
                }
                let renderer = ImageRenderer(content: sheet)
                renderer.scale = 1
                let image = try #require(renderer.uiImage)
                let data = try #require(image.pngData())
                let url = URL(fileURLWithPath: dir).appendingPathComponent("ios_\(effect)_\(light ? "light" : "dark").png")
                try data.write(to: url)
            }
        }
    }
}
#endif
