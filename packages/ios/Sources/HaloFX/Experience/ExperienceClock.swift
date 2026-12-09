import Foundation
#if canImport(QuartzCore)
import QuartzCore
#endif

/// The one clock of an experience ([Multimodal Timeline Design](docs/effects/experience/HALO_MULTIMODAL_TIMELINE_DESIGN.md)).
/// Every modality reads show time from it: the picture each frame, audio and haptics when they are scheduled, interaction
/// when it stamps a gesture. It runs on host time (`CACurrentMediaTime`, monotonic, the same timebase as `AVAudioTime`
/// host time and display-link timestamps), never on the wall clock, so a clock change or NTP step can't jump a show.
///
/// Pausing freezes show time; resuming shifts the origin by the paused span, so nothing downstream needs to know about it.
struct ExperienceClock: Sendable, Equatable {
    /// Host time at which show time is 0.
    private(set) var origin: Double
    /// Host time the clock was paused at, nil while running.
    private(set) var pausedAt: Double?

    init(origin: Double) { self.origin = origin }

    /// Monotonic host time in seconds.
    static func now() -> Double {
        #if canImport(QuartzCore)
        CACurrentMediaTime()
        #else
        Double(DispatchTime.now().uptimeNanoseconds) / 1e9
        #endif
    }

    /// Show time at `host` (frozen while paused). Negative before the start: nothing is drawn or heard yet.
    func showTime(at host: Double = Self.now()) -> Double { (pausedAt ?? host) - origin }

    var isPaused: Bool { pausedAt != nil }

    mutating func pause(at host: Double = Self.now()) {
        guard pausedAt == nil else { return }
        pausedAt = host
    }

    mutating func resume(at host: Double = Self.now()) {
        guard let pausedAt else { return }
        origin += max(0, host - pausedAt)
        self.pausedAt = nil
    }

    /// Host time at which show time `t` happens (for scheduling audio and haptics ahead).
    func hostTime(forShowTime t: Double) -> Double { origin + t }
}
