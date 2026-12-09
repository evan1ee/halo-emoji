#if canImport(CoreHaptics) && os(iOS)
import CoreHaptics
import QuartzCore
import HaloFXCore

/// The engine's physical haptics: merges explicit tactile choreography (`script.haptics`) with cue-derived tactile beats
/// (`script.cues`) into one synchronized CoreHaptics pattern started on the exact frame as picture and sound.
/// Supports crisp transients, weighty thuds, rising continuous crescendos (`CHHapticParameterCurve`), delicate flutter bursts,
/// and organic breathing swells so every effect delivers bespoke physical feedback without ever feeling muddy or nagging.
@MainActor
package final class EffectHapticsEngine {
    package nonisolated static let spacing = 0.08
    package nonisolated static let fastSpacing = 0.045
    package nonisolated static let limit = 28

    private let engine: CHHapticEngine
    private let player: any CHHapticAdvancedPatternPlayer
    private let scale: Float
    /// Called once if the haptic server stops or resets mid-show. The pattern is dropped (no resume); the rest plays on.
    package var onStopped: (() -> Void)?
    package private(set) var isStopped = false

    /// Ready to `play(atHost:)`, or nil without haptic hardware (the simulator, iPad) or when the pattern is empty.
    /// `scale` (0…1) is the resolved haptic intensity, applied to every event's intensity.
    package init?(script: EffectScript, scale: Double = 1) {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        let scale = Float(min(max(scale, 0), 1))
        let (events, curves) = Self.patternComponents(for: script, scale: scale)
        guard scale > 0, !events.isEmpty,
              let engine = try? CHHapticEngine(),
              let pattern = try? CHHapticPattern(events: events, parameterCurves: curves),
              let player = try? engine.makeAdvancedPlayer(with: pattern)
        else { return nil }
        engine.isAutoShutdownEnabled = true
        engine.playsHapticsOnly = true
        do { try engine.start() } catch { return nil }
        self.engine = engine
        self.player = player
        self.scale = scale
        engine.stoppedHandler = { [weak self] _ in Task { @MainActor in self?.systemStopped() } }
        engine.resetHandler = { [weak self] in Task { @MainActor in self?.systemStopped() } }
    }

    private func systemStopped() {
        guard !isStopped else { return }
        isStopped = true
        onStopped?()
    }

    /// Starts so the first event lands at host time `host` (the experience clock's start).
    package func play(atHost host: Double) {
        guard !isStopped else { return }
        let delay = max(0, host - CACurrentMediaTime())
        try? player.start(atTime: delay > 0.002 ? engine.currentTime + delay : CHHapticTimeImmediate)
    }

    /// Starts now (callers without a shared experience clock, such as the lucky wheel).
    package func play() { play(atHost: CACurrentMediaTime()) }

    package func pause() { try? player.pause(atTime: CHHapticTimeImmediate) }

    package func resume() {
        guard !isStopped else { return }
        try? player.resume(atTime: CHHapticTimeImmediate)
    }

    /// An interaction's tap, now (one transient, at the resolved scale).
    package func playLive(intensity: Double, sharpness: Double) {
        guard !isStopped else { return }
        let event = CHHapticEvent(eventType: .hapticTransient, parameters: [
            .init(parameterID: .hapticIntensity, value: Float(min(max(intensity, 0.05), 1)) * scale),
            .init(parameterID: .hapticSharpness, value: Float(min(max(sharpness, 0), 1))),
        ], relativeTime: 0)
        guard let pattern = try? CHHapticPattern(events: [event], parameters: []),
              let tap = try? engine.makePlayer(with: pattern)
        else { return }
        try? tap.start(atTime: CHHapticTimeImmediate)
    }

    package func stop() {
        isStopped = true
        try? player.stop(atTime: CHHapticTimeImmediate)
        engine.stop()
    }

    package nonisolated static func events(for script: EffectScript) -> [CHHapticEvent] {
        patternComponents(for: script).events
    }

    package nonisolated static func events(_ cues: [EffectScript.Cue]) -> [CHHapticEvent] {
        var dummy = EffectScript()
        dummy.cues = cues
        return patternComponents(for: dummy).events
    }

    nonisolated private static func patternComponents(for script: EffectScript, scale: Float = 1) -> (events: [CHHapticEvent], curves: [CHHapticParameterCurve]) {
        var events: [CHHapticEvent] = []
        var curves: [CHHapticParameterCurve] = []
        var transientTimes: [Double] = []
        var taps = 0
        func hasNearbyTransient(_ t: Double, gap: Double) -> Bool {
            transientTimes.contains { abs($0 - t) < gap }
        }

        // 1. Explicit bespoke haptic choreography (swells, flutters, pulses, custom taps & thuds).
        for h in script.haptics.sorted(by: { $0.time < $1.time }) where taps < limit {
            let intensity = Float(min(max(h.intensity, 0.05), 1))
            let sharpness = Float(min(max(h.sharpness, 0), 1))
            switch h.kind {
            case .tap:
                guard !hasNearbyTransient(h.time, gap: fastSpacing) else { continue }
                transientTimes.append(h.time)
                taps += 1
                events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                    .init(parameterID: .hapticIntensity, value: intensity),
                    .init(parameterID: .hapticSharpness, value: sharpness),
                ], relativeTime: h.time))
            case .thud:
                guard !hasNearbyTransient(h.time, gap: fastSpacing) else { continue }
                transientTimes.append(h.time)
                taps += 1
                events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                    .init(parameterID: .hapticIntensity, value: intensity),
                    .init(parameterID: .hapticSharpness, value: sharpness),
                ], relativeTime: h.time))
                let dur = max(0.08, h.duration)
                events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    .init(parameterID: .hapticIntensity, value: intensity * 0.55),
                    .init(parameterID: .hapticSharpness, value: max(0.05, sharpness * 0.35)),
                    .init(parameterID: .decayTime, value: Float(dur)),
                    .init(parameterID: .sustained, value: 0),
                ], relativeTime: h.time + 0.01, duration: dur))
            case .swell:
                let dur = max(0.14, h.duration)
                taps += 1
                events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    .init(parameterID: .hapticIntensity, value: intensity),
                    .init(parameterID: .hapticSharpness, value: sharpness),
                    .init(parameterID: .attackTime, value: Float(dur * 0.65)),
                    .init(parameterID: .decayTime, value: Float(dur * 0.35)),
                    .init(parameterID: .sustained, value: 0),
                ], relativeTime: h.time, duration: dur))
                curves.append(CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
                    .init(relativeTime: 0, value: 0.18),
                    .init(relativeTime: dur * 0.72, value: 1.0),
                    .init(relativeTime: dur, value: 0.08),
                ], relativeTime: h.time))
            case .pulse:
                let dur = max(0.12, h.duration)
                taps += 1
                events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    .init(parameterID: .hapticIntensity, value: intensity),
                    .init(parameterID: .hapticSharpness, value: sharpness),
                    .init(parameterID: .attackTime, value: Float(dur * 0.32)),
                    .init(parameterID: .decayTime, value: Float(dur * 0.68)),
                    .init(parameterID: .sustained, value: 0),
                ], relativeTime: h.time, duration: dur))
            case .flutter:
                let steps = max(2, min(5, Int(round(h.duration / 0.075))))
                let stepDt = max(fastSpacing, h.duration / Double(steps))
                for idx in 0..<steps where taps < limit {
                    let t = h.time + Double(idx) * stepDt
                    guard !hasNearbyTransient(t, gap: fastSpacing) else { continue }
                    transientTimes.append(t)
                    taps += 1
                    let taper = Float(1.0 - 0.35 * Double(idx) / Double(max(1, steps - 1)))
                    events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                        .init(parameterID: .hapticIntensity, value: max(0.08, intensity * taper)),
                        .init(parameterID: .hapticSharpness, value: sharpness),
                    ], relativeTime: t))
                }
            }
        }

        // 2. Cue-synchronized tactile beats (when not already covered closely by an explicit haptic event).
        for cue in script.cues where taps < limit {
            guard let shape = cueShape(cue) else { continue }
            let minGap = shape.intensity > 0.78 ? fastSpacing : spacing
            guard !hasNearbyTransient(cue.time, gap: minGap) else { continue }
            transientTimes.append(cue.time)
            taps += 1
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                .init(parameterID: .hapticIntensity, value: Float(min(1, shape.intensity))),
                .init(parameterID: .hapticSharpness, value: Float(shape.sharpness)),
            ], relativeTime: cue.time))
            if shape.rumble > 0 {
                events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    .init(parameterID: .hapticIntensity, value: Float(min(1, shape.intensity * 0.48))),
                    .init(parameterID: .hapticSharpness, value: Float(max(0.08, shape.sharpness * 0.25))),
                    .init(parameterID: .decayTime, value: Float(shape.rumble)),
                    .init(parameterID: .sustained, value: 0),
                ], relativeTime: cue.time + 0.01, duration: shape.rumble))
            }
        }
        events.sort { $0.relativeTime < $1.relativeTime }
        if scale < 1 {
            for event in events {
                for parameter in event.eventParameters where parameter.parameterID == .hapticIntensity { parameter.value *= scale }
            }
        }
        return (events, curves)
    }

    nonisolated private static func cueShape(_ cue: EffectScript.Cue) -> (intensity: Double, sharpness: Double, rumble: Double)? {
        switch cue.kind {
        case .boom: return (0.55 + 0.42 * cue.intensity, 0.28, cue.intensity > 0.85 ? 0.2 : 0.12)
        case .bang: return (1.0, 0.45, 0.22)
        case .pop: return (0.28 + 0.34 * cue.intensity, 0.86, 0)
        case .cannon: return (0.65 * cue.intensity + 0.22, 0.55, 0.09)
        case .heartbeat: return (0.78 * cue.intensity, cue.pitch > 1.05 ? 0.26 : 0.13, 0)
        case .swoosh: return (0.16 + 0.26 * cue.intensity, 0.58, 0)
        case .squeeze: return (0.32 + 0.36 * cue.intensity, 0.08, 0.55)
        case .thunder: return (0.55 + 0.42 * cue.intensity, 0.2, 0.42)
        case .zap: return (0.52 + 0.42 * cue.intensity, 0.96, 0)
        case .clap: return (0.6 + 0.4 * cue.intensity, 0.78, 0)
        case .boing: return (0.22 + 0.24 * cue.intensity, 0.32, 0)
        case .fanfare: return (0.48 + 0.42 * cue.intensity, 0.52, 0.16)
        case .clink: return (0.26 + 0.26 * cue.intensity, 0.94, 0)
        case .drumroll: return (0.38 + 0.38 * cue.intensity, 0.82, 0.28)
        case .arcade: return (0.4 + 0.35 * cue.intensity, 0.85, 0)
        case .bell: return (0.34 + 0.3 * cue.intensity, 0.72, 0.18)
        case .fire: return (0.26 + 0.3 * cue.intensity, 0.24, 0.28)
        case .ice: return (0.3 + 0.36 * cue.intensity, 0.96, 0)
        case .vortex: return (0.36 + 0.36 * cue.intensity, 0.18, 0.48)
        case .applause: return (0.28 + 0.32 * cue.intensity, 0.65, 0.22)
        case .bubblePop: return (0.18 + 0.22 * cue.intensity, 0.8, 0)
        case .sparklePing: return (0.16 + 0.22 * cue.intensity, 0.92, 0)
        case .honk: return (0.32 + 0.32 * cue.intensity, 0.45, 0.12)
        case .glitch: return (0.36 + 0.36 * cue.intensity, 0.98, 0)
        case .gong: return (0.38 + 0.32 * cue.intensity, 0.16, 0.44)
        case .bassDrop: return (0.72 + 0.28 * cue.intensity, 0.16, 0.34)
        case .kissPop: return (0.28 + 0.28 * cue.intensity, 0.82, 0)
        case .snip: return (0.42 + 0.32 * cue.intensity, 0.95, 0)
        case .lockClick: return (0.55 + 0.38 * cue.intensity, 0.92, 0.06)
        case .steamHiss: return (0.26 + 0.28 * cue.intensity, 0.35, 0.24)
        case .corkPop: return (0.52 + 0.4 * cue.intensity, 0.88, 0.08)
        case .laughChime: return (0.24 + 0.26 * cue.intensity, 0.74, 0)
        case .roar: return (0.55 + 0.4 * cue.intensity, 0.18, 0.48)
        case .discoBeat: return (0.46 + 0.34 * cue.intensity, 0.42, 0.14)
        case .cameraSnap: return (0.38 + 0.34 * cue.intensity, 0.95, 0)
        case .launch, .whistle, .crackle, .chime, .shimmer, .breeze, .fizz, .rain, .lullaby, .siren,
             .harp, .splash, .windChime, .notePluck, .padSwell, .flutter, .crystalChoir:
            return nil
        }
    }
}
#endif
