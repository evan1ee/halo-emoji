#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import HaloFXCore

/// Jointed bodies (`EffectScript.Particle.Chain`): a strip of tiles that share their corners, with one shader on the
/// compositor; stroked lines on Canvas.
package enum EffectChains {
    package static func opacity(_ p: EffectScript.Particle, age: Double) -> Double {
        guard let chain = p.chain, age >= 0, age <= p.life else { return 0 }
        let come = p.delay > 0 ? min(1, age / 0.12) : 1
        return chain.shown(at: age) * come * min(1, max(0, (p.life - age) / min(0.2, p.life * 0.25))) * p.color.opacity
    }

    private static func mix(_ a: EffectColor, _ b: EffectColor, _ u: Double) -> EffectColor {
        EffectColor(red: a.red + (b.red - a.red) * u, green: a.green + (b.green - a.green) * u, blue: a.blue + (b.blue - a.blue) * u)
    }

    package static func soft(_ p: EffectScript.Particle, age: Double) -> [EffectSoftShape] {
        let shown = opacity(p, age: age)
        guard let chain = p.chain, shown > 0.002 else { return [] }
        let line = chain.curve(at: age), n = line.count - 1
        guard n > 0 else { return [] }
        func color(_ u: Double, _ light: Double = 1) -> EffectSoftShape.Stop {
            let c = mix(p.color, chain.tip, u)
            return .init(color: EffectColor(red: min(1, c.red * light), green: min(1, c.green * light), blue: min(1, c.blue * light)), alpha: shown)
        }
        if chain.look == .links {
            return (0..<n).map { (i: Int) -> EffectSoftShape in
                let outer = i % 2 == 0
                let radius: Double = chain.width * (outer ? 0.4 : 0.16)
                let stop = color(Double(i) / Double(n), outer ? 0.9 : 1.15)
                return EffectSoftShape.polyline([line[i], line[i + 1]], radius, stop)
            }
        }
        if chain.width == chain.tipWidth, p.color == chain.tip { return [.polyline(line, chain.width / 2, color(0))] }
        return (0..<n).map { i in
            let u = (Double(i) + 0.5) / Double(n)
            return .polyline([line[i], line[i + 1]], (chain.width + (chain.tipWidth - chain.width) * u) / 2, color(u))
        }
    }

    /// Shape kind 16 (+ ¼ for the first tile, + ½ for the last): `pad` is the direction of the line at both ends, `inner` and
    /// `mid` the colours there with the opacity and how far along the tile starts, `extra` (gain, look, half width at both ends).
    package static func instances(_ p: EffectScript.Particle, age: Double, offset: EffectVector, scale: Double, isLight: Bool,
                          into out: inout [ShapeInstance]) {
        let shown = opacity(p, age: age)
        guard let chain = p.chain, shown > 0.002 else { return }
        let line = chain.curve(at: age).map { SIMD2(Float(($0.x + offset.dx) * scale), Float(($0.y + offset.dy) * scale)) }
        let n = line.count - 1
        guard n > 0 else { return }
        let linked = chain.look == .links, look = Float(EffectScript.Particle.Chain.Look.allCases.firstIndex(of: chain.look) ?? 0)
        var ways = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let d = line[i + 1] - line[i]
            ways[i] = (d * d).sum() > 1e-8 ? atan2(d.y, d.x) : i > 0 ? ways[i - 1] : 0
        }
        func between(_ a: Float, _ b: Float) -> Float {
            let turn = (b - a) - ((b - a) / (2 * .pi)).rounded() * 2 * .pi
            return a + turn / 2
        }
        var along: Float = 0
        for i in 0..<n {
            let u0 = Double(i) / Double(n), u1 = Double(i + 1) / Double(n), a = mix(p.color, chain.tip, u0), b = mix(p.color, chain.tip, u1)
            func half(_ u: Double) -> Float { Float((chain.width + (chain.tipWidth - chain.width) * u) / 2 * scale) }
            let from = linked || i == 0 ? ways[i] : between(ways[i - 1], ways[i]), to = linked || i == n - 1 ? ways[i] : between(ways[i], ways[i + 1])
            let kind: Float = linked ? 16.75 : 16 + (i == 0 ? 0.25 : 0) + (i == n - 1 ? 0.5 : 0)
            out.append(.init(from: line[i], to: line[i + 1], radius: max(half(u0), half(u1)), kind: kind, pad: SIMD2(from, to),
                             inner: SIMD4(Float(a.red), Float(a.green), Float(a.blue), Float(shown)),
                             mid: SIMD4(Float(b.red), Float(b.green), Float(b.blue), along),
                             extra: SIMD4(isLight ? 1.4 : 1, look + (linked && i % 2 == 1 ? 0.5 : 0), half(u0), half(u1))))
            along += ((line[i + 1] - line[i]) * (line[i + 1] - line[i])).sum().squareRoot()
        }
    }

}
