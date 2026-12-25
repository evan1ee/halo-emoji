// Rasterizes an optional message to an 8-bit alpha mask for EffectTextFormation in Wasm.
export function textBitmapSize(stageHeight: number) {
  return { width: 360, height: stageHeight < 360 ? 190 : 240 };
}

export function rasterizeMessage(text: string, width: number, height: number): Uint8Array {
  const canvas = new OffscreenCanvas(width, height);
  const ctx = canvas.getContext("2d", { willReadFrequently: true });
  if (!ctx) return new Uint8Array(width * height);
  ctx.clearRect(0, 0, width, height);
  ctx.fillStyle = "#fff";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  const lines = text.trim().split(/\r?\n/).slice(0, height < 220 ? 2 : 3);
  let fontSize = Math.floor(height * 0.42);
  while (fontSize > 16) {
    ctx.font = `700 ${fontSize}px system-ui, -apple-system, sans-serif`;
    if (lines.every((line) => ctx.measureText(line).width <= width * 0.9)) break;
    fontSize -= 2;
  }
  const lineHeight = fontSize * 1.15;
  const startY = height / 2 - ((lines.length - 1) * lineHeight) / 2;
  lines.forEach((line, i) => ctx.fillText(line, width / 2, startY + i * lineHeight));
  const rgba = ctx.getImageData(0, 0, width, height).data;
  const mask = new Uint8Array(width * height);
  for (let i = 0; i < mask.length; i++) mask[i] = rgba[i * 4 + 3];
  return mask;
}
