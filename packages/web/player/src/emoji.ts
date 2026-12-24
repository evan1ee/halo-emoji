// An emoji's own artwork in a square bitmap: the web counterpart of `EmojiGlyphCache.artwork`, laid out as GlyphArtwork.swift
// says. The glyph itself is the operating system's, so it differs between platforms.
export const ARTWORK_SIDE = 256;
const ARTWORK_PIXELS = 160;
/** The character's square, in the middle of the bitmap. */
const BOX = ARTWORK_PIXELS / 0.78;
/** The picture glyph.wgsl makes of it, which frames read, and its smaller copies. */
export const EMOJI_PIXELS = 768;
export const EMOJI_LEVELS = 9;

export function rasterize(emoji: string): OffscreenCanvas {
  const side = ARTWORK_SIDE;
  const canvas = new OffscreenCanvas(side, side);
  const context = canvas.getContext("2d")!;
  context.font = `${ARTWORK_PIXELS}px "Apple Color Emoji", "Segoe UI Emoji", "Noto Color Emoji", sans-serif`;
  // Centred on the font's line box, as CoreText's optical bounds are, not on the drawn pixels.
  const box = context.measureText(emoji);
  // On whole pixels, so that a bitmap font's picture is copied, not resampled.
  context.fillText(emoji, Math.round((side - box.width) / 2), Math.round((side + box.fontBoundingBoxAscent - box.fontBoundingBoxDescent) / 2));
  // As on iOS: a firecracker has no lit spark before the fuse reaches it.
  if (emoji === "🧨") {
    context.globalCompositeOperation = "destination-out";
    context.beginPath();
    // Core Graphics measures y from the bottom; a canvas from the top.
    const edge = (side - BOX) / 2;
    context.ellipse(edge + BOX * 0.78, edge + BOX * 0.66, BOX * 0.22, BOX * 0.24, 0, 0, Math.PI * 2);
    context.fill();
  }
  return canvas;
}
