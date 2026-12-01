import SwiftUI

/// A full-screen, one-shot particle effect over the timeline (Interactive Messages, ADR-0028, M23-4): fireworks, firecrackers,
/// confetti or rising hearts, drawn in one `Canvas` per frame (GPU-light, no views per particle), at most `duration`, never
/// hit-testable. The caller doesn't show it with Reduce Motion (ARCHITECTURE §7, §11).
public struct EffectPlayer: View {
    public enum Style: Sendable, Equatable { case heart, celebration, fireworks, firecrackers }

    public static let duration: TimeInterval = 2.8

    private let style: Style
    private let seed: UInt64
    private let onFinished: () -> Void
    @State private var start = Date()

    /// `seed` makes the pattern repeatable (the same event looks the same); `onFinished` runs once the effect is over.
    public init(style: Style, seed: UInt64, onFinished: @escaping () -> Void) {
        self.style = style
        self.seed = seed
        self.onFinished = onFinished
    }

    public var body: some View {
        TimelineView(.animation) { context in
            let elapsed = context.date.timeIntervalSince(start)
            Canvas { canvas, size in
                let particles = Self.particles(style, seed: seed, in: size)
                for particle in particles { particle.draw(in: &canvas, at: elapsed) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .seconds(Self.duration))  // best-effort: a cancelled effect just ends
            onFinished()
        }
    }

    // MARK: Particles

    struct Particle {
        enum Shape { case dot(CGFloat), confetti(CGSize), glyph(String, CGFloat), flash(CGFloat) }
        let shape: Shape
        let color: Color
        let origin: CGPoint
        let velocity: CGVector
        let gravity: CGFloat
        let delay: TimeInterval
        let life: TimeInterval
        let spin: Double

        func draw(in canvas: inout GraphicsContext, at time: TimeInterval) {
            let age = time - delay
            guard age >= 0, age <= life else { return }
            let progress = age / life
            let point = CGPoint(x: origin.x + velocity.dx * age, y: origin.y + velocity.dy * age + 0.5 * gravity * age * age)
            var context = canvas
            context.opacity = progress < 0.7 ? 1 : max(0, (1 - progress) / 0.3)
            switch shape {
            case .dot(let radius):
                context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
            case .confetti(let size):
                context.translateBy(x: point.x, y: point.y)
                context.rotate(by: .radians(spin * age))
                context.fill(Path(CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)), with: .color(color))
            case .glyph(let text, let pointSize):
                context.draw(Text(text).font(.system(size: pointSize)), at: point)
            case .flash(let radius):
                let grown = radius * CGFloat(0.4 + progress)
                context.fill(Path(ellipseIn: CGRect(x: point.x - grown, y: point.y - grown, width: grown * 2, height: grown * 2)),
                             with: .radialGradient(Gradient(colors: [color, color.opacity(0)]), center: point, startRadius: 0, endRadius: grown))
            }
        }
    }

    private static let palette: [Color] = [.red, .orange, .yellow, .green, .mint, .cyan, .blue, .purple, .pink]

    static func particles(_ style: Style, seed: UInt64, in size: CGSize) -> [Particle] {
        var random = SplitMix(seed: seed)
        func unit() -> CGFloat { CGFloat(random.next() % 10_000) / 10_000 }
        let width = max(size.width, 1), height = max(size.height, 1)
        var result: [Particle] = []
        switch style {
        case .fireworks:
            for burst in 0..<4 {
                let center = CGPoint(x: width * (0.2 + 0.6 * unit()), y: height * (0.15 + 0.35 * unit()))
                let color = palette[Int(random.next() % UInt64(palette.count))]
                let delay = Double(burst) * 0.45
                result.append(Particle(shape: .flash(46), color: color, origin: center, velocity: .zero, gravity: 0, delay: delay, life: 0.35, spin: 0))
                for index in 0..<36 {
                    let angle = Double(index) / 36 * 2 * .pi + Double(unit()) * 0.2
                    let speed = 120 + 90 * unit()
                    result.append(Particle(shape: .dot(2.6), color: color, origin: center,
                                           velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 90,
                                           delay: delay, life: 1.3, spin: 0))
                }
            }
        case .firecrackers:
            for pop in 0..<14 {
                let center = CGPoint(x: width * (0.1 + 0.8 * unit()), y: height * (0.55 + 0.35 * unit()))
                let delay = Double(pop) * 0.13 + Double(unit()) * 0.08
                result.append(Particle(shape: .flash(30), color: .yellow, origin: center, velocity: .zero, gravity: 0, delay: delay, life: 0.22, spin: 0))
                for _ in 0..<10 {
                    let angle = Double(unit()) * 2 * .pi
                    let speed = 80 + 120 * unit()
                    result.append(Particle(shape: .dot(1.8), color: unit() < 0.5 ? .red : .orange, origin: center,
                                           velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 60), gravity: 260,
                                           delay: delay, life: 0.7, spin: 0))
                }
            }
        case .celebration:
            for _ in 0..<90 {
                let origin = CGPoint(x: width * unit(), y: -20 - 120 * unit())
                result.append(Particle(shape: .confetti(CGSize(width: 6 + 4 * unit(), height: 10 + 6 * unit())),
                                       color: palette[Int(random.next() % UInt64(palette.count))], origin: origin,
                                       velocity: CGVector(dx: -40 + 80 * unit(), dy: 140 + 120 * unit()), gravity: 60,
                                       delay: Double(unit()) * 0.6, life: 2.2, spin: -6 + 12 * Double(unit())))
            }
        case .heart:
            for _ in 0..<24 {
                let origin = CGPoint(x: width * (0.1 + 0.8 * unit()), y: height + 30)
                result.append(Particle(shape: .glyph("❤️", 22 + 18 * unit()), color: .red, origin: origin,  // l10n:exempt: an emoji drawn as a particle
                                       velocity: CGVector(dx: -20 + 40 * unit(), dy: -(height * 0.45 + 120 * unit())), gravity: 40,
                                       delay: Double(unit()) * 0.9, life: 1.8, spin: 0))
            }
        }
        return result
    }
}

/// A small, fast, seedable generator, so an event's effect looks the same each time.
struct SplitMix: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
