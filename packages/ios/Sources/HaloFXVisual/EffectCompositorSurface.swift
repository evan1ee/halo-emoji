import SwiftUI
import HaloFXCore
import HaloFXDraw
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

/// Thread-safe cache of the pictures emoji are drawn from: each emoji's own artwork (`EmojiGlyphCache.artwork`), enlarged once on
/// the GPU with its edges rebuilt (`haloCompGlyphFragment`), with smaller copies for the aura and for emoji drawn small.
package final class EmojiTextureCache: @unchecked Sendable {
    private let queue: any MTLCommandQueue
    private let enlarge: any MTLRenderPipelineState
    private let lock = NSLock()
    private var textures: [String: any MTLTexture] = [:]
    /// The least recently used first.
    private var order: [String] = []
    /// Pictures kept, at ~3 MB each. A catalogue show uses at most 9.
    package static let limit = 12

    package init(queue: any MTLCommandQueue, enlarge: any MTLRenderPipelineState) {
        (self.queue, self.enlarge) = (queue, enlarge)
    }

    package func prewarm(_ emojis: some Sequence<String>) {
        for emoji in emojis where !emoji.isEmpty { _ = texture(for: emoji) }
    }

    package func texture(for emoji: String) -> (any MTLTexture)? {
        lock.lock()
        if let existing = textures[emoji] {
            if order.last != emoji { order.removeAll { $0 == emoji }; order.append(emoji) }
            lock.unlock()
            return existing
        }
        lock.unlock()
        guard let made = artwork(emoji).flatMap(enlarged) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        // Another thread may have made the same one meanwhile; keep the first, which a frame may already use.
        if let existing = textures[emoji] { return existing }
        textures[emoji] = made
        order.append(emoji)
        // A frame being drawn holds its own reference to what it uses.
        if order.count > Self.limit { textures[order.removeFirst()] = nil }
        return made
    }

    private func artwork(_ emoji: String) -> (any MTLTexture)? {
        #if canImport(CoreText) && canImport(CoreGraphics)
        guard let image = EmojiGlyphCache.artwork(for: emoji) else { return nil }
        let side = image.width
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: side, height: side, mipmapped: false)
        descriptor.usage = .shaderRead
        let texture = queue.device.makeTexture(descriptor: descriptor)
        texture?.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: bytes, bytesPerRow: side * 4)
        return texture
        #else
        return nil
        #endif
    }

    /// Not waited for: frames are drawn on the same queue, after it.
    private func enlarged(_ artwork: any MTLTexture) -> (any MTLTexture)? {
        let side = GlyphArtwork.enlarged
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: side, height: side, mipmapped: true)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        let pass = MTLRenderPassDescriptor()
        guard let texture = queue.device.makeTexture(descriptor: descriptor), let commands = queue.makeCommandBuffer() else { return nil }
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let draw = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        draw.setRenderPipelineState(enlarge)
        draw.setFragmentTexture(artwork, index: 0)
        draw.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        draw.endEncoding()
        guard let copies = commands.makeBlitCommandEncoder() else { return nil }
        copies.generateMipmaps(for: texture)
        copies.endEncoding()
        commands.commit()
        return texture
    }

    package func purge() {
        lock.lock()
        textures.removeAll()
        order.removeAll()
        lock.unlock()
    }

    /// Pictures kept now.
    package var count: Int { lock.withLock { textures.count } }
}

/// Unified HDR (`rgba16Float`) offscreen Metal compositor (Phase 2).
/// Renders back/light/front FX particles, cached native emoji textures, generator passes (`fog`, `sky`, `ring`),
/// ping-pong distortion & color passes (`swirl`, `lens`, `shockwave`, `ripple`, `shimmer`, `tint`, `dissolve`, `grade`),
/// and an HDR bloom chain with highlight-preserving filmic tone mapping to `bgra8Unorm`.
///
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
        let scale = EffectBackend.scale(screen: screenScale, renderScale: renderScale)
        let nextSize = CGSize(width: size.width * scale, height: size.height * scale)
        let sizeChanged = metalLayer.map { $0.drawableSize != nextSize } ?? false
        metalLayer?.contentsScale = scale
        metalLayer?.drawableSize = nextSize
        if sizeChanged, nextSize.width > 0, nextSize.height > 0 {
            compositor?.gpu.textures.purge()
        }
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
        autoreleasepool {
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
    }

    private func report(_ outcome: EffectMetalHealth.Outcome) {
        if let reason = health.record(outcome) { onDecline(reason) }
    }
}
#endif
