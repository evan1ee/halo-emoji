import SwiftUI

/// The compiled pass shaders (`Shaders/EffectPasses.metal`).
enum EffectShaders {
    static var library: ShaderLibrary { .bundle(.module) }

    /// Whether the compiled pass shaders ship in this build. Without them every pass is fitted away (pass limit 0) and
    /// identity passes leave their drawn substitutes.
    static let isAvailable: Bool = Bundle.module.url(forResource: "default", withExtension: "metallib") != nil

    static func color(_ c: SIMD4<Float>) -> Color {
        Color(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z), opacity: Double(c.w))
    }
}

/// Wraps the effect's Canvas in its Light & Surface passes at script time `time`: generated fog and sky behind it, rings in
/// front (added light), then colour passes and up to three distortions over the whole stack. With no active pass every
/// modifier is disabled and the view is exactly the Canvas, so effects without passes render as before.
struct EffectPassLayer<Content: View>: View {
    let passes: [EffectPass]
    let time: Double
    let size: CGSize
    @ViewBuilder let content: Content

    var body: some View {
        let active = passes.filter { $0.target == .effect && $0.isActive(at: time) }
        let behind = active.filter { $0.kind.stage == .generateBehind }
        let front = active.filter { $0.kind.stage == .generateFront }
        let colors = active.filter { $0.kind.stage == .color }
        let distorts = active.filter { $0.kind.stage == .distort }
        ZStack {
            ForEach(Array(behind.enumerated()), id: \.offset) { _, pass in generator(pass) }
            content
            ForEach(Array(front.enumerated()), id: \.offset) { _, pass in generator(pass).blendMode(.plusLighter) }
        }
        .modifier(ColorSlot(pass: colors.first, time: time))
        .modifier(DistortSlot(pass: distorts.first, time: time))
        .modifier(DistortSlot(pass: distorts.dropFirst().first, time: time))
        .modifier(DistortSlot(pass: distorts.dropFirst(2).first, time: time))
    }

    private func generator(_ pass: EffectPass) -> some View {
        Rectangle()
            .fill(.white)
            .colorEffect(EffectShaders.library.haloGenerate(
                .float(pass.kind.shaderIndex), .float2(pass.center), .float(pass.radius.value(at: time)),
                .float(pass.strength.value(at: time)), .float(pass.width), .float(time), .float(pass.seed),
                .color(EffectShaders.color(pass.colorA)), .color(EffectShaders.color(pass.colorB)), .float2(size)))
            .allowsHitTesting(false)
    }
}

/// One distortion slot: a fixed modifier that is disabled when it has no pass, so the view tree keeps its shape.
struct DistortSlot: ViewModifier {
    let pass: EffectPass?
    let time: Double

    func body(content: Content) -> some View {
        content.distortionEffect(Self.shader(pass, at: time), maxSampleOffset: Self.offset(pass, at: time), isEnabled: pass != nil)
    }

    static func shader(_ pass: EffectPass?, at time: Double) -> Shader {
        guard let pass else { return EffectShaders.library.haloDistort(.float(0), .float2(CGPoint.zero), .float(0), .float(0), .float(1), .float(0), .float(0)) }
        return EffectShaders.library.haloDistort(
            .float(pass.kind.shaderIndex), .float2(pass.center), .float(pass.radius.value(at: time)),
            .float(pass.strength.value(at: time)), .float(pass.width), .float(time), .float(pass.seed))
    }

    static func offset(_ pass: EffectPass?, at time: Double) -> CGSize {
        let m = pass?.maxSampleOffset(at: time) ?? 0
        return CGSize(width: m, height: m)
    }
}

/// One colour slot (tint or dissolve), disabled without a pass.
struct ColorSlot: ViewModifier {
    let pass: EffectPass?
    let time: Double

    func body(content: Content) -> some View {
        let shader = EffectShaders.library.haloColor(
            .float(pass?.kind.shaderIndex ?? 0), .float(pass?.strength.value(at: time) ?? 0), .float(pass?.width ?? 24),
            .float(pass?.seed ?? 0), .color(EffectShaders.color(pass?.colorA ?? [1, 1, 1, 1])))
        content.colorEffect(shader, isEnabled: pass != nil)
    }
}

/// The host hook: lets the screen behind an effect (the timeline) carry the effect's distortion passes that target it.
/// `EffectPlayer` publishes its show here; the host applies `effectScreenPasses(_:)` to its content. Tier 2 and up only
/// (`EffectScript.fitPasses` retargets timeline passes to the effect layer below that).
@MainActor @Observable
public final class EffectScreenPassSource {
    struct Running {
        var passes: [EffectPass]
        var timeline: EffectTimeline
        var start: Date
    }

    var running: Running?

    public init() {}

    func publish(_ script: EffectScript, start: Date) {
        let passes = script.passes.filter { $0.target == .timeline && $0.kind.stage == .distort }
        running = passes.isEmpty ? nil : Running(passes: passes, timeline: script.timeline, start: start)
    }

    func clear() { running = nil }
}

extension EnvironmentValues {
    /// The source an `EffectPlayer` publishes timeline-targeted passes to; nil where no host has opted in.
    @Entry public var effectScreenPassSource: EffectScreenPassSource?
}

private struct EffectScreenPasses: ViewModifier {
    let source: EffectScreenPassSource

    func body(content: Content) -> some View {
        // One TimelineView always, paused while nothing runs, so the host's view identity (and its scroll position) never
        // changes when a show starts or ends.
        let running = source.running
        TimelineView(AnimationTimelineSchedule(paused: running == nil)) { context in
            let t = running.map { $0.timeline.scriptTime(at: context.date.timeIntervalSince($0.start)) } ?? 0
            let active = running?.passes.first { $0.isActive(at: t) }
            content.modifier(DistortSlot(pass: active, time: t))
        }
    }
}

extension View {
    /// Opts this view (the timeline) in to effect passes that target the screen behind an effect, and provides the source
    /// effect players publish to. Without a running timeline pass it adds a disabled modifier only.
    public func effectScreenPasses(_ source: EffectScreenPassSource) -> some View {
        modifier(EffectScreenPasses(source: source)).environment(\.effectScreenPassSource, source)
    }
}
