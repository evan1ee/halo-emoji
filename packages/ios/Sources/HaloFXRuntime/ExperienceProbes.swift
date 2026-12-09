#if os(iOS)
import AVFoundation
import HaloFXAudio
import HaloFXCore
import HaloFXHaptics
import HaloFXLibrary
import HaloFXVisual
import CoreHaptics

/// Cheap reads of what the system allows now, for preference resolution (no session or engine is created here).
package enum AVAudioSessionProbe {
    @MainActor package static var otherAudioPlaying: Bool { AVAudioSession.sharedInstance().isOtherAudioPlaying }
}

package enum HapticsProbe {
    package static var supported: Bool { CHHapticEngine.capabilitiesForHardware().supportsHaptics }
}
#endif
