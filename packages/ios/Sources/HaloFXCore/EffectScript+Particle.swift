#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

// One particle of a show and its closed-form motion: position is a pure function of age.
extension EffectScript {
    /// One drawn thing. Its motion is closed-form (gravity plus air drag), so a frame costs a few multiplications per particle.
    package struct Particle: Sendable {
        package enum Kind: Sendable, CaseIterable {
            /// Light layer (added light): sparks, rocket comets, burst flashes.
            case spark, comet, flash
            /// Front layer: paper confetti and petals, emoji glyphs, balloons, snowflakes, four-point twinkle stars.
            case confetti, glyph, balloon, flake, star
            /// Back layer: drifting smoke, soft coloured glows.
            case smoke, glow
            /// Express shapes. Front: drawn hearts, soap bubbles, butterflies (and bats/feathers/seeds via trail), rain streaks,
            /// expanding rings, comic bursts, crystalline shards, organic flames, musical notes, glowing calligraphic trim-paths,
            /// volumetric 3D spheres/orbs, cinematic lens bokeh, retro pixels, and hexagonal force-field tiles.
            /// Light: lightning bolts (plus any drawn shape rendered additively). Back: sun rays, aurora curtains,
            /// directional light beams, luminous arcs.
            case heart, bubble, butterfly, drop, ring, burst, shard, flame, note
            case stroke, orb, bokeh, pixel, hex
            case bolt
            case ray, ribbon, beam, arc
            /// A drawn symbol (`EffectEmblem`, chosen by `trail`): front or light layer.
            case emblem
            /// A filled blade that opens (`blade`): any layer.
            case blade
            /// A jointed body, worked out in advance (`chain`): back or front layer.
            case chain
        }
        /// Closed-form trajectory model for a particle (defaults to `.ballistic`).
        package enum Motion: Sendable, Equatable {
            case ballistic
            case orbital(center: CGPoint, startRadius: Double, radialVelocity: Double, angularVelocity: Double)
            case homing(target: CGPoint, arcHeight: Double)
            case bounce(floorY: Double, restitution: Double)
            case spring(target: CGPoint, stiffness: Double, damping: Double)
            case figureEight(center: CGPoint, radiusX: Double, radiusY: Double, rate: Double)
            case bezier(control1: CGPoint, control2: CGPoint, target: CGPoint)
            case wave(amplitude: Double, frequency: Double)
            /// Falling-plate glide on top of ballistic drift: a lateral swing, descent fastest at the swing centre.
            case glide(amplitude: Double, rate: Double, lift: Double)
            /// A shared wind gust front on top of ballistic drift: one-sided push sin²(ωt − kx) integrated in closed form.
            case gust(strength: Double, rate: Double, lag: Double)
            /// A path simulated at script-build time by a capability module and replayed here (see `ParticleTrack`).
            case track(ParticleTrack)
        }
        /// Opt-in material. `nil` keeps the original look, so shared kinds (spark, smoke, confetti) only change in the
        /// effects that ask for it. combustion: layered flame. ember: black-body cooling spark. billow: rolling smoke.
        /// paper / foil: flip-angle shading (foil adds a specular glint). dust: lit only inside the script's light cones.
        /// defocus: a near-lens snowflake drawn as a soft blur.
        package enum Material: Sendable, Equatable, CaseIterable {
            case combustion, ember, billow, paper, foil, dust, defocus
            case volumetricFire, plasmaRing, causticWater, iceCrystal, lightShaft
        }
        package var kind: Kind
        package var color: EffectColor
        package var origin: CGPoint
        package var velocity: EffectVector
        package var gravity: Double = 0
        package var drag: Double = 0
        package var delay: Double
        package var life: Double
        package var size: Double
        /// Sparks and drops: seconds of path drawn behind the head. Confetti: 0 rectangle, 1 circle, 2 streamer, 3 petal, 4 leaf.
        /// Glyphs: which glyph. Rays: how many.
        package var trail: Double = 0
        package var twinkle = false
        package var spin: Double = 0
        package var flip: Double = 0
        package var sway: Double = 0
        package var swayRate: Double = 0
        package var phase: Double = 0
        /// Glyphs: when their scale pulses (a heartbeat, a squeeze), seconds after `delay`; empty for none.
        package var beats: [Double] = []
        /// An up-and-down drift like `sway`'s side to side (fireflies, butterflies), at 0.73 × `swayRate`.
        package var bob: Double = 0
        /// Bolts & strokes: the path points in screen coordinates.
        package var points: [CGPoint] = []
        /// Strokes: when it has as many points as `points`, the stroke morphs from `points` to these over its life.
        package var morphTarget: [CGPoint] = []
        /// When true, rotates the drawn shape to face its instantaneous direction of travel (+ `phase` angle offset).
        package var orientToPath = false
        /// A scalar over-life curve keyframe (`t` in 0...1, `value` multiplier).
        package struct CurveKey: Sendable, Equatable {
            package var t: Double
            package var value: Double
            package init(t: Double, value: Double) { (self.t, self.value) = (t, value) }
        }

        /// A color over-life curve keyframe (`t` in 0...1, `color`).
        package struct ColorKey: Sendable, Equatable {
            package var t: Double
            package var color: EffectColor
            package init(t: Double, color: EffectColor) { (self.t, self.color) = (t, color) }
        }

        package var motion: Motion = .ballistic
        package var material: Material?
        /// What kind `.blade` draws.
        package var blade: Blade?
        /// What kind `.chain` draws.
        package var chain: Chain?
        /// Which attractor of its field consumed it, when one did (`visual.capture`); its `life` ends at that moment.
        package var captured: Capture?
        /// The first time it touched each collider, in order (`visual.colliders`).
        package var hits: [Hit] = []
        /// The `EffectScript.masks` entry it is cut to.
        package var maskIndex: Int?
        /// 0 far … 1 near, kept only for a camera that tells them apart.
        package var planeDepth: Double?
        /// The place in its layer of the particle this one repeats (`EffectPlayback`); never in a plan.
        package var copyOf: Int?

        package struct Hit: Sendable, Equatable {
            package var age: Double
            package var point: CGPoint
            /// The event its collider announces, if any.
            package var emits: String?
        }

        package struct Capture: Sendable, Equatable {
            package let attractor: Int
            /// The event its attractor announces, if any.
            package var emits: String?
        }
        /// Velocity-aligned stretch factor (0 = none; >0 elongates fast sparks/debris along instantaneous velocity).
        package var stretch: Double = 0
        /// Optional analytical over-life curves (`[CurveKey]`), evaluated in O(1).
        package var sizeCurve: [CurveKey] = []
        package var opacityCurve: [CurveKey] = []
        package var colorCurve: [ColorKey] = []

        package func sizeMultiplier(at progress: Double) -> Double {
            Self.evalCurve(sizeCurve, at: progress, default: 1.0)
        }

        package func opacityMultiplier(at progress: Double) -> Double {
            Self.evalCurve(opacityCurve, at: progress, default: 1.0)
        }

        package func resolvedColor(at progress: Double) -> EffectColor {
            guard !colorCurve.isEmpty else { return color }
            let u = min(max(progress, 0), 1)
            if u <= colorCurve[0].t { return colorCurve[0].color }
            for i in 0..<(colorCurve.count - 1) {
                let a = colorCurve[i], b = colorCurve[i + 1]
                if u <= b.t {
                    let span = max(b.t - a.t, 1e-6)
                    let f = (u - a.t) / span
                    return EffectColor(
                        red: a.color.red + (b.color.red - a.color.red) * f,
                        green: a.color.green + (b.color.green - a.color.green) * f,
                        blue: a.color.blue + (b.color.blue - a.color.blue) * f,
                        opacity: a.color.opacity + (b.color.opacity - a.color.opacity) * f
                    )
                }
            }
            return colorCurve[colorCurve.count - 1].color
        }

        private static func evalCurve(_ keys: [CurveKey], at progress: Double, default fallback: Double) -> Double {
            guard !keys.isEmpty else { return fallback }
            let u = min(max(progress, 0), 1)
            if u <= keys[0].t { return keys[0].value }
            for i in 0..<(keys.count - 1) {
                let a = keys[i], b = keys[i + 1]
                if u <= b.t {
                    let span = max(b.t - a.t, 1e-6)
                    return a.value + (b.value - a.value) * ((u - a.t) / span)
                }
            }
            return keys[keys.count - 1].value
        }

        package func position(at age: Double) -> CGPoint {
            var x: Double, y: Double
            switch motion {
            case .ballistic:
                if drag < 0.001 {
                    x = origin.x + velocity.dx * age
                    y = origin.y + velocity.dy * age + 0.5 * gravity * age * age
                } else {
                    let reach = (1 - exp(-drag * age)) / drag
                    x = origin.x + velocity.dx * reach
                    y = origin.y + (velocity.dy - gravity / drag) * reach + gravity / drag * age
                }
            case let .orbital(center, startRadius, radialVelocity, angularVelocity):
                if radialVelocity < -25, startRadius > 4 {
                    // Exponential infall with analytical angular-momentum spin-up so inward vortexes tighten smoothly.
                    let k = min(2.2, abs(radialVelocity) / startRadius)
                    let radius = startRadius * exp(-k * age)
                    let spinIntegral = (exp(0.65 * k * age) - 1) / (0.65 * k)
                    let angle = phase + angularVelocity * spinIntegral
                    x = center.x + cos(angle) * radius
                    y = center.y + sin(angle) * radius
                } else {
                    let radius = max(0, startRadius + radialVelocity * age)
                    let angle = phase + angularVelocity * age
                    x = center.x + cos(angle) * radius
                    y = center.y + sin(angle) * radius
                }
            case let .homing(target, arcHeight):
                let t = min(1, max(0, age / max(0.001, life)))
                let u = 1 - pow(1 - t, 3)
                x = origin.x + (target.x - origin.x) * u
                y = origin.y + (target.y - origin.y) * u - sin(u * .pi) * arcHeight
            case let .bounce(floorY, restitution):
                x = origin.x + velocity.dx * age
                if gravity <= 0.001 {
                    y = origin.y + velocity.dy * age
                } else {
                    let y0 = min(origin.y, floorY)
                    let disc = max(0, velocity.dy * velocity.dy - 2 * gravity * (y0 - floorY))
                    let t0 = (-velocity.dy + sqrt(disc)) / gravity
                    if age <= t0 {
                        y = y0 + velocity.dy * age + 0.5 * gravity * age * age
                    } else {
                        let r = min(0.92, max(0, restitution))
                        var v = abs(velocity.dy + gravity * t0) * r
                        var rem = age - t0
                        y = floorY
                        for _ in 0..<6 {
                            let dur = 2 * v / gravity
                            if dur < 0.02 { break }
                            if rem <= dur {
                                y = floorY - v * rem + 0.5 * gravity * rem * rem
                                break
                            }
                            rem -= dur
                            v *= r
                        }
                    }
                }
            case let .spring(target, stiffness, damping):
                let w = max(0.5, stiffness)
                let z = max(0.5, damping)
                let decay = exp(-z * age)
                let factor = 1 - decay * (cos(w * age) + (z / w) * sin(w * age))
                x = origin.x + (target.x - origin.x) * factor
                y = origin.y + (target.y - origin.y) * factor
            case let .figureEight(center, radiusX, radiusY, rate):
                let theta = phase + rate * age
                x = center.x + radiusX * sin(theta)
                y = center.y + radiusY * sin(2 * theta) * 0.5
            case let .bezier(control1, control2, target):
                let t = min(1, max(0, age / max(0.001, life)))
                let mt = 1 - t
                let mt2 = mt * mt
                let t2 = t * t
                x = mt2 * mt * origin.x + 3 * mt2 * t * control1.x + 3 * mt * t2 * control2.x + t2 * t * target.x
                y = mt2 * mt * origin.y + 3 * mt2 * t * control1.y + 3 * mt * t2 * control2.y + t2 * t * target.y
            case let .glide(amplitude, rate, lift):
                (x, y) = ballistic(at: age)
                // vy = v0 + lift·cos 2θ: fastest through the bottom of the swing, near-stall (or a small climb) at each end.
                let w = max(0.05, rate)
                let theta = w * age + phase
                x += amplitude * (sin(theta) - sin(phase))
                y += lift / (2 * w) * (sin(2 * theta) - sin(2 * phase))
            case let .gust(strength, rate, lag):
                (x, y) = ballistic(at: age)
                // ∫ sin²(ωs + φ) ds = s/2 − sin(2(ωs + φ))/(4ω): wind only ever pushes one way, with lulls between gusts.
                let w = max(0.05, rate)
                let phi = -lag * origin.x
                x += strength * (age / 2 - (sin(2 * (w * age + phi)) - sin(2 * phi)) / (4 * w))
            case let .track(track):
                let point = track.point(at: age)
                x = point.x
                y = point.y
            case let .wave(amplitude, frequency):
                if drag < 0.001 {
                    x = origin.x + velocity.dx * age
                    y = origin.y + velocity.dy * age + 0.5 * gravity * age * age
                } else {
                    let reach = (1 - exp(-drag * age)) / drag
                    x = origin.x + velocity.dx * reach
                    y = origin.y + (velocity.dy - gravity / drag) * reach + gravity / drag * age
                }
                let speed = hypot(velocity.dx, velocity.dy)
                let perpX = speed > 0.001 ? -velocity.dy / speed : 0
                let perpY = speed > 0.001 ? velocity.dx / speed : 1
                let offset = amplitude * sin(frequency * age + phase)
                x += perpX * offset
                y += perpY * offset
            }
            if sway != 0 {
                // Dual-harmonic incommensurate sway avoids pendulum regularity while staying closed-form O(1).
                let harmonic = 0.74 * sin(swayRate * age + phase)
                    + 0.26 * sin(swayRate * 1.87 * age + phase * 1.63 + 1.1)
                x += sway * harmonic
            }
            if bob != 0 {
                let rate = swayRate * 0.73
                let harmonic = 0.76 * cos(rate * age + phase)
                    + 0.24 * cos(rate * 1.79 * age + phase * 1.41 + 0.7)
                y += bob * harmonic
            }
            return CGPoint(x: x, y: y)
        }

        private func ballistic(at age: Double) -> (Double, Double) {
            if drag < 0.001 {
                return (origin.x + velocity.dx * age, origin.y + velocity.dy * age + 0.5 * gravity * age * age)
            }
            let reach = (1 - exp(-drag * age)) / drag
            return (origin.x + velocity.dx * reach, origin.y + (velocity.dy - gravity / drag) * reach + gravity / drag * age)
        }

        /// The memberwise initializer, at `package` access (a synthesized one is never more than `internal`).
        package init(
            kind: Kind,
            color: EffectColor,
            origin: CGPoint,
            velocity: EffectVector,
            gravity: Double = 0,
            drag: Double = 0,
            delay: Double,
            life: Double,
            size: Double,
            trail: Double = 0,
            twinkle: Bool = false,
            spin: Double = 0,
            flip: Double = 0,
            sway: Double = 0,
            swayRate: Double = 0,
            phase: Double = 0,
            beats: [Double] = [],
            bob: Double = 0,
            points: [CGPoint] = [],
            morphTarget: [CGPoint] = [],
            orientToPath: Bool = false,
            motion: Motion = .ballistic,
            material: Material? = nil
        ) {
            self.kind = kind
            self.color = color
            self.origin = origin
            self.velocity = velocity
            self.gravity = gravity
            self.drag = drag
            self.delay = delay
            self.life = life
            self.size = size
            self.trail = trail
            self.twinkle = twinkle
            self.spin = spin
            self.flip = flip
            self.sway = sway
            self.swayRate = swayRate
            self.phase = phase
            self.beats = beats
            self.bob = bob
            self.points = points
            self.morphTarget = morphTarget
            self.orientToPath = orientToPath
            self.motion = motion
            self.material = material
        }
    }
}
