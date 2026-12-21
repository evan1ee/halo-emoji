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
    private let library: any MTLLibrary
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
    private static func shapeFragment(_ library: any MTLLibrary, puffs: Bool, useScene: Bool) -> (any MTLFunction)? {
        let constants = MTLFunctionConstantValues()
        var only = puffs
        var scene = useScene
        constants.setConstantValue(&only, type: .bool, index: 0)
        constants.setConstantValue(&scene, type: .bool, index: 1)
        return try? library.makeFunction(name: "haloCompShapeFragment", constantValues: constants)
    }

    /// Specializes a scene-aware shader from `Shaders/EffectCompositor.metal` using `haloUseScene` (`function_constant(1)`).
    private static func sceneFunction(_ library: any MTLLibrary, name: String, useScene: Bool) -> (any MTLFunction)? {
        let constants = MTLFunctionConstantValues()
        var scene = useScene
        constants.setConstantValue(&scene, type: .bool, index: 1)
        return try? library.makeFunction(name: name, constantValues: constants)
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
        guard let shapeV = Self.sceneFunction(library, name: "haloCompShapeVertex", useScene: true),
              let shapeF = Self.shapeFragment(library, puffs: false, useScene: true),
              let puffF = Self.shapeFragment(library, puffs: true, useScene: true),
              let elemF = Self.sceneFunction(library, name: "haloCompElementalFragment", useScene: true),
              let bladeV = Self.sceneFunction(library, name: "haloCompBladeVertex", useScene: true),
              let bladeF = Self.sceneFunction(library, name: "haloCompBladeFragment", useScene: true),
              let chainV = Self.sceneFunction(library, name: "haloCompChainVertex", useScene: true),
              let chainF = Self.sceneFunction(library, name: "haloCompChainFragment", useScene: true),
              let spriteV = Self.sceneFunction(library, name: "haloCompSpriteVertex", useScene: true),
              let spriteF = Self.sceneFunction(library, name: "haloCompSpriteFragment", useScene: true)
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
        guard let library = try? gpu.device.makeDefaultLibrary(bundle: Bundle.module),
              let shapeV = Self.sceneFunction(library, name: "haloCompShapeVertex", useScene: false),
              let shapeF = Self.shapeFragment(library, puffs: false, useScene: false),
              let puffF = Self.shapeFragment(library, puffs: true, useScene: false),
              let elemF = Self.sceneFunction(library, name: "haloCompElementalFragment", useScene: false),
              let bladeV = Self.sceneFunction(library, name: "haloCompBladeVertex", useScene: false),
              let bladeF = Self.sceneFunction(library, name: "haloCompBladeFragment", useScene: false),
              let chainV = Self.sceneFunction(library, name: "haloCompChainVertex", useScene: false),
              let chainF = Self.sceneFunction(library, name: "haloCompChainFragment", useScene: false),
              let spriteV = Self.sceneFunction(library, name: "haloCompSpriteVertex", useScene: false),
              let spriteF = Self.sceneFunction(library, name: "haloCompSpriteFragment", useScene: false),
              let fullV = library.makeFunction(name: "haloCompFullscreenVertex"),
              let genF = library.makeFunction(name: "haloCompGenerateFragment"),
              let distortF = library.makeFunction(name: "haloCompDistortFragment"),
              let colorF = library.makeFunction(name: "haloCompColorFragment"),
              let bloomExtractF = library.makeFunction(name: "haloCompBloomExtract"),
              let kawaseDownF = library.makeFunction(name: "haloCompKawaseDown"),
              let kawaseUpF = library.makeFunction(name: "haloCompKawaseUp"),
              let toneMapF = library.makeFunction(name: "haloCompToneMapFragment")
        else { return nil }
        self.library = library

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

