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

// The web player's view of the engine: compile a catalogue recipe, then ask for one `FrameList` at a time as a flat buffer
// of 32-bit words. The host (packages/web/player/src/core.ts) reads the same layout.
//
// Buffer: one (offset, length) pair of words for each section, in the order of `Web.frame`, then the sections.
enum Web {
    nonisolated(unsafe) static var script = EffectScript()
    nonisolated(unsafe) static var out: [UInt32] = []
    nonisolated(unsafe) static var emoji: [[UInt8]] = []
    nonisolated(unsafe) static var emojiIndex: [String: Int] = [:]

    static func index(of glyph: String) -> Int {
        if let found = emojiIndex[glyph] { return found }
        emojiIndex[glyph] = emoji.count
        emoji.append(Array(glyph.utf8))
        return emoji.count - 1
    }

    /// Why this show cannot be drawn whole by the web player yet; 0 when it can. Never play half a recipe.
    static func missing(_ script: EffectScript) -> Int32 {
        let all = script.back + script.light + script.front
        var missing: Int32 = 0
        if script.usesScene { missing |= 1 }
        if !script.textParticles.isEmpty { missing |= 2 }
        if all.contains(where: { $0.kind == .emblem || $0.kind == .blade || $0.kind == .chain }) { missing |= 4 }
        if all.contains(where: { [.volumetricFire, .plasmaRing, .causticWater, .iceCrystal, .lightShaft].contains($0.material) }) { missing |= 8 }
        if script.passes.contains(where: { $0.target != .effect }) { missing |= 16 }
        if all.contains(where: { $0.kind == .glyph }) && !script.glyphs.allSatisfy(GlyphSprite.isEmoji) { missing |= 32 }
        return missing
    }

    static func frame(at time: Double, width: Int, height: Int, scale: Double) {
        let viewport = SIMD2<Float>(Float(width), Float(height))
        let size = CGSize(width: Double(width) / scale, height: Double(height) / scale)
        let list = FrameList(script, at: time, size: size, viewport: viewport, scale: scale)
        let sectionCount = 15
        out.removeAll(keepingCapacity: true)
        out += repeatElement(0, count: sectionCount * 2)
        var section = 0
        func begin() { out[section * 2] = UInt32(out.count) }
        func end() { out[section * 2 + 1] = UInt32(out.count) - out[section * 2]; section += 1 }
        func raw<T>(_ values: [T]) { values.withUnsafeBytes { out.append(contentsOf: $0.bindMemory(to: UInt32.self)) } }
        func array<T>(_ values: [T]) { begin(); raw(values); end() }
        func sprite(_ emoji: String, _ uniforms: SpriteUniforms, unlit: Bool) {
            raw([uniforms])
            out += [UInt32(index(of: emoji)), unlit ? 1 : 0, 0, 0]
        }

        array(list.points)
        array([list.lights])
        array(list.behind)
        array(list.below)
        array(list.back)
        array(list.light)
        array(list.shadows)
        begin(); for s in list.characters { sprite(s.emoji, s.uniforms, unlit: s.unlit) }; end()
        array(list.front)
        begin(); for g in list.glyphs { sprite(g.emoji, g.uniforms(viewport: viewport), unlit: false) }; end()
        array(list.rings)
        array(list.vignettes)
        begin(); for pass in list.post { out += [pass.distorts ? 1 : 0, 0, 0, 0]; raw([pass.uniforms]) }; end()
        begin(); if let bloom = list.bloom { out += [bloom.strength.bitPattern, bloom.spread.bitPattern] }; end()
        let camera = list.camera
        array([camera.zoom, camera.roll, camera.pan.x, camera.pan.y, camera.chromaticAberration])
    }

    static func address<T>(_ values: [T]) -> Int32 {
        values.withUnsafeBufferPointer { Int32(Int(bitPattern: $0.baseAddress)) }
    }
}

/// Compiles recipe `index` of the catalogue for a stage in points. Returns what is missing (0: it can be drawn).
@_expose(wasm, "hf_prepare")
@_cdecl("hf_prepare")
func prepare(_ index: Int32, _ seed: UInt32, _ width: Double, _ height: Double) -> Int32 {
    let ids = HaloEmojiCatalogueBook.orderedIDs
    guard ids.indices.contains(Int(index)) else { return -1 }
    Web.script = EffectScript(effect: ids[Int(index)], seed: UInt64(seed), size: CGSize(width: width, height: height),
                              intensity: .normal, tier: .high, in: .haloEmoji)
    return Web.missing(Web.script)
}

/// The position of the recipe named by the `length` bytes at `hf_name()`, or -1.
@_expose(wasm, "hf_find")
@_cdecl("hf_find")
func find(_ length: Int32) -> Int32 {
    let id = String(decoding: Web.name.prefix(Int(length)), as: UTF8.self)
    return Int32(HaloEmojiCatalogueBook.orderedIDs.firstIndex(of: id) ?? -1)
}

extension Web {
    nonisolated(unsafe) static var name = [UInt8](repeating: 0, count: 64)
}

@_expose(wasm, "hf_name")
@_cdecl("hf_name")
func nameBuffer() -> Int32 { Web.address(Web.name) }

@_expose(wasm, "hf_duration")
@_cdecl("hf_duration")
func duration() -> Double { Web.script.duration }

/// Builds the frame at `time` seconds for a target of `width` × `height` pixels; returns the buffer's length in words.
@_expose(wasm, "hf_frame")
@_cdecl("hf_frame")
func frame(_ time: Double, _ width: Int32, _ height: Int32, _ scale: Double) -> Int32 {
    Web.frame(at: time, width: Int(width), height: Int(height), scale: scale)
    return Int32(Web.out.count)
}

@_expose(wasm, "hf_buffer")
@_cdecl("hf_buffer")
func buffer() -> Int32 { Web.address(Web.out) }

@_expose(wasm, "hf_emoji")
@_cdecl("hf_emoji")
func emojiBytes(_ index: Int32) -> Int32 { Web.address(Web.emoji[Int(index)]) }

@_expose(wasm, "hf_emoji_length")
@_cdecl("hf_emoji_length")
func emojiLength(_ index: Int32) -> Int32 { Int32(Web.emoji[Int(index)].count) }

/// The generated textures, by number: puffs, their normals, flames (cores, then envelopes), noise.
@_expose(wasm, "hf_texture")
@_cdecl("hf_texture")
func texture(_ which: Int32) -> Int32 {
    switch which {
    case 0: Web.address(SpriteTextures.puffs)
    case 1: Web.address(SpriteTextures.puffNormals)
    case 2: Web.address(Web.flames)
    default: Web.address(SpriteTextures.noise)
    }
}

extension Web {
    static let flames: [UInt8] = SpriteTextures.flameFrames.flatMap(\.core) + SpriteTextures.flameFrames.flatMap(\.envelope)
}
