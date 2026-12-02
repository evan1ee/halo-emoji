import SwiftUI

/// A full-screen, one-shot celebration over the timeline (Interactive Messages, ADR-0028, D157): fireworks with rockets,
/// trails and several shell types, firecracker strings with paper and smoke, confetti cannons, rising hearts with a
/// heartbeat. Each show is worked out once from `seed` (`EffectScript`), so every device that plays the same message plays
/// the same show, and its picture, sound (`EffectSound`) and haptics (`EffectHaptics`) start together from the same cues.
///
/// Cost: the script is built off the main thread; each frame is one `Canvas` drawn asynchronously with closed-form motion (no
/// views or state per particle); the show stops itself after at most `maximumDuration`; Low Power Mode thins the particles.
/// Never hit-testable. The caller doesn't show it with Reduce Motion (ARCHITECTURE §7, §11).
public struct EffectPlayer: View {
    public enum Style: Sendable, Equatable { case heart, celebration, fireworks, firecrackers }

    nonisolated public static let maximumDuration: TimeInterval = 5

    private let style: Style
    private let seed: UInt64
    private let feedback: Bool
    private let onFinished: () -> Void
    @State private var show: Show?

    private struct Show {
        let script: EffectScript
        let start: Date
    }

    /// `seed` makes the show repeatable; `feedback` false keeps it silent and still (tests, previews); `onFinished` runs once
    /// it is over.
    public init(style: Style, seed: UInt64, feedback: Bool = true, onFinished: @escaping () -> Void) {
        self.style = style
        self.seed = seed
        self.feedback = feedback
        self.onFinished = onFinished
    }

    public var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let show {
                    TimelineView(.animation) { timeline in
                        Canvas(rendersAsynchronously: true) { context, size in
                            Self.draw(show.script, at: timeline.date.timeIntervalSince(show.start), in: &context, size: size)
                        }
                    }
                }
            }
            .task { await run(size: geometry.size) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func run(size: CGSize) async {
        let style = style, seed = seed
        let density = ProcessInfo.processInfo.isLowPowerModeEnabled ? 0.55 : 1
        let script = await Self.build(style: style, seed: seed, size: size, density: density)
        #if os(iOS)
        let sound = feedback ? await EffectSound(script: script) : nil
        let haptics = feedback ? EffectHaptics(script: script) : nil
        #endif
        if !Task.isCancelled {
            show = Show(script: script, start: .now)
            #if os(iOS)
            sound?.play()
            haptics?.play()
            #endif
            try? await Task.sleep(for: .seconds(script.duration))  // best-effort: a cancelled show just ends
        }
        onFinished()
        #if os(iOS)
        haptics?.stop()
        // Let the last echo ring out after the picture ends, even though this view is going away.
        if let sound {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                sound.stop()
            }
        }
        #endif
    }

    /// Builds the script off the main thread (a few hundred particles: well under a frame, but never on the main actor).
    @concurrent nonisolated private static func build(style: Style, seed: UInt64, size: CGSize, density: Double) async -> EffectScript {
        EffectScript(style: style, seed: seed, size: size, density: density)
    }

    // MARK: Drawing

    static func draw(_ script: EffectScript, at time: TimeInterval, in context: inout GraphicsContext, size: CGSize) {
        for flash in script.flashes {
            let age = time - flash.time
            guard age >= 0, age < flash.life else { continue }
            let strength = flash.strength * (1 - age / flash.life)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(flash.color.opacity(strength)))
        }
        for particle in script.back { drawSmoke(particle, at: time, in: context) }
        var light = context
        light.blendMode = .plusLighter
        for (index, particle) in script.light.enumerated() { drawLight(particle, index: index, at: time, in: light) }
        let glyphs = script.glyphs.map { context.resolve(Text($0).font(.system(size: 64))) }
        for particle in script.front { drawFront(particle, glyphs: glyphs, at: time, in: context) }
    }

    private static func drawSmoke(_ particle: EffectScript.Particle, at time: TimeInterval, in context: GraphicsContext) {
        let age = time - particle.delay
        guard age >= 0, age <= particle.life else { return }
        let progress = age / particle.life
        let center = particle.position(at: age)
        let radius = particle.size * (0.4 + 1.2 * progress)
        let alpha = 0.3 * (1 - progress) * min(1, age / 0.1)
        context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                     with: .radialGradient(Gradient(colors: [particle.color.opacity(alpha), particle.color.opacity(0)]),
                                           center: center, startRadius: 0, endRadius: radius))
    }

    private static func drawLight(_ particle: EffectScript.Particle, index: Int, at time: TimeInterval, in context: GraphicsContext) {
        let age = time - particle.delay
        guard age >= 0, age <= particle.life else { return }
        let progress = age / particle.life
        let head = particle.position(at: age)
        if particle.kind == .flash {
            let radius = particle.size * (0.35 + 0.9 * progress)
            let alpha = 1 - progress
            context.fill(Path(ellipseIn: CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2)),
                         with: .radialGradient(Gradient(colors: [.white.opacity(alpha), particle.color.opacity(alpha * 0.6), particle.color.opacity(0)]),
                                               center: head, startRadius: 0, endRadius: radius))
            return
        }
        var alpha = progress < 0.6 ? 1 : (1 - progress) / 0.4
        if particle.twinkle, progress > 0.4 {
            let tick = UInt32(truncatingIfNeeded: Int(time * 22))
            let hash = (UInt32(truncatingIfNeeded: index) &* 0x9E37_79B1) ^ (tick &* 0x85EB_CA77)
            if (hash >> 7) & 3 == 0 { alpha *= 0.12 }
        }
        let hot = age < 0.07
        let color = hot ? Color.white : particle.color
        if particle.trail > 0 {
            let tail = particle.position(at: max(0, age - particle.trail))
            let middle = particle.position(at: max(0, age - particle.trail * 0.4))
            var far = Path(); far.move(to: tail); far.addLine(to: middle)
            var near = Path(); near.move(to: middle); near.addLine(to: head)
            context.stroke(far, with: .color(particle.color.opacity(alpha * 0.28)),
                           style: StrokeStyle(lineWidth: particle.size * 1.1, lineCap: .round))
            context.stroke(near, with: .color(particle.color.opacity(alpha * 0.65)),
                           style: StrokeStyle(lineWidth: particle.size * 1.5, lineCap: .round))
        }
        let radius = particle.size * (hot ? 1.7 : 1)
        context.fill(Path(ellipseIn: CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2)),
                     with: .color(color.opacity(alpha)))
        if particle.kind == .comet {
            let glow = particle.size * 3.4
            context.fill(Path(ellipseIn: CGRect(x: head.x - glow, y: head.y - glow, width: glow * 2, height: glow * 2)),
                         with: .color(particle.color.opacity(alpha * 0.22)))
        }
    }

    private static func drawFront(_ particle: EffectScript.Particle, glyphs: [GraphicsContext.ResolvedText], at time: TimeInterval,
                                  in context: GraphicsContext) {
        let age = time - particle.delay
        guard age >= 0, age <= particle.life else { return }
        let progress = age / particle.life
        let point = particle.position(at: age)
        var local = context
        local.translateBy(x: point.x, y: point.y)
        switch particle.kind {
        case .glyph:
            guard !glyphs.isEmpty else { return }
            let late: Double = min(1, age / 0.25) - 1
            let eased: Double = 1 + 2.2 * late * late * late + 1.2 * late * late  // ease out with a little overshoot
            var scale: Double = particle.size / 64 * eased
            for beat in particle.beats {
                let since = age - beat
                if since >= 0, since < 0.2 { scale *= 1 + 0.2 * sin(since / 0.2 * .pi) }
            }
            local.opacity = progress < 0.7 ? 1 : (1 - progress) / 0.3
            local.scaleBy(x: scale, y: scale)
            local.draw(glyphs[min(Int(particle.trail), glyphs.count - 1)], at: .zero)
        default:
            let turn = cos(particle.flip * age * 2 * .pi + particle.phase)
            local.rotate(by: .radians(particle.spin * age + particle.phase))
            local.scaleBy(x: 1, y: max(abs(turn), 0.12))
            local.opacity = (progress < 0.75 ? 1 : (1 - progress) / 0.25) * (turn < 0 ? 0.7 : 1)
            let side = particle.size
            let shape: Path = switch Int(particle.trail) {
            case 1: Path(ellipseIn: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
            case 2: Path(roundedRect: CGRect(x: -side * 0.2, y: -side * 1.6, width: side * 0.4, height: side * 3.2), cornerRadius: side * 0.2)
            default: Path(CGRect(x: -side / 2, y: -side * 0.75, width: side, height: side * 1.5))
            }
            local.fill(shape, with: .color(particle.color))
        }
    }
}
