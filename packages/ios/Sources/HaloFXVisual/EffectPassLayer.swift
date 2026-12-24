import SwiftUI
import HaloFXCore
import HaloFXDraw

/// The compiled pass shaders (`Shaders/EffectPasses.metal`).
package enum EffectShaders {
    package static var library: ShaderLibrary { .bundle(.module) }

    /// Whether the compiled pass shaders ship in this build. Without them every pass is fitted away (pass limit 0) and
    /// identity passes leave their drawn substitutes.
    /// The bundle holding this module's compiled `default.metallib`.
    package static let bundle: Bundle = .module

    package static let isAvailable: Bool = Bundle.module.url(forResource: "default", withExtension: "metallib") != nil

    /// Compiles the shader of every pass stage `passes` use, ahead of the show, so the first frame neither stalls nor
    /// draws without its pass. SwiftUI caches by function and argument types, so one compile per stage covers every pass.
    package static func precompile(_ passes: [EffectPass], size: CGSize) async {
        var done: Set<String> = []
        for pass in passes where isAvailable && done.insert("\(pass.kind.stage)").inserted {
            let t = pass.start
            switch pass.kind.stage {
            case .color:
                _ = try? await ColorSlot.shader(pass, at: t).compile(as: .colorEffect)  // best-effort: SwiftUI compiles it on first use instead
            case .distort:
                _ = try? await DistortSlot.shader(pass, at: t).compile(as: .distortionEffect)  // best-effort: SwiftUI compiles it on first use instead
            case .generateBehind, .generateFront:
                _ = try? await generatorShader(pass, at: t, size: size).compile(as: .colorEffect)  // best-effort: SwiftUI compiles it on first use instead
            case .light:
                break  // drawn by EffectRenderer, no shader
            }
        }
    }

    package static func generatorShader(_ pass: EffectPass, at time: Double, size: CGSize) -> Shader {
        library.haloGenerate(
            .float(pass.kind.shaderIndex), .float2(pass.center(at: time)), .float(pass.radius.value(at: time)),
            .float(pass.strength.value(at: time)), .float(pass.width), .float(time), .float(pass.seed),
            .color(color(pass.colorA)), .color(color(pass.colorB)), .float2(size))
    }

    package static func color(_ c: SIMD4<Float>) -> Color {
        Color(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z), opacity: Double(c.w))
    }
}

/// Wraps the effect's Canvas in its Light & Surface passes at script time `time`: generated fog and sky behind it, rings in
/// front (added light), then colour passes and up to three distortions over the whole stack. With no active pass every
/// modifier is disabled and the view is exactly the Canvas, so effects without passes render as before.
package struct EffectPassLayer<Content: View>: View {
    package let passes: [EffectPass]
    package let time: Double
    package let size: CGSize
    /// The show's camera rig, over everything including the passes; nil leaves the view tree as it was.
    package let camera: EffectScript.Camera?
    @ViewBuilder package let content: Content

    /// The memberwise initializer, at `package` access (a synthesized one is never more than `internal`).
    package init(passes: [EffectPass], time: Double, size: CGSize, camera: EffectScript.Camera? = nil, @ViewBuilder content: () -> Content) {
        self.passes = passes
        self.time = time
        self.size = size
        self.camera = camera
        self.content = content()
    }

    /// Whether `passes` include colour or distortion passes, which wrap the content in SwiftUI shader effects. A platform
    /// view (the Metal surface) cannot be drawn inside one, so the player draws such shows on Canvas.
    package nonisolated static func wrapsContent(_ passes: [EffectPass]) -> Bool {
        passes.contains { $0.target == .effect && ($0.kind.stage == .color || $0.kind.stage == .distort) }
    }

    package var body: some View {
        if let camera {
            passed.modifier(EffectCameraSlot(camera: camera, time: time, size: size))
        } else {
            passed
        }
    }

    @ViewBuilder
    private var passed: some View {
        if Self.wrapsContent(passes) {
            stack.modifier(ColorSlot(pass: colors.first, time: time))
                .modifier(DistortSlot(pass: distorts.first, time: time))
                .modifier(DistortSlot(pass: distorts.dropFirst().first, time: time))
                .modifier(DistortSlot(pass: distorts.dropFirst(2).first, time: time))
        } else {
            // Fixed for the whole show (it depends on the script, not the time), so the tree never changes shape mid-show.
            stack
        }
    }

    private var active: [EffectPass] {
        let live = passes.filter { $0.target == .effect && $0.isActive(at: time) }
        guard let parallax = EffectScript.Parallax(camera, at: time, size: size) else { return live }
        return live.map { parallax.placed($0, at: time) }
    }
    private var colors: [EffectPass] { active.filter { $0.kind.stage == .color } }
    private var distorts: [EffectPass] { active.filter { $0.kind.stage == .distort } }

    private var stack: some View {
        let active = active
        let behind = active.filter { $0.kind.stage == .generateBehind }
        let front = active.filter { $0.kind.stage == .generateFront }
        return ZStack {
            ForEach(Array(behind.enumerated()), id: \.offset) { _, pass in generator(pass) }
            content
            ForEach(Array(front.enumerated()), id: \.offset) { _, pass in generator(pass).blendMode(.plusLighter) }
        }
    }

    private func generator(_ pass: EffectPass) -> some View {
        Rectangle()
            .fill(.white)
            .colorEffect(EffectShaders.generatorShader(pass, at: time, size: size))
            .allowsHitTesting(false)
    }
}

/// One distortion slot: a fixed modifier that is disabled when it has no pass, so the view tree keeps its shape.
package struct DistortSlot: ViewModifier {
    package let pass: EffectPass?
    package let time: Double

    package func body(content: Content) -> some View {
        content.distortionEffect(Self.shader(pass, at: time), maxSampleOffset: Self.offset(pass, at: time), isEnabled: pass != nil)
    }

    package static func shader(_ pass: EffectPass?, at time: Double) -> Shader {
        guard let pass else { return EffectShaders.library.haloDistort(.float(0), .float2(CGPoint.zero), .float(0), .float(0), .float(1), .float(0), .float(0)) }
        return EffectShaders.library.haloDistort(
            .float(pass.kind.shaderIndex), .float2(pass.center(at: time)), .float(pass.radius.value(at: time)),
            .float(pass.strength.value(at: time)), .float(pass.width), .float(time), .float(pass.seed))
    }

    package static func offset(_ pass: EffectPass?, at time: Double) -> CGSize {
        let m = pass?.maxSampleOffset(at: time) ?? 0
        return CGSize(width: m, height: m)
    }
}

/// One colour slot (tint or dissolve), disabled without a pass.
package struct ColorSlot: ViewModifier {
    package let pass: EffectPass?
    package let time: Double

    package func body(content: Content) -> some View {
        content.colorEffect(Self.shader(pass, at: time), isEnabled: pass != nil)
    }

    package static func shader(_ pass: EffectPass?, at time: Double) -> Shader {
        EffectShaders.library.haloColor(
            .float(pass?.kind.shaderIndex ?? 0), .float(pass?.strength.value(at: time) ?? 0), .float(pass?.width ?? 24),
            .float(pass?.seed ?? 0), .color(EffectShaders.color(pass?.colorA ?? [1, 1, 1, 1])))
    }
}

/// The host hook: lets the screen behind an effect (the timeline) carry the effect's distortion passes that target it.
/// `EffectPlayer` publishes its show here; the host applies `effectScreenPasses(_:)` to its content. Tier 2 and up only
/// (`EffectScript.fitPasses` retargets timeline passes to the effect layer below that).
@MainActor @Observable
public final class EffectScreenPassSource {
    package struct Running {
        package var passes: [EffectPass]
        package var playback: EffectPlayback
        package var start: Date
    }

    package var running: Running?

    public init() {}

    package func publish(_ script: EffectScript, start: Date) {
        let passes = script.passes.filter { $0.target == .timeline && $0.kind.stage == .distort }
        running = passes.isEmpty ? nil : Running(passes: passes, playback: EffectPlayback(script), start: start)
    }

    package func clear() { running = nil }
}

extension EnvironmentValues {
    /// The source an `EffectPlayer` publishes timeline-targeted passes to; nil where no host has opted in.
    @Entry public var effectScreenPassSource: EffectScreenPassSource?
}

private struct EffectScreenPasses: ViewModifier {
    package let source: EffectScreenPassSource

    package func body(content: Content) -> some View {
        // One TimelineView always, paused while nothing runs, so the host's view identity (and its scroll position) never
        // changes when a show starts or ends.
        let running = source.running
        TimelineView(AnimationTimelineSchedule(paused: running == nil)) { context in
            let t = running.map { $0.playback.frame(at: context.date.timeIntervalSince($0.start)).time } ?? 0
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
