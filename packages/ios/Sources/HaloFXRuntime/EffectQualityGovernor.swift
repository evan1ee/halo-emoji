import Foundation
import HaloFXVisual

/// What a quality level asks of the renderers (ADR-0020). Render-time only: the plan never changes, so time, sound and
/// haptics are untouched, and a frame stays `f(plan, t)`.
public struct EffectQualitySettings: Sendable, Equatable {
    /// Frames per second the show is drawn at.
    public var frameRate: Int
    /// Whether Light & Surface passes that are not the effect's identity (`EffectPass.identity`) run.
    public var optionalPasses: Bool
    /// Resolution of the Metal layer, as a fraction of its usual one, which is the screen's up to 2 pixels a point (Canvas draws
    /// at full resolution). Above 1 on a phone that can afford its whole 3x screen (`EffectQualityGovernor.sharp`).
    public var renderScale: Double
    /// Share of thinnable particles (`EffectScript.thinnedInLowPower`) drawn, chosen by the Low Power index hash.
    public var density: Double

    public static let full = EffectQualitySettings(frameRate: 60, optionalPasses: true, renderScale: 1, density: 1)
}

/// The quality governor of ADR-0020 as a pure state machine over (frame work samples, thermal state, time), so it is
/// tested without a device. The runtime feeds it each drawn frame's work time and the thermal state, tells it when a show
/// starts and ends, and draws with `settings`.
///
/// - **Overload** is the rolling p95 of frame work over the current rung's budget (120 FPS: 4 ms, 60: 8 ms, 30: 16 ms)
///   continuously for `overloadSeconds`; each one steps down one rung, mid-show if need be. Single slow frames never do.
/// - **Ladder:** 120 (when opted in) → L0 at 60 → L1 (30 FPS, optional passes off, Metal at ×0.75) → L2 (thinnable
///   particles ×0.7) → L3 (Metal at ×0.5, thinnable ×0.5). Never reduced: shapes, colours, timing, beats, text, sound,
///   haptics, non-thinnable particles.
/// - **Thermal:** `serious` puts the ladder at L2 at once. (`critical` plays no effects; that rule is the session's.)
/// - **Recovery:** one rung up after `recoverySeconds` of stable conditions (while playing, p95 under 70 % of the higher
///   rung's budget; thermal nominal or fair throughout), applied only when a show starts, so a show never visibly improves
///   halfway. An overload within `relapseSeconds` of a recovery doubles the next recovery window, up to `maxRecoverySeconds`.
/// - **Sharp:** at the top of the ladder, a show whose p95 leaves room for `sharpCost` times the work earns the next one the
///   screen's full resolution (`sharpScale`), if the phone is cool. An overload takes that back first, before any rung.
///
/// By decision (ADR-0020 amendment), resolution steps apply to Metal only and L2 has no simulation reduction: the renderer
/// draws closed-form shapes, and fields are evaluated in the plan, which never depends on the level.
public struct EffectQualityGovernor: Sendable, Equatable {
    public enum Rung: Int, Sendable, Comparable, CaseIterable {
        /// L0 at 120 FPS, only when the app opts in.
        case high
        case l0, l1, l2, l3

        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

        /// Frame work budget in milliseconds at this rung's frame rate.
        public var budget: Double {
            switch self {
            case .high: 4
            case .l0: 8
            case .l1, .l2, .l3: 16
            }
        }

        public var settings: EffectQualitySettings {
            switch self {
            case .high: EffectQualitySettings(frameRate: 120, optionalPasses: true, renderScale: 1, density: 1)
            case .l0: .full
            case .l1: EffectQualitySettings(frameRate: 30, optionalPasses: false, renderScale: 0.75, density: 1)
            case .l2: EffectQualitySettings(frameRate: 30, optionalPasses: false, renderScale: 0.75, density: 0.7)
            case .l3: EffectQualitySettings(frameRate: 30, optionalPasses: false, renderScale: 0.5, density: 0.5)
            }
        }
    }

    public static let overloadSeconds = 2.0
    public static let recoverySeconds = 10.0
    public static let relapseSeconds = 30.0
    public static let maxRecoverySeconds = 60.0
    /// Recovery needs p95 under this share of the higher rung's budget.
    public static let headroom = 0.7
    /// Full resolution on a 3x screen: 1.5 times the usual 2 pixels a point, so 2.25 times the pixels.
    public static let sharpScale = 1.5
    public static let sharpCost = sharpScale * sharpScale
    /// After full resolution overloaded, it is not tried again for this long.
    public static let sharpRetrySeconds = 60.0
    /// Samples in the rolling window (half a second at 60 FPS).
    public static let window = 30

    /// The best rung this engine may reach: `.high` when the app opted in to 120 FPS.
    public let top: Rung
    public private(set) var rung: Rung
    public private(set) var thermal = 0
    /// Whether shows are drawn at the screen's full resolution now.
    public private(set) var sharp = false
    /// Steps taken, for aggregate telemetry (ADR-0020): down and up.
    public private(set) var stepsDown = 0
    public private(set) var stepsUp = 0
    /// Frames recorded, and the highest rolling p95 seen (ms), for telemetry and device runs.
    public private(set) var framesRecorded = 0
    public private(set) var peakP95 = 0.0
    /// The slowest single frame (ms) and how many frames took longer than one 60 FPS refresh (`hitchMilliseconds`):
    /// a first-use stall shows here even when it is too short-lived to move the rolling p95.
    public private(set) var worstFrame = 0.0
    public private(set) var hitches = 0
    /// One refresh at 60 FPS, in milliseconds.
    public static let hitchMilliseconds = 1000.0 / 60.0

    private var stats = EffectFrameStats(capacity: Self.window)
    private var overloadSince: Double?
    private var stableSince: Double?
    private var recoveryWindow = Self.recoverySeconds
    private var lastRecovery: Double?
    /// The highest rolling p95 over a full window of this show, and of the last one that ended.
    private var showP95: Double?
    private var lastShowP95: Double?
    private var sharpAfter = -Double.infinity

    public init(highFrameRate: Bool = false) {
        top = highFrameRate ? .high : .l0
        rung = top
    }

    public var settings: EffectQualitySettings {
        var settings = rung.settings
        if sharp { settings.renderScale = Self.sharpScale }
        return settings
    }

    /// One drawn frame's work time (CPU encode and GPU where measured), at monotonic time `now` in seconds.
    @discardableResult
    public mutating func record(frameMilliseconds: Double, at now: Double) -> Bool {
        guard frameMilliseconds.isFinite, frameMilliseconds >= 0 else { return false }
        stats.record(frameMilliseconds)
        framesRecorded += 1
        worstFrame = max(worstFrame, frameMilliseconds)
        if frameMilliseconds > Self.hitchMilliseconds { hitches += 1 }
        guard stats.samples.count >= Self.window / 2, let p95 = stats.p95 else { return false }
        peakP95 = max(peakP95, p95)
        if stats.samples.count >= Self.window { showP95 = max(showP95 ?? 0, p95) }
        if p95 > rung.budget {
            stableSince = nil
            let since = overloadSince ?? now
            overloadSince = since
            if now - since >= Self.overloadSeconds { return stepDown(at: now) }
        } else {
            overloadSince = nil
            if let higher = Rung(rawValue: rung.rawValue - 1), higher >= top, p95 < higher.budget * Self.headroom, thermal <= 1 {
                if stableSince == nil { stableSince = now }
            } else if rung != top {
                stableSince = nil
            }
        }
        return false
    }

    /// The system thermal state (0 nominal … 3 critical). `serious` applies L2 at once.
    @discardableResult
    public mutating func thermal(_ state: Int, at now: Double) -> Bool {
        thermal = state
        guard state >= 2 else { return false }
        stableSince = nil
        sharp = false
        guard rung < .l2 else { return false }
        rung = .l2
        stepsDown += 1
        reset()
        return true
    }

    /// A show starts: an earned recovery, or full resolution, is applied now, never mid-show.
    @discardableResult
    public mutating func showStarted(at now: Double) -> Bool {
        let was = sharp
        if sharp {
            sharp = thermal == 0
        } else if rung == top, thermal == 0, now >= sharpAfter, let p95 = lastShowP95 {
            sharp = p95 * Self.sharpCost <= rung.budget * Self.headroom
        }
        lastShowP95 = nil
        return recovered(at: now) || sharp != was
    }

    private mutating func recovered(at now: Double) -> Bool {
        guard rung > top, thermal <= 1, overloadSince == nil else { return false }
        guard let since = stableSince, now - since >= recoveryWindow else { return false }
        rung = Rung(rawValue: rung.rawValue - 1) ?? top
        stepsUp += 1
        lastRecovery = now
        stats.reset()
        stableSince = rung > top ? now : nil
        return true
    }

    /// A show ends: an overload still pending is dropped, and the idle time from here counts as stable (no overload
    /// pending), if the thermal state allows.
    public mutating func showEnded(at now: Double) {
        overloadSince = nil
        stats.reset()
        (lastShowP95, showP95) = (showP95, nil)
        if rung > top, thermal <= 1, stableSince == nil { stableSince = now }
    }

    private mutating func stepDown(at now: Double) -> Bool {
        if sharp {
            sharp = false
            sharpAfter = now + Self.sharpRetrySeconds
            stepsDown += 1
            reset()
            return true
        }
        guard rung < .l3 else {
            overloadSince = nil
            return false
        }
        rung = Rung(rawValue: rung.rawValue + 1) ?? .l3
        stepsDown += 1
        if let lastRecovery, now - lastRecovery < Self.relapseSeconds {
            recoveryWindow = min(recoveryWindow * 2, Self.maxRecoverySeconds)
        } else {
            recoveryWindow = Self.recoverySeconds
        }
        reset()
        return true
    }

    private mutating func reset() {
        overloadSince = nil
        stableSince = nil
        showP95 = nil
        stats.reset()
    }
}
