// An emoji as a square bitmap: the web counterpart of HaloFXVisual/EmojiGlyphCache.swift. The glyph itself is the
// operating system's, so it differs between platforms.
export const EMOJI_PIXELS = 256;

export function rasterize(emoji: string): OffscreenCanvas {
  const side = EMOJI_PIXELS;
  const canvas = new OffscreenCanvas(side, side);
  const context = canvas.getContext("2d")!;
  context.font = `${side * 0.78}px "Apple Color Emoji", "Segoe UI Emoji", "Noto Color Emoji", sans-serif`;
  // Centred on the font's line box, as CoreText's optical bounds are, not on the drawn pixels.
  const box = context.measureText(emoji);
  context.fillText(emoji, (side - box.width) / 2, (side + box.fontBoundingBoxAscent - box.fontBoundingBoxDescent) / 2);
  // As on iOS: a firecracker has no lit spark before the fuse reaches it.
  if (emoji === "🧨") {
    context.globalCompositeOperation = "destination-out";
    context.beginPath();
    // Core Graphics measures y from the bottom; a canvas from the top.
    context.ellipse(side * 0.78, side * 0.66, side * 0.22, side * 0.24, 0, 0, Math.PI * 2);
    context.fill();
  }
  return canvas;
}
