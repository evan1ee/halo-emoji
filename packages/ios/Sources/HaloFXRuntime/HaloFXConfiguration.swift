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
        /// The engine's choice: Canvas until the Metal path passes its device timing gate (ROADMAP M6), then Metal where
        /// the device has it and the show's soft layers are all ones it draws.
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

    /// Whether a show should try the Metal layer under this configuration (availability and coverage are checked after).
    package var prefersMetal: Bool {
        switch renderer {
        case .metal: true
        case .canvas, .automatic: false
        }
    }
}
