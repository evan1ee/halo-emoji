#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Filled growth: `bloom` opens blades around a centre, `unfold` swings them open from a hinge.
extension ShapeGrowthModule {
    package static let maximumBlades = 64
    private static let goldenAngle = Double.pi * (3 - 5.0.squareRoot())

    static func blades(_ block: Block) -> Int {
        let count = min(max(block.count ?? (block.shape == .bloom ? 24 : 9), 1), maximumBlades)
        return block.shape == .unfold && block.mirror == true ? count * 2 : count
    }

    /// The blades of a `bloom` or `unfold`, in drawing order. Their shape draws from `unit` and nothing else does.
    static func openingBlades(_ block: Block, at hinge: CGPoint, delay: Double, life: Double, colors: [EffectColor], on stage: EffectStage,
                              unit: () -> Double) -> [EffectScript.Particle] {
        typealias Blade = EffectScript.Particle.Blade
        let s = stage.scale, form = block.blade ?? (block.shape == .bloom ? .petal : .feather)
        let count = min(max(block.count ?? (block.shape == .bloom ? 24 : 9), 1), maximumBlades)
        let length = (block.radius ?? 90) * s
        let opens = block.open?.resolve(stage.script.timeline, named: stage.namedCurves)
            ?? EffectCurve(keys: [.init(t: delay, value: 0), .init(t: delay + min(1.2, life * 0.5), value: 1, ease: .outBack)])
        let stagger = max(0, block.stagger ?? 0.25)
        let flap = block.flap ?? 0, rate = block.flapRate ?? 2
        let base = colors.first ?? EffectColor(red: 1, green: 0.62, blue: 0.75), tip = colors.last ?? base

        func blade(_ hingeKind: Blade.Hinge, length: Double, breadth: Double, bend: Double, lag: Double, flap: Double, phase: Double) -> EffectScript.Particle {
            var p = EffectScript.Particle(kind: .blade, color: base, origin: hinge, velocity: .zero, delay: delay, life: life, size: length)
            p.blade = Blade(form: form, hinge: hingeKind, tip: tip, length: length, breadth: breadth, bend: bend, open: opens, lag: lag,
                            flap: flap, flapRate: rate, flapPhase: phase)
            return p
        }

        if block.shape == .bloom {
            let tilt = min(max(block.tilt ?? 0, 0), .pi / 2)
            let breadth = block.width.map { $0 * s } ?? length * form.breadth
            let turn = block.angle ?? -.pi / 2
            // Rings of equal petals, or (without `whorls`) the spiral a daisy or a lotus grows in.
            let rings = block.whorls.map { min(max($0, 1), count) }
            let made = (0..<count).map { k -> EffectScript.Particle in
                let around: Double, outward: Double
                if let rings {
                    let ring = k * rings / count, first = (ring * count + rings - 1) / rings, next = ((ring + 1) * count + rings - 1) / rings
                    let inRing = Double(next - first)
                    around = turn + (Double(k - first) + Double(ring % 2) / 2) / inRing * 2 * .pi
                    outward = rings == 1 ? 1 : Double(ring) / Double(rings - 1)
                } else {
                    around = turn + Double(k) * goldenAngle
                    outward = ((Double(k) + 0.5) / Double(count)).squareRoot()
                }
                let loose = form == .crystal ? 0 : 1.0
                let size = (0.45 + 0.55 * outward) * (1 + loose * (unit() - 0.5) * 0.1)
                return blade(.bloom(around: around + loose * (unit() - 0.5) * 0.08, lift: 1.1 - 0.95 * outward + 0.4 * sin(tilt), tilt: tilt), length: length * size,
                             breadth: breadth * (0.6 + 0.4 * outward), bend: loose * (unit() - 0.5) * 0.09, lag: stagger * (1 - outward),
                             flap: flap, phase: unit() * 2 * .pi)
            }
            // Far blades first, as they lie when open.
            func depth(_ p: EffectScript.Particle) -> Double {
                guard var b = p.blade else { return 0 }
                b.open = .constant(1)
                return b.pose(at: 0, age: 1).depth
            }
            return made.enumerated().map { ($0.offset, depth($0.element), $0.element) }.sorted { ($0.1, $0.0) < ($1.1, $1.0) }.map(\.2)
        }

        let angle = block.angle ?? -1.1, spread = block.spread ?? 1.5
        let wing = form == .feather
        let breadth = block.width.map { $0 * s } ?? (form == .panel ? 2 * length * tan(min(abs(spread) / Double(max(count - 1, 1)), 1.2) / 2) * 1.25 : length * form.breadth)
        var out: [EffectScript.Particle] = []
        for k in (0..<count).reversed() {
            let f = count == 1 ? 0 : Double(k) / Double(count - 1)
            let size = wing ? 1 - 0.45 * f : 1, bend = form == .panel || form == .crystal ? 0 : (wing ? 0.07 : 0.03) + (unit() - 0.5) * 0.02
            for side in block.mirror == true ? [1.0, -1.0] : [1.0] {
                func turned(_ h: Double) -> Double { side > 0 ? h : .pi - h }
                out.append(blade(.unfold(folded: turned(angle + spread), open: turned(angle + spread * f), arm: wing ? length * 0.42 * (1 - f) : 0,
                                         armFolded: turned(angle + spread), armOpen: turned(angle + 0.25)),
                                 length: length * size, breadth: breadth * (wing ? 0.8 + 0.2 * f : 1), bend: side * bend, lag: stagger * f,
                                 flap: side * flap, phase: f * 0.9))
            }
        }
        return out
    }
}

extension ShapeGrowthModule.Block {
    /// What is written for blades but could not play: a field its shape does not read, or a colour no blade shows. Mirrors
    /// `BLADE_FIELDS` in tools/spec-check/src/semantic.mjs.
    package var bladeProblems: [String] {
        let written: [(String, Bool)] = [("blade", blade != nil), ("count", count != nil), ("whorls", whorls != nil), ("open", open != nil),
                                         ("stagger", stagger != nil), ("tilt", tilt != nil), ("angle", angle != nil), ("mirror", mirror != nil),
                                         ("flap", flap != nil), ("flapRate", flapRate != nil)]
        let reads: Set<String> = switch shape {
        case .bloom: ["blade", "count", "whorls", "open", "stagger", "tilt", "angle", "flap", "flapRate"]
        case .unfold: ["blade", "count", "open", "stagger", "angle", "mirror", "flap", "flapRate"]
        default: []
        }
        var out = written.filter { $0.1 && !reads.contains($0.0) }.map { "\($0.0): `\(shape.rawValue)` does not use `\($0.0)`" }
        if [.bloom, .unfold].contains(shape), (colors?.count ?? 0) > 2 { out.append("colors: a blade shows two colours, at its hinge and at its tip") }
        return out
    }
}
