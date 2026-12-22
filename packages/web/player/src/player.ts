// The step 3 player: one recipe, played and scrubbed. Not the public player: Reduce Motion, flash safety and sound are
// step 4 of docs/plans/web-renderer.md, so nothing starts by itself.
import { loadEngine } from "./engine.ts";
import { createRenderer } from "./renderer.ts";

/** Recipes reviewed against iOS. A recipe joins only when everything it needs is drawn (step 5). */
const ENABLED = ["lightning_strike"];
const STAGE = { width: 390, height: 844 };

const element = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const canvas = element<HTMLCanvasElement>("stage");
const status = element("status");
const play = element<HTMLButtonElement>("play");
const scrub = element<HTMLInputElement>("scrub");

async function start() {
  const query = new URLSearchParams(location.search);
  const recipe = query.get("recipe") ?? ENABLED[0];
  if (!ENABLED.includes(recipe)) throw new Error(`${recipe} is not drawn on the web yet`);
  const scale = Math.min(Number(query.get("scale")) || devicePixelRatio, 3);
  const base = new URL("../dist/", import.meta.url);
  const engine = await loadEngine(base);
  const width = Math.round(STAGE.width * scale), height = Math.round(STAGE.height * scale);
  canvas.width = width;
  canvas.height = height;
  const renderer = await createRenderer(canvas, engine, new URL("../shaders/", import.meta.url));
  const show = engine.prepare(recipe, Number(query.get("seed") ?? 42), STAGE.width, STAGE.height);
  if (show.missing) throw new Error(`${recipe} needs something the web cannot draw yet (${show.missing})`);

  let time = 0, running = 0;
  const times: number[] = [];
  function draw(at: number) {
    time = at;
    const before = performance.now();
    renderer.draw(engine.frame(at, width, height, scale), width, height);
    times.push(performance.now() - before);
    scrub.value = String(at);
    status.textContent = `${recipe} · ${at.toFixed(2)} of ${show.duration.toFixed(2)} s · ${times.at(-1)!.toFixed(1)} ms CPU`;
  }
  function stop() {
    cancelAnimationFrame(running);
    running = 0;
    play.textContent = "Play";
  }
  scrub.max = String(show.duration);
  scrub.oninput = () => (stop(), draw(Number(scrub.value)));
  play.onclick = () => {
    if (running) return stop();
    const began = performance.now() - (time < show.duration ? time : 0) * 1000;
    play.textContent = "Pause";
    const tick = () => {
      const at = Math.min((performance.now() - began) / 1000, show.duration);
      draw(at);
      if (at < show.duration) running = requestAnimationFrame(tick);
      else stop();
    };
    tick();
  };
  play.disabled = scrub.disabled = false;
  draw(Number(query.get("t") ?? 0));
  Object.assign(window, { halo: { draw, times, device: renderer.device, duration: show.duration } });
}

// A show that cannot be drawn whole is not drawn.
start().catch((error: Error) => {
  status.textContent = error.message;
  console.error(error);
});
