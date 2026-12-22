import Foundation
import HaloFXCore
import HaloFXDraw

/// Rolling frame timings for adaptive quality ([GPU Performance & Profiling Strategy §2–4](docs/effects/gpu/HALO_GPU_PERFORMANCE_AND_PROFILING_STRATEGY.md)).
/// Holds the last `capacity` samples of one measure (frame interval, CPU encode or GPU time, in milliseconds) and answers
/// percentiles and the current over-budget streak, so the adaptive steps can trigger after a run of slow frames rather than
/// on a single spike. A value type: the owner keeps it on one thread.
package struct EffectFrameStats: Sendable, Equatable {
    package let capacity: Int
    package private(set) var samples: [Double] = []
    private var next = 0
    /// Consecutive samples over `budget`, most recent last.
    package private(set) var overBudgetStreak = 0
    package let budget: Double

    package init(capacity: Int = 120, budget: Double = 8) {
        self.capacity = max(1, capacity)
        self.budget = budget
        samples.reserveCapacity(self.capacity)
    }

    package mutating func record(_ milliseconds: Double) {
        guard milliseconds.isFinite, milliseconds >= 0 else { return }
        if samples.count < capacity {
            samples.append(milliseconds)
        } else {
            samples[next] = milliseconds
        }
        next = (next + 1) % capacity
        overBudgetStreak = milliseconds > budget ? overBudgetStreak + 1 : 0
    }

    /// The `p`-th percentile (0…1) by nearest rank, nil before the first sample.
    package func percentile(_ p: Double) -> Double? {
        guard !samples.isEmpty else { return nil }
        let sorted = samples.sorted()
        let rank = Int((min(max(p, 0), 1) * Double(sorted.count)).rounded(.up)) - 1
        return sorted[min(max(rank, 0), sorted.count - 1)]
    }

    /// The most recent sample.
    package var latest: Double? { samples.isEmpty ? nil : samples[(next + capacity - 1) % capacity] }

    package var p50: Double? { percentile(0.5) }
    package var p95: Double? { percentile(0.95) }

    /// True once `frames` samples in a row ran over budget (the in-show adaptive step trigger).
    package func sustainedOverBudget(frames: Int = 6) -> Bool { overBudgetStreak >= frames }

    package mutating func reset() { self = Self(capacity: capacity, budget: budget) }
}
