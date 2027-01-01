// The development player: a catalogue recipe, played and scrubbed, under the reader's preferences. It makes no sound yet, and
// nothing starts by itself. Sound is off until
// the reader turns it on, and is never remembered as on.
import { INTENSITIES, loadEngine } from "./engine.ts";
import { createGestureTracker } from "./interactions.ts";
import { loadPreferences, savePreferences, visualIndex, wantsStill } from "./preferences.ts";
import { createRenderer } from "./renderer.ts";
import { createSound } from "./sound.ts";
import { rasterizeMessage, textBitmapSize } from "./text.ts";

// Every catalogue recipe is offered: compare/compare.mjs holds each to the iOS picture. One that needs something not
// drawn here is refused by the engine (`missing`), never drawn in part.
const STAGE = { width: 390, height: 844 };

const element = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const canvas = element<HTMLCanvasElement>("stage");
const status = element("status");
const play = element<HTMLButtonElement>("play");
const scrub = element<HTMLInputElement>("scrub");

async function start() {
  const query = new URLSearchParams(location.search);
  const scale = Math.min(Number(query.get("scale")) || devicePixelRatio, 3);
  const base = new URL("../dist/", import.meta.url);
  const engine = await loadEngine(base);
  let recipe = query.get("recipe") ?? "lightning_strike";
  const picker = element<HTMLSelectElement>("recipe");
  picker.append(...engine.recipes.map((id) => new Option(id.replaceAll("_", " "), id)));
  picker.value = recipe;
  const intensity = INTENSITIES.find((each) => each === query.get("intensity")) ?? "normal";
  const light = query.get("theme") === "light";
  if (light) canvas.style.background = "#fff";
  const width = Math.round(STAGE.width * scale), height = Math.round(STAGE.height * scale);
  canvas.width = width;
  canvas.height = height;
  const backendParam = query.get("backend");
  const backend = backendParam === "webgpu" || backendParam === "webgl2" || backendParam === "auto" ? backendParam : "auto";
  const renderer = await createRenderer(canvas, engine, new URL("../shaders/", import.meta.url), { backend });
  const system = matchMedia("(prefers-reduced-motion: reduce)");
  const preferences = loadPreferences(localStorage);
  const reduce = element<HTMLInputElement>("reduce");
  const visual = element<HTMLSelectElement>("visual");
  function prepare() {
    const still = wantsStill(preferences, system.matches);
    // The system setting can't be overridden here.
    reduce.checked = still;
    reduce.disabled = system.matches;
    visual.value = preferences.visual;
    visual.disabled = still;
    const variation = Number(query.get("variation") ?? 2);
    const next = engine.prepare(recipe, Number(query.get("seed") ?? 42), STAGE.width, STAGE.height, still,
      visualIndex(preferences.visual), variation, intensity);
    if (next.missing) throw new Error(`${recipe} needs something the web cannot draw yet (${next.missing})`);
    return { ...next, still };
  }
  const message = query.get("message")?.trim();
  if (message) {
    const bmp = textBitmapSize(STAGE.height);
    engine.setMessage(message, bmp.width, bmp.height, rasterizeMessage(message, bmp.width, bmp.height));
  } else {
    engine.clearMessage();
  }
  let show = prepare();
  const sound = createSound(() => new AudioContext(), () => engine.sound());
  const speaker = element<HTMLInputElement>("sound");

  let time = 0, running = 0;
  const times: number[] = [];
  function draw(at: number) {
    time = at;
    const before = performance.now();
    renderer.draw(engine.frame(at, width, height, scale, light), width, height);
    times.push(performance.now() - before);
    canvas.style.opacity = String(engine.opacity(at));
    scrub.value = String(at);
    status.textContent = `${recipe}${show.still ? " · still" : ""} · ${at.toFixed(2)} of ${show.duration.toFixed(2)} s · ${times.at(-1)!.toFixed(1)} ms CPU`;
  }
  /** `ringOut`: the picture ended by itself, and its sound may finish in its room. */
  function stop(ringOut = false) {
    if (!ringOut) {
      sound.stop();
      engine.clearResponses();
    }
    cancelAnimationFrame(running);
    running = 0;
    play.textContent = "Play";
  }
  const stagePoint = (event: PointerEvent) => {
    const rect = canvas.getBoundingClientRect();
    return {
      x: ((event.clientX - rect.left) / Math.max(rect.width, 1)) * STAGE.width,
      y: ((event.clientY - rect.top) / Math.max(rect.height, 1)) * STAGE.height,
    };
  };
  const gestures = createGestureTracker(({ kind, x, y, strength }) => {
    if (!running || show.still) return;
    const responseId = engine.interact(kind, x, y, strength, time);
    if (responseId) sound.playBuffer(engine.responseSound(responseId));
  });
  canvas.addEventListener("pointerdown", (event) => {
    const pt = stagePoint(event);
    gestures.down(pt.x, pt.y, event.timeStamp);
  });
  canvas.addEventListener("pointermove", (event) => {
    const pt = stagePoint(event);
    gestures.move(pt.x, pt.y, event.timeStamp);
  });
  canvas.addEventListener("pointerup", (event) => {
    const pt = stagePoint(event);
    gestures.up(pt.x, pt.y, event.timeStamp);
  });
  canvas.addEventListener("pointercancel", () => gestures.cancel());
  scrub.max = String(show.duration);
  scrub.oninput = () => (stop(), draw(Number(scrub.value)));
  play.onclick = () => {
    if (running) return stop();
    const began = performance.now() - (time < show.duration ? time : 0) * 1000;
    play.textContent = "Pause";
    sound.play((performance.now() - began) / 1000);
    const tick = () => {
      const at = Math.min((performance.now() - began) / 1000, show.duration);
      draw(at);
      if (at < show.duration) running = requestAnimationFrame(tick);
      else stop(true);
    };
    tick();
  };
  // A changed preference applies at once, mid-show included.
  function apply() {
    savePreferences(localStorage, preferences);
    stop();
    sound.forget();
    show = prepare();
    draw(time);
  }
  reduce.onchange = () => ((preferences.reduceMotion = reduce.checked), apply());
  visual.onchange = () => ((preferences.visual = visual.value as typeof preferences.visual), apply());
  system.onchange = apply;
  // Turning sound on is the gesture browsers ask for before audio.
  speaker.onchange = () => (speaker.checked ? sound.enable() : sound.disable());
  // A hidden page is silent and still.
  document.addEventListener("visibilitychange", () => document.hidden && stop());
  picker.onchange = () => {
    stop();
    sound.forget();
    recipe = picker.value;
    show = prepare();
    scrub.max = String(show.duration);
    draw(0);
    history.replaceState(null, "", `?recipe=${recipe}`);
  };
  speaker.disabled = picker.disabled = play.disabled = scrub.disabled = false;
  draw(Number(query.get("t") ?? 0));
  Object.assign(window, { halo: { draw, times, backend: renderer.backend, device: renderer.device, get duration() { return show.duration; } } });
}

// A show that cannot be drawn whole is not drawn.
start().catch((error: Error) => {
  status.textContent = error.message;
  console.error(error);
});
