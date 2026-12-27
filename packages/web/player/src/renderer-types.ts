import type { Frame } from "./engine.ts";

export type RendererBackend = "webgpu" | "webgl2";

export interface RendererOptions {
  backend?: "auto" | RendererBackend;
}

export interface Renderer {
  readonly backend: RendererBackend;
  readonly device?: GPUDevice;
  draw(frame: Frame, width: number, height: number): void;
  waitIdle(): Promise<void>;
  getErrors(): number;
  isLost(): boolean;
  onContextLost(listener: (reason: string) => void): () => void;
  dispose(): void;
}
