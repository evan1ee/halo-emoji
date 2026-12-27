import Foundation
import HaloFXAudio
import HaloFXCore
import HaloFXHaptics
import HaloFXLibrary
import HaloFXVisual

/// How an engine instance draws, set by the app in code (D5): no launch arguments, environment variables or defaults are
/// read. Passed to `EffectPlayer`; the public engine API carries it too.
public struct HaloFXConfiguration: Sendable, Equatable {
    /// Whether shows may draw on Metal: the whole-frame compositor, or the soft-fill layer for shows it does not cover.
    public enum Renderer: Sendable, Equatable {
        /// The default: Metal wherever it is available and the compositor draws the whole show, on iOS and macOS; a show
        /// whose Metal frames keep running over the GPU budget is handed to Canvas for the rest of the show (ADR-0039).
        /// Canvas where Metal cannot draw the show.
        case automatic
        /// Always the SwiftUI `Canvas`.
        case canvas
        /// Metal wherever it is available and covers the show, even over the GPU budget (for profiling and tests); it still
        /// falls back to Canvas on GPU errors, stalls or no device.
        case metal
    }

    public var renderer: Renderer
    /// Opt in to 120 FPS on ProMotion displays (ADR-0016): the quality governor's top rung (ADR-0020). The app's Info.plist
    /// must also allow it (`CADisableMinimumFrameDurationOnPhone`). Off: shows run at 60 FPS at most.
    public var highFrameRate: Bool

    public init(renderer: Renderer = .automatic, highFrameRate: Bool = false) {
        self.renderer = renderer
        self.highFrameRate = highFrameRate
    }

    public static let `default` = HaloFXConfiguration()

    /// Whether this configuration lets a show use Metal at all; `EffectBackend` picks which path draws it.
    package var allowsMetal: Bool { renderer != .canvas }

    /// Whether a Metal show over the GPU budget falls back to Canvas (`EffectMetalHealth`, ADR-0039).
    package var metalFallsBackOverBudget: Bool { renderer == .automatic }
}

/// Optional attribution and Trust & Safety moderation policy wired into `HaloFXEngine` (ADR-0022, ADR-0023, ADR-0024).
/// Invalid signatures and blocklist hits are always refused. By default (`requireVerifiedSignature == false`),
/// unsigned and unknown-key recipes remain allowed.
public struct HaloFXIntegrityPolicy: Sendable {
    public var directory: CreatorDirectoryCache?
    public var blocklist: RecipeBlocklistStore?
    public var requireVerifiedSignature: Bool

    public init(
        directory: CreatorDirectoryCache? = nil,
        blocklist: RecipeBlocklistStore? = nil,
        requireVerifiedSignature: Bool = false
    ) {
        self.directory = directory
        self.blocklist = blocklist
        self.requireVerifiedSignature = requireVerifiedSignature
    }
}
