#if canImport(CoreHaptics) && os(iOS)
import CoreHaptics

/// The engine's haptics: the buzz of a show, from the same cues as its sound: a firm tap with a short rumble for
/// each boom and bang, light sharp taps for pops, a soft double beat for hearts, a feather tap for each meteor, a long soft
/// squeeze for a hug, a crack and a long rumble for lightning, a firm clap for a high five, light boings for laughter, a full
/// tap for a fanfare's last note. Kept sparse so it adds to the show without nagging: no two taps closer than `spacing`, at most `limit`
/// of them, nothing for hisses, whistles, crackle, chimes, wind, fizz, rain or lullabies (so calm shows don't buzz at all).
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
            case .thunder: shape = (0.55 + 0.4 * cue.intensity, 0.2, 0.4)
            case .zap: shape = (0.5 + 0.4 * cue.intensity, 0.95, 0)
            case .clap: shape = (0.6 + 0.4 * cue.intensity, 0.75, 0)
            case .boing: shape = (0.2 + 0.2 * cue.intensity, 0.3, 0)
            case .fanfare: shape = (0.5 + 0.4 * cue.intensity, 0.5, 0.15)
            case .clink: shape = (0.25 + 0.25 * cue.intensity, 0.92, 0)
            case .drumroll: shape = (0.35 + 0.35 * cue.intensity, 0.8, 0.25)
            case .arcade: shape = (0.4 + 0.35 * cue.intensity, 0.85, 0)
            case .bell: shape = (0.35 + 0.3 * cue.intensity, 0.72, 0.18)
            case .fire: shape = (0.25 + 0.3 * cue.intensity, 0.25, 0.28)
            case .ice: shape = (0.3 + 0.35 * cue.intensity, 0.95, 0)
            case .vortex: shape = (0.35 + 0.35 * cue.intensity, 0.2, 0.48)
            case .applause: shape = (0.28 + 0.32 * cue.intensity, 0.65, 0.22)
            case .bubblePop: shape = (0.18 + 0.22 * cue.intensity, 0.78, 0)
            case .sparklePing: shape = (0.15 + 0.2 * cue.intensity, 0.9, 0)
            case .honk: shape = (0.32 + 0.32 * cue.intensity, 0.45, 0.12)
            case .glitch: shape = (0.35 + 0.35 * cue.intensity, 0.96, 0)
            case .gong: shape = (0.38 + 0.3 * cue.intensity, 0.18, 0.42)
            case .bassDrop: shape = (0.7 + 0.3 * cue.intensity, 0.18, 0.32)
            case .launch, .whistle, .crackle, .chime, .shimmer, .breeze, .fizz, .rain, .lullaby, .siren,
                 .harp, .splash, .windChime: continue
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
