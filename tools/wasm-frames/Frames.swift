#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import HaloFXCore
import HaloFXDraw
import HaloFXLibrary

// Speed test: the shared shape builder (`HaloFXDraw`), as the Metal compositor calls it. Camera shake, masks,
// characters and passes are left out.
enum Frames {
    nonisolated(unsafe) static var script = EffectScript()
    nonisolated(unsafe) static var out: [Float] = []

    static func frame(at time: Double) {
        var points: [SIMD2<Float>] = [], glyphs: [GlyphSprite] = [], tags: [SceneTag] = []
        var instances: [ShapeInstance] = []
        for (particles, base, isLight) in [(script.back, 0, false), (script.light, 10_000, true), (script.front, 20_000, false)] {
            instances += ShapeBuilder.buildLayerInstances(
                particles, baseIndex: base, isLight: isLight, script: script, at: time, offset: .zero, scale: 1,
                stageWidth: 390, lightMode: false, density: 1, points: &points, glyphs: &glyphs, scene: false, tags: &tags)
        }
        instances += ShapeBuilder.buildVignettes(script, at: time, size: CGSize(width: 390, height: 844), scale: 1)
        out.removeAll(keepingCapacity: true)
        instances.withUnsafeBytes { out.append(contentsOf: $0.bindMemory(to: Float.self)) }
        points.withUnsafeBytes { out.append(contentsOf: $0.bindMemory(to: Float.self)) }
    }
}

/// Compiles recipe `index` of the catalogue (the first call also loads all recipes). Returns its duration in ms.
@_expose(wasm, "hf_prepare")
@_cdecl("hf_prepare")
func prepare(_ index: Int32) -> Int32 {
    let id = HaloEmojiCatalogueBook.orderedIDs[Int(index)]
    Frames.script = EffectScript(effect: id, seed: 42, size: CGSize(width: 390, height: 844), intensity: .epic,
                                 tier: .high, in: .haloEmoji)
    return Int32(Frames.script.duration * 1000)
}

/// Builds the shapes for one moment; returns how many floats are in the buffer.
@_expose(wasm, "hf_frame")
@_cdecl("hf_frame")
func frame(_ milliseconds: Double) -> Int32 {
    Frames.frame(at: milliseconds / 1000)
    return Int32(Frames.out.count)
}

@_expose(wasm, "hf_buffer")
@_cdecl("hf_buffer")
func buffer() -> Int32 {
    Frames.out.withUnsafeBufferPointer { Int32(Int(bitPattern: $0.baseAddress)) }
}
