import SwiftUI
import HaloFXCore
#if canImport(Metal)
import Metal
import QuartzCore
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Blend modes supported by the unified HDR Metal compositor (Phase 2).
package enum EffectCompositorBlendMode: Int, CaseIterable, Sendable {
    case normal = 0
    case plusLighter = 1
    case screen = 2
    case multiply = 3
    case alphaMask = 4

    func configure(_ attachment: MTLRenderPipelineColorAttachmentDescriptor?) {
        guard let attachment else { return }
        attachment.isBlendingEnabled = true
        attachment.rgbBlendOperation = .add
        attachment.alphaBlendOperation = .add
        switch self {
        case .normal:
            attachment.sourceRGBBlendFactor = .one
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        case .plusLighter:
            attachment.sourceRGBBlendFactor = .one
            attachment.destinationRGBBlendFactor = .one
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationAlphaBlendFactor = .one
        case .screen:
            attachment.sourceRGBBlendFactor = .one
            attachment.destinationRGBBlendFactor = .oneMinusSourceColor
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        case .multiply:
            attachment.sourceRGBBlendFactor = .destinationColor
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        case .alphaMask:
            attachment.sourceRGBBlendFactor = .destinationAlpha
            attachment.destinationRGBBlendFactor = .zero
            attachment.sourceAlphaBlendFactor = .destinationAlpha
            attachment.destinationAlphaBlendFactor = .zero
        }
    }
}

/// Thread-safe cache uploading `EmojiGlyphCache` CoreText rasters once into `MTLTexture`s for zero-Canvas emoji rendering.
package final class EmojiTextureCache: @unchecked Sendable {
    private let lock = NSLock()
    private var textures: [String: any MTLTexture] = [:]

    package init() {}

    package func prewarm(_ emojis: some Sequence<String>, device: any MTLDevice) {
        for emoji in emojis where !emoji.isEmpty {
            _ = texture(for: emoji, device: device)
        }
    }

    package func texture(for emoji: String, device: any MTLDevice) -> (any MTLTexture)? {
        lock.lock()
        if let existing = textures[emoji] {
            lock.unlock()
            return existing
        }
        lock.unlock()

        #if canImport(CoreText) && canImport(CoreGraphics)
        guard let cgImage = EmojiGlyphCache.shared.image(for: emoji) else { return nil }
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        desc.usage = .shaderRead
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        bytes.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                tex.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: base, bytesPerRow: width * 4)
            }
        }
        lock.lock()
        textures[emoji] = tex
        lock.unlock()
        return tex
        #else
        return nil
        #endif
    }

    package func purge() {
        lock.lock()
        textures.removeAll()
        lock.unlock()
    }
}

/// Unified HDR (`rgba16Float`) offscreen Metal compositor (Phase 2).
/// Renders back/light/front FX particles, cached native emoji textures, generator passes (`fog`, `sky`, `ring`),
/// ping-pong distortion & color passes (`swirl`, `lens`, `shockwave`, `ripple`, `shimmer`, `tint`, `dissolve`, `grade`),
/// and half/quarter-res separable Kawase HDR bloom with highlight-preserving filmic tone mapping to `bgra8Unorm`.
///
/// `@unchecked Sendable` justification: all pipeline states and static sprite arrays are immutable after init;
/// transient render targets and buffers come from `EffectGPU`'s thread-safe pools, and `emojiTextures` is lock-protected.
package final class EffectMetalCompositor: @unchecked Sendable {
    package static let hdrFormat: MTLPixelFormat = .rgba16Float
    package static let outputFormat: MTLPixelFormat = .bgra8Unorm
    package static let shared: EffectMetalCompositor? = EffectGPU.shared.flatMap { EffectMetalCompositor(gpu: $0) }

    package let gpu: EffectGPU
    package let emojiTextures = EmojiTextureCache()

    private let shapePipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    private let elementalPipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    private let puffPipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    private let bladePipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    private let chainPipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    private let spritePipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    private let generateNormal: any MTLRenderPipelineState
    private let generateAdditive: any MTLRenderPipelineState
    private let distortPipeline: any MTLRenderPipelineState
    private let colorPipeline: any MTLRenderPipelineState
    private let bloomExtractPipeline: any MTLRenderPipelineState
    private let kawaseDownPipeline: any MTLRenderPipelineState
    private let kawaseUpPipeline: any MTLRenderPipelineState
    private let toneMapPipeline: any MTLRenderPipelineState

    /// The pipelines of a show with masks, depth or liquid, made when the first one is prepared.
    private let sceneLock = NSLock()
    private var scenePipelines: ScenePipelines?

    /// The same four families as above, placed and cut; and the liquid.
    private struct ScenePipelines {
        var shapes: [EffectCompositorBlendMode: [any MTLRenderPipelineState]]
        var sprite: any MTLRenderPipelineState
        var liquid: (bending: any MTLRenderPipelineState, plain: any MTLRenderPipelineState)
    }

    private let puffs: any MTLTexture
    private let puffNormals: any MTLTexture
    private let flames: (any MTLTexture)?
    private let noiseTexture: any MTLTexture

    /// GPU representation of one 2D dynamic point light (48 bytes, 16-byte aligned).
    package struct PointLightGPU {
        package var posRadius: SIMD4<Float>      // (x, y, radius, falloff)
        package var colorIntensity: SIMD4<Float> // (r, g, b, intensity)
        package var rimPad: SIMD4<Float>         // (rim, 0, 0, 0)
    }

    /// Fixed-size uniform block for up to 8 active 2D point lights per frame.
    package struct LightUniforms {
        package var count: UInt32 = 0
        package var pad0: UInt32 = 0
        package var pad1: UInt32 = 0
        package var pad2: UInt32 = 0
        package var l0 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
        package var l1 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
        package var l2 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
        package var l3 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
        package var l4 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
        package var l5 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
        package var l6 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
        package var l7 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
    }

    /// GPU instance struct for shapes/particles (80 bytes, 16-byte aligned).
    package struct ShapeInstance {
        package var from: SIMD2<Float>
        package var to: SIMD2<Float>
        package var radius: Float
        package var kind: Float       // 0 solid, 1 radial, 2 profile, 3 night, 4 polygon, 5 puff, 6 ring, 7 star, 8 flame, 9 gradient polygon, 10–14 elemental materials, 15 blade, 16 chain
        package var pad: SIMD2<Float> // polyline (start, count) OR (rotation, aspect/frame)
        package var inner: SIMD4<Float>
        package var mid: SIMD4<Float>
        package var extra: SIMD4<Float> // (hdrGain, unused, lit, unused)
    }

    /// GPU uniform struct for emoji sprite / UV-clipped shatter fragment quad.
    package struct SpriteUniforms {
        package var viewport: SIMD2<Float>
        package var center: SIMD2<Float>
        package var size: SIMD2<Float>
        package var anchor: SIMD2<Float>
        package var scale: SIMD2<Float>
        package var rotation: Float
        package var opacity: Float
        package var tint: SIMD4<Float>
        package var uvRect: SIMD4<Float> // (uMin, vMin, uMax, vMax)
        /// `CharacterLook` (registry revision 19): (skewX, skewY, margin, time), (tintAmount, glow, blur, wave),
        /// (melt, 0, 0, 0), tint colour, aura colour. All zero draws the plain glyph.
        package var look0: SIMD4<Float> = .zero
        package var look1: SIMD4<Float> = .zero
        package var look2: SIMD4<Float> = .zero
        package var tintColor: SIMD4<Float> = .zero
        package var glowColor: SIMD4<Float> = .zero

        package mutating func apply(_ look: CharacterLook, time: Double) {
            guard !look.isPlain else { return }
            look0 = SIMD4(Float(look.skewX), Float(look.skewY), Float(look.margin), Float(time.truncatingRemainder(dividingBy: 600)))
            look1 = SIMD4(Float(look.tintAmount), Float(look.glow), Float(look.blur), Float(look.wave))
            look2 = SIMD4(Float(look.melt), 0, 0, 0)
            tintColor = SIMD4(Float(look.tint.red), Float(look.tint.green), Float(look.tint.blue), Float(look.tint.opacity))
            glowColor = SIMD4(Float(look.glowColor.red), Float(look.glowColor.green), Float(look.glowColor.blue),
                              Float(look.glowColor.opacity))
        }
    }

    /// GPU uniform struct for generator / distortion / color passes.
    package struct PassUniforms {
        package var viewport: SIMD2<Float>
        package var center: SIMD2<Float>
        package var kind: Float
        package var radius: Float
        package var strength: Float
        package var width: Float
        package var time: Float
        package var seed: Float
        package var scale: Float
        package var pad0: Float
        package var colorA: SIMD4<Float>
        package var colorB: SIMD4<Float>
    }

    /// Batched distortion uniforms: runs up to 8 consecutive distortion passes in one fullscreen pass.
    package struct DistortBatchUniforms {
        package var count: UInt32 = 0
        package var pad0: UInt32 = 0
        package var pad1: UInt32 = 0
        package var pad2: UInt32 = 0
        package var p0 = PassUniforms(viewport: .zero, center: .zero, kind: 0, radius: 0, strength: 0, width: 0, time: 0, seed: 0, scale: 1, pad0: 0, colorA: .zero, colorB: .zero)
        package var p1 = PassUniforms(viewport: .zero, center: .zero, kind: 0, radius: 0, strength: 0, width: 0, time: 0, seed: 0, scale: 1, pad0: 0, colorA: .zero, colorB: .zero)
        package var p2 = PassUniforms(viewport: .zero, center: .zero, kind: 0, radius: 0, strength: 0, width: 0, time: 0, seed: 0, scale: 1, pad0: 0, colorA: .zero, colorB: .zero)
        package var p3 = PassUniforms(viewport: .zero, center: .zero, kind: 0, radius: 0, strength: 0, width: 0, time: 0, seed: 0, scale: 1, pad0: 0, colorA: .zero, colorB: .zero)
        package var p4 = PassUniforms(viewport: .zero, center: .zero, kind: 0, radius: 0, strength: 0, width: 0, time: 0, seed: 0, scale: 1, pad0: 0, colorA: .zero, colorB: .zero)
        package var p5 = PassUniforms(viewport: .zero, center: .zero, kind: 0, radius: 0, strength: 0, width: 0, time: 0, seed: 0, scale: 1, pad0: 0, colorA: .zero, colorB: .zero)
        package var p6 = PassUniforms(viewport: .zero, center: .zero, kind: 0, radius: 0, strength: 0, width: 0, time: 0, seed: 0, scale: 1, pad0: 0, colorA: .zero, colorB: .zero)
        package var p7 = PassUniforms(viewport: .zero, center: .zero, kind: 0, radius: 0, strength: 0, width: 0, time: 0, seed: 0, scale: 1, pad0: 0, colorA: .zero, colorB: .zero)
    }

    /// GPU uniform struct for bloom, 2D camera rig (`zoom`, `pan`, `roll`, `chromaticAberration`), and tone mapping.
    package struct PostUniforms {
        package var texelSize: SIMD2<Float>
        package var offset: Float
        package var threshold: Float
        package var bloomStrength: Float
        package var exposure: Float
        package var camZoom: Float
        package var camRoll: Float
        package var camPan: SIMD2<Float>
        package var chromaAberration: Float
        package var pad1: Float

        package init(
            texelSize: SIMD2<Float>, offset: Float = 0, threshold: Float = 0,
            bloomStrength: Float = 0, exposure: Float = 1,
            camZoom: Float = 1, camRoll: Float = 0, camPan: SIMD2<Float> = .zero, chromaAberration: Float = 0
        ) {
            self.texelSize = texelSize
            self.offset = offset
            self.threshold = threshold
            self.bloomStrength = bloomStrength
            self.exposure = exposure
            self.camZoom = camZoom
            self.camRoll = camRoll
            self.camPan = camPan
            self.chromaAberration = chromaAberration
            self.pad1 = 0
        }
    }

    /// The shape shader without the smoke branch, or only that branch: smoke covers the screen many times over, and the code of
    /// every other shape made each of those pixels dearer.
    private static func shapeFragment(_ library: any MTLLibrary, puffs: Bool) -> (any MTLFunction)? {
        let constants = MTLFunctionConstantValues()
        var only = puffs
        constants.setConstantValue(&only, type: .bool, index: 0)
        return try? library.makeFunction(name: "haloCompShapeFragment", constantValues: constants)
    }

    private static func pipeline(_ device: any MTLDevice, vertex: any MTLFunction, fragment: any MTLFunction, format: MTLPixelFormat,
                                 blend: EffectCompositorBlendMode?) -> (any MTLRenderPipelineState)? {
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vertex
        desc.fragmentFunction = fragment
        desc.colorAttachments[0].pixelFormat = format
        if let blend { blend.configure(desc.colorAttachments[0]) }
        return try? device.makeRenderPipelineState(descriptor: desc)
    }

    /// Compiles what `script` needs beyond the plain shaders, ahead of its first frame.
    package func prewarm(_ script: EffectScript) { if script.usesScene { _ = sceneStates() } }

    private func sceneStates() -> ScenePipelines? {
        sceneLock.lock()
        defer { sceneLock.unlock() }
        if let scenePipelines { return scenePipelines }
        let source = EffectScene.shaderSource(from: Self.shaderSource + EffectBlades.shaderSource + EffectChains.shaderSource) + EffectLiquids.shaderSource
        guard let library = try? gpu.device.makeLibrary(source: source, options: nil),
              let shapeV = library.makeFunction(name: "haloCompShapeVertex"), let shapeF = Self.shapeFragment(library, puffs: false),
              let puffF = Self.shapeFragment(library, puffs: true), let elemF = library.makeFunction(name: "haloCompElementalFragment"),
              let bladeV = library.makeFunction(name: "haloCompBladeVertex"), let bladeF = library.makeFunction(name: "haloCompBladeFragment"),
              let chainV = library.makeFunction(name: "haloCompChainVertex"), let chainF = library.makeFunction(name: "haloCompChainFragment"),
              let spriteV = library.makeFunction(name: "haloCompSpriteVertex"), let spriteF = library.makeFunction(name: "haloCompSpriteFragment")
        else { return nil }
        func make(_ vertex: any MTLFunction, _ fragment: any MTLFunction, _ blend: EffectCompositorBlendMode?) -> (any MTLRenderPipelineState)? {
            Self.pipeline(gpu.device, vertex: vertex, fragment: fragment, format: Self.hdrFormat, blend: blend)
        }
        var shapes: [EffectCompositorBlendMode: [any MTLRenderPipelineState]] = [:]
        for mode in [EffectCompositorBlendMode.normal, .plusLighter] {
            // In the order of `family` in `drawShapes`.
            let states = [(shapeV, shapeF), (shapeV, puffF), (shapeV, elemF), (bladeV, bladeF), (chainV, chainF)].compactMap { make($0.0, $0.1, mode) }
            guard states.count == 5 else { return nil }
            shapes[mode] = states
        }
        guard let sprite = make(spriteV, spriteF, .normal), let liquid = EffectLiquids.pipelines(library, make) else { return nil }
        scenePipelines = ScenePipelines(shapes: shapes, sprite: sprite, liquid: liquid)
        return scenePipelines
    }

    package init?(gpu: EffectGPU) {
        self.gpu = gpu
        guard let library = try? gpu.device.makeLibrary(source: Self.shaderSource + EffectBlades.shaderSource + EffectChains.shaderSource, options: nil),
              let shapeV = library.makeFunction(name: "haloCompShapeVertex"),
              let shapeF = Self.shapeFragment(library, puffs: false), let puffF = Self.shapeFragment(library, puffs: true),
              let elemF = library.makeFunction(name: "haloCompElementalFragment"),
              let bladeV = library.makeFunction(name: "haloCompBladeVertex"), let bladeF = library.makeFunction(name: "haloCompBladeFragment"),
              let chainV = library.makeFunction(name: "haloCompChainVertex"), let chainF = library.makeFunction(name: "haloCompChainFragment"),
              let spriteV = library.makeFunction(name: "haloCompSpriteVertex"),
              let spriteF = library.makeFunction(name: "haloCompSpriteFragment"),
              let fullV = library.makeFunction(name: "haloCompFullscreenVertex"),
              let genF = library.makeFunction(name: "haloCompGenerateFragment"),
              let distortF = library.makeFunction(name: "haloCompDistortFragment"),
              let colorF = library.makeFunction(name: "haloCompColorFragment"),
              let bloomExtractF = library.makeFunction(name: "haloCompBloomExtract"),
              let kawaseDownF = library.makeFunction(name: "haloCompKawaseDown"),
              let kawaseUpF = library.makeFunction(name: "haloCompKawaseUp"),
              let toneMapF = library.makeFunction(name: "haloCompToneMapFragment")
        else { return nil }

        func makePipeline(vertex: any MTLFunction, fragment: any MTLFunction, format: MTLPixelFormat, blend: EffectCompositorBlendMode?) -> (any MTLRenderPipelineState)? {
            Self.pipeline(gpu.device, vertex: vertex, fragment: fragment, format: format, blend: blend)
        }

        var sPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var elPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var pPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var bPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var cPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var ePipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        for mode in EffectCompositorBlendMode.allCases {
            guard let sp = makePipeline(vertex: shapeV, fragment: shapeF, format: Self.hdrFormat, blend: mode),
                  let pp = makePipeline(vertex: shapeV, fragment: puffF, format: Self.hdrFormat, blend: mode),
                  let elp = makePipeline(vertex: shapeV, fragment: elemF, format: Self.hdrFormat, blend: mode),
                  let bp = makePipeline(vertex: bladeV, fragment: bladeF, format: Self.hdrFormat, blend: mode),
                  let cp = makePipeline(vertex: chainV, fragment: chainF, format: Self.hdrFormat, blend: mode),
                  let ep = makePipeline(vertex: spriteV, fragment: spriteF, format: Self.hdrFormat, blend: mode)
            else { return nil }
            sPipes[mode] = sp
            elPipes[mode] = elp
            pPipes[mode] = pp
            bPipes[mode] = bp
            cPipes[mode] = cp
            ePipes[mode] = ep
        }

        guard let genN = makePipeline(vertex: fullV, fragment: genF, format: Self.hdrFormat, blend: .normal),
              let genA = makePipeline(vertex: fullV, fragment: genF, format: Self.hdrFormat, blend: .plusLighter),
              let distP = makePipeline(vertex: fullV, fragment: distortF, format: Self.hdrFormat, blend: nil),
              let colP = makePipeline(vertex: fullV, fragment: colorF, format: Self.hdrFormat, blend: nil),
              let bExtP = makePipeline(vertex: fullV, fragment: bloomExtractF, format: Self.hdrFormat, blend: nil),
              let kDownP = makePipeline(vertex: fullV, fragment: kawaseDownF, format: Self.hdrFormat, blend: nil),
              let kUpP = makePipeline(vertex: fullV, fragment: kawaseUpF, format: Self.hdrFormat, blend: nil),
              let toneP = makePipeline(vertex: fullV, fragment: toneMapF, format: Self.outputFormat, blend: nil)
        else { return nil }

        // Upload puff sprite array + tangent-space normal/thickness array
        let puffSide = EffectPuffSprites.side
        let puffDesc = MTLTextureDescriptor()
        puffDesc.textureType = .type2DArray
        puffDesc.pixelFormat = .rgba8Unorm
        puffDesc.width = puffSide
        puffDesc.height = puffSide
        puffDesc.arrayLength = EffectPuffSprites.count
        puffDesc.usage = .shaderRead
        guard let puffs = gpu.device.makeTexture(descriptor: puffDesc),
              let puffNormals = gpu.device.makeTexture(descriptor: puffDesc) else { return nil }
        EffectPuffSprites.bytes.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            for slice in 0..<EffectPuffSprites.count {
                puffs.replace(
                    region: MTLRegionMake2D(0, 0, puffSide, puffSide),
                    mipmapLevel: 0,
                    slice: slice,
                    withBytes: base + slice * puffSide * puffSide * 4,
                    bytesPerRow: puffSide * 4,
                    bytesPerImage: puffSide * puffSide * 4
                )
            }
        }
        EffectPuffSprites.normalBytes.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            for slice in 0..<EffectPuffSprites.count {
                puffNormals.replace(
                    region: MTLRegionMake2D(0, 0, puffSide, puffSide),
                    mipmapLevel: 0,
                    slice: slice,
                    withBytes: base + slice * puffSide * puffSide * 4,
                    bytesPerRow: puffSide * 4,
                    bytesPerImage: puffSide * puffSide * 4
                )
            }
        }

        // Upload flame sprite array (64x128 x 8 frames) & 64x64 deterministic tileable noise texture
        guard let noiseTex = Self.buildNoiseTexture(device: gpu.device) else { return nil }
        self.flames = Self.buildFlameTextureArray(device: gpu.device)
        self.noiseTexture = noiseTex
        self.shapePipelines = sPipes
        self.elementalPipelines = elPipes
        self.puffPipelines = pPipes
        self.bladePipelines = bPipes
        self.chainPipelines = cPipes
        self.spritePipelines = ePipes
        self.generateNormal = genN
        self.generateAdditive = genA
        self.distortPipeline = distP
        self.colorPipeline = colP
        self.bloomExtractPipeline = bExtP
        self.kawaseDownPipeline = kDownP
        self.kawaseUpPipeline = kUpP
        self.toneMapPipeline = toneP
        self.puffs = puffs
        self.puffNormals = puffNormals
    }

    private static func buildNoiseTexture(device: any MTLDevice) -> (any MTLTexture)? {
        let side = 64
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: side, height: side, mipmapped: false)
        desc.usage = .shaderRead
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        var r = [UInt8](repeating: 0, count: side * side)
        var state: UInt64 = 0x9e37_79b9_7f4a_7c15
        for i in 0..<r.count {
            state &+= 0x9e37_79b9_7f4a_7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
            z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
            z = z ^ (z >> 31)
            r[i] = UInt8(truncatingIfNeeded: z >> 24)
        }
        var rgba = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let idx = y * side + x
                // Offset channels by coprime shifts so a single hardware bilinear sample interpolates Z slices.
                let idxG = ((y + 17) & 63) * side + ((x + 37) & 63)
                let idxB = ((y + 41) & 63) * side + ((x + 13) & 63)
                let idxA = ((y + 53) & 63) * side + ((x + 29) & 63)
                rgba[idx * 4 + 0] = r[idx]
                rgba[idx * 4 + 1] = r[idxG]
                rgba[idx * 4 + 2] = r[idxB]
                rgba[idx * 4 + 3] = r[idxA]
            }
        }
        rgba.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                tex.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: base, bytesPerRow: side * 4)
            }
        }
        return tex
    }

    private static func buildFlameTextureArray(device: any MTLDevice) -> (any MTLTexture)? {
        let w = EffectFlameSprites.width
        let h = EffectFlameSprites.height
        let count = EffectFlameSprites.frames
        let desc = MTLTextureDescriptor()
        desc.textureType = .type2DArray
        desc.pixelFormat = .rgba8Unorm
        desc.width = w
        desc.height = h
        desc.arrayLength = count * 2
        desc.usage = .shaderRead
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        // Slices 0–7: the hot cores; 8–15: the envelopes combustion flames wear around them.
        for frame in 0..<count {
            for (slice, pixels) in [(frame, EffectFlameSprites.rawFrames[frame].core), (count + frame, EffectFlameSprites.rawFrames[frame].envelope)] {
                pixels.withUnsafeBytes { raw in
                    if let base = raw.baseAddress {
                        tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, slice: slice,
                                    withBytes: base, bytesPerRow: w * 4, bytesPerImage: w * h * 4)
                    }
                }
            }
        }
        return tex
    }

    /// Resources borrowed for one encoded frame; caller recycles them in the command buffer completion handler.
    package struct FrameResources: @unchecked Sendable {
        package var buffers: [any MTLBuffer] = []
        package var textures: [any MTLTexture] = []

        package func recycle(to gpu: EffectGPU) {
            buffers.forEach(gpu.recycle)
            textures.forEach(gpu.recycle)
        }
    }

    /// Encodes a full `EffectScript` frame at `time` into `target` (`bgra8Unorm`), executing all layers, native emoji
    /// characters, generator passes, ping-pong distortion/color passes, separable Kawase HDR bloom, and filmic tone mapping.
    package func encode(
        _ script: EffectScript,
        at time: TimeInterval,
        size: CGSize,
        scale: Double,
        lightMode: Bool = false,
        density: Double = 1.0,
        optionalPasses: Bool = true,
        into target: any MTLTexture,
        commandBuffer: any MTLCommandBuffer
    ) -> FrameResources {
        var res = FrameResources()
        let width = target.width
        let height = target.height
        guard width > 0, height > 0 else { return res }

        guard let hdrA = gpu.texture(width: width, height: height, format: Self.hdrFormat, usage: [.renderTarget, .shaderRead]) else {
            return res
        }
        res.textures.append(hdrA)

        let activePasses = script.passes.filter { $0.target == .effect && $0.isActive(at: time) && ($0.identity || optionalPasses) }
        let behindGens = activePasses.filter { $0.kind.stage == .generateBehind }
        let frontGens = activePasses.filter { $0.kind.stage == .generateFront }
            .map { EffectScript.Parallax(script.camera, at: time, size: size)?.placed($0, at: time) ?? $0 }
        let parallax = EffectScript.Parallax(script.camera, at: time, size: size)
        let postPasses = activePasses.filter { $0.kind.stage == .distort || $0.kind.stage == .color }.map { parallax?.placed($0, at: time) ?? $0 }
        let activeBloom = activePasses.first { $0.kind == .bloom }

        // Build scene instances for all layers in one deterministic pass.
        let shake = EffectRenderer.shakeOffset(script, at: time)
        let scene = script.usesScene ? EffectScene(script, at: time, size: size, shake: shake) : nil
        var lightUniforms = buildLightUniforms(script, at: time, size: size, offset: shake, scale: scale)
        let belowShapes = EffectSoftShape.below(script, at: time, size: size, lightMode: lightMode)
        var points: [SIMD2<Float>] = []
        let belowItems = convertSoftShapes(belowShapes, offset: .zero, scale: scale, hdrGain: 1.0, points: &points)
        var glyphSprites: [GlyphSprite] = []
        var backTags: [EffectScene.Tag] = []
        let backItems = buildLayerInstances(script.back, baseIndex: 0, isLight: false, script: script, at: time, offset: shake, scale: scale, stageWidth: size.width, lightMode: lightMode, density: density, points: &points, glyphs: &glyphSprites, scene: scene, tags: &backTags)
        var lightTags: [EffectScene.Tag] = []
        let lightItems = buildLayerInstances(script.light, baseIndex: 10_000, isLight: true, script: script, at: time, offset: shake, scale: scale, stageWidth: size.width, lightMode: lightMode, density: density, points: &points, glyphs: &glyphSprites, scene: scene, tags: &lightTags)
        var frontTags: [EffectScene.Tag] = []
        let frontItems = buildLayerInstances(script.front, baseIndex: 20_000, isLight: false, script: script, at: time, offset: shake, scale: scale, stageWidth: size.width, lightMode: lightMode, density: density, points: &points, glyphs: &glyphSprites, scene: scene, tags: &frontTags)
        let vignetteItems = buildVignettes(script, at: time, size: size, scale: scale)
        var shadowItems: [ShapeInstance] = [], shadowTags: [EffectScene.Tag] = []
        if scene == nil {
            shadowItems = convertSoftShapes(EffectSoftShape.characterShadows(script, at: time, size: size), offset: shake, scale: scale,
                                            hdrGain: 1.0, points: &points)
        } else {
            for track in script.characters {
                let own = convertSoftShapes(EffectSoftShape.characterShadows([track], at: time, size: size), offset: shake, scale: scale, hdrGain: 1.0, points: &points)
                shadowItems += own
                shadowTags += Array(repeating: .init(track), count: own.count)
            }
        }

        // Upload shared polyline point buffer (if any).
        var pointBuffer: (any MTLBuffer)?
        if !points.isEmpty {
            let byteCount = points.count * MemoryLayout<SIMD2<Float>>.stride
            if let buf = gpu.buffer(length: byteCount) {
                points.withUnsafeBytes { raw in
                    if let base = raw.baseAddress { buf.contents().copyMemory(from: base, byteCount: byteCount) }
                }
                res.buffers.append(buf)
                pointBuffer = buf
            }
        }

        // 1. Primary HDR scene render pass into `hdrA`.
        let scenePass = MTLRenderPassDescriptor()
        scenePass.colorAttachments[0].texture = hdrA
        scenePass.colorAttachments[0].loadAction = .clear
        scenePass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        scenePass.colorAttachments[0].storeAction = .store

        if var enc = commandBuffer.makeRenderCommandEncoder(descriptor: scenePass) {
            var viewport = SIMD2<Float>(Float(width), Float(height))

            // 1a. Generator passes behind (`fog`, `sky`)
            for pass in behindGens {
                drawGenerator(pass, at: time, viewport: viewport, scale: Float(scale), additive: false, encoder: enc)
            }

            // 1b. Below (backdrop, screen flashes — unshaken)
            drawShapes(belowItems, mode: .normal, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)

            // 1c. Back FX
            drawShapes(backItems, mode: .normal, scene: scene, tags: backTags, scale: scale, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)

            // 1d. Light FX (additive HDR)
            drawShapes(lightItems, mode: .plusLighter, scene: scene, tags: lightTags, scale: scale, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)

            // 1d'. Liquid behind the characters. It reads the picture so far, so the pass is interrupted.
            if script.liquids.contains(where: { $0.behind && time >= $0.start && time <= $0.end }) {
                enc.endEncoding()
                drawLiquids(script, behind: true, at: time, size: size, scale: scale, bends: optionalPasses, scene: scene, lights: &lightUniforms,
                            target: hdrA, commandBuffer: commandBuffer, resources: &res)
                scenePass.colorAttachments[0].loadAction = .load
                guard let next = commandBuffer.makeRenderCommandEncoder(descriptor: scenePass) else { return res }
                enc = next
            }

            // 1e. Native Emoji Characters + Expression Overlays (sorted by zIndex, dynamically lit), over their contact shadows
            drawShapes(shadowItems, mode: .normal, scene: scene, tags: shadowTags, scale: scale, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)
            drawCharacters(script, at: time, size: size, offset: shake, scale: scale, viewport: viewport, lights: &lightUniforms, scene: scene, encoder: enc)

            // 1f. Front FX
            drawShapes(frontItems, mode: .normal, scene: scene, tags: frontTags, scale: scale, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)

            // 1f'. Emoji glyph particles (rising 💖, tumbling 🍀 …) as lit textured quads above the front layer.
            drawGlyphSprites(glyphSprites, viewport: viewport, lights: &lightUniforms, scene: scene, scale: scale, encoder: enc)

            // 1g. Generator passes in front (`ring` plasma SDF — additive HDR)
            for pass in frontGens {
                drawGenerator(pass, at: time, viewport: viewport, scale: Float(scale), additive: true, encoder: enc)
            }

            // 1h. Vignettes
            drawShapes(vignetteItems, mode: .normal, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)

            enc.endEncoding()
        }

        // 1i. Liquid in front, before the passes, so a lens bends it too.
        drawLiquids(script, behind: false, at: time, size: size, scale: scale, bends: optionalPasses, scene: scene, lights: &lightUniforms,
                    target: hdrA, commandBuffer: commandBuffer, resources: &res)

        // 2. Ping-pong distortion & color pass graph (batching up to 8 consecutive distortions into 1 fullscreen pass).
        var currentHDR: any MTLTexture = hdrA
        if !postPasses.isEmpty,
           let hdrB = gpu.texture(width: width, height: height, format: Self.hdrFormat, usage: [.renderTarget, .shaderRead]) {
            res.textures.append(hdrB)
            var nextHDR: any MTLTexture = hdrB
            let viewport = SIMD2<Float>(Float(width), Float(height))
            var idx = 0
            while idx < postPasses.count {
                let pass = postPasses[idx]
                let pDesc = MTLRenderPassDescriptor()
                pDesc.colorAttachments[0].texture = nextHDR
                pDesc.colorAttachments[0].loadAction = .dontCare
                pDesc.colorAttachments[0].storeAction = .store
                if pass.kind.stage == .distort {
                    var batch = DistortBatchUniforms()
                    var n = 0
                    while idx < postPasses.count, postPasses[idx].kind.stage == .distort, n < 8 {
                        let u = passUniforms(postPasses[idx], at: time, viewport: viewport, scale: Float(scale))
                        switch n {
                        case 0: batch.p0 = u
                        case 1: batch.p1 = u
                        case 2: batch.p2 = u
                        case 3: batch.p3 = u
                        case 4: batch.p4 = u
                        case 5: batch.p5 = u
                        case 6: batch.p6 = u
                        default: batch.p7 = u
                        }
                        n += 1
                        idx += 1
                    }
                    batch.count = UInt32(n)
                    if let enc = commandBuffer.makeRenderCommandEncoder(descriptor: pDesc) {
                        enc.setRenderPipelineState(distortPipeline)
                        enc.setFragmentTexture(currentHDR, index: 0)
                        enc.setFragmentTexture(noiseTexture, index: 1)
                        enc.setFragmentBytes(&batch, length: MemoryLayout<DistortBatchUniforms>.stride, index: 0)
                        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                        enc.endEncoding()
                    }
                } else {
                    if let enc = commandBuffer.makeRenderCommandEncoder(descriptor: pDesc) {
                        var u = passUniforms(pass, at: time, viewport: viewport, scale: Float(scale))
                        enc.setRenderPipelineState(colorPipeline)
                        enc.setFragmentTexture(currentHDR, index: 0)
                        enc.setFragmentTexture(noiseTexture, index: 1)
                        enc.setFragmentBytes(&u, length: MemoryLayout<PassUniforms>.stride, index: 0)
                        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                        enc.endEncoding()
                    }
                    idx += 1
                }
                swap(&currentHDR, &nextHDR)
            }
        }

        // 3. Quarter-res separable Kawase HDR bloom pass (when bloom pass is active).
        var bloomTexture: (any MTLTexture)?
        var bloomStrength: Float = 0
        if let bloom = activeBloom {
            let strength = Float(bloom.strength.value(at: time))
            let radius = Float(bloom.radius.value(at: time))
            if strength > 0.001, radius > 0.5 {
                let qtrW = max(1, width / 4), qtrH = max(1, height / 4)
                if let qtrA = gpu.texture(width: qtrW, height: qtrH, format: Self.hdrFormat, usage: [.renderTarget, .shaderRead]),
                   let qtrB = gpu.texture(width: qtrW, height: qtrH, format: Self.hdrFormat, usage: [.renderTarget, .shaderRead]) {
                    res.textures.append(contentsOf: [qtrA, qtrB])
                    let spread = max(1.0, min(4.0, radius / 12.0))
                    // B1: Bright extract (threshold > 1.0 soft knee) directly into qtrA
                    encodePost(pipeline: bloomExtractPipeline, src: currentHDR, dst: qtrA,
                               uniforms: PostUniforms(texelSize: SIMD2(1.0 / Float(width), 1.0 / Float(height)),
                                                      offset: 1.0, threshold: 0.92, bloomStrength: 1.0, exposure: 1.0),
                               commandBuffer: commandBuffer)
                    // B2: Kawase blur qtrA -> qtrB
                    encodePost(pipeline: kawaseDownPipeline, src: qtrA, dst: qtrB,
                               uniforms: PostUniforms(texelSize: SIMD2(1.0 / Float(qtrW), 1.0 / Float(qtrH)),
                                                      offset: spread * 1.25, threshold: 0, bloomStrength: 1, exposure: 1),
                               commandBuffer: commandBuffer)
                    // B3: Kawase upsample qtrB -> qtrA
                    encodePost(pipeline: kawaseUpPipeline, src: qtrB, dst: qtrA,
                               uniforms: PostUniforms(texelSize: SIMD2(1.0 / Float(qtrW), 1.0 / Float(qtrH)),
                                                      offset: spread, threshold: 0, bloomStrength: 1, exposure: 1),
                               commandBuffer: commandBuffer)
                    bloomTexture = qtrA
                    bloomStrength = strength
                }
            }
        }

        // 4. Final composite + 2D camera rig + chromatic aberration + filmic tone map to `bgra8Unorm`.
        let finalPass = MTLRenderPassDescriptor()
        finalPass.colorAttachments[0].texture = target
        finalPass.colorAttachments[0].loadAction = .dontCare
        finalPass.colorAttachments[0].storeAction = .store
        if let enc = commandBuffer.makeRenderCommandEncoder(descriptor: finalPass) {
            let camZoom = max(0.25, Float(script.camera?.zoom.value(at: time) ?? 1.0))
            let camPanX = Float(script.camera?.panX.value(at: time) ?? 0.0)
            let camPanY = Float(script.camera?.panY.value(at: time) ?? 0.0)
            let camRoll = Float(script.camera?.roll.value(at: time) ?? 0.0)
            let chroma = max(0.0, Float(script.camera?.chromaticAberration.value(at: time) ?? 0.0))
            var u = PostUniforms(
                texelSize: SIMD2(1.0 / Float(width), 1.0 / Float(height)),
                offset: 0,
                threshold: 0,
                bloomStrength: bloomStrength,
                exposure: 1.0,
                camZoom: camZoom,
                camRoll: camRoll,
                camPan: SIMD2(camPanX, camPanY),
                chromaAberration: chroma
            )
            enc.setRenderPipelineState(toneMapPipeline)
            enc.setFragmentTexture(currentHDR, index: 0)
            enc.setFragmentTexture(bloomTexture ?? currentHDR, index: 1)
            enc.setFragmentBytes(&u, length: MemoryLayout<PostUniforms>.stride, index: 0)
            enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            enc.endEncoding()
        }

        return res
    }

    /// Headless offscreen render + RGBA8 readback for automated tests, parity checks, and determinism verification.
    package func renderPixels(
        _ script: EffectScript,
        at time: TimeInterval,
        width: Int,
        height: Int,
        scale: Double,
        lightMode: Bool = false,
        density: Double = 1.0,
        optionalPasses: Bool = true
    ) -> [UInt8]? {
        guard let target = gpu.texture(width: width, height: height, format: Self.outputFormat, usage: [.renderTarget, .shaderRead]),
              let readback = gpu.device.makeBuffer(length: width * height * 4, options: .storageModeShared),
              let commandBuffer = gpu.queue.makeCommandBuffer()
        else { return nil }
        defer { gpu.recycle(target) }
        let logicalSize = CGSize(width: Double(width) / max(scale, 1e-3), height: Double(height) / max(scale, 1e-3))
        let res = encode(script, at: time, size: logicalSize, scale: scale, lightMode: lightMode,
                         density: density, optionalPasses: optionalPasses, into: target, commandBuffer: commandBuffer)
        guard let blit = commandBuffer.makeBlitCommandEncoder() else {
            res.recycle(to: gpu)
            return nil
        }
        blit.copy(from: target, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: width, height: height, depth: 1), to: readback, destinationOffset: 0,
                  destinationBytesPerRow: width * 4, destinationBytesPerImage: width * height * 4)
        blit.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        res.recycle(to: gpu)
        guard commandBuffer.status == .completed else { return nil }
        var pixels = Array(UnsafeBufferPointer(start: readback.contents().assumingMemoryBound(to: UInt8.self), count: width * height * 4))
        for i in stride(from: 0, to: pixels.count, by: 4) { pixels.swapAt(i, i + 2) } // BGRA -> RGBA
        return pixels
    }

    // MARK: - Pass Helpers

    private func encodePost(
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

    private func passUniforms(_ pass: EffectPass, at time: Double, viewport: SIMD2<Float>, scale: Float) -> PassUniforms {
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

    private func drawGenerator(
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

    private func buildLightUniforms(
        _ script: EffectScript,
        at time: TimeInterval,
        size: CGSize,
        offset: CGVector,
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

    private func drawShapes(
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
    private func window(_ scene: EffectScene?, _ tag: EffectScene.Tag, scale: Double, _ viewport: SIMD2<Float>, _ encoder: any MTLRenderCommandEncoder) {
        let width = Int(viewport.x), height = Int(viewport.y)
        let w = scene?.window(tag, scale: scale, width: width, height: height) ?? (x: 0, y: 0, width: width, height: height)
        encoder.setScissorRect(MTLScissorRect(x: w.x, y: w.y, width: w.width, height: w.height))
    }

    /// Draws emoji glyph particles as lit textured quads (the sprite pipeline the characters use).
    private func drawGlyphSprites(_ sprites: [GlyphSprite], viewport: SIMD2<Float>, lights: inout LightUniforms,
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
    private func setSprites(_ scene: EffectScene, _ tag: EffectScene.Tag, scale: Double, _ viewport: SIMD2<Float>, plain: any MTLRenderPipelineState, _ encoder: any MTLRenderCommandEncoder) {
        window(scene, tag, scale: scale, viewport, encoder)
        guard var place = scene.uniforms(tag, scale: scale), let state = sceneStates()?.sprite else { return encoder.setRenderPipelineState(plain) }
        encoder.setRenderPipelineState(state)
        encoder.setVertexBytes(&place, length: MemoryLayout<EffectScene.Uniforms>.stride, index: 5)
        encoder.setFragmentBytes(&place, length: MemoryLayout<EffectScene.Uniforms>.stride, index: 5)
    }

    /// Draws the liquids of one side over `target`, each reading what is under it from a copy of just its own part.
    private func drawLiquids(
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

    private func drawCharacters(
        _ script: EffectScript,
        at time: TimeInterval,
        size: CGSize,
        offset: CGVector,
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

    // MARK: - Instance Builders

    private func convertSoftShapes(
        _ shapes: [EffectSoftShape],
        offset: CGVector,
        scale: Double,
        hdrGain: Float,
        lit: Bool = false,
        points: inout [SIMD2<Float>]
    ) -> [ShapeInstance] {
        func pt(_ p: CGPoint) -> SIMD2<Float> { SIMD2(Float((p.x + offset.dx) * scale), Float((p.y + offset.dy) * scale)) }
        var out: [ShapeInstance] = []
        out.reserveCapacity(shapes.count)
        var passthrough: [EffectSoftShape] = []
        passthrough.reserveCapacity(shapes.count)
        for shape in shapes {
            // Gradient polygons (light cones, ray fans, aurora curtains): kind 9. The ramp's axis follows the outline in the
            // point buffer: `from`, `to`, then (1 for radial, 0 for linear, 0).
            if shape.closed, let ramp = shape.ramp, shape.points.count > 2, case let .solid(stop) = shape.fill {
                let mapped = shape.points.map(pt)
                let lo = mapped.reduce(mapped[0]) { pointwiseMin($0, $1) }, hi = mapped.reduce(mapped[0]) { pointwiseMax($0, $1) }
                var c = EffectMetalRenderer.components(stop)
                let opacity = c.w
                c.w = Float(ramp.alpha0) * opacity
                let first = Float(points.count)
                points += mapped
                points += [pt(ramp.from), pt(ramp.to), SIMD2(ramp.radial ? 1 : 0, 0)]
                out.append(ShapeInstance(from: lo, to: hi, radius: 0, kind: 9, pad: SIMD2(first, Float(mapped.count)), inner: c,
                                         mid: SIMD4(Float(ramp.at1), Float(ramp.alpha1) * opacity, Float(ramp.at2), Float(ramp.alpha2) * opacity),
                                         extra: SIMD4(hdrGain, 1, 0, 0)))
                continue
            }
            // Chunk long open polylines (lightning, fuses, trails) into 3-segment quads so the GPU never shades a giant screen-spanning AABB.
            if !shape.closed, shape.points.count > 4, case let .solid(stop) = shape.fill {
                out += Self.polyline(shape.points.map(pt), radius: Float(shape.radius * scale), color: EffectMetalRenderer.components(stop),
                                     hdrGain: hdrGain, lit: lit, points: &points)
            } else {
                passthrough.append(shape)
            }
        }
        if !passthrough.isEmpty {
            let base = EffectMetalRenderer.instances(passthrough, offset: offset, scale: scale, points: &points)
            for item in base {
                out.append(ShapeInstance(from: item.from, to: item.to, radius: item.radius, kind: item.radial,
                                         pad: item.pad, inner: item.inner, mid: item.mid, extra: SIMD4(hdrGain, 1, lit ? 1 : 0, 0)))
            }
        }
        return out
    }

    /// An open polyline as quads of at most three segments. Each quad knows its neighbours' nearest segments and leaves them the
    /// pixels that are closer to them, so a translucent line has one even opacity instead of a bead at every joint. A line that
    /// ends where it starts (a ring) is joined there too.
    private static func polyline(_ path: [SIMD2<Float>], radius: Float, color: SIMD4<Float>, hdrGain: Float, lit: Bool,
                                 points: inout [SIMD2<Float>]) -> [ShapeInstance] {
        guard let start = path.first, let finish = path.last, path.count >= 2 else { return [] }
        let gap = start - finish
        let closes = path.count > 3 && (gap * gap).sum() < 0.01
        if closes { points.append(path[path.count - 2]) }
        let base = points.count
        points += path
        if closes { points.append(path[1]) }
        var out: [ShapeInstance] = []
        var i = 0
        while i + 1 < path.count {
            let end = min(i + 4, path.count)
            let slice = path[i..<end]
            let lo = slice.reduce(slice[i]) { pointwiseMin($0, $1) }, hi = slice.reduce(slice[i]) { pointwiseMax($0, $1) }
            let links: Float = (i > 0 || closes ? 1 : 0) + (end < path.count || closes ? 2 : 0)
            out.append(ShapeInstance(from: lo, to: hi, radius: radius, kind: 0, pad: SIMD2(Float(base + i), Float(slice.count)),
                                     inner: color, mid: color, extra: SIMD4(hdrGain, 1, lit ? 1 : 0, links)))
            i = end - 1
        }
        return out
    }

    private func rgba(_ c: EffectColor, alpha: Double = 1.0) -> SIMD4<Float> {
        SIMD4(Float(c.red), Float(c.green), Float(c.blue), Float(c.opacity * alpha))
    }

    private func buildLayerInstances(
        _ particles: [EffectScript.Particle],
        baseIndex: Int,
        isLight: Bool,
        script: EffectScript,
        at time: TimeInterval,
        offset: CGVector,
        scale: Double,
        stageWidth: Double,
        lightMode: Bool,
        density: Double,
        points: inout [SIMD2<Float>],
        glyphs: inout [GlyphSprite],
        scene: EffectScene?,
        tags: inout [EffectScene.Tag]
    ) -> [ShapeInstance] {
        var out: [ShapeInstance] = []
        out.reserveCapacity(particles.count)
        func pt(_ p: CGPoint) -> SIMD2<Float> { SIMD2(Float((p.x + offset.dx) * scale), Float((p.y + offset.dy) * scale)) }
        let hdrBoost: Float = isLight ? 1.85 : 1.0

        for (index, raw) in particles.enumerated() where EffectScript.keeps(raw.kind, index: index, density: density) {
            var p = EffectRenderer.organic(raw, index: baseIndex + index, at: time, variation: script.variation)
            let age = time - p.delay
            guard age >= 0, age <= p.life else { continue }
            defer { if scene != nil, out.count > tags.count { tags += Array(repeating: .init(raw), count: out.count - tags.count) } }
            let progress = age / p.life
            let center = p.position(at: age)

            // Life curves: size and colour on the particle, opacity on the colour (SDF kinds) or the shapes below.
            let (grown, opacityMult) = EffectRenderer.matured(p, at: progress)
            p = grown
            if opacityMult != 1 { p.color.opacity *= opacityMult }

            // Velocity-aligned stretch for fast sparks, embers, rain, and debris.
            if let capsule = EffectRenderer.stretched(p, age: age, progress: progress, head: center) {
                out += convertSoftShapes([capsule], offset: offset, scale: scale, hdrGain: isLight ? 2.2 : 1.15, points: &points)
                continue
            }

            // Phase 3 stateless GPU elemental shaders (pure function of uv, t, seed).
            if let mat = p.material {
                let shaderKind: Float? = switch mat {
                case .volumetricFire: 10
                case .plasmaRing: 11
                case .causticWater: 12
                case .iceCrystal: 13
                case .lightShaft: 14
                default: nil
                }
                if let sk = shaderKind {
                    let alpha = sin(min(1, progress) * .pi)
                    let r = Float(max(4.0, p.size) * scale)
                    let rot = Float(p.spin * age + p.phase + (p.orientToPath ? EffectRenderer.heading(p, age: age) : 0))
                    let pos = pt(center)
                    let seedF = Float((baseIndex + index) & 0xFFFF) * 0.73 + Float(p.phase)
                    let gain: Float = (sk == 10 || sk == 11 || sk == 14) ? 2.2 : 1.35
                    out.append(ShapeInstance(from: pos, to: pos, radius: r, kind: sk,
                                             pad: SIMD2(rot, Float(time)),
                                             inner: rgba(p.color, alpha: alpha),
                                             mid: SIMD4(Float(progress), seedF, Float(p.trail), 0),
                                             extra: SIMD4(gain, 1, 0, 0)))
                    continue
                }
            }

            switch p.kind {
            case .glow:
                out += convertSoftShapes(EffectSoftShape.glow(p, progress: progress, center: center), offset: offset, scale: scale, hdrGain: isLight ? 1.5 : 1.0, points: &points)
            case .smoke:
                out += convertSoftShapes(EffectSoftShape.smoke(p, age: age, progress: progress, center: center, lightMode: lightMode), offset: offset, scale: scale, hdrGain: 1.0, points: &points)
            case .bokeh:
                out += convertSoftShapes(EffectSoftShape.bokeh(p, age: age, progress: progress, center: center), offset: offset, scale: scale, hdrGain: isLight ? 1.4 : 1.0, points: &points)
            case .stroke:
                out += convertSoftShapes(EffectSoftShape.stroke(p, age: age, progress: progress), offset: offset, scale: scale, hdrGain: hdrBoost, points: &points)
            case .spark, .comet:
                out += convertSoftShapes(EffectSoftShape.spark(p, index: index, time: time, age: age, progress: progress, head: center, lights: script.lights), offset: offset, scale: scale, hdrGain: hdrBoost, points: &points)
            case .flash:
                out += convertSoftShapes(EffectSoftShape.flash(p, progress: progress, center: center), offset: offset, scale: scale, hdrGain: 2.6, points: &points)
            case .star:
                let alpha = sin(progress * .pi) * (p.twinkle ? (0.65 + 0.35 * sin(time * 16 + p.phase)) : 1.0)
                let r = Float(p.size * (0.7 + 0.5 * sin(progress * .pi)) * scale)
                let c = rgba(p.color, alpha: alpha)
                let pos = pt(center)
                out.append(ShapeInstance(from: pos, to: pos, radius: r, kind: 7,
                                         pad: SIMD2(Float(p.spin * age + p.phase), 0),
                                         inner: c, mid: SIMD4(1, 1, 1, Float(alpha)),
                                         extra: SIMD4(isLight ? 2.0 : 1.15, 1, 0, 0)))
            case .ring where p.flip > 0:
                // A foreshortened ring (an ellipse) is an outline the figure pen strokes.
                let shapes = EffectSoftShape.figure(p, age: age, progress: progress, center: center, turn: EffectRenderer.heading(p, age: age))
                out += convertSoftShapes(shapes, offset: offset, scale: scale, hdrGain: isLight ? 2.0 : 1.2, points: &points)
            case .ring:
                let ease = 1 - pow(1 - progress, 2.5)
                let r = Float(max(2.0, p.size * (0.15 + 0.85 * ease) * scale))
                let alpha = (1 - progress) * min(1, progress * 8)
                let thickness = Float(max(1.5, p.size * 0.06 * (1 - progress * 0.6) * scale))
                let pos = pt(center)
                // The tile reaches to where the shader's glow has faded out (about six strokes), not to the stroke's edge, which
                // cut the glow off in a square.
                let halo = thickness * 0.5 + 4.8 * max(thickness * 1.2, 1)
                out.append(ShapeInstance(from: pos, to: pos, radius: r + halo, kind: 6,
                                         pad: SIMD2(r, thickness),
                                         inner: rgba(p.color, alpha: alpha), mid: SIMD4(1, 1, 1, Float(alpha)),
                                         extra: SIMD4(isLight ? 2.1 : 1.3, 1, 0, 0)))
            case .bolt:
                guard p.points.count >= 2 else { continue }
                let flicker = 0.55 + 0.45 * abs(sin(time * 42 + p.phase))
                let alpha = (1 - progress) * flicker
                let mapped = p.points.map(pt)
                // Outer colored halo + inner hot white HDR core, chunked into 3-segment quads for tight GPU AABBs.
                let haloC = rgba(p.color, alpha: alpha * 0.65)
                let coreC = SIMD4<Float>(1, 1, 1, Float(alpha))
                out += Self.polyline(mapped, radius: Float(p.size * 2.2 * scale), color: haloC, hdrGain: 2.0, lit: false, points: &points)
                out += Self.polyline(mapped, radius: Float(p.size * 0.75 * scale), color: coreC, hdrGain: 2.8, lit: false, points: &points)
            case .flame where p.material == .combustion:
                for sprite in EffectAdvanced.combustionSprites(p, age: age, progress: progress) {
                    let middle = CGPoint(x: center.x + sprite.rect.midX + sprite.lean * sprite.rect.midY, y: center.y + sprite.rect.midY)
                    let w = Float(sprite.rect.width * scale), h = Float(sprite.rect.height * scale)
                    let pos = pt(middle)
                    let slice = Float(sprite.frame + (sprite.isCore ? 0 : EffectFlameSprites.frames))
                    out.append(ShapeInstance(from: pos, to: pos, radius: (max(w, h) + abs(Float(sprite.lean)) * h) / 2, kind: 8,
                                             pad: SIMD2(0, slice),
                                             inner: rgba(sprite.isCore ? .white : p.color, alpha: sprite.opacity), mid: SIMD4(w, h, Float(sprite.lean), 1),
                                             extra: SIMD4(isLight ? 1.9 : 1.3, 1, 0, 0)))
                }
            case .flame:
                let alpha = sin(min(1, progress) * .pi)
                let r = Float(p.size * (0.65 + 0.65 * sin(progress * .pi)) * scale)
                let rot = Float(EffectRenderer.heading(p, age: age) + p.spin * age)
                let frame = Float(Int(floor(age * 16 + p.phase)) & 7)
                let pos = pt(center)
                out.append(ShapeInstance(from: pos, to: pos, radius: r, kind: 8,
                                         pad: SIMD2(rot, frame),
                                         inner: rgba(p.color, alpha: alpha), mid: SIMD4(Float(progress), 0, 0, 0),
                                         extra: SIMD4(1.9, 1, 0, 0)))
            case .confetti, .shard, .drop, .heart, .flake, .burst, .pixel, .hex, .bubble, .butterfly, .balloon, .note, .orb:
                let shapes = EffectSoftShape.figure(p, age: age, progress: progress, center: center, turn: EffectRenderer.heading(p, age: age),
                                                    lightMode: lightMode)
                out += convertSoftShapes(shapes, offset: offset, scale: scale, hdrGain: isLight ? 1.5 : 1.0, lit: true, points: &points)
            case .ray, .ribbon, .beam, .arc:
                let shapes = EffectSoftShape.light(p, age: age, progress: progress, center: center, width: stageWidth)
                out += convertSoftShapes(shapes, offset: offset, scale: scale, hdrGain: isLight ? 1.6 : 1.0, points: &points)
            case .glyph:
                guard var sprite = GlyphSprite(p, glyphs: script.glyphs, age: age, progress: progress, center: center, offset: offset,
                                               scale: scale) else { continue }
                sprite.tag = .init(raw)
                glyphs.append(sprite)
            case .blade:
                if let blade = EffectBlades.instance(p, age: age, center: center, offset: offset, scale: scale, isLight: isLight) { out.append(blade) }
            case .chain:
                EffectChains.instances(p, age: age, offset: offset, scale: scale, isLight: isLight, into: &out)
            case .emblem:
                // Clip-art emblems stay Canvas-only (the visual gates refuse them in Halo Emoji recipes).
                continue
            }
        }
        return out
    }

    private func buildVignettes(_ script: EffectScript, at time: TimeInterval, size: CGSize, scale: Double) -> [ShapeInstance] {
        var out: [ShapeInstance] = []
        let center = SIMD2<Float>(Float(size.width * 0.5 * scale), Float(size.height * 0.5 * scale))
        let radius = Float(hypot(size.width, size.height) * 0.56 * scale)
        for v in script.vignettes {
            let age = time - v.time
            guard age >= 0, age < v.life else { continue }
            let progress = age / v.life
            let alpha = Float(v.strength * pow(sin(progress * .pi), 0.75))
            guard alpha > 0.003 else { continue }
            let c = SIMD4<Float>(Float(v.color.red), Float(v.color.green), Float(v.color.blue), alpha)
            // Inverse radial vignette encoded as kind 2 profile (0 at center, alpha at edge)
            out.append(ShapeInstance(from: center, to: center, radius: radius, kind: 2,
                                     pad: .zero,
                                     inner: SIMD4(c.x, c.y, c.z, 0),
                                     mid: SIMD4(0.42, alpha * 0.32, 1.0, alpha),
                                     extra: SIMD4(1, 1, 0, 0)))
        }
        return out
    }

    // MARK: - Unified Metal Shaders (Compiled at Runtime)

    // l10n:exempt: Metal shader source, not user-facing text
    package static let shaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct Shape {
        float2 from;
        float2 to;
        float radius;
        float kind;
        float2 pad;
        float4 inner;
        float4 mid;
        float4 extra;
    };

    struct ShapeVarying {
        float4 position [[position]];
        float2 pixel;
        uint shape [[flat]];
    };

    struct SpriteUniforms {
        float2 viewport;
        float2 center;
        float2 size;
        float2 anchor;
        float2 scale;
        float rotation;
        float opacity;
        float4 tint;
        float4 uvRect;
        float4 look0;     // (skewX, skewY, margin, time)
        float4 look1;     // (tintAmount, glow, blur, wave)
        float4 look2;     // (melt, -, -, -)
        float4 tintColor;
        float4 glowColor;
    };

    struct PointLightGPU {
        float4 posRadius;      // (x, y, radius, falloff)
        float4 colorIntensity; // (r, g, b, intensity)
        float4 rimPad;         // (rim, 0, 0, 0)
    };

    struct LightUniforms {
        uint count;
        uint pad0;
        uint pad1;
        uint pad2;
        PointLightGPU lights[8];
    };

    struct SpriteVarying {
        float4 position [[position]];
        float2 uv;
        float2 pixel;
    };

    struct FullVarying {
        float4 position [[position]];
        float2 uv;
    };

    struct PassUniforms {
        float2 viewport;
        float2 center;
        float kind;
        float radius;
        float strength;
        float width;
        float time;
        float seed;
        float scale;
        float pad0;
        float4 colorA;
        float4 colorB;
    };

    struct PostUniforms {
        float2 texelSize;
        float offset;
        float threshold;
        float bloomStrength;
        float exposure;
        float camZoom;
        float camRoll;
        float2 camPan;
        float chromaAberration;
        float pad1;
    };

    struct DistortBatchUniforms {
        uint count;
        uint pad0;
        uint pad1;
        uint pad2;
        PassUniforms passes[8];
    };

    // MARK: Fast Texture-Backed 3D Smooth Value Noise (1 hardware bilinear sample per octave)
    static float haloTexNoise3D(float3 p, float seed, texture2d<float> noiseTex) {
        constexpr sampler wrapLinear(filter::linear, address::repeat);
        float3 q = p + float3(seed * 0.37, seed * 0.71, seed * 0.19);
        float3 i = floor(q);
        float3 f = q - i;
        f = f * f * (3.0 - 2.0 * f);
        float2 uv = (i.xy + float2(37.0, 17.0) * i.z + f.xy + 0.5) / 64.0;
        float2 rg = noiseTex.sample(wrapLinear, uv).rg;
        return mix(rg.x, rg.y, f.z) * 2.0 - 1.0;
    }

    static float haloTexFbm(float3 p, float seed, texture2d<float> noiseTex) {
        float sum = 0.5714286 * haloTexNoise3D(p, seed, noiseTex);
        sum += 0.2857143 * haloTexNoise3D(p * 2.03 + 11.3, seed + 1.0, noiseTex);
        sum += 0.1428571 * haloTexNoise3D(p * 4.07 + 23.7, seed + 2.0, noiseTex);
        return sum;
    }

    static float haloTexFbm2(float3 p, float seed, texture2d<float> noiseTex) {
        return 0.6666667 * haloTexNoise3D(p, seed, noiseTex)
             + 0.3333333 * haloTexNoise3D(p * 2.03 + 11.3, seed + 1.0, noiseTex);
    }

    // MARK: Noise (matches EffectPasses.metal)
    static float haloHash(float3 p, float seed) {
        int3 i = int3(floor(p));
        uint h = uint(i.x) * 0x8da6b343u ^ uint(i.y) * 0xd8163841u ^ uint(i.z) * 0xcb1ab31fu ^ uint(seed);
        h ^= h >> 15; h *= 0x2c1b3c6du; h ^= h >> 12; h *= 0x297a2d39u; h ^= h >> 15;
        return float(h) / 4294967295.0 * 2.0 - 1.0;
    }

    static float haloValueNoise(float3 p, float seed) {
        float3 i = floor(p), f = p - i;
        float3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
        float x00 = mix(haloHash(i, seed), haloHash(i + float3(1, 0, 0), seed), u.x);
        float x10 = mix(haloHash(i + float3(0, 1, 0), seed), haloHash(i + float3(1, 1, 0), seed), u.x);
        float x01 = mix(haloHash(i + float3(0, 0, 1), seed), haloHash(i + float3(1, 0, 1), seed), u.x);
        float x11 = mix(haloHash(i + float3(0, 1, 1), seed), haloHash(i + float3(1, 1, 1), seed), u.x);
        return mix(mix(x00, x10, u.y), mix(x01, x11, u.y), u.z);
    }

    static float haloFbm(float3 p, float seed) {
        float sum = 0.0, amp = 0.5, norm = 0.0;
        for (int o = 0; o < 4; o++) {
            sum += amp * haloValueNoise(p, seed + float(o));
            norm += amp;
            amp *= 0.5;
            p *= 2.0;
        }
        return sum / norm;
    }

    static float segmentDist(float2 p, float2 a, float2 b) {
        float2 ab = b - a;
        float h = dot(ab, ab) > 0.0 ? clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0) : 0.0;
        return length(p - (a + ab * h));
    }

    // Whether a pixel at the joint `j` of a-j-b belongs to j-b. Around a corner both are exactly as far, so the side of the joint
    // decides there: both quads then agree whatever the rounding, and no pixel is drawn twice or by neither.
    static bool pastJoint(float2 p, float2 a, float2 j, float2 b) {
        float before = segmentDist(p, a, j), after = segmentDist(p, j, b);
        if (abs(before - after) > 0.01) { return after < before; }
        float2 u = j - a, v = b - j;
        // Not zero: a symmetric ring puts whole columns of pixels exactly on the joint, where the sign is only rounding.
        return dot(p - j, u / max(length(u), 1e-4) + v / max(length(v), 1e-4)) >= 0.0137;
    }

    // MARK: Instanced Shapes / Particles
    vertex ShapeVarying haloCompShapeVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                            const device Shape *shapes [[buffer(0)]],
                                            constant float2 &viewport [[buffer(1)]],
                                            const device float2 *points [[buffer(2)]]) {
        Shape s = shapes[iid];
        float pad = s.radius + 2.0;
        float2 lo = min(s.from, s.to) - pad, hi = max(s.from, s.to) + pad;
        float2 corner = float2(vid & 1 ? hi.x : lo.x, vid & 2 ? hi.y : lo.y);
        // Lines and polygons (kinds 0 to 4 and 9) get a box turned along their longest edge when it is smaller: an upright
        // box around a slanted beam shades most of the screen for nothing.
        if (s.kind < 4.5 || (s.kind > 8.5 && s.kind < 9.5)) {
            uint count = uint(s.pad.y), first = uint(s.pad.x);
            float2 axis = s.to - s.from;
            if (count > 1) {
                axis = float2(0.0);
                for (uint i = 0; i + 1 < count; i++) {
                    float2 e = points[first + i + 1] - points[first + i];
                    if (dot(e, e) > dot(axis, axis)) { axis = e; }
                }
            }
            float reach = length(axis);
            if (reach > 1.0) {
                float2 u = axis / reach, v = float2(-u.y, u.x);
                float2 a = float2(dot(s.from, u), dot(s.from, v)), b = float2(dot(s.to, u), dot(s.to, v));
                float2 tlo = min(a, b), thi = max(a, b);
                if (count > 1) {
                    tlo = float2(1e9); thi = float2(-1e9);
                    for (uint i = 0; i < count; i++) {
                        float2 q = float2(dot(points[first + i], u), dot(points[first + i], v));
                        tlo = min(tlo, q); thi = max(thi, q);
                    }
                }
                tlo -= pad; thi += pad;
                float2 tight = thi - tlo, upright = hi - lo;
                if (tight.x * tight.y < upright.x * upright.y * 0.9) {
                    corner = u * (vid & 1 ? thi.x : tlo.x) + v * (vid & 2 ? thi.y : tlo.y);
                }
            }
        }
        ShapeVarying out;
        out.position = float4(corner / viewport * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
        out.pixel = corner;
        out.shape = iid;
        return out;
    }

    // MARK: 2D Dynamic Lighting Helpers (up to 8 active point lights)
    static float3 evalPointLight(PointLightGPU l, float2 pixel, float3 normal, float thickness) {
        float2 delta = l.posRadius.xy - pixel;
        float dist = length(delta);
        float radius = max(l.posRadius.z, 1.0);
        if (dist >= radius) { return float3(0.0); }
        float atten = pow(saturate(1.0 - dist / radius), max(l.posRadius.w, 0.25));
        float3 ldir = normalize(float3(delta, radius * 0.35));
        float ndotl = saturate(dot(normal, ldir) * 0.65 + 0.35);
        float scatter = (1.0 - thickness * 0.45) * 0.55;
        return l.colorIntensity.rgb * (l.colorIntensity.w * atten * (ndotl + scatter));
    }

    static float3 evalDynamicLights(float2 pixel, float3 normal, float thickness, constant LightUniforms &lu) {
        float3 accum = float3(0.0);
        for (uint i = 0u; i < min(lu.count, 8u); i++) { accum += evalPointLight(lu.lights[i], pixel, normal, thickness); }
        return accum;
    }

    // An emoji under the lights: an even bounce over its face plus each light's own `rim` along its outline (`edge`, 0...1).
    // 0.65 is the schema's default rim, at which the outline takes 0.75 of the light.
    static float3 evalEmojiLights(float2 pixel, float3 normal, float edge, constant LightUniforms &lu) {
        float3 accum = float3(0.0);
        for (uint i = 0u; i < min(lu.count, 8u); i++) {
            float rim = lu.lights[i].rimPad.x / 0.65;
            accum += evalPointLight(lu.lights[i], pixel, normal, 0.7) * (0.22 + edge * 0.75 * rim);
        }
        return accum;
    }

    fragment float4 haloCompElementalFragment(ShapeVarying in [[stage_in]],
                                              const device Shape *shapes [[buffer(0)]],
                                              constant LightUniforms &lights [[buffer(2)]],
                                              texture2d<float> noiseTex [[texture(3)]]) {
        Shape s = shapes[in.shape];
        float gain = max(s.extra.x, 0.0);

        // Kind 10: Stateless Volumetric Domain-Warped Fire / Fireball (material.volumetricFire)
        if (s.kind > 9.5 && s.kind < 10.5) {
            float2 q = in.pixel - s.from;
            float cr = cos(s.pad.x), sr = sin(s.pad.x);
            float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
            float r = length(p);
            if (r > 1.0) { return float4(0.0); }
            float t = s.pad.y;
            float seed = s.mid.y;
            float2 warp = float2(
                haloTexFbm2(float3(p * 2.4 + float2(0.0, t * 2.6), t * 0.8), seed, noiseTex),
                haloTexFbm2(float3(p * 2.4 + float2(5.2, t * 2.9), t * 0.8), seed + 7.0, noiseTex)
            );
            float f = haloTexFbm(float3((p + warp * 0.42) * 3.0 + float2(0.0, t * 3.4), t * 1.1), seed + 13.0, noiseTex) * 0.5 + 0.5;
            float mask = smoothstep(1.0, 0.18, r + (f - 0.5) * 0.45);
            float temp = saturate(mask * (0.65 + 0.75 * f) * (1.15 - s.mid.x * 0.55));
            // Black-body ramp: deep red -> orange -> gold -> incandescent white HDR core
            float3 col = mix(float3(0.45, 0.05, 0.01), float3(1.0, 0.36, 0.04), smoothstep(0.08, 0.45, temp));
            col = mix(col, float3(1.0, 0.86, 0.35), smoothstep(0.45, 0.78, temp));
            col = mix(col, float3(1.8, 1.75, 1.55), smoothstep(0.78, 1.0, temp));
            col = mix(col, col * s.inner.rgb * 1.6, 0.25);
            float a = saturate(mask * smoothstep(0.08, 0.32, temp) * s.inner.a);
            return float4(col * gain * a, a);
        }

        // Kind 11: Stateless Accretion / Plasma Ring (material.plasmaRing)
        if (s.kind > 10.5 && s.kind < 11.5) {
            float2 q = in.pixel - s.from;
            float cr = cos(s.pad.x), sr = sin(s.pad.x);
            float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
            float r = length(p);
            if (r > 1.0) { return float4(0.0); }
            float angle = atan2(p.y, p.x);
            float t = s.pad.y;
            float seed = s.mid.y;
            float swirl = haloTexFbm(float3(cos(angle * 2.0 + t * 2.4) * 1.8, sin(angle * 2.0 + t * 2.4) * 1.8, r * 4.5 - t * 1.8), seed, noiseTex) * 0.5 + 0.5;
            float ringDist = abs(r - 0.62);
            float photonRing = exp(-ringDist * 16.0);
            float disk = exp(-ringDist * 4.8) * (0.45 + 0.85 * swirl);
            float doppler = 0.72 + 0.45 * cos(angle - 0.6);
            float3 warm = s.inner.rgb * float3(1.15, 0.85, 0.55);
            float3 hot = mix(s.inner.rgb, float3(1.5, 1.6, 1.9), 0.7);
            float3 col = mix(warm, hot, saturate(photonRing * 1.2 + doppler * 0.35)) * doppler;
            float a = saturate((disk + photonRing * 1.1) * s.inner.a);
            return float4(col * gain * a, a);
        }

        // Kind 12: Stateless Caustic / Refractive Water (material.causticWater)
        if (s.kind > 11.5 && s.kind < 12.5) {
            float2 q = in.pixel - s.from;
            float cr = cos(s.pad.x), sr = sin(s.pad.x);
            float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
            float r = length(p);
            if (r > 1.0) { return float4(0.0); }
            float t = s.pad.y, seed = s.mid.y;
            float n1 = haloTexFbm(float3(p * 3.8 + float2(t * 1.2, -t * 0.9), t * 0.7), seed, noiseTex);
            float n2 = haloTexFbm(float3(p * 4.6 - float2(t * 1.1, t * 1.4), t * 0.7), seed + 9.0, noiseTex);
            float caustic = pow(saturate(1.0 - abs(n1 + n2) * 1.7), 3.0);
            float fresnel = pow(saturate(r), 2.2) * 0.55;
            float edge = smoothstep(1.0, 0.55, r + n1 * 0.18);
            float3 col = mix(s.inner.rgb, float3(0.82, 0.98, 1.0), saturate(caustic * 0.85 + fresnel));
            col += evalDynamicLights(in.pixel, normalize(float3(n1, n2, 0.8)), 0.4, lights) * 0.65;
            float a = saturate(edge * (0.45 + 0.55 * caustic + fresnel * 0.4) * s.inner.a);
            return float4(col * gain * a, a);
        }

        // Kind 13: Stateless Crystalline Ice / Frost Refraction (material.iceCrystal)
        if (s.kind > 12.5 && s.kind < 13.5) {
            float2 q = in.pixel - s.from;
            float cr = cos(s.pad.x), sr = sin(s.pad.x);
            float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
            float r = length(p);
            if (r > 1.0) { return float4(0.0); }
            float angle = atan2(p.y, p.x);
            float hex = abs(cos(angle * 3.0)) * 0.16;
            float facet = haloTexNoise3D(float3(floor(p * 5.0), 0.0), s.mid.y, noiseTex) * 0.5 + 0.5;
            float edge = smoothstep(1.0, 0.68, r + hex);
            float rim = smoothstep(0.55, 0.92, r + hex) * edge;
            float spec = pow(saturate(facet), 2.5) * 0.85;
            float3 col = mix(s.inner.rgb, float3(0.92, 0.98, 1.0), saturate(spec + rim * 0.8));
            col += evalDynamicLights(in.pixel, normalize(float3(p.x, p.y, 0.6)), 0.3, lights) * 0.8;
            float a = saturate(edge * (0.55 + 0.45 * facet + rim * 0.5) * s.inner.a);
            return float4(col * gain * a, a);
        }

        // Kind 14: Stateless Volumetric Light Shafts (material.lightShaft)
        if (s.kind > 13.5) {
            float2 q = in.pixel - s.from;
            float cr = cos(s.pad.x), sr = sin(s.pad.x);
            float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
            if (abs(p.x) > 1.0 || abs(p.y) > 1.0) { return float4(0.0); }
            float axial = saturate(1.0 - abs(p.y));
            float widthFade = exp(-abs(p.x) * (3.2 - axial * 1.4));
            float rays = 0.55 + 0.45 * haloTexFbm(float3(p.x * 7.5, p.y * 1.2 - s.pad.y * 0.4, s.pad.y * 0.25), s.mid.y, noiseTex);
            float a = saturate(axial * widthFade * rays * s.inner.a);
            float3 col = mix(s.inner.rgb, float3(1.0), saturate(widthFade * 0.45)) * gain;
            return float4(col * a, a);
        }
        return float4(0.0);
    }

    constant bool haloPuffs [[function_constant(0)]];

    fragment float4 haloCompShapeFragment(ShapeVarying in [[stage_in]],
                                          const device Shape *shapes [[buffer(0)]],
                                          const device float2 *points [[buffer(1)]],
                                          constant LightUniforms &lights [[buffer(2)]],
                                          texture2d_array<float> puffs [[texture(0)]],
                                          texture2d_array<float> flames [[texture(1)]],
                                          texture2d_array<float> puffNormals [[texture(2)]]) {
        constexpr sampler linear(filter::linear, address::clamp_to_zero);
        Shape s = shapes[in.shape];
        // The exact pixel centre: the interpolated one rounds differently in differently turned quads, and the two quads that
        // meet at a joint must agree on whose pixel it is.
        in.pixel = in.position.xy;
        float gain = max(s.extra.x, 0.0);

        // Kind 5: Puff sprite with tangent-space normal + dynamic 2D point lighting
        if (haloPuffs) {
            float2 q = in.pixel - s.from;
            float cr = cos(s.mid.y), sr = sin(s.mid.y);
            float2 local = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr);
            float2 uv = local / max(2.0 * s.radius, 1e-4) + 0.5;
            if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return float4(0.0); }
            float4 t = puffs.sample(linear, uv, uint(s.mid.x));
            if (t.a < 0.002) { return float4(0.0); }
            float3 dyn = float3(0.0);
            if (lights.count > 0u) {
                float4 nSample = puffNormals.sample(linear, uv, uint(s.mid.x));
                float3 nLocal = nSample.rgb * 2.0 - 1.0;
                float3 nWorld = normalize(float3(nLocal.x * cr - nLocal.y * sr, nLocal.x * sr + nLocal.y * cr, max(nLocal.z, 0.2)));
                dyn = evalDynamicLights(in.pixel, nWorld, nSample.a, lights);
            }
            float3 litRgb = (t.rgb * s.inner.rgb + dyn * t.a * 0.85) * s.inner.a * gain;
            return float4(litRgb, t.a * s.inner.a);
        }

        // Kind 6: Expanding Ring SDF
        if (s.kind > 5.5 && s.kind < 6.5) {
            float dist = length(in.pixel - s.from);
            float ringR = s.pad.x;
            float halfW = max(s.pad.y * 0.5, 0.75);
            float d = abs(dist - ringR) - halfW;
            float core = 1.0 - smoothstep(-0.75, 1.0, d);
            float glow = exp(-max(d, 0.0) / max(halfW * 2.4, 1.0)) * 0.5;
            float a = saturate((core + glow) * s.inner.a);
            float3 rgb = mix(s.inner.rgb, float3(1.0), core * 0.45) * gain;
            return float4(rgb * a, a);
        }

        // Kind 7: 4-point Glowing Star SDF
        if (s.kind > 6.5 && s.kind < 7.5) {
            float2 q = in.pixel - s.from;
            float cr = cos(s.pad.x), sr = sin(s.pad.x);
            float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
            float spike = max(exp(-abs(p.x) * 7.0) * exp(-abs(p.y) * 1.4),
                              exp(-abs(p.y) * 7.0) * exp(-abs(p.x) * 1.4));
            float core = exp(-dot(p, p) * 6.5);
            float a = saturate((spike * 0.75 + core) * s.inner.a);
            float3 rgb = mix(s.inner.rgb, float3(1.0), saturate(core * 0.8)) * gain;
            return float4(rgb * a, a);
        }

        // Kind 8: Flame sprite
        if (s.kind > 7.5 && s.kind < 8.5) {
            float2 q = in.pixel - s.from;
            if (s.mid.w > 0.5) {
                // Combustion: one leaned sprite of the layered flame, `mid` = (width, height, lean, 1).
                float2 cuv = float2((q.x - s.mid.z * q.y) / max(s.mid.x, 1e-4) + 0.5, q.y / max(s.mid.y, 1e-4) + 0.5);
                if (cuv.x < 0.0 || cuv.x > 1.0 || cuv.y < 0.0 || cuv.y > 1.0) { return float4(0.0); }
                float4 c = flames.sample(linear, cuv, uint(s.pad.y) & 15u);
                return float4(c.rgb * s.inner.rgb * s.inner.a * gain, c.a * s.inner.a);
            }
            float cr = cos(s.pad.x), sr = sin(s.pad.x);
            float2 local = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr);
            float2 uv = float2(local.x / max(s.radius * 1.15, 1e-4) + 0.5,
                               local.y / max(s.radius * 2.1, 1e-4) + 0.5);
            if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return float4(0.0); }
            float4 t = flames.sample(linear, uv, uint(s.pad.y) & 7u);
            if (t.a < 0.002) { return float4(0.0); }
            float a = t.a * s.inner.a;
            return float4(t.rgb * mix(float3(1.0), s.inner.rgb, 0.35) * s.inner.a * gain, a);
        }

        // Kinds 0..4: Standard soft-fill SDFs (solid, radial, profile, night, polygon, polyline)
        float d;
        uint count = uint(s.pad.y);
        if (count > 0 && s.kind > 3.5) {
            uint first = uint(s.pad.x);
            float2 p = in.pixel, v0 = points[first];
            float nearest = dot(p - v0, p - v0), sign = 1.0;
            for (uint i = 0, j = count - 1; i < count; j = i, i++) {
                float2 a = points[first + i], b = points[first + j];
                float2 e = b - a, w = p - a;
                float2 q = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-12), 0.0, 1.0);
                nearest = min(nearest, dot(q, q));
                bool c1 = p.y >= a.y, c2 = p.y < b.y, c3 = e.x * w.y > e.y * w.x;
                if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) { sign = -sign; }
            }
            d = sign * sqrt(nearest);
        } else if (count > 0) {
            uint first = uint(s.pad.x);
            d = 1e9;
            for (uint i = 0; i + 1 < count; i++) {
                d = min(d, segmentDist(in.pixel, points[first + i], points[first + i + 1]));
            }
        } else {
            d = segmentDist(in.pixel, s.from, s.to);
        }

        if (s.kind > 8.5) {
            // Kind 9: gradient polygon. Alpha follows a four-stop profile along the ramp axis stored after the outline.
            float cov = clamp(0.5 - d, 0.0, 1.0);
            if (cov <= 0.0) { return float4(0.0); }
            uint first = uint(s.pad.x);
            float2 ra = points[first + count], rb = points[first + count + 1];
            bool radial = points[first + count + 2].x > 0.5;
            float2 ab = rb - ra;
            float t = radial ? length(in.pixel - ra) / max(length(ab), 1e-4)
                             : dot(in.pixel - ra, ab) / max(dot(ab, ab), 1e-6);
            t = clamp(t, 0.0, 1.0);
            float s1 = s.mid.x, a1 = s.mid.y, s2 = s.mid.z, a2 = s.mid.w;
            float a = t < s1 ? mix(s.inner.a, a1, t / max(s1, 1e-4))
                    : t < s2 ? mix(a1, a2, (t - s1) / max(s2 - s1, 1e-4))
                    : mix(a2, 0.0, (t - s2) / max(1.0 - s2, 1e-4));
            a *= cov;
            return float4(s.inner.rgb * gain * a, a);
        }
        if (s.kind > 3.5) {
            float cov = clamp(0.5 - d, 0.0, 1.0);
            if (cov <= 0.0) { return float4(0.0); }
            float3 lit = s.inner.rgb;
            if (s.extra.z > 0.5 && lights.count > 0u) {
                float2 q = in.pixel - (s.from + s.to) * 0.5;
                float reach = max(length(s.to - s.from) * 0.5 + s.radius, 1.0);
                lit += evalDynamicLights(in.pixel, normalize(float3(q / reach, 0.75)), 0.6, lights) * 0.7;
            }
            float a = s.inner.a * cov;
            return float4(lit * gain * a, a);
        }
        if (s.kind < 0.5) {
            float cov = clamp(s.radius - d + 0.5, 0.0, 1.0);
            if (cov <= 0.0) { return float4(0.0); }
            // One quad of a longer line: pixels nearer to the neighbouring quad's segment are that quad's to draw.
            uint links = uint(s.extra.w);
            if (count > 0 && links > 0u) {
                uint first = uint(s.pad.x), last = first + count - 1;
                if ((links & 1u) && segmentDist(in.pixel, points[first - 1], points[first]) <= d + 0.01
                    && !pastJoint(in.pixel, points[first - 1], points[first], points[first + 1])) { return float4(0.0); }
                if ((links & 2u) && segmentDist(in.pixel, points[last], points[last + 1]) <= d + 0.01
                    && pastJoint(in.pixel, points[last - 1], points[last], points[last + 1])) { return float4(0.0); }
            }
            float3 lit = s.inner.rgb;
            if (s.extra.z > 0.5 && lights.count > 0u) {
                float2 q = in.pixel - (s.from + s.to) * 0.5;
                float reach = max(length(s.to - s.from) * 0.5 + s.radius, 1.0);
                lit += evalDynamicLights(in.pixel, normalize(float3(q / reach, 0.75)), 0.6, lights) * 0.7;
            }
            float a = s.inner.a * cov;
            return float4(lit * gain * a, a);
        }
        if (d >= s.radius) { return float4(0.0); }
        float t = clamp(d / max(s.radius, 1e-4), 0.0, 1.0);
        if (s.kind > 2.5) {
            float s0 = s.mid.w;
            float a = t < s0 ? s.inner.a
                    : t < 0.42 ? mix(s.inner.a, s.mid.x, (t - s0) / (0.42 - s0))
                    : t < 0.72 ? mix(s.mid.x, s.mid.y, (t - 0.42) / 0.30)
                    : mix(s.mid.y, s.mid.z, (t - 0.72) / 0.28);
            return float4(s.inner.rgb * gain * a, a);
        }
        if (s.kind > 1.5) {
            float s1 = s.mid.x, a1 = s.mid.y, s2 = s.mid.z, a2 = s.mid.w;
            float a = t < s1 ? mix(s.inner.a, a1, t / max(s1, 1e-4))
                    : t < s2 ? mix(a1, a2, (t - s1) / max(s2 - s1, 1e-4))
                    : mix(a2, 0.0, (t - s2) / max(1.0 - s2, 1e-4));
            return float4(s.inner.rgb * gain * a, a);
        }
        float4 c = t < 0.48 ? mix(s.inner, s.mid, t / 0.48) : mix(s.mid, float4(s.mid.rgb, 0.0), (t - 0.48) / 0.52);
        return float4(c.rgb * gain * c.a, c.a);
    }

    // MARK: Native Emoji Textured Quads with Dynamic Rim & Bounce Lighting
    vertex SpriteVarying haloCompSpriteVertex(uint vid [[vertex_id]], constant SpriteUniforms &u [[buffer(0)]]) {
        float m = u.look0.z;
        float2 quad = float2(vid & 1 ? 1.0 : 0.0, vid & 2 ? 1.0 : 0.0) * (1.0 + 2.0 * m) - m;
        // Shear about the glyph's middle, in its own box, before scale and turn.
        float2 box = (quad - u.anchor) * u.size;
        float2 mid = (float2(0.5) - u.anchor) * u.size;
        float2 d = box - mid;
        box = mid + float2(d.x + u.look0.x * d.y, d.y + u.look0.y * d.x);
        float2 local = box * u.scale;
        float cr = cos(u.rotation), sr = sin(u.rotation);
        float2 rotated = float2(local.x * cr - local.y * sr, local.x * sr + local.y * cr);
        float2 pixel = u.center + rotated;
        SpriteVarying out;
        out.position = float4(pixel / u.viewport * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
        out.uv = mix(u.uvRect.xy, u.uvRect.zw, quad);
        out.pixel = pixel;
        return out;
    }

    fragment float4 haloCompSpriteFragment(SpriteVarying in [[stage_in]],
                                           constant SpriteUniforms &u [[buffer(0)]],
                                           constant LightUniforms &lights [[buffer(1)]],
                                           texture2d<float> spriteTex [[texture(0)]]) {
        constexpr sampler linear(filter::linear, address::clamp_to_zero);
        float2 uv = in.uv;
        float4 tex;
        float4 aura = float4(0.0);
        bool looked = any(u.look1 != float4(0.0)) || u.look2.x != 0.0;
        if (looked) {
            float tintK = u.look1.x, glow = u.look1.y, blur = u.look1.z, wave = u.look1.w, melt = u.look2.x;
            // Wave: rows slide sideways. Melt: below 35 % each column stretches down by its own amount.
            uv.x -= wave * 0.07 * sin(uv.y * 14.0 + u.look0.w * 9.0);
            if (melt > 0.0) {
                float sag = melt * 0.08, top = 0.35;
                uv.y -= sag;
                float col = floor(saturate(uv.x) * 18.0);
                float h = fract(sin(col * 12.9898) * 43758.5453);
                if (uv.y > top) { uv.y = top + (uv.y - top) / (1.0 + melt * (0.35 + 0.9 * h)); }
            }
            if (blur > 0.0) {
                float r = blur * 0.06;
                tex = spriteTex.sample(linear, uv) * 0.2;
                for (int i = 0; i < 8; i++) {
                    float a = float(i) * 0.785398;
                    tex += spriteTex.sample(linear, uv + float2(cos(a), sin(a)) * r) * 0.1;
                }
            } else {
                tex = spriteTex.sample(linear, uv);
            }
            // The aura's samples are taken only where they can show: not under an opaque glyph, nor beyond their reach.
            float reach = 0.06 + glow * 0.16;
            bool near = all(uv > -reach) && all(uv < 1.0 + reach);
            if (glow > 0.0 && near && tex.a < 0.9995) {
                // Three rings of 16 taps, each ring turned, weighted toward the glyph: a smooth falloff, no stepped copies.
                float r = 0.04 + glow * 0.16, acc = 0.0, wsum = 0.0;
                for (int ring = 1; ring <= 3; ring++) {
                    float rr = r * float(ring) / 3.0, w = 1.0 / float(ring);
                    for (int i = 0; i < 16; i++) {
                        float a = float(i) * 0.392699 + float(ring) * 0.13;
                        acc += spriteTex.sample(linear, uv + float2(cos(a), sin(a)) * rr).a * w;
                        wsum += w;
                    }
                }
                float aa = saturate(acc / wsum * 1.8) * min(1.0, glow * 1.3) * u.glowColor.a;
                aura = float4(u.glowColor.rgb * aa, aa);
            }
            if (tintK > 0.0) {
                float lum = dot(tex.rgb, float3(0.299, 0.587, 0.114));
                tex.rgb = mix(tex.rgb, u.tintColor.rgb * lum * 1.25, tintK);
            }
        } else {
            tex = spriteTex.sample(linear, uv);
        }
        if (tex.a < 0.002 && aura.a < 0.002) { return float4(0.0); }
        float3 rgb = tex.rgb * u.tint.rgb;
        if (lights.count > 0u) {
            // Estimate soft 2D surface normal from glyph alpha gradient for directional rim & bounce lighting.
            float step = 0.015;
            float ax = spriteTex.sample(linear, uv + float2(step, 0.0)).a - spriteTex.sample(linear, uv - float2(step, 0.0)).a;
            float ay = spriteTex.sample(linear, uv + float2(0.0, step)).a - spriteTex.sample(linear, uv - float2(0.0, step)).a;
            float3 n = normalize(float3(-ax * 2.5, -ay * 2.5, 0.65));
            float edge = saturate(length(float2(ax, ay)) * 2.2);
            rgb += evalEmojiLights(in.pixel, n, edge, lights) * tex.a;
        }
        // The aura sits behind the glyph (premultiplied "over").
        float4 glyph = float4(rgb, tex.a);
        float4 outc = glyph + aura * (1.0 - tex.a);
        return outc * u.opacity;
    }

    // MARK: Fullscreen Triangle-Strip Quad
    vertex FullVarying haloCompFullscreenVertex(uint vid [[vertex_id]]) {
        float2 uv = float2(vid & 1 ? 1.0 : 0.0, vid & 2 ? 1.0 : 0.0);
        FullVarying out;
        out.position = float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
        out.uv = uv;
        return out;
    }

    // MARK: Generator Passes (0 fog, 1 ring, 2 sky)
    fragment float4 haloCompGenerateFragment(FullVarying in [[stage_in]],
                                             constant PassUniforms &u [[buffer(0)]],
                                             texture2d<float> noiseTex [[texture(0)]]) {
        float2 pos = in.uv * u.viewport;
        if (u.kind < 0.5) {
            float cell = max(u.width, 1.0);
            float n = haloTexFbm(float3(pos / cell, u.time * 0.25), u.seed, noiseTex) * 0.5 + 0.5;
            n += 0.35 * haloTexFbm(float3(pos / (cell * 0.45) + 31.0, u.time * 0.4), u.seed, noiseTex);
            float edge = u.radius > 0.0 ? smoothstep(u.radius, u.radius * 0.35, length(pos - u.center)) : 1.0;
            float alpha = saturate((n - 0.35) * 1.6) * u.strength * edge * u.colorA.a;
            return float4(u.colorA.rgb * alpha, alpha);
        } else if (u.kind < 1.5) {
            float d = abs(length(pos - u.center) - u.radius) - u.width * 0.5;
            float core = 1.0 - smoothstep(-1.0, 1.0, d);
            float glow = exp(-max(d, 0.0) / max(u.width * 1.5, 1.0)) * 0.6;
            float angle = atan2(pos.y - u.center.y, pos.x - u.center.x);
            float flicker = 0.75 + 0.25 * haloTexNoise3D(float3(angle * 3.0, u.time * 3.0, 0.0), u.seed, noiseTex);
            float alpha = saturate((core + glow) * u.strength * flicker) * u.colorA.a;
            float3 rgb = mix(u.colorA.rgb, float3(1.0), core * 0.6) * (1.0 + core * 1.4);
            return float4(rgb * alpha, alpha);
        } else {
            float y = saturate(in.uv.y);
            float4 c = mix(u.colorA, u.colorB, y);
            float alpha = c.a * u.strength;
            return float4(c.rgb * alpha, alpha);
        }
    }

    // MARK: Batched Distortion Passes (0 swirl, 1 lens, 2 shockwave, 3 ripple, 4 shimmer)
    fragment float4 haloCompDistortFragment(FullVarying in [[stage_in]],
                                            constant DistortBatchUniforms &batch [[buffer(0)]],
                                            texture2d<float> src [[texture(0)]],
                                            texture2d<float> noiseTex [[texture(1)]]) {
        constexpr sampler linear(filter::linear, address::clamp_to_edge);
        uint n = min(batch.count, 8u);
        float2 viewport = batch.passes[0].viewport;
        float2 samplePos = in.uv * viewport;
        for (uint i = 0u; i < n; i++) {
            PassUniforms u = batch.passes[i];
            float2 d = samplePos - u.center;
            float dist = length(d);
            float2 dir = dist > 1e-3 ? d / dist : float2(0.0);
            if (u.kind < 0.5) {
                if (dist < u.radius && u.radius > 0.0) {
                    float k = 1.0 - dist / u.radius;
                    float a = u.strength * 3.14159265 * k * k;
                    float c = cos(a), s = sin(a);
                    samplePos = u.center + float2(d.x * c - d.y * s, d.x * s + d.y * c);
                }
            } else if (u.kind < 1.5) {
                float einstein = u.radius * sqrt(max(u.strength, 0.0));
                float source = dist - einstein * einstein / max(dist, 1.0);
                samplePos = u.center + dir * source;
            } else if (u.kind < 2.5) {
                float x = (dist - u.radius) / max(u.width, 1.0);
                float push = exp(-x * x) * x;
                samplePos = samplePos - dir * push * u.strength * u.width;
            } else if (u.kind < 3.5) {
                float phase = (dist - u.time * u.width * 2.0) / max(u.width, 1.0) * 6.2831853;
                float amp = u.strength * u.scale * exp(-dist / max(u.radius, 1.0));
                samplePos = samplePos + dir * sin(phase) * amp;
            } else {
                float mask = u.radius > 0.0 ? smoothstep(u.radius, u.radius * 0.5, dist) : 1.0;
                float2 q = samplePos / max(u.width, 1.0);
                float2 nv = float2(haloTexFbm(float3(q, u.time * 2.0), u.seed, noiseTex),
                                   haloTexFbm(float3(q + 17.0, u.time * 2.0), u.seed, noiseTex));
                samplePos = samplePos + nv * u.strength * u.scale * mask;
            }
        }
        return src.sample(linear, samplePos / viewport);
    }

    // MARK: Color Passes (0 tint, 1 dissolve, 2 grade)
    fragment float4 haloCompColorFragment(FullVarying in [[stage_in]],
                                          constant PassUniforms &u [[buffer(0)]],
                                          texture2d<float> src [[texture(0)]],
                                          texture2d<float> noiseTex [[texture(1)]]) {
        constexpr sampler linear(filter::linear, address::clamp_to_edge);
        float4 col = src.sample(linear, in.uv);
        if (u.kind < 0.5) {
            float3 rgb = mix(col.rgb, u.colorA.rgb * col.a, saturate(u.strength));
            return float4(rgb, col.a);
        }
        if (u.kind > 1.5) {
            float3 w = float3(0.2126, 0.7152, 0.0722);
            float luma = dot(col.rgb, w);
            float3 graded = u.colorA.rgb * (luma / max(dot(u.colorA.rgb, w), 1e-3));
            float3 rgb = mix(col.rgb, min(graded, float3(max(col.a, luma))), saturate(u.strength));
            return float4(rgb, col.a);
        }
        float2 pos = in.uv * u.viewport;
        float n = haloTexFbm(float3(pos / max(u.width, 1.0), 0.0), u.seed, noiseTex) * 0.5 + 0.5;
        float edge = n - u.strength;
        if (edge < 0.0) { return float4(0.0); }
        float rim = 1.0 - smoothstep(0.0, 0.06, edge);
        return float4(col.rgb + u.colorA.rgb * rim * 1.8 * col.a, col.a);
    }

    // MARK: Separable Kawase HDR Bloom
    fragment float4 haloCompBloomExtract(FullVarying in [[stage_in]],
                                         constant PostUniforms &u [[buffer(0)]],
                                         texture2d<float> src [[texture(0)]]) {
        constexpr sampler linear(filter::linear, address::clamp_to_edge);
        float4 c = src.sample(linear, in.uv);
        float peak = max(c.r, max(c.g, c.b));
        float knee = 0.25;
        float soft = clamp(peak - u.threshold + knee, 0.0, 2.0 * knee);
        soft = (soft * soft) / max(4.0 * knee, 1e-4);
        float contrib = max(soft, peak - u.threshold) / max(peak, 1e-4);
        return float4(c.rgb * max(contrib, 0.0), 0.0);
    }

    fragment float4 haloCompKawaseDown(FullVarying in [[stage_in]],
                                       constant PostUniforms &u [[buffer(0)]],
                                       texture2d<float> src [[texture(0)]]) {
        constexpr sampler linear(filter::linear, address::clamp_to_edge);
        float2 o = u.texelSize * u.offset;
        float4 sum = src.sample(linear, in.uv) * 4.0;
        sum += src.sample(linear, in.uv + float2(-o.x, -o.y));
        sum += src.sample(linear, in.uv + float2( o.x, -o.y));
        sum += src.sample(linear, in.uv + float2(-o.x,  o.y));
        sum += src.sample(linear, in.uv + float2( o.x,  o.y));
        return sum * 0.125;
    }

    fragment float4 haloCompKawaseUp(FullVarying in [[stage_in]],
                                     constant PostUniforms &u [[buffer(0)]],
                                     texture2d<float> src [[texture(0)]]) {
        constexpr sampler linear(filter::linear, address::clamp_to_edge);
        float2 o = u.texelSize * u.offset;
        float4 sum = src.sample(linear, in.uv + float2(-o.x * 2.0, 0.0));
        sum += src.sample(linear, in.uv + float2(-o.x,  o.y)) * 2.0;
        sum += src.sample(linear, in.uv + float2( 0.0,  o.y * 2.0));
        sum += src.sample(linear, in.uv + float2( o.x,  o.y)) * 2.0;
        sum += src.sample(linear, in.uv + float2( o.x * 2.0, 0.0));
        sum += src.sample(linear, in.uv + float2( o.x, -o.y)) * 2.0;
        sum += src.sample(linear, in.uv + float2( 0.0, -o.y * 2.0));
        sum += src.sample(linear, in.uv + float2(-o.x, -o.y)) * 2.0;
        return sum / 12.0;
    }

    // MARK: Final Composite + Highlight-Preserving Filmic Tone Map
    static float3 filmicHighlightRoll(float3 x) {
        // Linear below 0.85 to keep SDR emoji & UI colors faithful; smooth highlight shoulder above 0.85.
        float3 linearPart = min(x, float3(0.85));
        float3 over = max(x - float3(0.85), float3(0.0));
        // Fast-math tanh overflows to NaN for large arguments, which turned the hottest channels black; it is 1 by 8.
        float3 shoulder = 0.15 * tanh(min(over / 0.25, float3(8.0)));
        return clamp(linearPart + shoulder, 0.0, 1.0);
    }

    fragment float4 haloCompToneMapFragment(FullVarying in [[stage_in]],
                                            constant PostUniforms &u [[buffer(0)]],
                                            texture2d<float> sceneTex [[texture(0)]],
                                            texture2d<float> bloomTex [[texture(1)]]) {
        constexpr sampler linear(filter::linear, address::clamp_to_zero);
        // Apply deterministic 2D camera rig (zoom, pan, roll) around stage center.
        float2 centered = in.uv - 0.5;
        float cr = cos(-u.camRoll), sr = sin(-u.camRoll);
        // Roll in pixels, not in UV, so a tall stage turns instead of shearing.
        float2 px = centered / u.texelSize;
        float2 camUV = float2(px.x * cr - px.y * sr, px.x * sr + px.y * cr) * u.texelSize / max(u.camZoom, 0.25) + 0.5 + u.camPan;
        float4 scene;
        if (u.chromaAberration > 0.0005) {
            float2 dir = (camUV - 0.5) * u.chromaAberration * 0.025;
            float r = sceneTex.sample(linear, camUV + dir).r;
            float4 g = sceneTex.sample(linear, camUV);
            float b = sceneTex.sample(linear, camUV - dir).b;
            scene = float4(r, g.g, b, g.a);
        } else {
            scene = sceneTex.sample(linear, camUV);
        }
        float3 bloom = u.bloomStrength > 0.001 ? bloomTex.sample(linear, camUV).rgb * u.bloomStrength : float3(0.0);
        float3 hdr = scene.rgb * u.exposure + bloom;
        float3 mapped = filmicHighlightRoll(hdr);
        float bloomAlpha = saturate(max(bloom.r, max(bloom.g, bloom.b)) * 0.65);
        float alpha = saturate(max(scene.a, bloomAlpha));
        return float4(mapped, alpha);
    }
    """
}

// MARK: - SwiftUI CAMetalLayer Surface for Unified Compositor

#if canImport(UIKit)
package struct EffectCompositorSurface: UIViewRepresentable {
    package let script: EffectScript
    package let time: TimeInterval
    package let lightMode: Bool
    package let density: Double
    package let optionalPasses: Bool
    package let fallsBackOverBudget: Bool
    package let renderScale: Double
    package let onStats: (@MainActor (EffectFrameStats) -> Void)?
    package let onDecline: @MainActor (EffectMetalHealth.Reason) -> Void

    package init(script: EffectScript, time: TimeInterval, lightMode: Bool = false, density: Double = 1.0,
                 optionalPasses: Bool = true, fallsBackOverBudget: Bool = false, renderScale: Double = 1.0,
                 onStats: (@MainActor (EffectFrameStats) -> Void)? = nil,
                 onDecline: @escaping @MainActor (EffectMetalHealth.Reason) -> Void = { _ in }) {
        self.script = script
        self.time = time
        self.lightMode = lightMode
        self.density = density
        self.optionalPasses = optionalPasses
        self.fallsBackOverBudget = fallsBackOverBudget
        self.renderScale = renderScale
        self.onStats = onStats
        self.onDecline = onDecline
    }

    package func makeUIView(context: Context) -> EffectCompositorSurfaceView {
        let view = EffectCompositorSurfaceView()
        view.presenter.fallsBackOverBudget = fallsBackOverBudget
        return view
    }

    package func updateUIView(_ view: EffectCompositorSurfaceView, context: Context) {
        view.presenter.onDecline = onDecline
        view.presenter.onStats = onStats
        view.presenter.renderScale = renderScale
        view.presenter.render(script, at: time, lightMode: lightMode, density: density, optionalPasses: optionalPasses)
    }
}

package final class EffectCompositorSurfaceView: UIView {
    package override static var layerClass: AnyClass { CAMetalLayer.self }
    package let presenter = EffectCompositorPresenter()

    package override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        if let metalLayer = layer as? CAMetalLayer { presenter.attach(metalLayer) }
    }

    @available(*, unavailable)
    package required init?(coder: NSCoder) { nil }

    package override func layoutSubviews() {
        super.layoutSubviews()
        presenter.resize(bounds.size, scale: window?.screen.scale ?? traitCollection.displayScale)
    }
}
#elseif canImport(AppKit)
package struct EffectCompositorSurface: NSViewRepresentable {
    package let script: EffectScript
    package let time: TimeInterval
    package let lightMode: Bool
    package let density: Double
    package let optionalPasses: Bool
    package let fallsBackOverBudget: Bool
    package let renderScale: Double
    package let onStats: (@MainActor (EffectFrameStats) -> Void)?
    package let onDecline: @MainActor (EffectMetalHealth.Reason) -> Void

    package init(script: EffectScript, time: TimeInterval, lightMode: Bool = false, density: Double = 1.0,
                 optionalPasses: Bool = true, fallsBackOverBudget: Bool = false, renderScale: Double = 1.0,
                 onStats: (@MainActor (EffectFrameStats) -> Void)? = nil,
                 onDecline: @escaping @MainActor (EffectMetalHealth.Reason) -> Void = { _ in }) {
        self.script = script
        self.time = time
        self.lightMode = lightMode
        self.density = density
        self.optionalPasses = optionalPasses
        self.fallsBackOverBudget = fallsBackOverBudget
        self.renderScale = renderScale
        self.onStats = onStats
        self.onDecline = onDecline
    }

    package func makeNSView(context: Context) -> EffectCompositorSurfaceView {
        let view = EffectCompositorSurfaceView()
        view.presenter.fallsBackOverBudget = fallsBackOverBudget
        return view
    }

    package func updateNSView(_ view: EffectCompositorSurfaceView, context: Context) {
        view.presenter.onDecline = onDecline
        view.presenter.onStats = onStats
        view.presenter.renderScale = renderScale
        view.presenter.render(script, at: time, lightMode: lightMode, density: density, optionalPasses: optionalPasses)
    }
}

package final class EffectCompositorSurfaceView: NSView {
    package let presenter = EffectCompositorPresenter()

    package override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    @available(*, unavailable)
    package required init?(coder: NSCoder) { nil }

    package override func makeBackingLayer() -> CALayer {
        let layer = CAMetalLayer()
        presenter.attach(layer)
        return layer
    }

    package override func hitTest(_ point: NSPoint) -> NSView? { nil }

    package override func layout() {
        super.layout()
        presenter.resize(bounds.size, scale: window?.backingScaleFactor ?? 2)
    }

    package override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        presenter.resize(bounds.size, scale: window?.backingScaleFactor ?? 2)
    }
}
#endif

/// Presents `EffectScript` frames through `EffectMetalCompositor` into a `CAMetalLayer`.
@MainActor
package final class EffectCompositorPresenter {
    private var metalLayer: CAMetalLayer?
    private var gate = EffectFrameGate()
    private var size = CGSize.zero
    private var screenScale: CGFloat = 2
    package private(set) var stats = EffectFrameStats()
    package private(set) var health = EffectMetalHealth()
    package var fallsBackOverBudget = false {
        didSet { health = EffectMetalHealth(fallsBackOverBudget: fallsBackOverBudget) }
    }
    package var onDecline: @MainActor (EffectMetalHealth.Reason) -> Void = { _ in }
    package var onStats: (@MainActor (EffectFrameStats) -> Void)?
    package var renderScale = 1.0 {
        didSet { if renderScale != oldValue { applySize() } }
    }
    private let compositor = EffectMetalCompositor.shared

    package init() {}

    package func attach(_ layer: CAMetalLayer) {
        metalLayer = layer
        guard let compositor else { return }
        layer.device = compositor.gpu.device
        layer.pixelFormat = EffectMetalCompositor.outputFormat
        layer.isOpaque = false
        layer.framebufferOnly = true
        layer.maximumDrawableCount = EffectFrameGate.limit
        layer.allowsNextDrawableTimeout = true
    }

    package func resize(_ size: CGSize, scale: CGFloat) {
        self.size = size
        screenScale = scale
        applySize()
    }

    private func applySize() {
        // Cap base HDR offscreen scale at 2× (780×1688 on iPhone 16) to cut rgba16Float fill-rate & VRAM by 2.25×.
        let scale = min(screenScale, 2.0) * min(max(renderScale, 0.25), 1)
        metalLayer?.contentsScale = scale
        metalLayer?.drawableSize = CGSize(width: size.width * scale, height: size.height * scale)
    }

    package func render(_ script: EffectScript, at time: TimeInterval, lightMode: Bool, density: Double, optionalPasses: Bool) {
        guard !health.declined else { return }
        guard let compositor else {
            report(.unavailable)
            return
        }
        guard let metalLayer, size.width > 0, size.height > 0 else {
            report(.noDrawable)
            return
        }
        guard gate.begin() else {
            report(.skipped)
            return
        }
        guard let drawable = metalLayer.nextDrawable(), let commandBuffer = compositor.gpu.queue.makeCommandBuffer() else {
            gate.end()
            report(.noDrawable)
            return
        }
        let resources = compositor.encode(script, at: time, size: size, scale: metalLayer.contentsScale,
                                          lightMode: lightMode, density: density, optionalPasses: optionalPasses,
                                          into: drawable.texture, commandBuffer: commandBuffer)
        commandBuffer.present(drawable)
        let gpu = compositor.gpu
        commandBuffer.addCompletedHandler { [weak self] buffer in
            resources.recycle(to: gpu)
            let failed = buffer.status == .error
            let milliseconds = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.gate.end()
                    if failed {
                        self.report(.gpuError)
                    } else {
                        self.stats.record(milliseconds)
                        self.onStats?(self.stats)
                        self.report(milliseconds > EffectMetalHealth.gpuBudget ? .slow : .ok)
                    }
                }
            }
        }
        commandBuffer.commit()
    }

    private func report(_ outcome: EffectMetalHealth.Outcome) {
        if let reason = health.record(outcome) { onDecline(reason) }
    }
}
#endif

/// One emoji glyph particle as a textured quad: the pop-in with overshoot, the swell on each beat and the fade over the last
/// 30 % of `EffectRenderer.drawGlyph`, in drawable pixels.
package struct GlyphSprite {
    package var emoji: String
    package var center: SIMD2<Float>
    package var side: Float
    package var rotation: Float
    package var opacity: Float
    package var flip: Bool
    package var tag = EffectScene.Tag.plain

    /// Nil when the glyph is lettering rather than an emoji (lettering stays on Canvas, `EffectBackend.isComposited`).
    package init?(_ p: EffectScript.Particle, glyphs: [String], age: Double, progress: Double, center: CGPoint, offset: CGVector,
                  scale: Double) {
        guard !glyphs.isEmpty else { return nil }
        let glyph = glyphs[min(max(Int(p.trail), 0), glyphs.count - 1)]
        guard GlyphSprite.isEmoji(glyph) else { return nil }
        let late = min(1, age / 0.25) - 1
        var k = p.size / 64 * (1 + 2.2 * late * late * late + 1.2 * late * late)
        for beat in p.beats {
            let since = age - beat
            if since >= 0, since < 0.2 { k *= 1 + 0.2 * sin(since / 0.2 * .pi) }
        }
        let turn = p.orientToPath ? EffectRenderer.heading(p, age: age) : (p.spin != 0 ? p.spin * age + p.phase : 0)
        emoji = glyph
        self.center = SIMD2(Float((center.x + offset.dx) * scale), Float((center.y + offset.dy) * scale))
        // A 64-point emoji's em box: the cached raster draws the glyph at 0.78 of its square.
        side = Float(64 / 0.78 * k * scale)
        rotation = Float(turn)
        opacity = Float(progress < 0.7 ? 1 : (1 - progress) / 0.3)
        flip = p.flip < 0
    }

    package static func isEmoji(_ glyph: String) -> Bool {
        glyph.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F }
    }
}

