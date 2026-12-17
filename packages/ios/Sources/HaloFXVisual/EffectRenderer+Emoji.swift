import SwiftUI
import HaloFXCore

/// Native emoji character renderer (ADR-0030, Phase 2).
/// Composites `EffectScript.characters` between background FX (`back`/`light`) and foreground FX (`front`),
/// with independent `scaleX`/`scaleY` squash & stretch, rotation, facing flip, opacity, and centered em-box framing.
extension EffectRenderer {
    /// Base design-point height of a `scale: 1.0` emoji character on a 390pt stage.
    private static let emojiBaseDesignSize: Double = 96.0

    /// Pre-rasterizes every native emoji used by `script` (initial glyphs, mid-show glyph swaps, and expression overlays)
    /// so live frames never stall on CoreText Apple Color Emoji rasterization.
    package static func prewarmCharacters(in script: EffectScript) {
        #if canImport(CoreText) && canImport(CoreGraphics)
        guard !script.characters.isEmpty else { return }
        var emojis: [String] = []
        emojis.reserveCapacity(script.characters.count * 3)
        for track in script.characters {
            for kf in track.keyframes {
                emojis.append(kf.emoji)
            }
            for exp in track.expressions {
                if let ov = exp.overlayEmoji ?? ExpressionLibrary.preset(for: exp.kind).defaultOverlay {
                    emojis.append(ov)
                }
            }
        }
        EmojiGlyphCache.shared.prewarm(emojis)
        #endif
    }

    /// Builds, ahead of the show's clock, every lazily generated resource `script` draws with, so the first frame that
    /// needs one does not generate it: the C4 flame sprites (8 frames of 3D fbm; ~42 ms on an iPhone 16, measured as one
    /// 44 ms frame on a cold `rocket_launch`) and the native emoji glyph rasters. Safe off the main thread: the sprites are
    /// a `static let` (initialised once, thread-safe) and the glyph cache is locked.
    package static func prewarm(_ script: EffectScript) {
        let usesSpriteFlames = [script.back, script.light, script.front].contains { layer in
            layer.contains { $0.kind == .flame && $0.material == .combustion }
        }
        if usesSpriteFlames { _ = EffectFlameSprites.images }
        prewarmCharacters(in: script)
    }

    static func drawCharacters(_ script: EffectScript, at time: TimeInterval, in context: GraphicsContext, size: CGSize,
                               lights: [ActiveLight] = []) {
        guard !script.characters.isEmpty else { return }
        let stageScale = min(size.width, size.height) / EffectLimits.designWidth
        let baseSide = emojiBaseDesignSize * stageScale

        for track in script.characters {
            guard let pose = track.pose(at: time), pose.opacity > 0.002 else { continue }
            var character = context
            character.opacity = pose.opacity
            let sx = pose.flipX ? -pose.scaleX : pose.scaleX
            let rect = CGRect(
                x: -baseSide * pose.anchorX,
                y: -baseSide * pose.anchorY,
                width: baseSide,
                height: baseSide
            )
            // The glyph's middle on stage (the pose places its anchor), where the lights are measured.
            let midX = rect.midX * sx, midY = rect.midY * pose.scaleY
            let center = CGPoint(x: pose.x * size.width + midX * cos(pose.rotation) - midY * sin(pose.rotation),
                                 y: pose.y * size.height + midX * sin(pose.rotation) + midY * cos(pose.rotation))
            drawLit(lights, center: center, side: baseSide * max(abs(pose.scaleX), abs(pose.scaleY)), in: character) { target in
                var local = target
                local.translateBy(x: pose.x * size.width, y: pose.y * size.height)
                if pose.rotation != 0 { local.rotate(by: .radians(pose.rotation)) }
                local.scaleBy(x: sx, y: pose.scaleY)
                #if canImport(CoreText) && canImport(CoreGraphics)
                if let cgImage = EmojiGlyphCache.shared.image(for: pose.emoji) {
                    local.draw(Image(decorative: cgImage, scale: 1.0), in: rect)
                    return
                }
                #endif
                let fallback = local.resolve(Text(pose.emoji).font(.system(size: baseSide * 0.82)))
                local.draw(fallback, at: CGPoint(x: rect.midX, y: rect.midY))
            }

            // Draw anchored emotional overlay cues (e.g. 💢, 💦, ❤️, 💫) in screen orientation around the character.
            for overlay in pose.overlays where overlay.opacity > 0.002 {
                var ovCtx = context
                ovCtx.opacity = pose.opacity * overlay.opacity
                let flipSign = pose.flipX ? -1.0 : 1.0
                let ox = pose.x * size.width + overlay.offsetX * baseSide * pose.scaleX * flipSign
                let oy = pose.y * size.height + overlay.offsetY * baseSide * pose.scaleY
                ovCtx.translateBy(x: ox, y: oy)
                if overlay.rotation != 0 {
                    ovCtx.rotate(by: .radians(overlay.rotation))
                }
                let ovSide = baseSide * overlay.scale
                let ovRect = CGRect(x: -ovSide * 0.5, y: -ovSide * 0.5, width: ovSide, height: ovSide)
                #if canImport(CoreText) && canImport(CoreGraphics)
                if let ovImg = EmojiGlyphCache.shared.image(for: overlay.emoji) {
                    ovCtx.draw(Image(decorative: ovImg, scale: 1.0), in: ovRect)
                    continue
                }
                #endif
                let ovFallback = ovCtx.resolve(Text(overlay.emoji).font(.system(size: ovSide * 0.82)))
                ovCtx.draw(ovFallback, at: .zero)
            }
        }
    }
}
