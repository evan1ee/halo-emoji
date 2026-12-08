#if os(iOS)
import AVFoundation
import CoreHaptics

/// Cheap reads of what the system allows now, for preference resolution (no session or engine is created here).
enum AVAudioSessionProbe {
    @MainActor static var otherAudioPlaying: Bool { AVAudioSession.sharedInstance().isOtherAudioPlaying }
}

enum HapticsProbe {
    static var supported: Bool { CHHapticEngine.capabilitiesForHardware().supportsHaptics }
}
#endif
