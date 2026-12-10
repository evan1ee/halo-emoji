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

/// GPU plan step 3: the on-screen home of the Metal renderer. A `CAMetalLayer` between two Canvas layers draws one
/// `EffectFramePlan` per SwiftUI frame (the same `TimelineView` tick, so it shares the show clock with Canvas, sound and
/// haptics). The main thread never waits on the GPU: at most `EffectFrameGate.limit` frames are in flight, a frame over
/// that is skipped, and the drawable request times out instead of blocking.
///
/// Clean fallback (M6): when the GPU keeps failing or, with `fallsBackOverBudget`, keeps running over budget
/// (`EffectMetalHealth`), the surface calls `onDecline` once and the player draws the rest of the show on Canvas, the whole
/// frame, never half on each.
#if canImport(UIKit)
package struct EffectMetalSurface: UIViewRepresentable {
    package let plan: EffectFramePlan
    package let fallsBackOverBudget: Bool
    /// Resolution as a fraction of the screen's (the quality governor's `renderScale`).
    package let renderScale: Double
    package let onStats: (@MainActor (EffectFrameStats) -> Void)?
    package let onDecline: @MainActor (EffectMetalHealth.Reason) -> Void

    package init(plan: EffectFramePlan, fallsBackOverBudget: Bool = false, renderScale: Double = 1,
                 onStats: (@MainActor (EffectFrameStats) -> Void)? = nil,
                 onDecline: @escaping @MainActor (EffectMetalHealth.Reason) -> Void = { _ in }) {
        self.plan = plan
        self.fallsBackOverBudget = fallsBackOverBudget
        self.renderScale = renderScale
        self.onStats = onStats
        self.onDecline = onDecline
    }

    package func makeUIView(context: Context) -> EffectMetalSurfaceView {
        let view = EffectMetalSurfaceView()
        view.presenter.fallsBackOverBudget = fallsBackOverBudget
        return view
    }

    package func updateUIView(_ view: EffectMetalSurfaceView, context: Context) {
        view.presenter.onDecline = onDecline
        view.presenter.onStats = onStats
        view.presenter.renderScale = renderScale
        view.presenter.render(plan)
    }
}

package final class EffectMetalSurfaceView: UIView {
    package override static var layerClass: AnyClass { CAMetalLayer.self }
    package let presenter = EffectMetalPresenter()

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
package struct EffectMetalSurface: NSViewRepresentable {
    package let plan: EffectFramePlan
    package let fallsBackOverBudget: Bool
    /// Resolution as a fraction of the screen's (the quality governor's `renderScale`).
    package let renderScale: Double
    package let onStats: (@MainActor (EffectFrameStats) -> Void)?
    package let onDecline: @MainActor (EffectMetalHealth.Reason) -> Void

    package init(plan: EffectFramePlan, fallsBackOverBudget: Bool = false, renderScale: Double = 1,
                 onStats: (@MainActor (EffectFrameStats) -> Void)? = nil,
                 onDecline: @escaping @MainActor (EffectMetalHealth.Reason) -> Void = { _ in }) {
        self.plan = plan
        self.fallsBackOverBudget = fallsBackOverBudget
        self.renderScale = renderScale
        self.onStats = onStats
        self.onDecline = onDecline
    }

    package func makeNSView(context: Context) -> EffectMetalSurfaceView {
        let view = EffectMetalSurfaceView()
        view.presenter.fallsBackOverBudget = fallsBackOverBudget
        return view
    }

    package func updateNSView(_ view: EffectMetalSurfaceView, context: Context) {
        view.presenter.onDecline = onDecline
        view.presenter.onStats = onStats
        view.presenter.renderScale = renderScale
        view.presenter.render(plan)
    }
}

package final class EffectMetalSurfaceView: NSView {
    package let presenter = EffectMetalPresenter()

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

/// Draws frame plans into a `CAMetalLayer`, the same on iOS and macOS.
@MainActor
package final class EffectMetalPresenter {
    private var metalLayer: CAMetalLayer?
    private var gate = EffectFrameGate()
    private var size = CGSize.zero
    /// GPU time per frame, for adaptive quality (plan step 7) and the device profiling harness.
    package private(set) var stats = EffectFrameStats()
    package private(set) var health = EffectMetalHealth()
    /// Set before the first frame: whether a run of frames over the GPU budget declines the show (`.automatic`).
    package var fallsBackOverBudget = false {
        didSet { health = EffectMetalHealth(fallsBackOverBudget: fallsBackOverBudget) }
    }
    package var onDecline: @MainActor (EffectMetalHealth.Reason) -> Void = { _ in }
    /// Called with the rolling GPU timings after each presented frame (profiling only).
    package var onStats: (@MainActor (EffectFrameStats) -> Void)?
    private let renderer = EffectMetalRenderer.shared

    package init() {}

    package func attach(_ layer: CAMetalLayer) {
        metalLayer = layer
        guard let renderer else { return }
        layer.device = renderer.gpu.device
        layer.pixelFormat = EffectMetalRenderer.pixelFormat
        layer.isOpaque = false
        layer.framebufferOnly = true
        layer.maximumDrawableCount = EffectFrameGate.limit
        layer.allowsNextDrawableTimeout = true
    }

    /// The drawable's resolution as a fraction of the screen's; the layer scales it up to fill the view.
    package var renderScale = 1.0 {
        didSet { if renderScale != oldValue { applySize() } }
    }
    private var screenScale: CGFloat = 2

    package func resize(_ size: CGSize, scale: CGFloat) {
        self.size = size
        screenScale = scale
        applySize()
    }

    private func applySize() {
        let scale = screenScale * min(max(renderScale, 0.25), 1)
        metalLayer?.contentsScale = scale
        metalLayer?.drawableSize = CGSize(width: size.width * scale, height: size.height * scale)
    }

    package func render(_ plan: EffectFramePlan) {
        guard !health.declined else { return }
        guard let renderer else {
            report(.unavailable)
            return
        }
        // No layer or not laid out (yet): nothing can be drawn. A surface that is never laid out (inside a SwiftUI shader
        // effect, for one) stalls and declines, so the show falls back to Canvas instead of silently missing its soft layers.
        guard let metalLayer, size.width > 0, size.height > 0 else {
            report(.noDrawable)
            return
        }
        guard gate.begin() else {
            report(.skipped)
            return
        }
        guard let drawable = metalLayer.nextDrawable(), let commandBuffer = renderer.gpu.queue.makeCommandBuffer() else {
            gate.end()
            report(.noDrawable)
            return
        }
        let borrowed = Borrowed(buffers: renderer.encode(plan, scale: metalLayer.contentsScale, into: drawable.texture,
                                                         commandBuffer: commandBuffer))
        commandBuffer.present(drawable)
        let gpu = renderer.gpu
        commandBuffer.addCompletedHandler { [weak self] buffer in
            borrowed.buffers.forEach(gpu.recycle)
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

    /// The frame's pooled buffers, handed back from Metal's completion thread. `MTLBuffer` is thread-safe; the pool is locked.
    private struct Borrowed: @unchecked Sendable { let buffers: [any MTLBuffer] }

    private func report(_ outcome: EffectMetalHealth.Outcome) {
        if let reason = health.record(outcome) { onDecline(reason) }
    }
}
#endif

/// Whether the Metal surface should keep drawing a show. A frame that cannot be drawn is not a reason by itself (a skip under
/// load is normal), but a run of GPU errors, a long run with no frame reaching the screen, or (with `fallsBackOverBudget`)
/// a run of frames over the GPU budget hands the rest of the show to Canvas (ADR-0028). Decided once per show: a declined
/// surface never comes back mid-show, so the picture never flips between backends.
package struct EffectMetalHealth: Sendable, Equatable {
    /// `ok` and `slow` are presented frames, within and over `gpuBudget`.
    package enum Outcome: Sendable, Equatable { case ok, slow, skipped, noDrawable, gpuError, unavailable }
    package enum Reason: String, Sendable, Equatable { case unavailable, gpuErrors, stalled, overBudget }

    /// GPU errors in a row before declining (one can be a transient).
    package static let errorLimit = 3
    /// Frames in a row with nothing presented (about half a second at 60 FPS) before declining.
    package static let stallLimit = 30
    /// GPU milliseconds a frame may take at 60 FPS (the `EffectFrameStats` budget).
    package static let gpuBudget = 8.0
    /// Presented frames in a row over `gpuBudget` (about a third of a second at 60 FPS) before declining.
    package static let overBudgetLimit = 20

    package let fallsBackOverBudget: Bool
    package private(set) var declined = false
    private var errors = 0
    private var stalls = 0
    private var slow = 0

    package init(fallsBackOverBudget: Bool = false) {
        self.fallsBackOverBudget = fallsBackOverBudget
    }

    /// Records one frame's outcome; returns the reason the first time the surface declines, nil otherwise.
    package mutating func record(_ outcome: Outcome) -> Reason? {
        guard !declined else { return nil }
        var reason: Reason?
        switch outcome {
        case .ok:
            errors = 0
            stalls = 0
            slow = 0
        case .slow:
            errors = 0
            stalls = 0
            slow += 1
            if fallsBackOverBudget, slow >= Self.overBudgetLimit { reason = .overBudget }
        case .skipped, .noDrawable:
            stalls += 1
            if stalls >= Self.stallLimit { reason = .stalled }
        case .gpuError:
            errors += 1
            if errors >= Self.errorLimit { reason = .gpuErrors }
        case .unavailable:
            reason = .unavailable
        }
        if reason != nil { declined = true }
        return reason
    }
}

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
