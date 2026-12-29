import SwiftUI
import HaloFXCore
import HaloFXDraw
#if canImport(Metal)
import Metal
import QuartzCore

/// `@unchecked Sendable` justification: all pipeline states and static sprite arrays are immutable after init;
/// transient render targets and buffers come from `EffectGPU`'s thread-safe pools, and `emojiTextures` is lock-protected.
package final class EffectMetalCompositor: @unchecked Sendable {
    package static let hdrFormat: MTLPixelFormat = .rgba16Float
    package static let outputFormat: MTLPixelFormat = .bgra8Unorm
    package static let shared: EffectMetalCompositor? = EffectGPU.shared.flatMap { EffectMetalCompositor(gpu: $0) }

    package let gpu: EffectGPU
    private let library: any MTLLibrary
    package let emojiTextures: EmojiTextureCache

    let shapePipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    let discPipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    let rampPipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    let firePipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    let elementalPipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    let puffPipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    let bladePipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    let chainPipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    let spritePipelines: [EffectCompositorBlendMode: any MTLRenderPipelineState]
    let generateNormal: any MTLRenderPipelineState
    let generateAdditive: any MTLRenderPipelineState
    let distortPipeline: any MTLRenderPipelineState
    let colorPipeline: any MTLRenderPipelineState
    let bloomExtractPipeline: any MTLRenderPipelineState
    let bloomDownPipeline: any MTLRenderPipelineState
    let bloomUpPipeline: any MTLRenderPipelineState
    package let toneMapPipeline: any MTLRenderPipelineState

    /// The pipelines of a show with masks, depth or liquid, made when the first one is prepared.
    private let sceneLock = NSLock()
    private var scenePipelines: ScenePipelines?

    /// The same four families as above, placed and cut; and the liquid.
    struct ScenePipelines {
        var shapes: [EffectCompositorBlendMode: [any MTLRenderPipelineState]]
        var sprite: any MTLRenderPipelineState
        var liquid: (bending: any MTLRenderPipelineState, plain: any MTLRenderPipelineState)
    }

    let puffs: any MTLTexture
    let puffNormals: any MTLTexture
    let flames: (any MTLTexture)?
    let noiseTexture: any MTLTexture

    package typealias ShapeInstance = HaloFXDraw.ShapeInstance
    package typealias PointLightGPU = HaloFXDraw.PointLightGPU
    package typealias LightUniforms = HaloFXDraw.LightUniforms
    package typealias SpriteUniforms = HaloFXDraw.SpriteUniforms
    package typealias PassUniforms = HaloFXDraw.PassUniforms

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

    /// Makes what `script` needs beyond the plain shaders, ahead of its first frame: its scene shaders and its emoji.
    package func prewarm(_ script: EffectScript, emojis: some Sequence<String>) {
        if script.usesScene { _ = sceneStates() }
        emojiTextures.prewarm(emojis)
    }

    func sceneStates() -> ScenePipelines? {
        sceneLock.lock()
        defer { sceneLock.unlock() }
        if let scenePipelines { return scenePipelines }
        guard let shapeV = Self.sceneFunction(library, name: "haloCompShapeVertex", useScene: true),
              let shapeF = Self.shapeFragment(library, puffs: false, useScene: true),
              let discF = Self.sceneFunction(library, name: "haloCompDiscFragment", useScene: true),
              let rampF = Self.sceneFunction(library, name: "haloCompRampFragment", useScene: true),
              let fireF = Self.sceneFunction(library, name: "haloCompFireFragment", useScene: true),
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
            let states = [(shapeV, shapeF), (shapeV, puffF), (shapeV, elemF), (bladeV, bladeF), (chainV, chainF), (shapeV, discF), (shapeV, rampF), (shapeV, fireF)].compactMap { make($0.0, $0.1, mode) }
            guard states.count == 8 else { return nil }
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
              let discF = Self.sceneFunction(library, name: "haloCompDiscFragment", useScene: false),
              let rampF = Self.sceneFunction(library, name: "haloCompRampFragment", useScene: false),
              let fireF = Self.sceneFunction(library, name: "haloCompFireFragment", useScene: false),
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
              let bloomDownF = library.makeFunction(name: "haloCompBloomDown"),
              let bloomUpF = library.makeFunction(name: "haloCompBloomUp"),
              let toneMapF = library.makeFunction(name: "haloCompToneMapFragment"),
              let glyphF = library.makeFunction(name: "haloCompGlyphFragment"),
              let glyphP = Self.pipeline(gpu.device, vertex: fullV, fragment: glyphF, format: .rgba8Unorm, blend: nil)
        else { return nil }
        self.library = library
        emojiTextures = EmojiTextureCache(queue: gpu.queue, enlarge: glyphP)

        func makePipeline(vertex: any MTLFunction, fragment: any MTLFunction, format: MTLPixelFormat, blend: EffectCompositorBlendMode?) -> (any MTLRenderPipelineState)? {
            Self.pipeline(gpu.device, vertex: vertex, fragment: fragment, format: format, blend: blend)
        }

        var sPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var dPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var rPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var fPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var elPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var pPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var bPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var cPipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        var ePipes: [EffectCompositorBlendMode: any MTLRenderPipelineState] = [:]
        for mode in EffectCompositorBlendMode.allCases {
            guard let sp = makePipeline(vertex: shapeV, fragment: shapeF, format: Self.hdrFormat, blend: mode),
                  let dp = makePipeline(vertex: shapeV, fragment: discF, format: Self.hdrFormat, blend: mode),
                  let rp = makePipeline(vertex: shapeV, fragment: rampF, format: Self.hdrFormat, blend: mode),
                  let fp = makePipeline(vertex: shapeV, fragment: fireF, format: Self.hdrFormat, blend: mode),
                  let pp = makePipeline(vertex: shapeV, fragment: puffF, format: Self.hdrFormat, blend: mode),
                  let elp = makePipeline(vertex: shapeV, fragment: elemF, format: Self.hdrFormat, blend: mode),
                  let bp = makePipeline(vertex: bladeV, fragment: bladeF, format: Self.hdrFormat, blend: mode),
                  let cp = makePipeline(vertex: chainV, fragment: chainF, format: Self.hdrFormat, blend: mode),
                  let ep = makePipeline(vertex: spriteV, fragment: spriteF, format: Self.hdrFormat, blend: mode)
            else { return nil }
            sPipes[mode] = sp
            dPipes[mode] = dp
            rPipes[mode] = rp
            fPipes[mode] = fp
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
              let bDownP = makePipeline(vertex: fullV, fragment: bloomDownF, format: Self.hdrFormat, blend: nil),
              let bUpP = makePipeline(vertex: fullV, fragment: bloomUpF, format: Self.hdrFormat, blend: .plusLighter),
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
        self.discPipelines = dPipes
        self.rampPipelines = rPipes
        self.firePipelines = fPipes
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
        self.bloomDownPipeline = bDownP
        self.bloomUpPipeline = bUpP
        self.toneMapPipeline = toneP
        self.puffs = puffs
        self.puffNormals = puffNormals
        #if canImport(UIKit)
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.gpu.purge()
            self.emojiTextures.purge()
        }
        #endif
    }

    private static func buildNoiseTexture(device: any MTLDevice) -> (any MTLTexture)? {
        let side = SpriteTextures.noiseSide
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: side, height: side, mipmapped: false)
        desc.usage = .shaderRead
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        let rgba = SpriteTextures.noise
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
    /// characters, generator passes, ping-pong distortion/color passes, HDR bloom, and filmic tone mapping.
    package func encode(
        _ script: EffectScript,
        at time: TimeInterval,
        size: CGSize,
        scale: Double,
        lightMode: Bool = false,
        density: Double = 1.0,
        optionalPasses: Bool = true,
        responses: [EffectInteraction.Response] = [],
        includeText: Bool = false,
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

        let viewport = SIMD2<Float>(Float(width), Float(height))
        var list = FrameList(script, at: time, size: size, viewport: viewport, scale: scale,
                             lightMode: lightMode, density: density, optionalPasses: optionalPasses, includeText: includeText)
        for response in responses {
            let local = time - response.start
            guard local >= 0, local <= response.script.duration else { continue }
            list.append(FrameList(response.script, at: local, size: size, viewport: viewport, scale: scale,
                                  lightMode: lightMode, density: density, optionalPasses: optionalPasses))
        }
        let scene = list.scene
        var lightUniforms = list.lights
        let points = list.points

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
            for pass in list.behind {
                drawGenerator(pass, additive: false, encoder: enc)
            }

            // 1b. Below (backdrop, screen flashes — unshaken)
            drawShapes(list.below, mode: .normal, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)

            // 1c. Back FX
            drawShapes(list.back, mode: .normal, scene: scene, tags: list.backTags, scale: scale, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)

            // 1d. Light FX (additive HDR)
            drawShapes(list.light, mode: .plusLighter, scene: scene, tags: list.lightTags, scale: scale, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)

            // 1d'. Liquid behind the characters. It reads the picture so far, so the pass is interrupted.
            if !list.liquidsBehind.isEmpty {
                enc.endEncoding()
                drawLiquids(list.liquidsBehind, lights: &lightUniforms, target: hdrA, commandBuffer: commandBuffer, resources: &res)
                scenePass.colorAttachments[0].loadAction = .load
                guard let next = commandBuffer.makeRenderCommandEncoder(descriptor: scenePass) else { return res }
                enc = next
            }

            // 1e. Native Emoji Characters + Expression Overlays (sorted by zIndex, dynamically lit), over their contact shadows
            drawShapes(list.shadows, mode: .normal, scene: scene, tags: list.shadowTags, scale: scale, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)
            drawCharacters(list.characters, scale: scale, viewport: viewport, lights: &lightUniforms, scene: scene, encoder: enc)

            // 1f. Front FX
            drawShapes(list.front, mode: .normal, scene: scene, tags: list.frontTags, scale: scale, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)

            // 1f'. Emoji glyph particles (rising 💖, tumbling 🍀 …) as lit textured quads above the front layer.
            drawGlyphSprites(list.glyphs, viewport: viewport, lights: &lightUniforms, scene: scene, scale: scale, encoder: enc)

            // 1g. Generator passes in front (`ring` plasma SDF — additive HDR)
            for pass in list.rings {
                drawGenerator(pass, additive: true, encoder: enc)
            }

            // 1h. Vignettes
            drawShapes(list.vignettes, mode: .normal, viewport: &viewport, lights: &lightUniforms, pointBuffer: pointBuffer, encoder: enc, resources: &res)

            enc.endEncoding()
        }

        // 1i. Liquid in front, before the passes, so a lens bends it too.
        drawLiquids(list.liquidsInFront, lights: &lightUniforms, target: hdrA, commandBuffer: commandBuffer, resources: &res)

        // 2. Ping-pong distortion & color pass graph (batching up to 8 consecutive distortions into 1 fullscreen pass).
        var currentHDR: any MTLTexture = hdrA
        if !list.post.isEmpty,
           let hdrB = gpu.texture(width: width, height: height, format: Self.hdrFormat, usage: [.renderTarget, .shaderRead]) {
            res.textures.append(hdrB)
            var nextHDR: any MTLTexture = hdrB
            var idx = 0
            while idx < list.post.count {
                let pass = list.post[idx]
                let pDesc = MTLRenderPassDescriptor()
                pDesc.colorAttachments[0].texture = nextHDR
                pDesc.colorAttachments[0].loadAction = .dontCare
                pDesc.colorAttachments[0].storeAction = .store
                if pass.distorts {
                    var batch = DistortBatchUniforms()
                    var n = 0
                    while idx < list.post.count, list.post[idx].distorts, n < 8 {
                        let u = list.post[idx].uniforms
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
                        var u = pass.uniforms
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

        // 3. HDR bloom: what is brighter than white, down a chain of halved sizes and back up, each level over the next.
        var bloomTexture: (any MTLTexture)?
        var bloomStrength: Float = 0
        if let bloom = list.bloom {
            let chain = (0..<FrameList.Bloom.levels).compactMap { level in
                gpu.texture(width: max(1, width >> (level + 2)), height: max(1, height >> (level + 2)), format: Self.hdrFormat,
                            usage: [.renderTarget, .shaderRead])
            }
            res.textures.append(contentsOf: chain)
            if chain.count == FrameList.Bloom.levels {
                func texel(_ texture: any MTLTexture) -> SIMD2<Float> { SIMD2(1 / Float(texture.width), 1 / Float(texture.height)) }
                encodePost(pipeline: bloomExtractPipeline, src: currentHDR, dst: chain[0],
                           uniforms: PostUniforms(texelSize: texel(currentHDR), threshold: FrameList.Bloom.threshold),
                           commandBuffer: commandBuffer)
                for level in 1..<chain.count {
                    encodePost(pipeline: bloomDownPipeline, src: chain[level - 1], dst: chain[level],
                               uniforms: PostUniforms(texelSize: texel(chain[level - 1])), commandBuffer: commandBuffer)
                }
                for level in (1..<chain.count).reversed() {
                    encodePost(pipeline: bloomUpPipeline, src: chain[level], dst: chain[level - 1], over: true,
                               uniforms: PostUniforms(texelSize: texel(chain[level]), offset: 1, bloomStrength: bloom.share),
                               commandBuffer: commandBuffer)
                }
                bloomTexture = chain[0]
                bloomStrength = bloom.strength
            }
        }

        // 4. Final composite + 2D camera rig + chromatic aberration + filmic tone map to `bgra8Unorm`.
        let finalPass = MTLRenderPassDescriptor()
        finalPass.colorAttachments[0].texture = target
        finalPass.colorAttachments[0].loadAction = .dontCare
        finalPass.colorAttachments[0].storeAction = .store
        if let enc = commandBuffer.makeRenderCommandEncoder(descriptor: finalPass) {
            var u = PostUniforms(
                texelSize: SIMD2(1.0 / Float(width), 1.0 / Float(height)),
                offset: 0,
                threshold: 0,
                bloomStrength: bloomStrength,
                exposure: 1.0,
                camZoom: list.camera.zoom,
                camRoll: list.camera.roll,
                camPan: list.camera.pan,
                chromaAberration: list.camera.chromaticAberration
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
        optionalPasses: Bool = true,
        responses: [EffectInteraction.Response] = [],
        includeText: Bool = false
    ) -> [UInt8]? {
        guard let target = gpu.texture(width: width, height: height, format: Self.outputFormat, usage: [.renderTarget, .shaderRead]),
              let readback = gpu.device.makeBuffer(length: width * height * 4, options: .storageModeShared),
              let commandBuffer = gpu.queue.makeCommandBuffer()
        else { return nil }
        defer { gpu.recycle(target) }
        let logicalSize = CGSize(width: Double(width) / max(scale, 1e-3), height: Double(height) / max(scale, 1e-3))
        let res = encode(script, at: time, size: logicalSize, scale: scale, lightMode: lightMode,
                         density: density, optionalPasses: optionalPasses, responses: responses,
                         includeText: includeText, into: target, commandBuffer: commandBuffer)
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

}
#endif
