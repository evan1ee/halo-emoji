/// Halved copies of a square premultiplied RGBA8 picture, each pixel the mean of the four it covers. The web player makes the
/// same ones (`emoji.ts`), so an aura looks alike on both.
package enum GlyphMips {
    /// The picture and up to five smaller ones.
    package static func levels(_ pixels: [UInt8], side: Int) -> [[UInt8]] {
        var out = [pixels], side = side
        while out.count < 6, side > 1, side.isMultiple(of: 2) {
            let from = out[out.count - 1], half = side / 2
            var to = [UInt8](repeating: 0, count: half * half * 4)
            for y in 0..<half {
                for x in 0..<half {
                    let a = (y * 2 * side + x * 2) * 4, b = a + side * 4
                    for c in 0..<4 {
                        let sum = Int(from[a + c]) + Int(from[a + 4 + c]) + Int(from[b + c]) + Int(from[b + 4 + c])
                        to[(y * half + x) * 4 + c] = UInt8((sum + 2) / 4)
                    }
                }
            }
            out.append(to)
            side = half
        }
        return out
    }
}
