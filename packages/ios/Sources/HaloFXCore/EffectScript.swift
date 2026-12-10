import Foundation

/// Everything one show does, worked out once before it starts: the particles to draw, the
/// screen flashes and veil, and the sound and haptic cues. The picture (`EffectRenderer`), the sound (`EffectAudioEngine`) and
/// the buzz (`EffectHapticsEngine`) all read this one script, so they stay in step, and the same effect, seed and intensity
/// give every device the same show (scaled to its screen). Pure and `Sendable`: it is built off the main thread.
///
/// Effects don't build scripts themselves: a choreography in `Library/` composes one on an `EffectStage`, and the engine
/// finishes it here (sorted cues, the time cap, Low Power thinning), so every effect gets the same guarantees.
package struct EffectScript: Sendable {
    /// The small particles Low Power Mode thins (`density` below 1); the others always draw.
    package static let thinnedInLowPower: Set<Particle.Kind> = [.spark, .confetti, .smoke, .flake, .star, .drop, .bubble, .bokeh, .pixel]

    /// Whether the particle at `index` of its layer survives thinning to `density` (0…1): thinnable kinds keep a fixed,
    /// index-hashed share, everything else always stays. Low Power Mode applies it when the script is built; the quality
    /// governor (ADR-0020) applies the same hash at render time, so both thin the same particles.
    package static func keeps(_ kind: Particle.Kind, index: Int, density: Double) -> Bool {
        guard density < 1, thinnedInLowPower.contains(kind) else { return true }
        return Double((UInt64(index) &* 0x9E37_79B9_7F4A_7C15) >> 54) / 1024 < density
    }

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
        package var motion: Motion = .ballistic
        package var material: Material?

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

    /// A volumetric light cone dust can be lit by (`material: .dust`). Angles are radians, screen space; `spin` matches
    /// the beam particle's sweep so the lit region follows a moving beam.
    package struct LightCone: Sendable, Equatable {
        package var origin: CGPoint
        package var angle: Double
        package var spin: Double
        package var spread: Double
        package var reach: Double
        package var start: Double
        package var life: Double

        /// The memberwise initializer, at `package` access (a synthesized one is never more than `internal`).
        package init(
            origin: CGPoint,
            angle: Double,
            spin: Double,
            spread: Double,
            reach: Double,
            start: Double,
            life: Double
        ) {
            self.origin = origin
            self.angle = angle
            self.spin = spin
            self.spread = spread
            self.reach = reach
            self.start = start
            self.life = life
        }
    }

    /// A short full-screen wash of light, for big bursts and bangs.
    package struct Flash: Sendable {
        package var time: Double
        package var color: EffectColor
        package var strength: Double
        package var life: Double

        /// The memberwise initializer, at `package` access (a synthesized one is never more than `internal`).
        package init(
            time: Double,
            color: EffectColor,
            strength: Double,
            life: Double
        ) {
            self.time = time
            self.color = color
            self.strength = strength
            self.life = life
        }
    }

    /// A damped screen-space shake offset for heavy impacts (mic drop, volcano, fist bump, boom).
    package struct Shake: Sendable {
        package var time: Double
        package var amplitude: Double
        package var life: Double
        package var frequency: Double
        package var phase: Double
    }

    /// A radial edge glow / frost / heat / alarm vignette framing the screen borders.
    package struct Vignette: Sendable {
        package var time: Double
        package var color: EffectColor
        package var strength: Double
        package var life: Double
    }

    /// Room/acoustic reverb space for audio rendering so intimate shows feel close and cosmic shows feel vast.
    package enum AcousticSpace: Sendable, Equatable, CaseIterable {
        case intimate, studio, outdoor, cathedral
    }

    /// An explicit physical haptic choreography event, synchronized with picture and sound.
    package struct Haptic: Sendable, Equatable {
        package enum Kind: Sendable, Equatable, CaseIterable {
            case tap, thud, swell, flutter, pulse
        }
        package var time: Double
        package var kind: Kind
        package var intensity: Double
        package var sharpness: Double
        package var duration: Double
    }

    /// A sound (and maybe a buzz) at `time`. `pan` is −1 (left) … 1 (right), from where it happens on screen.
    package struct Cue: Sendable, Equatable {
        package enum Kind: Sendable, Equatable, CaseIterable {
            case launch, whistle, boom, crackle, pop, bang, cannon, chime, heartbeat, shimmer
            /// Continuous motion cues: a meteor's rush, a soft wind, a hug's warm squeeze.
            case swoosh, breeze, squeeze
            /// Express audio cues: thunder, an electric crack, champagne fizz, a clap, a cartoon boing, a brass fanfare,
            /// rain, a music-box lullaby, a glass clink, an alert siren sweep, a snare drumroll, and a retro arcade arpeggio.
            case thunder, zap, fizz, clap, boing, fanfare, rain, lullaby, clink, siren, drumroll, arcade
            /// Craftsmanship audio cues: resonant bell, harp glissando, water splash, hearth fire, crystalline ice,
            /// cosmic vortex, crowd applause, bubble pop, delicate sparkle ping, comic honk, digital glitch, temple gong,
            /// sub-bass drop, and pentatonic wind chimes.
            case bell, harp, splash, fire, ice, vortex, applause, bubblePop, sparklePing, honk, glitch, gong, bassDrop, windChime
            /// Bespoke musical & foley voices: pitched melodic pluck, warm harmonic pad swell, playful kiss pop,
            /// metallic scissor snip, mechanical padlock latch, pressurized steam hiss, hollow bottle cork pop,
            /// bubbly marimba giggle, mythic breath roar, papery wing/page flutter, punchy disco groove beat,
            /// stage spotlight/camera shutter snap, and ethereal glass-harmonica crystal choir.
            case notePluck, padSwell, kissPop, snip, lockClick, steamHiss, corkPop, laughChime, roar, flutter, discoBeat, cameraSnap, crystalChoir
        }
        package var time: Double
        package var kind: Kind
        package var intensity: Double
        package var pan: Double
        package var variation: UInt64
        package var pitch: Double = 1.0
        /// Optional shaping (schema 3): an envelope and a loop. nil plays the voice as synthesised.
        package var shape: Shape?

        package struct Shape: Sendable, Equatable {
            package var attack: Double = 0
            package var release: Double = 0
            /// Repeat the voice until this show time, crossfading each repeat over `crossfade` seconds.
            package var loopUntil: Double?
            package var crossfade: Double = 0.02
        }
    }

    /// One element particle forming an optional message on screen (`EffectTextFormation`, Style A).
    package struct TextParticle: Sendable {
        package var shape: EffectTextFormation.Shape
        package var spawn: EffectTextFormation.Spawn
        package var hold: EffectTextFormation.Hold
        package var disperse: EffectTextFormation.Disperse
        package var color: EffectColor
        package var origin: CGPoint
        package var target: CGPoint
        package var center: CGPoint
        package var delay: Double
        package var assembleDuration: Double
        package var holdEnd: Double
        package var life: Double
        package var size: Double
        package var arcHeight: Double
        package var phase: Double
        package var spin: Double
        package var twinkleRate: Double
        package var disperseVelocity: EffectVector

        package func state(at time: TimeInterval) -> (position: CGPoint, previous: CGPoint, alpha: Double, scale: Double)? {
            let age = time - delay
            guard age >= 0, age <= life else { return nil }

            let holdLocalEnd = holdEnd - delay
            if age < assembleDuration {
                let pos = assembledPosition(at: age)
                let prev = assembledPosition(at: max(0, age - 0.04))
                let t = min(1, age / max(0.001, assembleDuration))
                let u = 1 - pow(1 - t, 3)
                let scale: Double
                if spawn == .popIn {
                    scale = t < 0.7 ? (0.12 + 1.13 * (t / 0.7)) : (1.25 - 0.25 * ((t - 0.7) / 0.3))
                } else {
                    scale = 0.65 + 0.35 * u
                }
                return (pos, prev, min(1, age / 0.14), scale)
            } else if age < holdLocalEnd {
                return holdState(at: time)
            } else {
                let dt = max(0, age - holdLocalEnd)
                let pdt = max(0, dt - 0.04)
                let disperseSpan = max(0.2, life - holdLocalEnd)
                let prog = min(1, dt / disperseSpan)
                let pos = dispersedPosition(dt: dt, span: disperseSpan)
                let prev = dispersedPosition(dt: pdt, span: disperseSpan)
                var alpha = max(0, 1 - pow(prog, 1.35))
                if shape == .spark || shape == .ember {
                    alpha *= max(0, 0.45 + 0.55 * sin(time * 26 + phase))
                }
                if disperse == .glitchOut {
                    alpha *= sin(time * 38 + phase) > -0.25 ? 1.0 : 0.15
                }
                alpha = min(1, max(0, alpha))
                let scale: Double = switch disperse {
                case .implode: max(0.12, 1 - prog * 0.85)
                case .steamDissipate: 1.0 + prog * 0.75
                case .popBurst: 1.0 + prog * 0.55
                default: max(0.3, 1 - prog * 0.35)
                }
                return (pos, prev, alpha, scale)
            }
        }

        private func assembledPosition(at age: Double) -> CGPoint {
            let t = min(1, max(0, age / max(0.001, assembleDuration)))
            let u = 1 - pow(1 - t, 3)
            if spawn == .vortexIn {
                let dx = origin.x - target.x
                let dy = origin.y - target.y
                let rem = 1 - u
                let theta = rem * 2.4
                let cosT = cos(theta), sinT = sin(theta)
                return CGPoint(
                    x: target.x + (dx * cosT - dy * sinT) * rem,
                    y: target.y + (dx * sinT + dy * cosT) * rem
                )
            }
            let arc = arcHeight > 0 ? -sin(u * .pi) * arcHeight : 0
            return CGPoint(
                x: origin.x + (target.x - origin.x) * u,
                y: origin.y + (target.y - origin.y) * u + arc
            )
        }

        private func holdState(at time: TimeInterval) -> (position: CGPoint, previous: CGPoint, alpha: Double, scale: Double) {
            switch hold {
            case .gentleBob:
                let bobAmp: Double = shape == .balloon ? 1.3 : (shape == .firefly || shape == .wisp ? 1.1 : 0.55)
                let point = CGPoint(
                    x: target.x + cos(time * 3.1 + phase) * bobAmp * 0.7,
                    y: target.y + sin(time * 3.6 + phase) * bobAmp
                )
                let alpha = (shape == .spark || shape == .firefly) ? 0.70 + 0.30 * sin(time * twinkleRate + phase) : 1.0
                return (point, point, alpha, 1.0)
            case .heartbeat:
                let cycle = (time * 1.14).truncatingRemainder(dividingBy: 1.0)
                let beat1 = exp(-pow((cycle - 0.14) / 0.055, 2))
                let beat2 = 0.72 * exp(-pow((cycle - 0.30) / 0.055, 2))
                let pulse = min(1, beat1 + beat2)
                let point = CGPoint(
                    x: target.x + (target.x - center.x) * pulse * 0.035,
                    y: target.y + (target.y - center.y) * pulse * 0.035
                )
                return (point, point, min(1, 0.88 + 0.12 * pulse), 1.0 + pulse * 0.18)
            case .shimmer:
                let point = CGPoint(
                    x: target.x + cos(time * 2.4 + phase) * 0.45,
                    y: target.y + sin(time * 2.8 + phase) * 0.45
                )
                let tw = 0.55 + 0.45 * sin(time * twinkleRate + phase)
                return (point, point, tw, 0.88 + 0.24 * tw)
            case .wave:
                let wavePhase = target.x * 0.032 - time * 5.2
                let point = CGPoint(
                    x: target.x + cos(wavePhase + phase * 0.2) * 1.2,
                    y: target.y + sin(wavePhase) * 3.6
                )
                return (point, point, 0.84 + 0.16 * sin(wavePhase + 1.0), 0.94 + 0.10 * sin(wavePhase))
            case .heatRise:
                let point = CGPoint(
                    x: target.x + sin(time * 9.5 + phase) * 1.1,
                    y: target.y - abs(sin(time * 6.0 + phase)) * 1.8
                )
                let alpha = 0.76 + 0.24 * sin(time * (twinkleRate * 0.8) + phase)
                let scale = 0.92 + 0.16 * sin(time * 7.5 + phase)
                return (point, point, alpha, scale)
            case .freezeLock:
                let glint = pow(max(0, sin((target.x + target.y) * 0.018 - time * 4.2)), 6)
                return (target, target, 0.86 + 0.14 * glint, 1.0 + 0.14 * glint)
            case .glitchJitter:
                let tick = floor(time * 14)
                let raw = sin(tick * 12.9898 + phase * 78.233) * 43_758.5453
                let frac = raw - floor(raw)
                if frac > 0.82 {
                    let point = CGPoint(
                        x: target.x + (frac - 0.91) * 46,
                        y: target.y + sin(tick + phase) * 1.5
                    )
                    return (point, point, 0.45 + 0.55 * abs(sin(tick * 3 + phase)), 1.0)
                }
                return (target, target, 0.95, 1.0)
            case .vortexHum:
                let dx = target.x - center.x
                let dy = target.y - center.y
                let swirl = 0.028 * sin(time * 3.4)
                let breathe = 1.0 + 0.025 * sin(time * 2.8 + phase * 0.15)
                let cosS = cos(swirl), sinS = sin(swirl)
                let point = CGPoint(
                    x: center.x + (dx * cosS - dy * sinS) * breathe,
                    y: center.y + (dx * sinS + dy * cosS) * breathe
                )
                return (point, point, 0.82 + 0.18 * sin(time * 5.0 + phase), 0.94 + 0.12 * sin(time * 4.2 + phase))
            }
        }

        private func dispersedPosition(dt: Double, span: Double) -> CGPoint {
            switch disperse {
            case .gravity:
                return CGPoint(x: target.x + disperseVelocity.dx * dt * 0.65,
                               y: target.y + disperseVelocity.dy * dt * 0.75 + 210 * dt * dt)
            case .floatUp:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + sin(dt * 4 + phase) * 16,
                               y: target.y + disperseVelocity.dy * dt)
            case .windRight:
                return CGPoint(x: target.x + disperseVelocity.dx * dt,
                               y: target.y + disperseVelocity.dy * dt + sin(dt * 5 + phase) * 18)
            case .flutterDown:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + sin(dt * 6 + phase) * 14,
                               y: target.y + disperseVelocity.dy * dt + 140 * dt * dt)
            case .crackle:
                return CGPoint(x: target.x + disperseVelocity.dx * dt,
                               y: target.y + disperseVelocity.dy * dt + 165 * dt * dt)
            case .wander:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + cos(phase + dt * 2.5) * 24,
                               y: target.y + disperseVelocity.dy * dt + sin(phase + dt * 2.1) * 24)
            case .implode:
                let pull = min(1, pow(dt / span, 1.45))
                let dx = target.x - center.x
                let dy = target.y - center.y
                let angle = pull * 4.2
                let rem = 1 - pull
                return CGPoint(
                    x: center.x + (dx * cos(angle) - dy * sin(angle)) * rem,
                    y: center.y + (dx * sin(angle) + dy * cos(angle)) * rem
                )
            case .shatter:
                return CGPoint(x: target.x + disperseVelocity.dx * dt,
                               y: target.y + disperseVelocity.dy * dt + 260 * dt * dt)
            case .steamDissipate:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + sin(dt * 3.2 + phase) * 22,
                               y: target.y + disperseVelocity.dy * dt)
            case .waveWash:
                return CGPoint(x: target.x + disperseVelocity.dx * dt,
                               y: target.y + disperseVelocity.dy * dt + sin(target.x * 0.025 + dt * 7.0) * 24)
            case .glitchOut:
                let step = floor(dt * 18) / 18
                return CGPoint(x: target.x + disperseVelocity.dx * step,
                               y: target.y + disperseVelocity.dy * step)
            case .popBurst:
                let reach = (1 - exp(-4.5 * dt)) * 0.35
                return CGPoint(x: target.x + disperseVelocity.dx * reach,
                               y: target.y + disperseVelocity.dy * reach)
            case .emberAscend:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + sin(dt * 7.5 + phase) * 18,
                               y: target.y + disperseVelocity.dy * dt - 120 * dt * dt)
            }
        }
    }

    package var back: [Particle] = []
    package var light: [Particle] = []
    package var front: [Particle] = []
    package var textParticles: [TextParticle] = []
    package var textAdditive = false
    package var flashes: [Flash] = []
    package var shakes: [Shake] = []
    package var vignettes: [Vignette] = []
    package var cues: [Cue] = []
    package var haptics: [Haptic] = []
    package var lights: [LightCone] = []
    package var glyphs: [String] = []
    /// A dark veil behind the show (a night sky, so light shows up in Light Mode too): its strongest opacity, 0 for none.
    package var backdrop: Double = 0
    package var backdropColor = EffectColor(red: 0.02, green: 0.03, blue: 0.1)
    package var backdropDelay: Double = 0
    package var backdropFadeIn: Double = 0.35
    package var backdropHoldEnd: Double?
    package var acousticSpace: AcousticSpace = .outdoor
    package var duration: Double = 0
    /// Named acts, beats and an optional time remap (Choreography).
    package var timeline = EffectTimeline()
    /// Light & Surface passes, already fitted to `tier`.
    package var passes: [EffectPass] = []
    /// The quality tier the show was built for.
    package var tier: EffectTier = .high
    /// Experience layer (schema 3): what a gesture does, the Reduce Motion still, the recipe's own mix.
    package var interactions: [EffectInteraction] = []
    package var posterTime: Double?
    package var defaults = ExperienceDefaults()
    /// The show's seed (interaction responses derive theirs from it).
    package var seed: UInt64 = 0
    /// The instance's variation, applied at creation; the renderer reads its temporal part each frame.
    package var variation = EffectVariation.neutral

    package var particleCount: Int { back.count + light.count + front.count + textParticles.count }

    /// Empty, for the stage to fill.
    package init() {}

    /// The show for `effect` in `library` (an unknown id gives an empty, zero-length show). `density` below 1 thins
    /// the particles (Low Power Mode) without changing the show's timing or sound. When `message` is non-empty, element particles
    /// form the message on screen (Style A), drawn by `glyphs`; when `message` is nil or empty, or there is no `glyphs`, the
    /// original show is untouched.
    package init(effect: String, seed: UInt64, size: CGSize, intensity: EffectIntensity = .normal, density: Double = 1,
         message: String? = nil, glyphs: (any GlyphRasterizer)? = nil, tier: EffectTier = .high,
         shadersAvailable: Bool = true, variation: EffectVariation = .neutral, in library: EffectLibrary) {
        guard let definition = library.definition(effect) else { self.init(); return }
        var stage = EffectStage(seed: seed, size: size, intensity: intensity, tier: tier)
        definition.compose(&stage)
        self.init(composed: stage.script, effect: effect, seed: seed, size: size, intensity: intensity, density: density,
                  message: message, glyphs: glyphs, tier: tier, shadersAvailable: shadersAvailable, variation: variation,
                  library: library)
    }

    /// Finishes a composed script: sorts cues, fits lives into the show, thins for Low Power, forms the message, fits passes
    /// to the tier and measures the duration. Shared by registry effects and test-only recipe books.
    package init(composed: EffectScript, effect: String, seed: UInt64, size: CGSize, intensity: EffectIntensity = .normal,
         density: Double = 1, message: String? = nil, glyphs: (any GlyphRasterizer)? = nil, tier: EffectTier = .high,
         shadersAvailable: Bool = true, variation: EffectVariation = .neutral, library: EffectLibrary = .empty) {
        self = composed
        self.seed = seed
        // The instance's variation goes on before anything is fitted or thinned, so every later step sees the final show.
        apply(variation, scale: min(size.width, size.height) / EffectLimits.designWidth)
        fitPasses(to: tier, shadersAvailable: shadersAvailable)
        cues.sort { $0.time < $1.time }
        haptics.sort { $0.time < $1.time }
        // Nothing outlives the show: a late particle just fades a little sooner.
        let limit = EffectLimits.maximumDuration - 0.05
        func fit(_ particles: inout [Particle]) {
            for index in particles.indices { particles[index].life = min(particles[index].life, max(limit - particles[index].delay, 0.05)) }
        }
        fit(&back); fit(&light); fit(&front)
        // Low Power Mode drops a fixed share of the small particles after the whole show is built, so the random stream,
        // and with it the timing, positions and sound, stay the same as at full density.
        if density < 1 {
            func thin(_ particles: inout [Particle]) {
                var index = 0
                particles.removeAll { particle in
                    defer { index += 1 }
                    return !Self.keeps(particle.kind, index: index, density: density)
                }
            }
            thin(&back); thin(&light); thin(&front)
        }
        let trimmedMessage = message?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let trimmedMessage, !trimmedMessage.isEmpty, let glyphs {
            let formation = EffectTextFormation.build(
                message: trimmedMessage,
                effect: effect,
                seed: seed,
                size: size,
                intensity: intensity,
                density: density,
                glyphs: glyphs,
                library: library
            )
            textParticles = formation.particles
            textAdditive = formation.additive
            if !textParticles.isEmpty {
                if backdrop == 0 { backdropColor = formation.backdropColor }
                backdrop = max(backdrop, formation.minBackdrop)
            }
        }
        let textEnds = textParticles.map { $0.delay + $0.life }
        let ends = (back + light + front).map { $0.delay + $0.life } + textEnds + flashes.map { $0.time + $0.life }
            + shakes.map { $0.time + $0.life } + vignettes.map { $0.time + $0.life }
            + cues.map { $0.time + 0.6 } + haptics.map { $0.time + $0.duration }
        let passEnds = passes.map { min($0.end, EffectLimits.maximumDuration) }
        duration = min((ends + passEnds).max() ?? 0, EffectLimits.maximumDuration)
        // A remapped show runs for its remap's length in show time (slow motion lasts longer, within the cap).
        if let remapped = timeline.remappedDuration { duration = min(max(remapped, 0), EffectLimits.maximumDuration) }
    }
}

/// A small, fast, seedable generator, so a seed gives the same show on every device.
package struct SplitMix: RandomNumberGenerator, Sendable {
    private var state: UInt64
    package init(seed: UInt64) { state = seed }
    package mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
