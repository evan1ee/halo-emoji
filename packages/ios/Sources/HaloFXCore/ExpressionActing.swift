#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// How an expression is played with the whole body and face (`emoji.acting`, registry revision 34, ADR-0052): the pose it holds, how that
/// pose moves, the jolt it starts with, and what its cue emoji does. Data per expression; every frame is a function of its age.
package struct ExpressionActing: Sendable, Equatable {
    /// Amounts of bend, bulge and upright squash, as in `CharacterFlex`. Bend above 0 is forward, the way the character faces.
    package struct Body: Sendable, Equatable {
        package var bend = 0.0, bulge = 0.0, squash = 0.0
        init(_ bend: Double, _ bulge: Double, _ squash: Double) { (self.bend, self.bulge, self.squash) = (bend, bulge, squash) }
    }

    /// The rhythm of the moving part.
    package enum Beat: Sendable, Equatable {
        /// To and fro.
        case wave
        /// In and out, one-sided.
        case breath
        /// Two thumps and a rest.
        case heart
        /// Three quick gasps in, one long breath out.
        case sobs
        /// Quick chuckles that die down, then a gulp of air.
        case chuckles
        /// Never the same twice, small and fast.
        case shiver
        /// Still, then a sudden jerk.
        case twitch
    }

    /// Where the cue emoji comes from and what it does.
    package enum Cue: Sendable, Equatable {
        /// Wells up in both eyes in turn and runs down the cheeks.
        case tears
        /// Squirts out of the corners of both eyes in arcs.
        case squirt
        /// Beads on the brow and slides down the side of the face.
        case sweat
        /// Throbs at the temple.
        case temple
        /// Pops up over the head, whichever way up it is.
        case above
        /// Circles the crown.
        case halo
        /// Rises from the top of the head and fades.
        case rise
        /// Twinkles at the edges.
        case glint
        /// Flashes where the blow landed, once.
        case blow
    }

    package var hold: Body
    package var move: Body
    package var beat: Beat
    /// Beats a second.
    package var rate: Double
    /// The jolt at the start, which rings out.
    package var jolt = Body(0, 0, 0)
    package var cue: Cue
    /// The cue emoji when the recipe names none; nil: the expression's own, or none.
    package var emoji: String?

    package static func of(_ kind: ExpressionKind) -> Self {
        switch kind {
        case .happyJoy: .init(hold: .init(0, 0.16, 0), move: .init(0.38, 0.14, 0.08), beat: .wave, rate: 1.6, cue: .glint)
        case .happyExcited: .init(hold: .init(0, 0.12, -0.10), move: .init(0.30, 0.26, 0.16), beat: .wave, rate: 2.6, jolt: .init(0, 0.3, -0.3), cue: .glint)
        case .happyLaughing: .init(hold: .init(-0.24, 0.10, 0), move: .init(0.34, 0.36, 0.26), beat: .chuckles, rate: 1.0, cue: .squirt, emoji: "💧")
        case .angryAngry: .init(hold: .init(0.20, 0.22, 0.02), move: .init(0.08, 0.10, 0.05), beat: .shiver, rate: 7, jolt: .init(0.2, 0.2, 0.1), cue: .temple)
        case .angryFurious: .init(hold: .init(0.10, 0.55, 0.10), move: .init(0.16, 0.24, 0.10), beat: .shiver, rate: 10, jolt: .init(0, 0.35, 0.3), cue: .temple)
        case .angryFrustrated: .init(hold: .init(0.12, -0.10, 0.10), move: .init(0.30, 0.25, 0.28), beat: .twitch, rate: 1.7, cue: .temple)
        case .sadSad: .init(hold: .init(0.36, -0.16, 0.14), move: .init(0.06, 0.05, 0.05), beat: .breath, rate: 0.5, cue: .tears)
        case .sadCrying: .init(hold: .init(0.18, -0.08, 0.12), move: .init(-0.10, 0.18, -0.22), beat: .sobs, rate: 0.9, cue: .tears)
        case .sadDisappointed: .init(hold: .init(0.56, -0.28, 0.26), move: .init(0.05, 0.12, -0.10), beat: .breath, rate: 0.4, jolt: .init(-0.3, 0.3, -0.25), cue: .tears)
        case .surpriseSurprised: .init(hold: .init(-0.06, 0.06, -0.10), move: .init(0.04, 0.05, 0.03), beat: .breath, rate: 1.2, jolt: .init(-0.15, -0.25, -0.5), cue: .above)
        case .surpriseShocked: .init(hold: .init(-0.34, -0.22, -0.16), move: .init(0.08, 0.05, 0.05), beat: .shiver, rate: 9, jolt: .init(-0.5, 0.2, -0.3), cue: .above)
        case .surpriseAmazed: .init(hold: .init(-0.20, 0.10, -0.16), move: .init(-0.05, 0.30, -0.08), beat: .breath, rate: 0.8, cue: .glint)
        case .fearScared: .init(hold: .init(-0.34, -0.70, 0.05), move: .init(0.14, 0.12, 0.08), beat: .shiver, rate: 9, jolt: .init(-0.2, -0.2, -0.3), cue: .sweat)
        case .fearNervous: .init(hold: .init(0, -0.20, 0.04), move: .init(0.30, 0.06, 0.06), beat: .twitch, rate: 1.3, cue: .sweat, emoji: "💧")
        case .loveLoving: .init(hold: .init(0.05, 0.08, 0), move: .init(0.10, 0.42, -0.08), beat: .heart, rate: 1.2, cue: .rise)
        case .loveShy: .init(hold: .init(0.44, -0.14, 0.10), move: .init(-0.20, 0.06, 0), beat: .breath, rate: 0.7, cue: .rise)
        case .loveAffectionate: .init(hold: .init(0.30, 0.16, 0.04), move: .init(0.22, 0.10, 0), beat: .wave, rate: 0.7, cue: .rise)
        case .confusionConfused: .init(hold: .init(0.10, 0, 0), move: .init(0.42, 0, 0.05), beat: .wave, rate: 0.6, cue: .above)
        case .confusionDizzy: .init(hold: .init(0, 0, 0.06), move: .init(0.58, 0.18, 0.12), beat: .wave, rate: 1.1, cue: .halo)
        case .confidenceProud: .init(hold: .init(-0.22, 0.40, -0.18), move: .init(-0.05, 0.16, -0.05), beat: .breath, rate: 0.6, cue: .glint)
        case .confidenceCool: .init(hold: .init(-0.28, 0, 0), move: .init(0.12, 0.05, 0.03), beat: .wave, rate: 0.8, cue: .glint)
        case .confidenceDetermined: .init(hold: .init(0.28, 0.20, 0), move: .init(0.04, 0.14, 0.04), beat: .breath, rate: 1.0, jolt: .init(-0.4, 0, -0.15), cue: .glint)
        case .painHurt: .init(hold: .init(-0.12, -0.10, 0.14), move: .init(0.08, 0, 0.05), beat: .shiver, rate: 6, jolt: .init(-0.7, -0.2, 0.35), cue: .blow)
        case .painStunned: .init(hold: .init(0, -0.10, 0.16), move: .init(0.40, 0.06, 0.05), beat: .wave, rate: 0.7, jolt: .init(-0.4, 0.3, 0.3), cue: .halo)
        case .mischiefPlayful: .init(hold: .init(0, 0.06, -0.04), move: .init(0.40, 0.12, 0.12), beat: .wave, rate: 1.9, cue: .glint)
        case .mischiefTeasing: .init(hold: .init(0.34, 0, -0.05), move: .init(-0.46, 0.10, 0.12), beat: .twitch, rate: 2.2, cue: .glint)
        }
    }

    /// The body at `age` seconds.
    package func body(at age: Double, phase: Double) -> CharacterFlex {
        let (side, depth) = Self.swing(beat, at: age * rate, phase: phase)
        // It swings through its rest while it dies down: about four swings a second.
        let ring = exp(-5 * age) * cos(8 * .pi * age)
        // The pose is taken up quickly, not at once.
        let up = CharacterEase.easeOut.evaluate(min(age / 0.3, 1))
        var out = CharacterFlex()
        out.bend = hold.bend * up + move.bend * side + jolt.bend * ring
        out.bulge = hold.bulge * up + move.bulge * depth + jolt.bulge * ring
        out.squash = hold.squash * up + move.squash * depth + jolt.squash * ring
        return out
    }

    /// The beat at `x` beats: to the side (−1 … 1) and in depth (−1 … 1).
    static func swing(_ beat: Beat, at x: Double, phase: Double) -> (side: Double, depth: Double) {
        let u = x - floor(x)
        func thump(_ at: Double, _ width: Double) -> Double { let d = (u - at) / width; return exp(-d * d) }
        switch beat {
        case .wave: return (sin(2 * .pi * x), cos(4 * .pi * x))
        case .breath: let b = 0.5 - 0.5 * cos(2 * .pi * x); return (b, b)
        case .heart: let b = thump(0.12, 0.07) + 0.65 * thump(0.36, 0.08); return (sin(.pi * x), b)
        case .sobs:
            let gasps = thump(0.08, 0.05) + thump(0.22, 0.05) + thump(0.36, 0.05)
            return (gasps, gasps - 0.6 * thump(0.7, 0.14))
        case .chuckles:
            guard u < 0.72 else { let gulp = sin(.pi * (u - 0.72) / 0.28); return (-0.9 * gulp, -0.7 * gulp) }
            let left = 1 - 0.6 * u / 0.72, shake = sin(2 * .pi * 5 * u / 0.72)
            return (left * abs(shake) * 0.7, left * shake)
        case .shiver:
            let a = 2 * .pi * x
            return (0.6 * sin(a + phase) + 0.4 * sin(1.71 * a), 0.5 * sin(0.83 * a) + 0.5 * sin(1.37 * a + phase))
        case .twitch:
            // Out fast, back slowly; every other one the other way.
            let jerk = u < 0.16 ? CharacterEase.easeOut.evaluate(u / 0.16) : exp(-6 * (u - 0.16))
            return (Int(floor(x)) % 2 == 0 ? jerk : -0.6 * jerk, jerk)
        }
    }

    /// The cue's emoji at `age`, each at a place on the face. Offsets and sizes are in sides of the glyph's square.
    package func cues(_ emoji: String, at age: Double, fade: Double) -> [CharacterOverlayPose] {
        func one(_ part: EmojiPart, _ x: Double, _ y: Double, _ size: Double, turn: Double = 0, _ opacity: Double = 1) -> CharacterOverlayPose {
            .init(emoji: emoji, offsetX: x, offsetY: y, scale: max(size, 0.01), rotation: turn, opacity: min(max(opacity * fade, 0), 1), part: part)
        }
        /// The `n`-th of a stream: how far through its life, once it has begun.
        func life(_ every: Double, after wait: Double) -> Double? {
            let x = (age - wait) / every
            return x < 0 ? nil : x - floor(x)
        }
        switch cue {
        case .tears:
            return [(EmojiPart.eyeLeft, -1.0, 0.0), (.eyeRight, 1.0, 0.45)].compactMap { part, side, wait in
                life(0.9, after: wait).map { u in
                    let swell = min(u / 0.25, 1), fall = max(0, u - 0.25) / 0.75
                    return one(part, side * (0.03 + 0.05 * fall), 0.09 + 0.62 * fall * fall, 0.17 * swell, 1 - max(0, fall - 0.75) * 4)
                }
            }
        case .squirt:
            return [(EmojiPart.eyeLeft, -1.0, 0.0), (.eyeRight, 1.0, 0.0), (.eyeLeft, -1.0, 0.19), (.eyeRight, 1.0, 0.19)].enumerated().compactMap { i, p in
                life(0.38, after: p.2).map { u in
                    let out = 0.14 + (i < 2 ? 0.62 : 0.46) * u, up = -0.30 * u + 0.62 * u * u
                    let heading = atan2(-0.30 + 1.24 * u, i < 2 ? 0.62 : 0.46)
                    // A drop is drawn point up: it flies with its point behind.
                    return one(p.0, p.1 * out, up, 0.20 - 0.05 * u, turn: p.1 * (heading - .pi / 2), min(1, u * 8) * (1 - max(0, u - 0.7) / 0.3))
                }
            }
        case .sweat:
            return life(1.3, after: 0.1).map { u in
                let swell = min(u / 0.3, 1), fall = max(0, u - 0.3) / 0.7
                return [one(.eyeRight, 0.17 + 0.03 * fall, -0.17 + 0.42 * fall * fall, 0.20 * swell, 1 - max(0, fall - 0.75) * 4)]
            } ?? []
        case .temple:
            let throb = pow(max(0, sin(2 * .pi * 2.4 * age)), 2), pop = CharacterEase.outBack.evaluate(min(age / 0.2, 1))
            return [one(.eyeRight, 0.17, -0.21, (0.30 + 0.07 * throb) * pop, turn: 0.10 * sin(2 * .pi * 1.2 * age))]
        case .above:
            let pop = CharacterEase.outBack.evaluate(min(age / 0.22, 1))
            return [one(.top, 0, -0.24 - 0.025 * sin(2 * .pi * 1.3 * age), 0.40 * pop, turn: 0.12 * sin(2 * .pi * 0.9 * age))]
        case .halo:
            return (0..<3).map { i in
                let a = 2 * .pi * (0.75 * age + Double(i) / 3), near = 0.5 + 0.5 * sin(a)
                return one(.top, 0.42 * cos(a), -0.03 + 0.10 * sin(a), 0.27 + 0.13 * near, turn: 0.4 * cos(a), 0.55 + 0.45 * near)
            }
        case .rise:
            return [(0.24, 0.0), (-0.22, 0.4), (0.04, 0.8)].compactMap { x, wait in
                life(1.2, after: wait).map { u in
                    one(.top, x + 0.05 * sin(2 * .pi * u), 0.06 - 0.55 * u, 0.26 * min(u / 0.2, 1), turn: 0.2 * sin(2 * .pi * u + x * 9), 1 - max(0, u - 0.6) / 0.4)
                }
            }
        case .glint:
            return [(EmojiPart.right, 0.02, -0.30, 0.0), (.left, 0.0, -0.18, 0.45)].compactMap { part, x, y, wait in
                life(0.9, after: wait).map { u in one(part, x, y, 0.30 * sin(.pi * u), turn: 0.6 * u, sin(.pi * u)) }
            }
        case .blow:
            guard age < 0.32 else { return [] }
            return [one(.right, -0.02, 0, 0.62 * CharacterEase.outExpo.evaluate(min(age / 0.12, 1)), turn: 0.2, 1 - max(0, age - 0.18) / 0.14)]
        }
    }
}

extension ExpressionLayer {
    /// The emoji drawn beside the character, if any.
    package var cueEmoji: String? {
        overlayEmoji ?? ((acting ?? 0) > 0 ? ExpressionActing.of(kind).emoji : nil) ?? ExpressionLibrary.preset(for: kind).defaultOverlay
    }
}

extension CharacterPose {
    /// A stage on which the square of a character of scale 1 has a side of 1.
    private static let unitStage = CGSize(width: EffectLimits.designWidth / designSide, height: EffectLimits.designWidth / designSide)

    /// The highest point of the artwork as it stands or lies on the stage, taking its outline for an oval.
    private var crown: SIMD2<Double> {
        func at(_ part: EmojiPart) -> SIMD2<Double> { reach(to: part, on: Self.unitStage) }
        let across: SIMD2<Double> = (at(.right) - at(.left)) / 2, up: SIMD2<Double> = (at(.feet) - at(.top)) / 2
        let rise = max(sqrt(across.y * across.y + up.y * up.y), 1e-6)
        return at(.middle) - SIMD2((across.x * across.y + up.x * up.y) / rise, rise)
    }

    /// Puts the cues that name a place on it, now that the pose is known: turned, bent and scaled as the artwork is.
    mutating func pinOverlays() {
        for i in overlays.indices {
            guard let part = overlays[i].part else { continue }
            let mirror = flipX ? -1.0 : 1.0, size = sqrt(max(abs(scaleX * scaleY), 1e-4))
            let there = part == .top ? crown : reach(to: part, on: Self.unitStage)
            let across = there.x + overlays[i].offsetX * size * mirror, down = there.y + overlays[i].offsetY * size
            // Renderers scale an overlay's offset with the character, and mirror it.
            overlays[i].offsetX = across / (max(abs(scaleX), 0.01) * mirror)
            overlays[i].offsetY = down / max(abs(scaleY), 0.01)
            overlays[i].scale *= size
            overlays[i].rotation *= mirror
        }
    }
}
