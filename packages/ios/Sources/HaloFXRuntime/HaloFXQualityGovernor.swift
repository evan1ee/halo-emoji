import Foundation
import Observation
import Synchronization

/// The engine's quality governor (ADR-0020): one `EffectQualityGovernor` whose state spans shows, fed by the players that
/// draw with it. `HaloFXEngine` owns one; an `EffectPlayer` used on its own shares `shared`, so the state still spans an
/// app's shows. Observable through `settings`, which changes only when the level does (never once per frame).
@MainActor
@Observable
public final class HaloFXQualityGovernor {
    /// The process-wide governor for players created without an engine.
    public static let shared = HaloFXQualityGovernor()

    /// What players draw with now.
    public private(set) var settings: EffectQualitySettings
    @ObservationIgnored public private(set) var state: EffectQualityGovernor

    public init(highFrameRate: Bool = false) {
        state = EffectQualityGovernor(highFrameRate: highFrameRate)
        settings = state.settings
    }

    /// Monotonic seconds (wall-clock jumps never count as time passing).
    public static var now: Double { ProcessInfo.processInfo.systemUptime }

    /// One drawn frame's work. Safe to call while SwiftUI updates a view: a level change is published on the next turn.
    public func record(frameMilliseconds: Double) {
        if state.record(frameMilliseconds: frameMilliseconds, at: Self.now) { publish() }
    }

    public func thermal(_ state: ProcessInfo.ThermalState) {
        if self.state.thermal(state.rawValue, at: Self.now) { publish() }
    }

    public func showStarted() {
        if state.showStarted(at: Self.now) { publish() }
    }

    public func showEnded() { state.showEnded(at: Self.now) }

    private func publish() {
        let next = state.settings
        Task { @MainActor in self.settings = next }
    }
}

/// Collects one frame's work time from the places that draw it (a Canvas closure may run off the main thread; the Metal
/// presenter reports GPU time on the main thread) until the player takes it once per tick.
public final class EffectFrameMeter: Sendable {
    private struct Frame { var canvas = 0.0; var gpu = 0.0; var drawn = false }
    private let frame = Mutex(Frame())

    public init() {}

    /// CPU time spent recording a Canvas frame, in milliseconds.
    public func canvas(_ milliseconds: Double) { frame.withLock { $0.canvas += milliseconds; $0.drawn = true } }

    /// GPU time of the latest presented Metal frame, in milliseconds.
    public func gpu(_ milliseconds: Double) { frame.withLock { $0.gpu = milliseconds; $0.drawn = true } }

    /// The work since the last call (Canvas CPU plus the latest GPU time), nil when nothing was drawn.
    public func take() -> Double? {
        frame.withLock { frame in
            defer { frame = Frame() }
            return frame.drawn ? frame.canvas + frame.gpu : nil
        }
    }

    /// Times `body` as Canvas work.
    public func measure<T>(_ body: () -> T) -> T {
        let start = DispatchTime.now().uptimeNanoseconds
        let result = body()
        canvas(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
        return result
    }
}
