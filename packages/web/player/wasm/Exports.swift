#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import HaloFXAudio
import HaloFXCore
import HaloFXDraw
import HaloFXLibrary

// The web player's view of the engine: compile a catalogue recipe, then ask for one `FrameList` at a time as a flat buffer
// of 32-bit words. The host (packages/web/player/src/core.ts) reads the same layout.
//
// Buffer: one (offset, length) pair of words for each section, in the order of `Web.frame`, then the sections.
enum Web {
    nonisolated(unsafe) static var script = EffectScript() { didSet { playback = EffectPlayback(script) } }
    nonisolated(unsafe) static var playback = EffectPlayback(EffectScript())
    /// The recipe the host handed in (`hf_load`), as index -1.
    nonisolated(unsafe) static var loaded: (library: EffectLibrary, id: String)?
    nonisolated(unsafe) static var input: [UInt8] = []
    /// What a refused recipe asks to be played instead.
    nonisolated(unsafe) static var fallback: [UInt8] = []
    /// Reduce Motion: every time shows the still.
    nonisolated(unsafe) static var reduced = false
    /// Gesture responses active for the current show (`hf_interact`).
    nonisolated(unsafe) static var responses: [EffectInteraction.Response] = []
    nonisolated(unsafe) static var responseCounts: [EffectInteraction.Gesture: Int] = [:]
    nonisolated(unsafe) static var stageSize = CGSize(width: 390, height: 844)
    nonisolated(unsafe) static var tier: EffectTier = .high
    nonisolated(unsafe) static var message: [UInt8] = []
    nonisolated(unsafe) static var textBitmap: [UInt8] = []
    nonisolated(unsafe) static var textBitmapSize = (width: 0, height: 0)
    nonisolated(unsafe) static var out: [UInt32] = []
    nonisolated(unsafe) static var sound: (left: [Float], right: [Float]) = ([], [])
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
        if all.contains(where: { $0.kind == .emblem }) { missing |= 2 }
        if script.passes.contains(where: { $0.target != .effect }) { missing |= 4 }
        if all.contains(where: { $0.kind == .glyph }) && !script.glyphs.allSatisfy(GlyphSprite.isEmoji) { missing |= 8 }
        return missing
    }

    struct WebGlyphRasterizer: GlyphRasterizer {
        func rasterize(_ text: String, width: Int, height: Int, maxLines: Int) -> [UInt8]? {
            guard width == Web.textBitmapSize.width, height == Web.textBitmapSize.height,
                  Web.textBitmap.count == width * height else { return nil }
            return Web.textBitmap
        }
    }

    static func frame(at time: Double, width: Int, height: Int, scale: Double) {
        let viewport = SIMD2<Float>(Float(width), Float(height))
        let size = CGSize(width: Double(width) / scale, height: Double(height) / scale)
        let (script, time) = reduced ? (script, script.stillTime) : playback.frame(at: time)
        var list = FrameList(script, at: time, size: size, viewport: viewport, scale: scale,
                             optionalPasses: !reduced, includeText: true)
        if !reduced && !responses.isEmpty {
            func shift(_ shapes: inout [ShapeInstance], by base: Float) {
                guard base > 0 else { return }
                for i in shapes.indices {
                    let k = shapes[i].kind
                    if (k < 4.5 || (k > 8.5 && k < 9.5)), shapes[i].pad.y > 0 { shapes[i].pad.x += base }
                }
            }
            for response in responses {
                let local = time - response.start
                guard local >= 0, local <= response.script.duration else { continue }
                var rList = FrameList(response.script, at: local, size: size, viewport: viewport, scale: scale,
                                      optionalPasses: !reduced)
                let basePoints = Float(list.points.count)
                shift(&rList.back, by: basePoints)
                shift(&rList.light, by: basePoints)
                shift(&rList.front, by: basePoints)
                list.points += rList.points
                list.back += rList.back
                list.light += rList.light
                list.front += rList.front
                list.glyphs += rList.glyphs
                if list.scene != nil {
                    list.backTags += Array(repeating: .plain, count: rList.back.count)
                    list.lightTags += Array(repeating: .plain, count: rList.light.count)
                    list.frontTags += Array(repeating: .plain, count: rList.front.count)
                }
            }
        }
        let sectionCount = 22
        // How each tag is cut and placed this frame: entry 0 leaves a thing as it is. Each entry is the window of pixels to
        // shade, then `SceneUniforms`.
        var places: [(tag: SceneTag, window: PixelRect, uniforms: EffectScene.Uniforms)] = []
        var placed: [SceneTag: UInt32] = [:]
        places.append((.plain, PixelRect(x: 0, y: 0, width: width, height: height), EffectScene.Uniforms()))
        func place(_ tag: SceneTag) -> UInt32 {
            guard let scene = list.scene, let uniforms = scene.uniforms(tag, scale: scale) else { return 0 }
            if let found = placed[tag] { return found }
            placed[tag] = UInt32(places.count)
            places.append((tag, scene.window(tag, scale: scale, width: width, height: height), uniforms))
            return UInt32(places.count - 1)
        }
        func rect(_ r: PixelRect) { out += [UInt32(r.x), UInt32(r.y), UInt32(r.width), UInt32(r.height)] }
        out.removeAll(keepingCapacity: true)
        out += repeatElement(0, count: sectionCount * 2)
        var section = 0
        func begin() { out[section * 2] = UInt32(out.count) }
        func end() { out[section * 2 + 1] = UInt32(out.count) - out[section * 2]; section += 1 }
        func raw<T>(_ values: [T]) { values.withUnsafeBytes { out.append(contentsOf: $0.bindMemory(to: UInt32.self)) } }
        func array<T>(_ values: [T]) { begin(); raw(values); end() }
        func sprite(_ emoji: String, _ uniforms: SpriteUniforms, unlit: Bool, _ tag: SceneTag) {
            raw([uniforms])
            out += [UInt32(index(of: emoji)), unlit ? 1 : 0, place(tag), 0]
        }
        func liquids(_ draws: [LiquidRules.Draw]) {
            begin()
            for liquid in draws {
                rect(liquid.area)
                rect(liquid.copy ?? PixelRect(x: 0, y: 0, width: 0, height: 0))
                raw([liquid.uniforms])
                raw([liquid.place])
                out += [UInt32(liquid.tops.count), UInt32(liquid.drops.count)]
                raw(liquid.tops)
                for drop in liquid.drops { raw([drop]) }
            }
            end()
        }

        array(list.points)
        array([list.lights])
        array(list.behind)
        array(list.below)
        array(list.back)
        array(list.light)
        array(list.shadows)
        begin(); for s in list.characters { sprite(s.emoji, s.uniforms, unlit: s.unlit, s.tag) }; end()
        array(list.front)
        begin(); for g in list.glyphs { sprite(g.emoji, g.uniforms(viewport: viewport), unlit: false, g.tag) }; end()
        array(list.rings)
        array(list.vignettes)
        begin(); for pass in list.post { out += [pass.distorts ? 1 : 0, 0, 0, 0]; raw([pass.uniforms]) }; end()
        begin(); if let bloom = list.bloom { out += [bloom.strength.bitPattern, bloom.share.bitPattern, FrameList.Bloom.threshold.bitPattern] }; end()
        let camera = list.camera
        array([camera.zoom, camera.roll, camera.pan.x, camera.pan.y, camera.chromaticAberration])
        for tags in [list.backTags, list.lightTags, list.shadowTags, list.frontTags] { begin(); for tag in tags { out.append(place(tag)) }; end() }
        liquids(list.liquidsBehind)
        liquids(list.liquidsInFront)
        // Last, so every tag above has its entry.
        begin(); for entry in places { rect(entry.window); raw([entry.uniforms]) }; end()
    }

    static func address<T>(_ values: [T]) -> Int32 {
        values.withUnsafeBufferPointer { Int32(Int(bitPattern: $0.baseAddress)) }
    }
}

/// Compiles recipe `index` of the catalogue for a stage in points, under the reader's preferences: `reduceMotion` (the
/// system's or their own), `visual` (0 subtle, 1 balanced, 2 full), and `variationVersion` (0 neutral, 1 or 2 per-send).
/// Returns what is missing (0: it can be drawn). The browser has no haptics; sound is rendered apart, by `hf_sound`.
@_expose(wasm, "hf_prepare")
@_cdecl("hf_prepare")
func prepare(_ index: Int32, _ seed: UInt32, _ width: Double, _ height: Double, _ reduceMotion: Int32, _ visual: Int32, _ variationVersion: Int32) -> Int32 {
    let ids = HaloEmojiCatalogueBook.orderedIDs
    let levels = EffectSensoryPreferences.VisualLevel.allCases
    let source: (library: EffectLibrary, id: String)?
    if index < 0 { source = Web.loaded } else { source = ids.indices.contains(Int(index)) ? (.haloEmoji, ids[Int(index)]) : nil }
    guard let source, levels.indices.contains(Int(visual)) else { return -1 }
    let preferences = EffectSensoryPreferences(sound: false, haptics: false, reduceMotion: reduceMotion != 0,
                                               visual: levels[Int(visual)])
    let resolved = ExperiencePreferenceResolver.resolve(preferences, system: .init(hapticsSupported: false))
    let (tier, density): (EffectTier, Double)
    switch resolved.visual {
    case let .full(t, d): (tier, density, Web.reduced) = (t, d, false)
    case .reduced: (tier, density, Web.reduced) = (.mobile, 1, true)
    case nil: return -1
    }
    Web.stageSize = CGSize(width: width, height: height)
    Web.tier = tier
    Web.responses = []
    Web.responseCounts = [:]
    let variation: EffectVariation = variationVersion > 0
        ? EffectVariation.resolve(effect: source.id, seed: UInt64(seed), version: Int(variationVersion), library: source.library)
        : .neutral
    let textMessage = Web.message.isEmpty ? nil : String(decoding: Web.message, as: UTF8.self)
    let glyphs: (any GlyphRasterizer)? = (textMessage != nil && !Web.textBitmap.isEmpty) ? Web.WebGlyphRasterizer() : nil
    let script = EffectScript(effect: source.id, seed: UInt64(seed), size: Web.stageSize,
                              intensity: .normal, density: density, message: textMessage, glyphs: glyphs,
                              tier: tier, variation: variation, enforcesTier: !Web.reduced, in: source.library)
    Web.script = Web.reduced ? script.stilled : script
    return Web.missing(Web.script)
}

@_expose(wasm, "hf_message_buffer")
@_cdecl("hf_message_buffer")
func messageBuffer(_ length: Int32) -> Int32 {
    Web.message = [UInt8](repeating: 0, count: max(0, Int(length)))
    return Web.address(Web.message)
}

@_expose(wasm, "hf_text_bitmap")
@_cdecl("hf_text_bitmap")
func textBitmapBuffer(_ width: Int32, _ height: Int32) -> Int32 {
    let w = max(0, Int(width)), h = max(0, Int(height))
    Web.textBitmapSize = (w, h)
    Web.textBitmap = [UInt8](repeating: 0, count: w * h)
    return Web.address(Web.textBitmap)
}

@_expose(wasm, "hf_clear_message")
@_cdecl("hf_clear_message")
func clearMessage() {
    Web.message = []
    Web.textBitmap = []
    Web.textBitmapSize = (0, 0)
}

/// Dispatches a gesture (`0` tap, `1` longPress, `2` drag) at stage points `(x, y)` and show `time`.
/// Returns the 1-based index of the added response, or `0` when ignored (reduced motion, no handler, or limit reached).
@_expose(wasm, "hf_interact")
@_cdecl("hf_interact")
func interact(_ gestureCode: Int32, _ x: Double, _ y: Double, _ strength: Double, _ time: Double) -> Int32 {
    let gesture: EffectInteraction.Gesture
    switch gestureCode {
    case 0: gesture = .tap
    case 1: gesture = .longPress
    case 2: gesture = .drag
    default: return 0
    }
    guard !Web.reduced,
          let interaction = Web.script.interactions.first(where: { $0.gesture == gesture }) else { return 0 }
    let count = Web.responseCounts[gesture, default: 0]
    guard count < interaction.limit else { return 0 }
    Web.responseCounts[gesture] = count + 1
    let response = interaction.respond(at: CGPoint(x: x, y: y), strength: strength, start: time, index: Web.responses.count,
                                       seed: Web.script.seed, size: Web.stageSize, tier: Web.tier)
    Web.responses.append(response)
    return Int32(Web.responses.count)
}

/// Synthesises the sound cue for 1-based gesture response `index` into `Web.sound` (read via `hf_sound_channel`).
@_expose(wasm, "hf_response_sound")
@_cdecl("hf_response_sound")
func responseSound(_ index: Int32, _ volume: Double) -> Int32 {
    let i = Int(index) - 1
    guard Web.responses.indices.contains(i), let cue = Web.responses[i].cue else { return 0 }
    let preferences = EffectSensoryPreferences(haptics: false, volume: volume)
    guard let gain = ExperiencePreferenceResolver.resolve(preferences, system: .init(hapticsSupported: false),
                                                          defaults: Web.script.defaults).audio?.gain
    else { return 0 }
    var cueScript = EffectScript()
    cueScript.cues = [cue]
    cueScript.duration = 0.8
    var channels = EffectSynth.show(cueScript).channels
    for idx in channels.left.indices { channels.left[idx] *= Float(gain) }
    for idx in channels.right.indices { channels.right[idx] *= Float(gain) }
    Web.sound = (channels.left, channels.right)
    return Int32(channels.left.count)
}

/// Clears active gesture responses (e.g. when restarting or scrubbing back to 0).
@_expose(wasm, "hf_clear_responses")
@_cdecl("hf_clear_responses")
func clearResponses() {
    Web.responses = []
    Web.responseCounts = [:]
}

/// How opaque the picture is at `time`: the still dissolves in and out, motion is always opaque.
@_expose(wasm, "hf_opacity")
@_cdecl("hf_opacity")
func opacity(_ time: Double) -> Double {
    Web.reduced ? EffectScript.stillOpacity(at: time, duration: Web.playback.length) : 1
}

/// Room for `length` bytes of recipe JSON.
@_expose(wasm, "hf_input")
@_cdecl("hf_input")
func input(_ length: Int32) -> Int32 {
    Web.input = [UInt8](repeating: 0, count: Int(length))
    return Web.address(Web.input)
}

/// Reads and registers the recipe at `hf_input`, by the rules every host uses. 1 when it can play; 0 when it is refused,
/// and then `hf_fallback` names what it asks for instead (never half of it).
@_expose(wasm, "hf_load")
@_cdecl("hf_load")
func load() -> Int32 {
    Web.loaded = nil
    Web.fallback = []
    switch EffectRecipeReader.readAny(Data(Web.input)) {
    case let .failure(refusal):
        Web.fallback = Array((refusal.fallback ?? "").utf8)
        return 0
    case let .success(definition):
        var library = EffectLibrary.empty
        guard (try? library.register(definition)) != nil else { return 0 }
        Web.loaded = (library, definition.id)
        return 1
    }
}

@_expose(wasm, "hf_fallback")
@_cdecl("hf_fallback")
func fallbackName() -> Int32 { Web.address(Web.fallback) }

@_expose(wasm, "hf_fallback_length")
@_cdecl("hf_fallback_length")
func fallbackLength() -> Int32 { Int32(Web.fallback.count) }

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
func duration() -> Double { Web.playback.length }

/// Renders the show's sound with the synthesis iOS plays, at `volume` (0…1). Returns the samples in each channel, 0 when
/// the preference rules allow none. The host asks only after the reader has turned sound on.
@_expose(wasm, "hf_sound")
@_cdecl("hf_sound")
func sound(_ volume: Double) -> Int32 {
    let preferences = EffectSensoryPreferences(haptics: false, volume: volume)
    guard let gain = ExperiencePreferenceResolver.resolve(preferences, system: .init(hapticsSupported: false),
                                                          defaults: Web.script.defaults).audio?.gain
    else { return 0 }
    var channels = EffectSynth.show(Web.script).channels
    for i in channels.left.indices { channels.left[i] *= Float(gain) }
    for i in channels.right.indices { channels.right[i] *= Float(gain) }
    Web.sound = (channels.left, channels.right)
    return Int32(channels.left.count)
}

@_expose(wasm, "hf_sound_channel")
@_cdecl("hf_sound_channel")
func soundChannel(_ channel: Int32) -> Int32 { Web.address(channel == 0 ? Web.sound.left : Web.sound.right) }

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
