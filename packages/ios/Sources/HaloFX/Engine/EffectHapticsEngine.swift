#if canImport(CoreHaptics) && os(iOS)
import CoreHaptics

/// The engine's haptics (D157, D158): the buzz of a show, from the same cues as its sound: a firm tap with a short rumble for
/// each boom and bang, light sharp taps for pops, a soft double beat for hearts, a feather tap for each meteor, a long soft
/// squeeze for a hug. Kept sparse so it adds to the show without nagging: no two taps closer than `spacing`, at most `limit`
/// of them, nothing for hisses, whistles, crackle, chimes or wind (so snow and petals don't buzz at all).
@MainActor
final class EffectHapticsEngine {
    nonisolated static let spacing = 0.11
    nonisolated static let limit = 16

    private let engine: CHHapticEngine
    private let player: CHHapticPatternPlayer

    /// Ready to `play()`, or nil without haptic hardware (the simulator, iPad) or when the pattern is empty.
    init?(script: EffectScript) {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        let events = Self.events(script.cues)
        guard !events.isEmpty,
              let engine = try? CHHapticEngine(),
              let pattern = try? CHHapticPattern(events: events, parameters: []),
              let player = try? engine.makePlayer(with: pattern)
        else { return nil }
        engine.isAutoShutdownEnabled = true
        engine.playsHapticsOnly = true
        do { try engine.start() } catch { return nil }
        self.engine = engine
        self.player = player
    }

    func play() { try? player.start(atTime: CHHapticTimeImmediate) }

    func stop() {
        try? player.stop(atTime: CHHapticTimeImmediate)
        engine.stop()
    }

    nonisolated static func events(_ cues: [EffectScript.Cue]) -> [CHHapticEvent] {
        var events: [CHHapticEvent] = []
        var last = -Double.infinity
        var taps = 0
        for cue in cues where taps < limit {
            let shape: (intensity: Double, sharpness: Double, rumble: Double)
            switch cue.kind {
            case .boom: shape = (0.55 + 0.4 * cue.intensity, 0.3, cue.intensity > 0.9 ? 0.18 : 0.1)
            case .bang: shape = (1, 0.45, 0.22)
            case .pop: shape = (0.3 + 0.3 * cue.intensity, 0.85, 0)
            case .cannon: shape = (0.65 * cue.intensity + 0.2, 0.55, 0.08)
            case .heartbeat: shape = (0.75 * cue.intensity, 0.15, 0)
            case .swoosh: shape = (0.15 + 0.25 * cue.intensity, 0.6, 0)
            case .squeeze: shape = (0.3 + 0.35 * cue.intensity, 0.1, 0.55)
            case .launch, .whistle, .crackle, .chime, .shimmer, .breeze: continue
            }
            // Big moments may sit close to the previous tap; small ones keep their distance.
            guard cue.time - last >= (shape.intensity > 0.8 ? 0.06 : spacing) else { continue }
            last = cue.time
            taps += 1
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                .init(parameterID: .hapticIntensity, value: Float(shape.intensity)),
                .init(parameterID: .hapticSharpness, value: Float(shape.sharpness)),
            ], relativeTime: cue.time))
            if shape.rumble > 0 {
                events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    .init(parameterID: .hapticIntensity, value: Float(shape.intensity * 0.45)),
                    .init(parameterID: .hapticSharpness, value: 0.1),
                    .init(parameterID: .decayTime, value: Float(shape.rumble)),
                    .init(parameterID: .sustained, value: 0),
                ], relativeTime: cue.time + 0.01, duration: shape.rumble))
            }
        }
        return events
    }
}
#endif
