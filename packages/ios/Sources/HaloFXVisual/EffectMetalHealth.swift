/// Whether the compositor should keep drawing a show. A frame that cannot be drawn is not a reason by itself (a skip under
/// load is normal), but a run of GPU errors, a long run with no frame reaching the screen, or (with `fallsBackOverBudget`)
/// a run of frames over the GPU budget hands the rest of the show to Canvas (ADR-0039). Decided once per show: a declined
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
