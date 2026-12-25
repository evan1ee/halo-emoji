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

extension EffectScript {
    /// Whether the show has masks, liquid, or a camera that tells near from far.
    package var usesScene: Bool { !masks.isEmpty || !liquids.isEmpty || camera?.parallax != nil || camera?.focus != nil }
}

extension EffectScript.Parallax {
    /// `pass` where the camera sees it at `time`; one that covers the whole screen stays.
    package func placed(_ pass: EffectPass, at time: Double) -> EffectPass {
        guard let depth = pass.planeDepth else { return pass }
        let (k, offset) = place(depth), center = pass.center(at: time)
        var out = pass
        out.centerPath = nil
        out.center = CGPoint(x: center.x * k + offset.dx, y: center.y * k + offset.dy)
        out.radius = pass.radius.scaled(k)
        out.width *= k
        return out
    }
}

/// One emoji quad of a frame: what to rasterise and where to put it.
package struct SpriteDraw {
    package var emoji: String
    package var uniforms: SpriteUniforms
    package var tag: SceneTag
    /// Shadows thrown by lights take none themselves.
    package var unlit = false
}

/// Everything one frame draws, in the order it is drawn. Every GPU backend executes this list and adds no rules of its own
/// (ADR-0040). `scene` says how each
/// tag is cut and placed.
package struct FrameList {
    /// One distortion (runs of them are batched) or colour pass over the picture so far.
    package struct PostPass {
        package var distorts: Bool
        package var uniforms: PassUniforms
    }

    /// Light spilling around what is brighter than white: a chain of halved sizes, each blurred level added to the one above it.
    package struct Bloom: Sendable {
        /// Sizes in the chain, the largest a quarter of the target.
        package static let levels = 5
        /// Above white, so an emoji's own colours stay crisp and only light blooms.
        package static let threshold: Float = 1.06
        /// How much of the finished chain is added to the picture.
        package var strength: Float
        /// How much of each level the one above it takes: more reaches further.
        package var share: Float

        package init(strength: Float, radius: Float) {
            share = min(0.94, max(0.6, 0.62 + 0.011 * radius))
            // The chain's levels add up to this many times the light that went in; what comes out is about 1.7 times it.
            let sum = (1 - pow(share, Float(Self.levels))) / (1 - share)
            self.strength = strength * 1.7 / sum
        }
    }

    package struct Camera {
        package var zoom: Float = 1
        package var roll: Float = 0
        package var pan: SIMD2<Float> = .zero
        package var chromaticAberration: Float = 0
    }

    package var points: [SIMD2<Float>] = []
    package var lights = LightUniforms()
    package var behind: [PassUniforms] = []
    package var below: [ShapeInstance] = []
    package var back: [ShapeInstance] = []
    package var backTags: [SceneTag] = []
    /// Additive.
    package var light: [ShapeInstance] = []
    package var lightTags: [SceneTag] = []
    package var shadows: [ShapeInstance] = []
    package var shadowTags: [SceneTag] = []
    package var characters: [SpriteDraw] = []
    package var front: [ShapeInstance] = []
    package var frontTags: [SceneTag] = []
    package var glyphs: [GlyphSprite] = []
    /// Additive generators in front.
    package var rings: [PassUniforms] = []
    package var vignettes: [ShapeInstance] = []
    package var post: [PostPass] = []
    package var bloom: Bloom?
    package var camera = Camera()
    /// Nil for a show with no masks, liquid or depth.
    package var scene: EffectScene?
    package var liquidsBehind: [LiquidRules.Draw] = []
    package var liquidsInFront: [LiquidRules.Draw] = []

    /// `size` is the stage in points; `viewport` the target in pixels. `includeText` adds element-formed text particles to the
    /// frame list (used by backends without a separate text overlay Canvas).
    package init(_ script: EffectScript, at time: Double, size: CGSize, viewport: SIMD2<Float>, scale: Double, lightMode: Bool = false,
                 density: Double = 1, optionalPasses: Bool = true, includeText: Bool = false) {
        let active = script.passes.filter { $0.target == .effect && $0.isActive(at: time) && ($0.identity || optionalPasses) }
        let parallax = EffectScript.Parallax(script.camera, at: time, size: size)
        func uniforms(_ pass: EffectPass) -> PassUniforms {
            FrameRules.passUniforms(pass, at: time, viewport: viewport, scale: Float(scale))
        }
        behind = active.filter { $0.kind.stage == .generateBehind }.map(uniforms)
        rings = active.filter { $0.kind.stage == .generateFront }.map { uniforms(parallax?.placed($0, at: time) ?? $0) }
        post = active.filter { $0.kind.stage == .distort || $0.kind.stage == .color }.map {
            PostPass(distorts: $0.kind.stage == .distort, uniforms: uniforms(parallax?.placed($0, at: time) ?? $0))
        }
        if let pass = active.first(where: { $0.kind == .bloom }) {
            let strength = Float(pass.strength.value(at: time)), radius = Float(pass.radius.value(at: time))
            if strength > 0.001, radius > 0.5 { bloom = Bloom(strength: strength, radius: radius) }
        }
        camera = Camera(zoom: max(0.25, Float(script.camera?.zoom.value(at: time) ?? 1.0)),
                        roll: Float(script.camera?.roll.value(at: time) ?? 0.0),
                        pan: SIMD2(Float(script.camera?.panX.value(at: time) ?? 0.0), Float(script.camera?.panY.value(at: time) ?? 0.0)),
                        chromaticAberration: max(0.0, Float(script.camera?.chromaticAberration.value(at: time) ?? 0.0)))

        let shake = FrameRules.shakeOffset(script, at: time)
        let scene = script.usesScene
        if scene {
            self.scene = EffectScene(script, at: time, size: size, shake: shake)
            let width = Int(viewport.x), height = Int(viewport.y)
            liquidsBehind = LiquidRules.draws(script, behind: true, at: time, size: size, scale: scale, width: width, height: height,
                                              bends: optionalPasses, scene: self.scene)
            liquidsInFront = LiquidRules.draws(script, behind: false, at: time, size: size, scale: scale, width: width, height: height,
                                               bends: optionalPasses, scene: self.scene)
        }
        lights = FrameRules.lightUniforms(script, at: time, size: size, offset: shake, scale: scale)
        below = ShapeBuilder.convertSoftShapes(EffectSoftShape.below(script, at: time, size: size, lightMode: lightMode), offset: .zero,
                                               scale: scale, hdrGain: 1.0, points: &points)
        let brightPage = script.isBrightPage(lightMode: lightMode)
        back = ShapeBuilder.buildLayerInstances(script.back, baseIndex: 0, isLight: false, script: script, at: time, offset: shake, scale: scale, stageWidth: size.width, lightMode: brightPage, density: density, points: &points, glyphs: &glyphs, scene: scene, tags: &backTags, size: size, shutter: optionalPasses)
        light = ShapeBuilder.buildLayerInstances(script.light, baseIndex: 10_000, isLight: true, script: script, at: time, offset: shake, scale: scale, stageWidth: size.width, lightMode: brightPage, density: density, points: &points, glyphs: &glyphs, scene: scene, tags: &lightTags, size: size, shutter: optionalPasses)
        front = ShapeBuilder.buildLayerInstances(script.front, baseIndex: 20_000, isLight: false, script: script, at: time, offset: shake, scale: scale, stageWidth: size.width, lightMode: brightPage, density: density, points: &points, glyphs: &glyphs, scene: scene, tags: &frontTags, size: size, shutter: optionalPasses)
        vignettes = ShapeBuilder.buildVignettes(script, at: time, size: size, scale: scale)
        if !scene {
            shadows = ShapeBuilder.convertSoftShapes(EffectSoftShape.characterShadows(script, at: time, size: size), offset: shake, scale: scale,
                                                     hdrGain: 1.0, points: &points)
        } else {
            for track in script.characters {
                let own = ShapeBuilder.convertSoftShapes(EffectSoftShape.characterShadows([track], at: time, size: size), offset: shake, scale: scale, hdrGain: 1.0, points: &points)
                shadows += own
                shadowTags += Array(repeating: .init(track), count: own.count)
            }
        }
        characters = FrameRules.sprites(script, at: time, size: size, offset: shake, scale: scale, viewport: viewport,
                                        shutter: optionalPasses)
        if includeText, !script.textParticles.isEmpty {
            let textShapes = ShapeBuilder.buildTextInstances(script.textParticles, at: time, offset: shake, scale: scale,
                                                             additive: script.textAdditive, points: &points)
            if script.textAdditive {
                light += textShapes
                if scene { lightTags += Array(repeating: .plain, count: textShapes.count) }
            } else {
                front += textShapes
                if scene { frontTags += Array(repeating: .plain, count: textShapes.count) }
            }
        }
        if scene, let lens = script.camera?.focus?.lens(at: time, size: size) { focus(through: lens, scale: scale) }
        if scene, script.camera?.parallax == nil { flatten() }
        if optionalPasses {
            let lapping = FrameRules.lapping(back, script, at: time, size: size, offset: shake, scale: scale)
            front.insert(contentsOf: lapping.map(\.shape), at: 0)
            if scene { frontTags.insert(contentsOf: lapping.map { backTags[$0.index] }, at: 0) }
        } else {
            // Skip the finer noise read in puff shaders when a device is short of time or reduced motion is active.
            for i in back.indices where back[i].kind == 5 { back[i].extra.z = 1 }
            for i in light.indices where light[i].kind == 5 { light[i].extra.z = 1 }
            for i in front.indices where front[i].kind == 5 { front[i].extra.z = 1 }
        }
    }

    /// Merges another frame list's points, shapes, and glyphs into this one, shifting polyline/polygon point offsets.
    package mutating func append(_ other: FrameList) {
        let basePoints = Float(points.count)
        func shift(_ shapes: [ShapeInstance]) -> [ShapeInstance] {
            guard basePoints > 0 else { return shapes }
            var copy = shapes
            for i in copy.indices {
                let k = copy[i].kind
                if (k < 4.5 || (k > 8.5 && k < 9.5)), copy[i].pad.y > 0 { copy[i].pad.x += basePoints }
            }
            return copy
        }
        let addedBack = shift(other.back)
        let addedLight = shift(other.light)
        let addedFront = shift(other.front)
        points += other.points
        back += addedBack
        light += addedLight
        front += addedFront
        glyphs += other.glyphs
        if scene != nil {
            backTags += Array(repeating: .plain, count: addedBack.count)
            lightTags += Array(repeating: .plain, count: addedLight.count)
            frontTags += Array(repeating: .plain, count: addedFront.count)
        }
    }
}

extension FrameRules {
    /// Smoke that lies behind a character's feet, once more in front of it but only around the feet: a character stands in smoke, it
    /// is not cut out of it. A copy says where in `pad` (pixels) and how far and how strongly in `extra.y` and `extra.w`.
    static func lapping(_ back: [ShapeInstance], _ script: EffectScript, at time: Double, size: CGSize, offset: EffectVector, scale: Double) -> [(shape: ShapeInstance, index: Int)] {
        guard back.contains(where: { $0.kind == 5 }) else { return [] }
        let feet = script.characters.compactMap { track -> (at: SIMD2<Float>, reach: Float, strength: Float)? in
            guard let pose = track.pose(at: time), pose.opacity > 0.05 else { return nil }
            let to = pose.reach(to: .feet, on: size)
            let x = (pose.x * size.width + to.x + offset.dx) * scale, y = (pose.y * size.height + to.y + offset.dy) * scale
            return (SIMD2(Float(x), Float(y)), Float(0.62 * CharacterPose.side(on: size) * abs(pose.scaleX) * scale), Float(0.8 * pose.opacity))
        }
        var out: [(ShapeInstance, Int)] = []
        for (index, puff) in back.enumerated() where puff.kind == 5 {
            for spot in feet {
                // Only while smoke is around: the most drawn thing there is, so no more of it than shows.
                guard out.count < 24 else { return out }
                let way = puff.from - spot.at
                guard abs(way.x) < puff.radius * 0.8 + spot.reach, abs(way.y) < puff.radius * 0.8 + spot.reach * 0.3 else { continue }
                var copy = puff
                copy.pad = spot.at
                (copy.extra.y, copy.extra.w) = (spot.reach, spot.strength)
                out.append((copy, index))
            }
        }
        return out
    }

    package static func passUniforms(_ pass: EffectPass, at time: Double, viewport: SIMD2<Float>, scale: Float) -> PassUniforms {
        let center = pass.center(at: time)
        return PassUniforms(
            viewport: viewport,
            center: SIMD2(Float(center.x) * scale, Float(center.y) * scale),
            kind: pass.kind.shaderIndex,
            radius: Float(pass.radius.value(at: time)) * scale,
            strength: Float(pass.strength.value(at: time)),
            width: Float(pass.width) * scale,
            time: Float(time),
            seed: Float(pass.seed),
            scale: scale,
            pad0: 0,
            colorA: pass.colorA,
            colorB: pass.colorB
        )
    }

    package static func lightUniforms(_ script: EffectScript, at time: Double, size: CGSize, offset: EffectVector, scale: Double) -> LightUniforms {
        var u = LightUniforms()
        let active = activeLights(script, at: time, size: size).map { light in
            PointLightGPU(
                posRadius: SIMD4(Float((light.center.x + offset.dx) * scale), Float((light.center.y + offset.dy) * scale),
                                 Float(light.radius * scale), Float(light.falloff)),
                colorIntensity: SIMD4(Float(light.color.red), Float(light.color.green), Float(light.color.blue), Float(light.intensity)),
                rimPad: SIMD4(Float(light.rim), 0, 0, 0)
            )
        }
        u.count = UInt32(active.count)
        if active.count > 0 { u.l0 = active[0] }
        if active.count > 1 { u.l1 = active[1] }
        if active.count > 2 { u.l2 = active[2] }
        if active.count > 3 { u.l3 = active[3] }
        if active.count > 4 { u.l4 = active[4] }
        if active.count > 5 { u.l5 = active[5] }
        if active.count > 6 { u.l6 = active[6] }
        if active.count > 7 { u.l7 = active[7] }
        return u
    }

    /// Cast shadows, then the characters with their ghosts and overlays, then shattered pieces. `shutter`: fast ones streak.
    package static func sprites(_ script: EffectScript, at time: Double, size: CGSize, offset: EffectVector, scale: Double,
                                viewport: SIMD2<Float>, shutter: Bool) -> [SpriteDraw] {
        guard !script.characters.isEmpty || !script.emojiFragments.isEmpty else { return [] }
        var out: [SpriteDraw] = []
        let stageScale = min(size.width, size.height) / EffectLimits.designWidth
        let baseSide = Float(characterDesignSize * stageScale * scale)

        // Shadows thrown by lights, under every character.
        for shadow in castShadows(script, at: time, size: size) {
            // The shader shears about the glyph's middle, so its feet are put back where they stand.
            let shear = -shadow.shear / shadow.width
            let slip = shear * (shadow.stand - 0.5) * Double(baseSide) * shadow.width
            var u = SpriteUniforms(
                viewport: viewport,
                center: SIMD2(Float((shadow.feet.x + offset.dx) * scale - slip), Float((shadow.feet.y + offset.dy) * scale)),
                size: SIMD2(baseSide, baseSide), anchor: SIMD2(0.5, Float(shadow.stand)),
                scale: SIMD2(Float(shadow.width), Float(-shadow.length)), rotation: 0, opacity: Float(shadow.opacity),
                tint: SIMD4(1, 1, 1, 1), uvRect: SIMD4(0, 0, 1, 1))
            u.look0 = SIMD4(Float(shear), 0, 0.12, 0)
            u.look1 = SIMD4(1, 0, Float(shadow.blur), 0)
            u.tintColor = SIMD4(0, 0, 0, 1)
            out.append(SpriteDraw(emoji: shadow.emoji, uniforms: u, tag: shadow.tag, unlit: true))
        }

        for track in script.characters {
            guard let pose = track.pose(at: time), pose.opacity > 0.002 else { continue }
            let tag = SceneTag(track)
            func main(_ emoji: String, _ pose: CharacterPose, at time: Double, opacity: Double) -> SpriteUniforms {
                var u = SpriteUniforms(
                    viewport: viewport,
                    center: SIMD2(Float((pose.x * size.width + offset.dx) * scale), Float((pose.y * size.height + offset.dy) * scale)),
                    size: SIMD2(baseSide, baseSide),
                    anchor: SIMD2(Float(pose.anchorX), Float(pose.anchorY)),
                    scale: SIMD2(Float(pose.flipX ? -pose.scaleX : pose.scaleX), Float(pose.scaleY)),
                    rotation: Float(pose.rotation),
                    opacity: Float(opacity),
                    tint: SIMD4(1, 1, 1, 1),
                    uvRect: SIMD4(0, 0, 1, 1)
                )
                u.apply(pose.look, time: time)
                u.apply(pose.flex)
                return u
            }
            func view(_ time: Double) -> CharacterShutter.Affine {
                CharacterShutter.view(script, track.planeDepth, at: time, size: size, scale: scale)
            }
            /// `shown`: when this pose is struck, which for an echo is before `time`.
            func draw(_ pose: CharacterPose, shown: Double) {
                var streak = main(pose.emoji, pose, at: time, opacity: 1)
                if shutter {
                    CharacterShutter.smear(&streak, view: view(time), at: 0, scale: scale) { by in
                        track.pose(at: shown + by).map { (main($0.emoji, $0, at: time, opacity: 1), view(time + by)) }
                    }
                }
                func glyph(_ emoji: String, opacity: Double) {
                    guard opacity > 0.002 else { return }
                    var u = main(emoji, pose, at: time, opacity: opacity)
                    (u.smear0, u.smear1) = (streak.smear0, streak.smear1)
                    out.append(SpriteDraw(emoji: emoji, uniforms: u, tag: tag))
                }
                if let from = pose.blendFrom, pose.blend < 1 {
                    glyph(from, opacity: pose.opacity * (1 - pose.blend))
                    glyph(pose.emoji, opacity: pose.opacity * pose.blend)
                } else {
                    glyph(pose.emoji, opacity: pose.opacity)
                }
            }
            if let ghost = track.ghost {
                for i in stride(from: ghost.count, through: 1, by: -1) {
                    let shown = time - Double(i) * ghost.spacing
                    guard var echo = track.pose(at: shown) else { continue }
                    echo.opacity *= ghost.opacity * (1 - Double(i - 1) / Double(ghost.count + 1))
                    if let tint = ghost.tint { echo.look.tint = tint; echo.look.tintAmount = max(echo.look.tintAmount, 0.65) }
                    draw(echo, shown: shown)
                }
            }
            draw(pose, shown: time)
            func worn(_ overlay: CharacterOverlayPose, _ pose: CharacterPose) -> SpriteUniforms {
                let flipSign = pose.flipX ? -1.0 : 1.0
                let ox = pose.x * size.width + overlay.offsetX * (characterDesignSize * stageScale) * pose.scaleX * flipSign + offset.dx
                let oy = pose.y * size.height + overlay.offsetY * (characterDesignSize * stageScale) * pose.scaleY + offset.dy
                let side = Float(characterDesignSize * stageScale * overlay.scale * scale)
                return SpriteUniforms(
                    viewport: viewport,
                    center: SIMD2(Float(ox * scale), Float(oy * scale)),
                    size: SIMD2(side, side),
                    anchor: SIMD2(0.5, 0.5),
                    scale: SIMD2(1, 1),
                    rotation: Float(overlay.rotation),
                    opacity: Float(pose.opacity * overlay.opacity),
                    tint: SIMD4(1, 1, 1, 1),
                    uvRect: SIMD4(0, 0, 1, 1)
                )
            }
            for (i, overlay) in pose.overlays.enumerated() where overlay.opacity > 0.002 {
                var u = worn(overlay, pose)
                if shutter {
                    CharacterShutter.smear(&u, view: view(time), at: 0, scale: scale) { by in
                        guard let there = track.pose(at: time + by), there.overlays.indices.contains(i),
                              there.overlays[i].emoji == overlay.emoji else { return nil }
                        return (worn(there.overlays[i], there), view(time + by))
                    }
                }
                out.append(SpriteDraw(emoji: overlay.emoji, uniforms: u, tag: tag))
            }
        }

        // Deterministic UV-clipped emoji fragments (`interaction.fx.shatter`).
        for frag in script.emojiFragments {
            let age = time - frag.delay
            guard age >= 0, age <= frag.life else { continue }
            let side = Float(frag.size * scale)
            func piece(at a: Double) -> SpriteUniforms {
                let (pos, turn, shown) = frag.state(at: a)
                return SpriteUniforms(
                    viewport: viewport,
                    center: SIMD2(Float((pos.x + offset.dx) * scale), Float((pos.y + offset.dy) * scale)),
                    size: SIMD2(side, side),
                    anchor: SIMD2(0.5, 0.5),
                    scale: SIMD2(frag.assembly?.flipX == true ? -1 : 1, 1),
                    rotation: Float(turn),
                    opacity: Float(shown),
                    tint: SIMD4(1, 1, 1, 1),
                    uvRect: SIMD4(frag.uvMin.x, frag.uvMin.y, frag.uvMax.x, frag.uvMax.y)
                )
            }
            var u = piece(at: age)
            if shutter {
                let view0 = CharacterShutter.view(script, frag.planeDepth, at: time, size: size, scale: scale)
                CharacterShutter.smear(&u, view: view0, at: 0, scale: scale) { by in
                    let a2 = age + by
                    guard a2 >= 0, a2 <= frag.life else { return nil }
                    return (piece(at: a2), CharacterShutter.view(script, frag.planeDepth, at: time + by, size: size, scale: scale))
                }
            }
            out.append(SpriteDraw(emoji: frag.emoji, uniforms: u, tag: .init(frag)))
        }
        return out
    }
}
