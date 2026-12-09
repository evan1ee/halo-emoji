import Foundation
import HaloFXAudio
import HaloFXCore
import HaloFXHaptics
import HaloFXLibrary
import HaloFXVisual

/// Reading the device is runtime code: the core only takes the facts as values (ADR-0015, MIGRATION_PLAN §4.1).
extension EffectDeviceFacts {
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

    /// From the shared Metal context, so the effects system has one device ([GPU architecture](docs/effects/gpu/HALO_GPU_SHARED_METAL_RESOURCE_ARCHITECTURE.md)).
    private static var detectedGPUFamily: Int { EffectGPU.shared?.gpuFamily ?? 0 }
}
