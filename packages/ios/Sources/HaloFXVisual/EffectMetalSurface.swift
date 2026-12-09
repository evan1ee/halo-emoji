import SwiftUI
import HaloFXCore
#if canImport(UIKit) && canImport(Metal)
import Metal
import QuartzCore
import UIKit

/// GPU plan step 3: the on-screen home of the Metal renderer. A `CAMetalLayer` between two Canvas layers draws one
/// `EffectFramePlan` per SwiftUI frame (the same `TimelineView` tick, so it shares the show clock with Canvas, sound and
/// haptics). The main thread never waits on the GPU: at most `EffectFrameGate.limit` frames are in flight, a frame over
/// that is skipped, and the drawable request times out instead of blocking.
package struct EffectMetalSurface: UIViewRepresentable {
    package let plan: EffectFramePlan

    package init(plan: EffectFramePlan) { self.plan = plan }

    package func makeUIView(context: Context) -> EffectMetalSurfaceView { EffectMetalSurfaceView() }

    package func updateUIView(_ view: EffectMetalSurfaceView, context: Context) { view.render(plan) }
}

package final class EffectMetalSurfaceView: UIView {
    package override static var layerClass: AnyClass { CAMetalLayer.self }
    private var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }
    private var gate = EffectFrameGate()
    /// GPU time per frame, for adaptive quality (plan step 7) and the device profiling harness.
    package private(set) var stats = EffectFrameStats()
    private let renderer = EffectMetalRenderer.shared

    package override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        if let metalLayer, let renderer {
            metalLayer.device = renderer.gpu.device
            metalLayer.pixelFormat = EffectMetalRenderer.pixelFormat
            metalLayer.isOpaque = false
            metalLayer.framebufferOnly = true
            metalLayer.maximumDrawableCount = EffectFrameGate.limit
            metalLayer.allowsNextDrawableTimeout = true
        }
    }

    @available(*, unavailable)
    package required init?(coder: NSCoder) { nil }

    package override func layoutSubviews() {
        super.layoutSubviews()
        let scale = window?.screen.scale ?? traitCollection.displayScale
        metalLayer?.contentsScale = scale
        metalLayer?.drawableSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
    }

    package func render(_ plan: EffectFramePlan) {
        guard let renderer, let metalLayer, bounds.width > 0, bounds.height > 0, gate.begin() else { return }
        guard let drawable = metalLayer.nextDrawable(), let commandBuffer = renderer.gpu.queue.makeCommandBuffer() else {
            gate.end()
            return
        }
        let borrowed = renderer.encode(plan, scale: metalLayer.contentsScale, into: drawable.texture,
                                       commandBuffer: commandBuffer)
        commandBuffer.present(drawable)
        let gpu = renderer.gpu
        commandBuffer.addCompletedHandler { [weak self] buffer in
            borrowed.forEach(gpu.recycle)
            let milliseconds = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
            DispatchQueue.main.async {
                self?.gate.end()
                self?.stats.record(milliseconds)
            }
        }
        commandBuffer.commit()
    }
}
#endif

/// How many frames may be queued on the GPU before the next is skipped rather than waited for.
package struct EffectFrameGate: Sendable {
    package static let limit = 3
    package private(set) var inFlight = 0
    package private(set) var skipped = 0

    /// Takes a slot, or counts a skip when every slot is busy.
    package mutating func begin() -> Bool {
        guard inFlight < Self.limit else {
            skipped += 1
            return false
        }
        inFlight += 1
        return true
    }

    package mutating func end() { inFlight = max(0, inFlight - 1) }
}
