import SwiftUI
import HaloFXCore
import HaloFXDraw

/// Native emoji character renderer (ADR-0030, Phase 2).
/// Composites `EffectScript.characters` between background FX (`back`/`light`) and foreground FX (`front`),
/// with independent `scaleX`/`scaleY` squash & stretch, rotation, facing flip, opacity, and centered em-box framing.
extension EffectRenderer {
    /// Base design-point height of a `scale: 1.0` emoji character on a 390pt stage.
    static let emojiBaseDesignSize: Double = 96.0

    /// Pre-rasterizes every native emoji used by `script` (initial glyphs, mid-show glyph swaps, and expression overlays)
    /// so live frames never stall on CoreText Apple Color Emoji rasterization.
    package static func prewarmCharacters(in script: EffectScript) {
        #if canImport(CoreText) && canImport(CoreGraphics)
        EmojiGlyphCache.shared.prewarm(characterEmojis(script))
        #endif
    }

    private static func characterEmojis(_ script: EffectScript) -> [String] {
        var emojis: [String] = []
        emojis.reserveCapacity(script.characters.count * 3)
        for track in script.characters {
            for kf in track.keyframes {
                emojis.append(kf.emoji)
            }
            for exp in track.expressions {
                if let ov = exp.cueEmoji {
                    emojis.append(ov)
                }
            }
        }
        return emojis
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
        #if canImport(Metal)
        let usesCompositor = EffectBackend.pick(script, passes: script.passes, allowsMetal: true,
                                                compositorAvailable: EffectMetalCompositor.shared != nil) == .compositor
        if usesCompositor {
            EffectMetalCompositor.shared?.prewarm(script, emojis: characterEmojis(script) + script.glyphs.filter(GlyphSprite.isEmoji))
        } else {
            prewarmCharacters(in: script)
        }
        #else
        prewarmCharacters(in: script)
        #endif
    }

    static func drawCharacters(_ script: EffectScript, at time: TimeInterval, in context: GraphicsContext, size: CGSize,
                               lights: [ActiveLight] = [], scene: EffectScene? = nil, optionalPasses: Bool = true) {
        guard !script.characters.isEmpty else { return }
        let stageScale = min(size.width, size.height) / EffectLimits.designWidth
        let baseSide = emojiBaseDesignSize * stageScale
        let stage = context
        if let scene {
            for track in script.characters {
                EffectSoftShape.draw(EffectSoftShape.characterShadows([track], at: time, size: size), in: scene.context(.init(track), in: stage, size: size))
            }
        } else {
            EffectSoftShape.draw(EffectSoftShape.characterShadows(script, at: time, size: size), in: context)
        }
        drawCastShadows(script, at: time, in: stage, size: size, scene: scene)

        for track in script.characters {
            guard let pose = track.pose(at: time), pose.opacity > 0.002 else { continue }
            let context = scene?.context(.init(track), in: stage, size: size) ?? stage
            // Afterimages first (oldest faintest), then the character itself.
            if let ghost = track.ghost {
                for i in stride(from: ghost.count, through: 1, by: -1) {
                    guard var echo = track.pose(at: time - Double(i) * ghost.spacing) else { continue }
                    echo.opacity *= ghost.opacity * (1 - Double(i - 1) / Double(ghost.count + 1))
                    if let tint = ghost.tint { echo.look.tint = tint; echo.look.tintAmount = max(echo.look.tintAmount, 0.65) }
                    echo.overlays = []
                    drawPose(echo, time: time, baseSide: baseSide, size: size, lights: [], in: context)
                }
            }
            if optionalPasses, let offsets = characterShutterOffsets(track, at: time, size: size) {
                var streak = context
                streak.opacity = pose.opacity
                streak.drawLayer { avg in
                    for (k, dt) in offsets.enumerated() {
                        guard var samplePose = track.pose(at: time + dt) else { continue }
                        samplePose.opacity = 1.0 / Double(k + 1)
                        samplePose.overlays = []
                        drawPose(samplePose, time: time + dt, baseSide: baseSide, size: size, lights: lights, in: avg)
                    }
                }
            } else {
                drawPose(pose, time: time, baseSide: baseSide, size: size, lights: lights, in: context)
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

    /// Evenly spaced shutter offsets across `[time - open/2, time + open/2]` for fast-moving items, or `nil` when slow or cut (ADR-0045).
    static func shutterOffsets(positions: [CGPoint]) -> [Double]? {
        guard positions.count == 5 else { return nil }
        let whole = hypot(positions[4].x - positions[0].x, positions[4].y - positions[0].y)
        guard whole > CharacterShutter.slow else { return nil }
        let most = zip(positions, positions.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }.max() ?? 0
        guard most <= CharacterShutter.cut * whole else { return nil }
        let share = CharacterShutter.share(whole)
        guard share > 0.01 else { return nil }
        let count = min(7, max(3, Int(ceil(whole * share / 4.0))))
        return (0..<count).map { i in ((Double(i) + 0.5) / Double(count) - 0.5) * share * CharacterShutter.open }
    }

    private static func characterShutterOffsets(_ track: CharacterTrack, at time: Double, size: CGSize) -> [Double]? {
        let shares = [-0.5, -0.25, 0.0, 0.25, 0.5]
        var points: [CGPoint] = []
        points.reserveCapacity(5)
        for s in shares {
            guard let p = track.pose(at: time + s * CharacterShutter.open) else { return nil }
            points.append(CGPoint(x: p.x * size.width, y: p.y * size.height))
        }
        return shutterOffsets(positions: points)
    }

    private static func drawPose(_ pose: CharacterPose, time: Double, baseSide: Double, size: CGSize, lights: [ActiveLight],
                                 in context: GraphicsContext) {
        var character = context
        character.opacity = pose.opacity
        let sx = pose.flipX ? -pose.scaleX : pose.scaleX
        let rect = CGRect(x: -baseSide * pose.anchorX, y: -baseSide * pose.anchorY, width: baseSide, height: baseSide)
        // The glyph's middle on stage (the pose places its anchor), where the lights are measured.
        let midX = rect.midX * sx, midY = rect.midY * pose.scaleY
        let center = CGPoint(x: pose.x * size.width + midX * cos(pose.rotation) - midY * sin(pose.rotation),
                             y: pose.y * size.height + midX * sin(pose.rotation) + midY * cos(pose.rotation))
        drawLit(lights, center: center, side: baseSide * max(abs(pose.scaleX), abs(pose.scaleY)), in: character) { target in
            var local = target
            local.translateBy(x: pose.x * size.width, y: pose.y * size.height)
            if pose.rotation != 0 { local.rotate(by: .radians(pose.rotation)) }
            local.scaleBy(x: sx, y: pose.scaleY)
            if let from = pose.blendFrom, pose.blend < 1 {
                var out = local
                out.opacity *= 1 - pose.blend
                drawLookGlyph(from, in: rect, look: pose.look, flex: pose.flex, time: time, context: out)
                var into = local
                into.opacity *= pose.blend
                drawLookGlyph(pose.emoji, in: rect, look: pose.look, flex: pose.flex, time: time, context: into)
            } else {
                drawLookGlyph(pose.emoji, in: rect, look: pose.look, flex: pose.flex, time: time, context: local)
            }
        }
    }
}

