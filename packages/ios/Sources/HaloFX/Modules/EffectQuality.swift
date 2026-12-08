import Foundation
#if canImport(Metal)
import Metal
#endif

/// Quality tiers ([iOS Rendering Strategy §3](docs/effects/cinematic/HALO_IOS_CINEMATIC_RENDERING_STRATEGY.md)). A tier is
/// resolved once per show, from the device and its state, and stored in the script, so a show never changes tier mid-play.
public enum EffectTier: Int, Sendable, Comparable, CaseIterable {
    /// Tier 1: broad compatibility; at most one pass, on the effect layer.
    case mobile = 1
    /// Tier 2: up to two passes, layer-sampling passes, the timeline host hook.
    case high = 2
    /// Tier 3: up to three passes and native (baked compute) extensions.
    case experimental = 3

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// Light & Surface passes a show may run at this tier.
    var passLimit: Int { rawValue }

    /// Whether passes may target the timeline behind the effect (the host hook).
    var allowsHostHook: Bool { self >= .high }

    /// The budget at this tier: the standard budget scaled ×0.6 / ×1.0 / ×1.4 (soft fill ×0.6 / ×1.0 / ×1.2).
    var budget: EffectBudget {
        let base = EffectBudget.standard
        let (particles, soft): (Double, Double) = switch self {
        case .mobile: (0.6, 0.6)
        case .high: (1.0, 1.0)
        case .experimental: (1.4, 1.2)
        }
        return EffectBudget(peakParticles: Int(Double(base.peakParticles) * particles), peakSoftFill: base.peakSoftFill * soft,
                            trackSamples: Int(Double(base.trackSamples) * particles))
    }
}

/// What decides a tier, as plain values so the policy is testable without a device.
public struct EffectDeviceFacts: Sendable, Equatable {
    /// The highest Apple GPU family supported (7 = A14, 8 = A15/A16, 9 = A17 Pro/A18); 0 when unknown.
    public var gpuFamily: Int
    /// 0 nominal, 1 fair, 2 serious, 3 critical (`ProcessInfo.ThermalState`).
    public var thermal: Int
    public var lowPower: Bool

    public init(gpuFamily: Int, thermal: Int, lowPower: Bool) {
        self.gpuFamily = gpuFamily
        self.thermal = thermal
        self.lowPower = lowPower
    }

    /// This device, now.
    public static var current: Self {
        let info = ProcessInfo.processInfo
        let thermal = switch info.thermalState {
        case .nominal: 0
        case .fair: 1
        case .serious: 2
        case .critical: 3
        @unknown default: 2
        }
        return Self(gpuFamily: Self.detectedGPUFamily, thermal: thermal, lowPower: info.isLowPowerModeEnabled)
    }

    private static let detectedGPUFamily: Int = {
        #if canImport(Metal)
        guard let device = MTLCreateSystemDefaultDevice() else { return 0 }
        let families: [(MTLGPUFamily, Int)] = [(.apple9, 9), (.apple8, 8), (.apple7, 7), (.apple6, 6)]
        return families.first { device.supportsFamily($0.0) }?.1 ?? 0
        #else
        return 0
        #endif
    }()
}

enum EffectQuality {
    /// GPU family sets the ceiling; heat and Low Power lower it. `nil` means play no show (critical heat): the caller falls
    /// back as for Reduce Motion.
    static func tier(for facts: EffectDeviceFacts) -> EffectTier? {
        guard facts.thermal < 3 else { return nil }
        var tier: EffectTier = facts.gpuFamily >= 9 ? .experimental : facts.gpuFamily >= 7 ? .high : .mobile
        if facts.lowPower || facts.thermal >= 2 { tier = .mobile }
        if facts.thermal == 1, let lower = EffectTier(rawValue: tier.rawValue - 1) { tier = lower }
        return tier
    }
}
