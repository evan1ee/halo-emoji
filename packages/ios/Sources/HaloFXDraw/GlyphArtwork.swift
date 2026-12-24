/// How an emoji's own picture reaches the screen. A texture holds the artwork at its own size, one to one and on whole pixels, so
/// nothing is softened on the way in. A shader enlarges it once with its edges rebuilt (`haloCompGlyphFragment` in
/// EffectCompositor.metal, glyph.wgsl on the web), and frames read the larger picture.
package enum GlyphArtwork {
    /// The largest picture Apple Color Emoji has of an emoji, in pixels.
    package static let pixels = 160.0
    /// The share of a character's square that picture fills.
    package static let share = 0.78
    /// The square, in pixels, at which the artwork is drawn one to one.
    package static let box = pixels / share
    /// The texture of the artwork, with the box in its middle.
    package static let side = 256
    /// The enlarged picture: the character's square, edge to edge.
    package static let enlarged = 768
}
