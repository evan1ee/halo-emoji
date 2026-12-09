import Foundation
import HaloFXAudio
import HaloFXCore
import HaloFXHaptics
import HaloFXLibrary
import HaloFXVisual

/// How an engine instance draws, set by the app in code (D5): no launch arguments, environment variables or defaults are
/// read. Passed to `EffectPlayer`; the public engine API carries it too.
public struct HaloFXConfiguration: Sendable, Equatable {
    /// Which backend draws the soft fills (glows, sparks, comets, flashes, smoke, bokeh, strokes, stars).
    public enum Renderer: Sendable, Equatable {
        /// The engine's choice: Metal on a GPU family whose device timing run passed the gate (`EffectMetalGate`), where
        /// the show's soft layers are all ones it draws; Canvas everywhere else.
        case automatic
        /// Always the SwiftUI `Canvas`.
        case canvas
        /// The Metal soft-fill layer under a Canvas for the rest, where Metal is available and covers the show's soft
        /// layers; otherwise the Canvas, so a show is never drawn half on a backend that cannot draw it.
        case metal
    }

    public var renderer: Renderer

    public init(renderer: Renderer = .automatic) {
        self.renderer = renderer
    }

    public static let `default` = HaloFXConfiguration()

    /// Whether a show draws its soft layers with Metal: never on `.canvas`; on `.metal` wherever Metal works and covers the
    /// show; on `.automatic` only where, in addition, this GPU family passed the device timing gate. Otherwise the whole
    /// frame is Canvas, so a show is never drawn half on a backend that cannot draw it.
    package func usesMetal(metalAvailable: Bool, coversShow: Bool, gpuFamily: Int) -> Bool {
        guard metalAvailable, coversShow else { return false }
        switch renderer {
        case .canvas: return false
        case .metal: return true
        case .automatic: return EffectMetalGate.passes(gpuFamily: gpuFamily)
        }
    }
}

/// The M6 device timing gate (docs/rendering/METAL_RENDERING.md): the platform and Apple GPU family pairs (`ios-9`,
/// `macos-8`) on which a physical-device run of `EffectMetalTimingTests` passed on every measured effect, recorded in
/// `docs/performance/evidence/metal_timing.json` and evaluated by `tools/spec-check/bin/metal-gate.mjs`. `npm run check`
/// keeps this set equal to what that file passes. Empty: `.automatic` draws with Canvas everywhere.
package enum EffectMetalGate {
    package static let passed: Set<String> = []

    package static var platform: String {
        #if os(macOS)
        "macos"
        #else
        "ios"
        #endif
    }

    package static func passes(gpuFamily: Int) -> Bool { passed.contains("\(platform)-\(gpuFamily)") }
}
