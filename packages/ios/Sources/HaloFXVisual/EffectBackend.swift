import Foundation
import HaloFXCore

/// Which backend draws a show. One decision, shared by `EffectPlayer`, the profiler and the render CLI, so what is measured
/// and recorded is what plays.
package enum EffectBackend: String, Sendable, CaseIterable {
    /// `EffectMetalCompositor`: the whole frame on the GPU.
    case compositor
    /// `EffectMetalRenderer` for the soft layers, Canvas for the rest.
    case softFill
    /// `EffectRenderer` in a `Canvas`, inside `EffectPassLayer`.
    case canvas

    /// The best backend that draws all of `script` with `passes` (already fitted to the quality level). Canvas draws every
    /// show, so a kind a GPU path has no shape for is never drawn as something else.
    package static func pick(_ script: EffectScript, passes: [EffectPass], allowsMetal: Bool,
                             compositorAvailable: Bool, softFillAvailable: Bool) -> Self {
        guard allowsMetal else { return .canvas }
        if compositorAvailable, coversWholeFrame(script, passes: passes) { return .compositor }
        if softFillAvailable, EffectFramePlan.coversSoftLayers(of: script), !wrapsContent(passes) { return .softFill }
        return .canvas
    }

    /// Whether the compositor has a shape for every particle of `script`.
    package static func coversWholeFrame(_ script: EffectScript, passes: [EffectPass]) -> Bool {
        // The message is a Canvas above the compositor, which a colour or distortion pass could not reach.
        if !script.textParticles.isEmpty, wrapsContent(passes) { return false }
        return [script.back, script.light, script.front].allSatisfy { $0.allSatisfy { isComposited($0, glyphs: script.glyphs) } }
    }

    /// The kinds the compositor draws: every kind but clip-art emblems and lettering glyphs (emoji glyphs are textured
    /// quads; rays, beams, arcs and ribbons are gradient polygons; orbs, butterflies, balloons and notes are figure outlines).
    package static func isComposited(_ particle: EffectScript.Particle, glyphs: [String] = []) -> Bool {
        if particle.material?.isElemental == true { return true }
        switch particle.kind {
        case .emblem: return false
        case .glyph:
            guard !glyphs.isEmpty else { return false }
            return GlyphSprite.isEmoji(glyphs[min(max(Int(particle.trail), 0), glyphs.count - 1)])
        default: return true
        }
    }

    private static func wrapsContent(_ passes: [EffectPass]) -> Bool {
        passes.contains { $0.target == .effect && ($0.kind.stage == .color || $0.kind.stage == .distort) }
    }
}

extension EffectScript.Particle.Material {
    /// The Phase 3 materials that draw the whole particle themselves, whatever its kind.
    package var isElemental: Bool {
        switch self {
        case .volumetricFire, .plasmaRing, .causticWater, .iceCrystal, .lightShaft: true
        case .combustion, .ember, .billow, .paper, .foil, .dust, .defocus: false
        }
    }
}

extension EffectScript {
    /// Whether the show has masks, liquid, or a camera that tells near from far.
    package var usesScene: Bool { !masks.isEmpty || !liquids.isEmpty || camera?.parallax != nil }

    /// Whether the show uses a feature the soft-fill plan (`EffectFramePlan`) does not know: a camera, dynamic lights,
    /// emoji fragments, life curves, stretch or an elemental material.
    package var isCinematic: Bool {
        if camera != nil || !pointLights.isEmpty || !emojiFragments.isEmpty || usesScene { return true }
        return [back, light, front].contains { layer in
            layer.contains {
                $0.stretch > 0 || !$0.sizeCurve.isEmpty || !$0.opacityCurve.isEmpty || !$0.colorCurve.isEmpty
                    || $0.material?.isElemental == true
            }
        }
    }
}
