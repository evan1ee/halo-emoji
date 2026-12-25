#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// What touching others does to a character (`emoji.contact`, registry revision 35, ADR-0053): how far it is held off, and how flat it
/// is pressed. Worked out once when the show is planned, so a frame needs no history.
package struct CharacterPress: Sendable, Equatable {
    package static let rate = 60.0
    /// The flattest a body is pressed, as a `CharacterFlex.squash`: to about four fifths. A face pressed further is an egg.
    static let flattest = 0.3
    /// How far two bodies of softness 1 stay sunk into each other, as a share of their reach: soft things meet in a patch, not a point.
    static let sink = 0.12

    package var start: Double
    /// `rate` times a second from `start`: a move in fractions of the stage, and a squash on the stage as amount · (cos 2a, sin 2a),
    /// which adds up over several touches and has no jump where an angle turns over.
    package var shifts: [SIMD2<Float>]
    package var flats: [SIMD2<Float>]

    package func at(_ time: Double) -> (shift: SIMD2<Double>, flat: SIMD2<Double>) {
        let x = max(0, (time - start) * Self.rate), i = Int(x)
        func read(_ row: [SIMD2<Float>]) -> SIMD2<Double> {
            guard i + 1 < row.count else { return row.last.map { SIMD2<Double>($0) } ?? .zero }
            let a = SIMD2<Double>(row[i]), b = SIMD2<Double>(row[i + 1])
            return a + (b - a) * (x - Double(i))
        }
        return (read(shifts), read(flats))
    }

    /// A character's outline on the stage, in points: the ellipse through the edges of its artwork, turned and scaled as it is.
    package struct Outline: Sendable {
        package var middle: SIMD2<Double>
        var across, down: SIMD2<Double>

        package init(_ pose: CharacterPose, on size: CGSize) {
            let left = pose.reach(to: .left, on: size), right = pose.reach(to: .right, on: size)
            let top = pose.reach(to: .top, on: size), feet = pose.reach(to: .feet, on: size)
            across = (right - left) / 2
            down = (feet - top) / 2
            middle = SIMD2(pose.x * size.width, pose.y * size.height) + (top + feet) / 2
        }

        /// How far it reaches from its middle along a direction of length 1.
        package func extent(_ n: SIMD2<Double>) -> Double {
            let a = (across * n).sum(), b = (down * n).sum()
            return (a * a + b * b).squareRoot()
        }
    }

    /// The direction from one middle to the other, and how far apart they are. Two on the same spot part sideways.
    private static func line(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> (n: SIMD2<Double>, length: Double) {
        let d = b - a, length = (d * d).sum().squareRoot()
        return length > 1e-6 ? (d / length, length) : (SIMD2(1, 0), 0)
    }

    /// Where two outlines meet: the middle of what they share, or of the gap between them.
    package static func meeting(_ a: Outline, _ b: Outline) -> SIMD2<Double> {
        let (n, length) = line(a.middle, b.middle)
        return a.middle + n * ((length + a.extent(n) - b.extent(n)) / 2)
    }

    /// One body at one moment: `softness` 0 is held off whole, 1 gives way where it stands.
    struct Body {
        var outline: Outline
        var softness, presence: Double
        var shift = SIMD2(0.0, 0.0), flat = SIMD2(0.0, 0.0)

        /// Its reach along `n`, pressed as flat as it is by now.
        func extent(_ n: SIMD2<Double>) -> Double {
            let along = flat.x * (n.x * n.x - n.y * n.y) + flat.y * 2 * n.x * n.y
            return outline.extent(n) * exp(-0.7 * along)
        }
    }

    /// Lets the bodies press on each other: they sink in a little and are flattened as far as they are soft, then what still overlaps is
    /// held apart. The smaller of two gives way more.
    static func press(_ bodies: inout [Body]) {
        func each(_ meet: (Int, Int, _ n: SIMD2<Double>, _ overlap: Double, _ share: Double) -> Void) {
            for i in bodies.indices { for j in bodies.indices where j > i {
                let (n, length) = line(bodies[i].outline.middle + bodies[i].shift, bodies[j].outline.middle + bodies[j].shift)
                let a = bodies[i].extent(n), b = bodies[j].extent(n)
                let overlap = (a + b) * (1 - sink * min(bodies[i].softness, bodies[j].softness)) - length
                if overlap > 0, a + b > 1e-6 { meet(i, j, n, overlap, b / (a + b)) }
            } }
        }
        var flats = [SIMD2<Double>](repeating: .zero, count: bodies.count)
        each { i, j, n, overlap, share in
            let turned = SIMD2(n.x * n.x - n.y * n.y, 2 * n.x * n.y), here = min(bodies[i].presence, bodies[j].presence)
            for (k, part) in [(i, share), (j, 1 - share)] {
                let given = min(overlap * part * bodies[k].softness * here / max(bodies[k].extent(n), 1e-6), 0.9)
                flats[k] += turned * (-log(1 - given) / 0.7)
            }
        }
        for k in bodies.indices {
            let amount = (flats[k] * flats[k]).sum().squareRoot()
            bodies[k].flat = amount > flattest ? flats[k] * (flattest / amount) : flats[k]
        }
        for _ in 0..<4 {
            var moves = [SIMD2<Double>](repeating: .zero, count: bodies.count)
            each { i, j, n, overlap, share in
                let push = overlap * min(bodies[i].presence, bodies[j].presence)
                moves[i] -= n * (push * share)
                moves[j] += n * (push * (1 - share))
            }
            for k in bodies.indices { bodies[k].shift += moves[k] }
        }
    }
}

extension CharacterTrack {
    /// Keeps the characters named in `softness` out of each other, wherever keys, actions and expressions take them.
    package static func touch(_ tracks: inout [CharacterTrack], softness: [String: Double], on size: CGSize) {
        let cast = tracks.indices.filter { softness[tracks[$0].id] != nil }
        guard cast.count > 1, let start = cast.map({ tracks[$0].start }).min(), let end = cast.map({ tracks[$0].end }).max() else { return }
        let still = tracks, stage = SIMD2(Double(size.width), Double(size.height))
        let steps = max(1, Int(((end - start) * CharacterPress.rate).rounded(.up)))
        var shifts = [[SIMD2<Float>]](repeating: [], count: cast.count), flats = shifts, touched = [Bool](repeating: false, count: cast.count)
        for step in 0...steps {
            let time = min(end, start + Double(step) / CharacterPress.rate)
            var here: [Int] = [], bodies: [CharacterPress.Body] = []
            for (slot, index) in cast.enumerated() {
                guard let pose = still[index].pose(at: time), pose.opacity > 0 else { continue }
                here.append(slot)
                bodies.append(.init(outline: .init(pose, on: size), softness: softness[pose.id] ?? 0, presence: pose.opacity))
            }
            CharacterPress.press(&bodies)
            for slot in cast.indices { shifts[slot].append(.zero); flats[slot].append(.zero) }
            for (slot, body) in zip(here, bodies) where body.shift != .zero || body.flat != .zero {
                shifts[slot][step] = SIMD2<Float>(body.shift / stage)
                flats[slot][step] = SIMD2<Float>(body.flat)
                touched[slot] = true
            }
        }
        for (slot, index) in cast.enumerated() where touched[slot] {
            tracks[index].press = CharacterPress(start: start, shifts: shifts[slot], flats: flats[slot])
        }
    }

    /// Moves and flattens a pose as far as those it touches make it.
    func pressed(_ x: inout Double, _ y: inout Double, _ sx: inout Double, _ sy: inout Double, _ look: inout CharacterLook,
                 rotation: Double, flipped: Bool, at time: Double) {
        guard let press else { return }
        let (shift, flat) = press.at(time)
        x += shift.x
        y += shift.y
        let amount = (flat * flat).sum().squareRoot()
        guard amount > 1e-4 else { return }
        // From the stage to the glyph's own square, which is turned and may be mirrored.
        let angle = atan2(flat.y, flat.x) / 2 - rotation
        var squeeze = CharacterFlex()
        squeeze.squash = amount
        squeeze.squashAngle = flipped ? .pi - angle : angle
        squeeze.squashed(&sx, &sy, &look)
    }
}
