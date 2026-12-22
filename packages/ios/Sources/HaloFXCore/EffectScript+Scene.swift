#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

// What a whole scene shares (registry 24, ADR-0037): masks, depth for the camera, reassembly, liquid, and sound and touch
// that change while they last. All of it is a pure function of show time.

extension EffectScript {
    /// A shape things are cut to (`visual.masks`). Lengths are stage points.
    package struct Mask: Sendable, Equatable {
        package enum Kind: String, Sendable, CaseIterable { case circle, ring, edge, path }
        package var kind: Kind
        package var center: CGPoint
        /// The centre over time when it stands on a character, from `start`.
        package var centerTrack: ParticleTrack?
        package var radius: EffectCurve
        package var width: EffectCurve
        package var angle: EffectCurve
        /// A path's corners in units of `radius`.
        package var points: [CGPoint]
        package var soft: Double
        package var outside: Bool
        package var start: Double
        package var end: Double
        /// The depth of the character it stands on.
        package var planeDepth: Double?

        /// The shape at `t`, or nil while nothing is cut.
        package func cut(at t: Double) -> Cut? {
            guard t >= start, t <= end else { return nil }
            return Cut(kind: kind, center: centerTrack?.point(at: t - start) ?? center, radius: max(0, kind == .edge ? .infinity : radius.value(at: t)),
                       travel: kind == .edge ? radius.value(at: t) : 0, width: max(0, width.value(at: t)), angle: angle.value(at: t),
                       points: points, soft: soft, outside: outside)
        }

        /// A mask at one moment.
        package struct Cut: Sendable, Equatable {
            package var kind: Kind
            package var center: CGPoint
            package var radius: Double
            /// How far an edge has moved along `angle`.
            package var travel: Double
            package var width: Double
            package var angle: Double
            package var points: [CGPoint]
            package var soft: Double
            package var outside: Bool

            /// A path's corners where they stand.
            package var outline: [CGPoint] {
                let c = cos(angle) * radius, s = sin(angle) * radius
                return points.map { CGPoint(x: center.x + $0.x * c - $0.y * s, y: center.y + $0.x * s + $0.y * c) }
            }

            /// Distance to the boundary, negative inside. The compositor's shader has the same function.
            package func distance(_ p: CGPoint) -> Double {
                let dx = p.x - center.x, dy = p.y - center.y
                switch kind {
                case .circle: return hypot(dx, dy) - radius
                case .ring: return abs(hypot(dx, dy) - radius) - width / 2
                case .edge: return travel - (dx * cos(angle) + dy * sin(angle))
                case .path:
                    let v = outline
                    guard v.count > 2 else { return .infinity }
                    var best = Double.infinity, inside = false
                    for i in v.indices {
                        let a = v[i], b = v[(i + v.count - 1) % v.count]
                        let ex = b.x - a.x, ey = b.y - a.y, wx = p.x - a.x, wy = p.y - a.y
                        let h = min(max((wx * ex + wy * ey) / max(ex * ex + ey * ey, 1e-9), 0), 1)
                        best = min(best, hypot(wx - ex * h, wy - ey * h))
                        if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
                    }
                    return inside ? -best : best
                }
            }

            /// How much of something at `p` is left, 0...1.
            package func coverage(_ p: CGPoint) -> Double {
                let inside = min(max(0.5 - distance(p) / max(soft, 0.5), 0), 1)
                return outside ? 1 - inside : inside
            }
        }
    }

    /// Where things stand under a camera that tells near from far (`stage.camera.depth`). Applied to each thing before the
    /// camera moves the whole picture, so both together give it the zoom and pan of its own distance.
    package struct Parallax: Sendable, Equatable {
        package var amount: Double
        package var zoom: Double
        /// Points.
        package var pan: EffectVector
        package var size: CGSize

        /// Nil when the camera moves everything as one plane.
        package init?(_ camera: Camera?, at time: Double, size: CGSize) {
            guard let camera, let depth = camera.parallax else { return nil }
            amount = min(max(depth.value(at: time), 0), 1)
            zoom = max(0.25, camera.zoom.value(at: time))
            pan = EffectVector(dx: camera.panX.value(at: time) * size.width, dy: camera.panY.value(at: time) * size.height)
            self.size = size
            if amount < 1e-4 || (abs(zoom - 1) < 1e-6 && abs(pan.dx) < 1e-6 && abs(pan.dy) < 1e-6) { return nil }
        }

        /// `p` goes to `p * scale + offset`. Depth 0.5, the stage plane, stays where it is.
        package func place(_ depth: Double?) -> (scale: Double, offset: EffectVector) {
            let near = 1 + amount * 1.1 * ((depth ?? 0.5) - 0.5)
            let k = pow(zoom, near - 1), cx = size.width / 2, cy = size.height / 2
            return (k, EffectVector(dx: cx + pan.dx - k * (cx + pan.dx * near), dy: cy + pan.dy - k * (cy + pan.dy * near)))
        }
    }

    /// A body of liquid (`visual.liquids`). Lengths are stage points.
    package struct Liquid: Sendable {
        package struct Surface: Sendable, Equatable {
            package var level: EffectCurve
            package var left: Double
            package var right: Double
            package var amplitude: Double
            package var wavelength: Double
            package var phase: Double
        }

        /// Waves running both ways from where something struck the surface.
        package struct Ripple: Sendable, Equatable {
            package var time: Double
            package var x: Double
            package var strength: Double
        }

        package var colors: [EffectColor]
        package var opacity: Double
        package var refraction: Double
        package var thickness: Double
        package var surface: Surface?
        /// Drops on their way; one that falls in ends there.
        package var blobs: [Particle]
        package var ripples: [Ripple]
        package var behind: Bool
        package var start: Double
        package var end: Double
        package var scale: Double
        package var maskIndex: Int?

        /// How far apart two parts still join, points.
        package var joining: Double { (5 + 24 * thickness) * scale }

        /// The surface's height above its level at `x` (points up). A sum of damped waves, so any time can be asked for.
        package func wave(at x: Double, _ t: Double) -> Double {
            guard let s = surface else { return 0 }
            let k = 2 * .pi / s.wavelength, calm = 1 - 0.75 * thickness
            var h = s.amplitude * calm * (0.62 * sin(k * x - 2.3 * t + s.phase) + 0.38 * sin(1.73 * k * x + 1.7 * t + s.phase * 2.1))
            let length = 46 * scale, speed = 190 * scale * calm, damping = 1.5 + 7 * thickness
            for ripple in ripples {
                let age = t - ripple.time
                guard age > 0, age < 4 else { continue }
                let r = abs(x - ripple.x), front = speed * age + length * 0.5
                guard r < front else { continue }
                let edge = min(1, (front - r) / (length * 0.5)), rise = min(1, age / 0.07)
                h += ripple.strength * rise * edge * exp(-damping * age) / (1 + r / (length * 2.2)) * cos(2 * .pi * (r - speed * age) / length)
            }
            return h
        }

        /// Stage height of the surface at `x`, or nil where there is none.
        package func top(at x: Double, _ t: Double) -> Double? {
            guard let s = surface, x >= s.left, x <= s.right else { return nil }
            return s.level.value(at: t) - wave(at: x, t)
        }

        /// A drop at `t`: its head, the tail it draws out behind it, and its radius; nil when it is not there.
        package func drop(_ i: Int, at t: Double) -> (head: CGPoint, tail: CGPoint, radius: Double)? {
            let p = blobs[i], age = t - p.delay
            guard age >= 0, age < p.life else { return nil }
            let grow = min(1, 0.35 + age / 0.12), shrink = min(1, (p.life - age) / 0.16)
            let radius = p.size * grow * shrink.squareRoot()
            guard radius > 0.2 else { return nil }
            let head = p.position(at: age), before = p.position(at: max(0, age - 0.035))
            let dx = before.x - head.x, dy = before.y - head.y, long = hypot(dx, dy), most = p.size * 1.5
            let k = long > most ? most / long : 1
            return (head, CGPoint(x: head.x + dx * k, y: head.y + dy * k), radius)
        }
    }
}

extension EffectScript.EmojiFragment {
    /// A piece on its way to its place in a character (`interaction.fx.assemble`): its path is played backwards.
    package struct Assembly: Sendable, Equatable {
        /// The age at which it is in place.
        package var arrive: Double
        package var flipX: Bool
        /// Fades in over `appear` seconds; `leave` pieces of the old character fade out halfway instead of arriving.
        package var appear: Double
        package var leave: Bool
    }

    /// Where the piece is at `age`, how far it is turned, and how much of it shows.
    package func state(at age: Double) -> (center: CGPoint, rotation: Double, opacity: Double) {
        guard let a = assembly else { return (position(at: age), rotation + spin * age, 1 - pow(age / life, 2)) }
        let left = max(0, a.arrive - age), u = min(1, age / max(a.arrive, 1e-6))
        let swap = min(max((u - 0.3) / 0.3, 0), 1)
        return (position(at: left), rotation + spin * left, a.leave ? 1 - swap : a.appear > 0 ? min(1, age / a.appear) : swap)
    }
}

extension EffectScript.Cue {
    /// How a cue changes while it sounds (`audio.motion`, `audio.ducking`), in show time.
    package struct Motion: Sendable, Equatable {
        package var gain: EffectCurve?
        /// −1 left … 1 right.
        package var pan: EffectCurve?
        package var pitch: EffectCurve?
        /// Hertz.
        package var cutoff: EffectCurve?
        package var duck: Duck?

        package init(gain: EffectCurve? = nil, pan: EffectCurve? = nil, pitch: EffectCurve? = nil, cutoff: EffectCurve? = nil, duck: Duck? = nil) {
            (self.gain, self.pan, self.pitch, self.cutoff, self.duck) = (gain, pan, pitch, cutoff, duck)
        }

        package var isEmpty: Bool { gain == nil && pan == nil && pitch == nil && cutoff == nil && duck == nil }
    }

    /// Makes room for other cues at `times`.
    package struct Duck: Sendable, Equatable {
        package var amount: Double
        package var attack: Double
        package var release: Double
        package var times: [Double]

        package init(amount: Double, attack: Double, release: Double, times: [Double]) {
            (self.amount, self.attack, self.release, self.times) = (amount, attack, release, times)
        }

        /// How long the mix stays down before it comes back.
        package static let hold = 0.09

        package func gain(at t: Double) -> Double {
            var down = 0.0
            for hit in times {
                let after = t - hit
                // It starts to dip just before, so the blow itself is clear.
                if after < -attack { continue }
                down = max(down, after < 0 ? 1 + after / attack : after < Self.hold ? 1 : max(0, 1 - (after - Self.hold) / max(release, 1e-3)))
            }
            return 1 - amount * down * down * (3 - 2 * down)
        }
    }
}

extension EffectScript.Haptic {
    /// How a continuous touch changes while it lasts (`haptics.curves`), in show time.
    package struct Feel: Sendable, Equatable {
        package var intensity: EffectCurve?
        package var sharpness: EffectCurve?

        package init(intensity: EffectCurve? = nil, sharpness: EffectCurve? = nil) { (self.intensity, self.sharpness) = (intensity, sharpness) }

        /// Control points in one Core Haptics parameter curve. It takes 16, but refuses to start a pattern that has five such full
        /// curves (error -4899, measured on iPhone 16), and then nothing is felt. Twelve of 12 play.
        package static let pointsPerCurve = 12

        /// `curve` as straight pieces over a touch that starts at `start`, in seconds from its start: at most `pointsPerCurve` points a list,
        /// each list starting on the last point of the one before.
        package static func pieces(_ curve: EffectCurve, start: Double, duration: Double) -> [[(t: Double, value: Double)]] {
            let steps = max(2, min(60, Int((duration / 0.025).rounded(.up))))
            let all = (0...steps).map { k -> (t: Double, value: Double) in
                let t = duration * Double(k) / Double(steps)
                return (t, min(max(curve.value(at: start + t), 0), 1))
            }
            return stride(from: 0, to: all.count - 1, by: pointsPerCurve - 1).map { Array(all[$0..<min($0 + pointsPerCurve, all.count)]) }
        }
    }
}
