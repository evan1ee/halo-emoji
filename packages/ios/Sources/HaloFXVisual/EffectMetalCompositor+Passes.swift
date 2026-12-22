import SwiftUI
import HaloFXCore
import HaloFXDraw
#if canImport(Metal)
import Metal

extension EffectMetalCompositor {
    // MARK: - Pass Helpers

    func encodePost(
        pipeline: any MTLRenderPipelineState,
        src: any MTLTexture,
        dst: any MTLTexture,
        uniforms: PostUniforms,
        commandBuffer: any MTLCommandBuffer
    ) {
        let desc = MTLRenderPassDescriptor()
        desc.colorAttachments[0].texture = dst
        desc.colorAttachments[0].loadAction = .dontCare
        desc.colorAttachments[0].storeAction = .store
        guard let enc = commandBuffer.makeRenderCommandEncoder(descriptor: desc) else { return }
        var u = uniforms
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentTexture(src, index: 0)
        enc.setFragmentBytes(&u, length: MemoryLayout<PostUniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        enc.endEncoding()
    }

    func passUniforms(_ pass: EffectPass, at time: Double, viewport: SIMD2<Float>, scale: Float) -> PassUniforms {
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

    func drawGenerator(
        _ pass: EffectPass,
        at time: Double,
        viewport: SIMD2<Float>,
        scale: Float,
        additive: Bool,
        encoder: any MTLRenderCommandEncoder
    ) {
        var u = passUniforms(pass, at: time, viewport: viewport, scale: scale)
        encoder.setRenderPipelineState(additive ? generateAdditive : generateNormal)
        encoder.setFragmentTexture(noiseTexture, index: 0)
        encoder.setFragmentBytes(&u, length: MemoryLayout<PassUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }

    func buildLightUniforms(
        _ script: EffectScript,
        at time: TimeInterval,
        size: CGSize,
        offset: EffectVector,
        scale: Double
    ) -> LightUniforms {
        var u = LightUniforms()
        let active = EffectRenderer.activeLights(script, at: time, size: size).map { light in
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

    func drawShapes(
        _ items: [ShapeInstance],
        mode: EffectCompositorBlendMode,
        scene: EffectScene? = nil,
        tags: [EffectScene.Tag] = [],
        scale: Double = 1,
        viewport: inout SIMD2<Float>,
        lights: inout LightUniforms,
        pointBuffer: (any MTLBuffer)?,
        encoder: any MTLRenderCommandEncoder,
        resources: inout FrameResources
    ) {
        guard !items.isEmpty, let shapePipe = shapePipelines[mode], let elemPipe = elementalPipelines[mode],
              let puffPipe = puffPipelines[mode], let bladePipe = bladePipelines[mode], let chainPipe = chainPipelines[mode] else { return }
        let length = items.count * MemoryLayout<ShapeInstance>.stride
        guard let buf = gpu.buffer(length: length) else { return }
        items.withUnsafeBytes { raw in
            if let base = raw.baseAddress { buf.contents().copyMemory(from: base, byteCount: length) }
        }
        resources.buffers.append(buf)
        encoder.setVertexBuffer(buf, offset: 0, index: 0)
        encoder.setVertexBytes(&viewport, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
        encoder.setFragmentBuffer(buf, offset: 0, index: 0)
        if let pointBuffer {
            encoder.setVertexBuffer(pointBuffer, offset: 0, index: 2)
            encoder.setFragmentBuffer(pointBuffer, offset: 0, index: 1)
        } else {
            var zero = SIMD2<Float>.zero
            encoder.setVertexBytes(&zero, length: MemoryLayout<SIMD2<Float>>.stride, index: 2)
            encoder.setFragmentBytes(&zero, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
        }
        encoder.setFragmentBytes(&lights, length: MemoryLayout<LightUniforms>.stride, index: 2)
        encoder.setFragmentTexture(puffs, index: 0)
        encoder.setFragmentTexture(flames ?? puffs, index: 1)
        encoder.setFragmentTexture(puffNormals, index: 2)
        encoder.setFragmentTexture(noiseTexture, index: 3)

        // Dispatch contiguous runs of standard shapes, smoke and elemental shaders to keep each one's register pressure low.
        func family(_ item: ShapeInstance) -> Int { item.kind > 15.5 ? 4 : item.kind > 14.5 ? 3 : item.kind > 9.5 ? 2 : item.kind > 4.5 && item.kind < 5.5 ? 1 : 0 }
        let placed = scene != nil && tags.count == items.count ? sceneStates()?.shapes[mode] : nil
        var runStart = 0
        while runStart < items.count {
            let kind = family(items[runStart])
            var runEnd = runStart + 1
            while runEnd < items.count && family(items[runEnd]) == kind && (placed == nil || tags[runEnd] == tags[runStart]) { runEnd += 1 }
            if let placed, var place = scene?.uniforms(tags[runStart], scale: scale) {
                encoder.setRenderPipelineState(placed[kind])
                window(scene, tags[runStart], scale: scale, viewport, encoder)
                encoder.setVertexBytes(&place, length: MemoryLayout<EffectScene.Uniforms>.stride, index: 5)
                encoder.setFragmentBytes(&place, length: MemoryLayout<EffectScene.Uniforms>.stride, index: 5)
            } else {
                encoder.setRenderPipelineState(kind == 4 ? chainPipe : kind == 3 ? bladePipe : kind == 2 ? elemPipe : kind == 1 ? puffPipe : shapePipe)
                if placed != nil { window(nil, .plain, scale: scale, viewport, encoder) }
            }
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4,
                                   instanceCount: runEnd - runStart, baseInstance: runStart)
            runStart = runEnd
        }
        if placed != nil { window(nil, .plain, scale: scale, viewport, encoder) }
    }

    /// Shades only where the mask of `tag` leaves something; everywhere without one.
    func window(_ scene: EffectScene?, _ tag: EffectScene.Tag, scale: Double, _ viewport: SIMD2<Float>, _ encoder: any MTLRenderCommandEncoder) {
        let width = Int(viewport.x), height = Int(viewport.y)
        let w = scene?.window(tag, scale: scale, width: width, height: height) ?? (x: 0, y: 0, width: width, height: height)
        encoder.setScissorRect(MTLScissorRect(x: w.x, y: w.y, width: w.width, height: w.height))
    }

    /// Draws emoji glyph particles as lit textured quads (the sprite pipeline the characters use).
    func drawGlyphSprites(_ sprites: [GlyphSprite], viewport: SIMD2<Float>, lights: inout LightUniforms,
                                  scene: EffectScene? = nil, scale: Double = 1, encoder: any MTLRenderCommandEncoder) {
        guard !sprites.isEmpty, let pipeline = spritePipelines[.normal] else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&lights, length: MemoryLayout<LightUniforms>.stride, index: 1)
        for sprite in sprites {
            guard let tex = emojiTextures.texture(for: sprite.emoji, device: gpu.device) else { continue }
            if let scene { setSprites(scene, sprite.tag, scale: scale, viewport, plain: pipeline, encoder) }
            var u = SpriteUniforms(viewport: viewport, center: sprite.center, size: SIMD2(sprite.side, sprite.side),
                                   anchor: SIMD2(0.5, 0.5), scale: SIMD2(sprite.flip ? -1 : 1, 1), rotation: sprite.rotation,
                                   opacity: sprite.opacity, tint: SIMD4(1, 1, 1, 1), uvRect: SIMD4(0, 0, 1, 1))
            encoder.setVertexBytes(&u, length: MemoryLayout<SpriteUniforms>.stride, index: 0)
            encoder.setFragmentBytes(&u, length: MemoryLayout<SpriteUniforms>.stride, index: 0)
            encoder.setFragmentTexture(tex, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        if scene != nil { window(nil, .plain, scale: scale, viewport, encoder) }
    }

    /// The sprite pipeline for things with `tag`: the plain one unless they are cut or moved now.
    func setSprites(_ scene: EffectScene, _ tag: EffectScene.Tag, scale: Double, _ viewport: SIMD2<Float>, plain: any MTLRenderPipelineState, _ encoder: any MTLRenderCommandEncoder) {
        window(scene, tag, scale: scale, viewport, encoder)
        guard var place = scene.uniforms(tag, scale: scale), let state = sceneStates()?.sprite else { return encoder.setRenderPipelineState(plain) }
        encoder.setRenderPipelineState(state)
        encoder.setVertexBytes(&place, length: MemoryLayout<EffectScene.Uniforms>.stride, index: 5)
        encoder.setFragmentBytes(&place, length: MemoryLayout<EffectScene.Uniforms>.stride, index: 5)
    }

    /// Draws the liquids of one side over `target`, each reading what is under it from a copy of just its own part.
    func drawLiquids(
        _ script: EffectScript, behind: Bool, at time: Double, size: CGSize, scale: Double, bends: Bool, scene: EffectScene?,
        lights: inout LightUniforms, target: any MTLTexture, commandBuffer: any MTLCommandBuffer, resources: inout FrameResources
    ) {
        for liquid in script.liquids where liquid.behind == behind {
            guard let pose = EffectLiquids.pose(liquid, at: time, size: size, shake: EffectRenderer.shakeOffset(script, at: time)), let states = sceneStates()?.liquid else { continue }
            let full = CGRect(x: 0, y: 0, width: target.width, height: target.height)
            let area = CGRect(x: pose.bounds.minX * scale, y: pose.bounds.minY * scale, width: pose.bounds.width * scale, height: pose.bounds.height * scale)
                .integral.intersection(full)
                .intersection(scene.map { let w = $0.window(.init(liquid.maskIndex, nil), scale: scale, width: target.width, height: target.height)
                                          return CGRect(x: w.x, y: w.y, width: w.width, height: w.height) } ?? full)
            guard !area.isNull, area.width >= 1, area.height >= 1 else { continue }
            var copy: (any MTLTexture)?
            if bends, liquid.refraction > 0.01, let texture = gpu.texture(width: target.width, height: target.height, format: Self.hdrFormat, usage: [.renderTarget, .shaderRead]) {
                resources.textures.append(texture)
                // Room for what it bends in from beside it.
                let wide = area.insetBy(dx: -34 * liquid.scale * scale, dy: -34 * liquid.scale * scale).integral.intersection(full)
                let origin = MTLOrigin(x: Int(wide.minX), y: Int(wide.minY), z: 0)
                if let blit = commandBuffer.makeBlitCommandEncoder() {
                    blit.copy(from: target, sourceSlice: 0, sourceLevel: 0, sourceOrigin: origin, sourceSize: MTLSize(width: Int(wide.width), height: Int(wide.height), depth: 1),
                              to: texture, destinationSlice: 0, destinationLevel: 0, destinationOrigin: origin)
                    blit.endEncoding()
                    copy = texture
                }
            }
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = target
            pass.colorAttachments[0].loadAction = .load
            pass.colorAttachments[0].storeAction = .store
            guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
            let body = liquid.colors[0], edge = liquid.colors.last ?? body
            var u = EffectLiquids.Uniforms(
                viewport: SIMD2(Float(target.width), Float(target.height)), span: SIMD2(Float(pose.left * scale), Float(pose.right * scale)),
                counts: SIMD2(Float(pose.tops.count), Float(pose.drops.count)), join: SIMD2(Float(liquid.joining * 0.45 * scale), Float(liquid.scale * scale)),
                look: SIMD4(Float(liquid.opacity), Float(liquid.refraction), copy == nil ? 0 : 1, Float(time)),
                body: SIMD4(Float(body.red), Float(body.green), Float(body.blue), Float(body.opacity)),
                edge: SIMD4(Float(edge.red), Float(edge.green), Float(edge.blue), Float(edge.opacity)))
            var tops = pose.tops.isEmpty ? [0] : pose.tops.map { Float($0 * scale) }
            // Two entries a drop: (head, tail), then (radius, how far from the head it can still matter, squared).
            var drops: [SIMD4<Float>] = pose.drops.isEmpty ? [.zero, .zero] : []
            for drop in pose.drops {
                let long = hypot(drop.head.x - drop.tail.x, drop.head.y - drop.tail.y)
                let reach = Float((long + drop.radius + liquid.joining * 0.45 * 8) * scale + 4)
                drops.append(SIMD4(Float(drop.head.x * scale), Float(drop.head.y * scale), Float(drop.tail.x * scale), Float(drop.tail.y * scale)))
                drops.append(SIMD4(Float(drop.radius * scale), reach * reach, 0, 0))
            }
            var place = scene?.uniforms(.init(liquid.maskIndex, nil), scale: scale) ?? .init()
            encoder.setScissorRect(MTLScissorRect(x: Int(area.minX), y: Int(area.minY), width: Int(area.width), height: Int(area.height)))
            encoder.setRenderPipelineState(copy == nil ? states.plain : states.bending)
            encoder.setFragmentBytes(&u, length: MemoryLayout<EffectLiquids.Uniforms>.stride, index: 0)
            encoder.setFragmentBytes(&tops, length: tops.count * MemoryLayout<Float>.stride, index: 1)
            encoder.setFragmentBytes(&drops, length: drops.count * MemoryLayout<SIMD4<Float>>.stride, index: 2)
            encoder.setFragmentBytes(&lights, length: MemoryLayout<LightUniforms>.stride, index: 3)
            encoder.setFragmentBytes(&place, length: MemoryLayout<EffectScene.Uniforms>.stride, index: 5)
            encoder.setFragmentTexture(copy ?? puffs, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
    }

    func drawCharacters(
        _ script: EffectScript,
        at time: TimeInterval,
        size: CGSize,
        offset: EffectVector,
        scale: Double,
        viewport: SIMD2<Float>,
        lights: inout LightUniforms,
        scene: EffectScene? = nil,
        encoder: any MTLRenderCommandEncoder
    ) {
        guard (!script.characters.isEmpty || !script.emojiFragments.isEmpty), let pipeline = spritePipelines[.normal] else { return }
        let stageScale = min(size.width, size.height) / EffectLimits.designWidth
        let baseSide = Float(96.0 * stageScale * scale)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&lights, length: MemoryLayout<LightUniforms>.stride, index: 1)

        func drawGlyph(_ emoji: String, _ pose: CharacterPose, opacity: Double) {
            guard opacity > 0.002, let tex = emojiTextures.texture(for: emoji, device: gpu.device) else { return }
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
            encoder.setVertexBytes(&u, length: MemoryLayout<SpriteUniforms>.stride, index: 0)
            encoder.setFragmentBytes(&u, length: MemoryLayout<SpriteUniforms>.stride, index: 0)
            encoder.setFragmentTexture(tex, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        func drawPose(_ pose: CharacterPose) {
            if let from = pose.blendFrom, pose.blend < 1 {
                drawGlyph(from, pose, opacity: pose.opacity * (1 - pose.blend))
                drawGlyph(pose.emoji, pose, opacity: pose.opacity * pose.blend)
            } else {
                drawGlyph(pose.emoji, pose, opacity: pose.opacity)
            }
        }

        // Shadows thrown by lights, under every character.
        let cast = EffectRenderer.castShadows(script, at: time, size: size)
        if !cast.isEmpty {
            var dark = LightUniforms()
            encoder.setFragmentBytes(&dark, length: MemoryLayout<LightUniforms>.stride, index: 1)
            for shadow in cast {
                guard let tex = emojiTextures.texture(for: shadow.emoji, device: gpu.device) else { continue }
                if let scene { setSprites(scene, shadow.tag, scale: scale, viewport, plain: pipeline, encoder) }
                // The shader shears about the glyph's middle, so its feet are put back where they stand.
                let shear = -shadow.shear / shadow.width
                let slip = shear * (EffectRenderer.CastShadow.feet - 0.5) * Double(baseSide) * shadow.width
                var u = SpriteUniforms(
                    viewport: viewport,
                    center: SIMD2(Float((shadow.feet.x + offset.dx) * scale - slip), Float((shadow.feet.y + offset.dy) * scale)),
                    size: SIMD2(baseSide, baseSide), anchor: SIMD2(0.5, Float(EffectRenderer.CastShadow.feet)),
                    scale: SIMD2(Float(shadow.width), Float(-shadow.length)), rotation: 0, opacity: Float(shadow.opacity),
                    tint: SIMD4(1, 1, 1, 1), uvRect: SIMD4(0, 0, 1, 1))
                u.look0 = SIMD4(Float(shear), 0, 0.12, 0)
                u.look1 = SIMD4(1, 0, Float(shadow.blur), 0)
                u.tintColor = SIMD4(0, 0, 0, 1)
                encoder.setVertexBytes(&u, length: MemoryLayout<SpriteUniforms>.stride, index: 0)
                encoder.setFragmentBytes(&u, length: MemoryLayout<SpriteUniforms>.stride, index: 0)
                encoder.setFragmentTexture(tex, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
            encoder.setFragmentBytes(&lights, length: MemoryLayout<LightUniforms>.stride, index: 1)
            encoder.setRenderPipelineState(pipeline)
        }

        for track in script.characters {
            guard let pose = track.pose(at: time), pose.opacity > 0.002 else { continue }
            if let scene { setSprites(scene, .init(track), scale: scale, viewport, plain: pipeline, encoder) }
            if let ghost = track.ghost {
                for i in stride(from: ghost.count, through: 1, by: -1) {
                    guard var echo = track.pose(at: time - Double(i) * ghost.spacing) else { continue }
                    echo.opacity *= ghost.opacity * (1 - Double(i - 1) / Double(ghost.count + 1))
                    if let tint = ghost.tint { echo.look.tint = tint; echo.look.tintAmount = max(echo.look.tintAmount, 0.65) }
                    drawPose(echo)
                }
            }
            drawPose(pose)
            for overlay in pose.overlays where overlay.opacity > 0.002 {
                guard let ovTex = emojiTextures.texture(for: overlay.emoji, device: gpu.device) else { continue }
                let flipSign = pose.flipX ? -1.0 : 1.0
                let ox = pose.x * size.width + overlay.offsetX * (96.0 * stageScale) * pose.scaleX * flipSign + offset.dx
                let oy = pose.y * size.height + overlay.offsetY * (96.0 * stageScale) * pose.scaleY + offset.dy
                let ovSide = Float(96.0 * stageScale * overlay.scale * scale)
                var u = SpriteUniforms(
                    viewport: viewport,
                    center: SIMD2(Float(ox * scale), Float(oy * scale)),
                    size: SIMD2(ovSide, ovSide),
                    anchor: SIMD2(0.5, 0.5),
                    scale: SIMD2(1, 1),
                    rotation: Float(overlay.rotation),
                    opacity: Float(pose.opacity * overlay.opacity),
                    tint: SIMD4(1, 1, 1, 1),
                    uvRect: SIMD4(0, 0, 1, 1)
                )
                encoder.setVertexBytes(&u, length: MemoryLayout<SpriteUniforms>.stride, index: 0)
                encoder.setFragmentBytes(&u, length: MemoryLayout<SpriteUniforms>.stride, index: 0)
                encoder.setFragmentTexture(ovTex, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
        }

        // Draw deterministic UV-clipped emoji fragments (`interaction.fx.shatter`).
        for frag in script.emojiFragments {
            let age = time - frag.delay
            guard age >= 0, age <= frag.life else { continue }
            guard let tex = emojiTextures.texture(for: frag.emoji, device: gpu.device) else { continue }
            let (pos, turn, shown) = frag.state(at: age)
            if let scene { setSprites(scene, .init(frag), scale: scale, viewport, plain: pipeline, encoder) }
            let side = Float(frag.size * scale)
            var u = SpriteUniforms(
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
            encoder.setVertexBytes(&u, length: MemoryLayout<SpriteUniforms>.stride, index: 0)
            encoder.setFragmentBytes(&u, length: MemoryLayout<SpriteUniforms>.stride, index: 0)
            encoder.setFragmentTexture(tex, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        if scene != nil { window(nil, .plain, scale: scale, viewport, encoder) }
    }

}
#endif
