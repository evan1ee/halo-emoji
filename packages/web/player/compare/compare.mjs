// The web player against iOS: renders moments of each catalogue recipe with the iOS compositor (HaloFXRender), draws the
// same moments with the web player in headless Chrome, and measures the difference. Needs macOS, Chrome and a built
// player (`npm run build`). Usage: node compare/compare.mjs [recipe ids or
// recipe .json files…]; with none, the whole catalogue. RESULTS=file.json also compares the sound, and each recipe's
// `<file>.without.json` as if the web had drawn that instead (a control), and writes every row there.
import { execFile, execFileSync, spawn } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

const player = fileURLToPath(new URL("..", import.meta.url));
const root = join(player, "../../..");
const catalogue = join(root, "packages/ios/Sources/HaloFXLibrary/Resources/CatalogueV5");
const out = join(player, "dist/compare");
const chrome = process.env.CHROME ?? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const port = 4174;
/** Shares of each show's duration; MOMENTS=24 samples that many evenly instead. */
const MOMENTS = process.env.MOMENTS
  ? Array.from({ length: Number(process.env.MOMENTS) }, (_, i) => (i + 0.5) / Number(process.env.MOMENTS))
  : [0.08, 0.17, 0.25, 0.33, 0.42, 0.53, 0.67, 0.85];
const BACKEND = process.env.BACKEND ?? "webgpu";
const VARIATION = Number(process.env.VARIATION ?? 0);
const variationArgs = VARIATION ? ["--variation", String(VARIATION)] : [];
/** THEME=light and INTENSITY=subtle|epic compare a light page and the other sizes of show. */
const THEME = process.env.THEME ?? "dark", INTENSITY = process.env.INTENSITY ?? "normal";
/** SEED=12345678901234567890 compares another performance; hosts seed from 64 bits. */
const SEED = process.env.SEED ?? "42";
/** A recipe passes when no moment is further off than this: mean of 255, and share of pixels over 24 levels. On a light
 * page iOS flattens its picture onto white before rounding, and the web rounds once more when the page shows through its
 * canvas: up to 2 levels, which black hides. */
const LIMIT = { mean: THEME === "light" ? 0.5 : 0.25, over: 0.3 };
const MESSAGE = process.env.MESSAGE ?? "";
const INTERACT = process.env.INTERACT ?? "";
function parseInteract(spec) {
  if (!spec) return undefined;
  const at = spec.indexOf("@");
  if (at <= 0) return undefined;
  const [x, y, strength, time] = spec.slice(at + 1).split(",").map(Number);
  return { gesture: spec.slice(0, at), x, y, strength, time };
}
const interactObj = parseInteract(INTERACT);

const swift = (...args) => execFileSync("swift", args, { cwd: root, encoding: "utf8" });
swift("build", "-c", "release", "--product", "HaloFXRender");
const tool = join(swift("build", "-c", "release", "--show-bin-path").trim(), "HaloFXRender");

const wanted = process.argv.slice(2);
const files = readdirSync(catalogue).filter((f) => f.endsWith(".json"));
const recipes = wanted.length
  ? wanted.map((w) => (w.endsWith(".json")
    ? { id: w.replace(/[/.]/g, "_"), path: resolve(w), loaded: true }
    : { id: w, path: join(catalogue, files.find((f) => f.split(".")[0] === w) ?? `${w}.json`), loaded: false }))
  : files.map((f) => ({ id: f.split(".")[0], path: join(catalogue, f), loaded: false })).sort((a, b) => a.id.localeCompare(b.id));
rmSync(out, { recursive: true, force: true });
mkdirSync(out, { recursive: true });
const refused = [];
const run = async (...args) => (await promisify(execFile)(tool, args, { encoding: "utf8", maxBuffer: 1 << 26 })).stdout;
async function reference({ id, path: recipe, loaded }) {
  const messageArgs = MESSAGE ? ["--message", MESSAGE] : [];
  let inspected;
  try {
    inspected = JSON.parse(await run("inspect", recipe, "--seed", SEED, "--width", "390", "--height", "844", "--intensity", INTENSITY, ...variationArgs, ...messageArgs));
  } catch {
    inspected = { ok: false };
  }
  // A recipe iOS refuses has no picture to compare.
  if (!inspected.ok) return refused.push(id), undefined;
  const { duration } = inspected;
  const times = MOMENTS.map((m) => Math.round(m * duration * 100) / 100);
  const dir = join(out, id);
  mkdirSync(dir, { recursive: true });
  const renderExtras = [
    ...(MESSAGE ? ["--message", MESSAGE, "--gpu-text", "--dump-text-bitmap", join(dir, "text_bitmap.bin")] : []),
    ...(INTERACT ? ["--interact", INTERACT] : []),
  ];
  await run("render", recipe, "--out", dir, "--seed", SEED, "--width", "390", "--height", "844", "--scale", "2",
    "--theme", THEME, "--intensity", INTENSITY, "--pictures-only", "--times", times.join(","), ...variationArgs, ...renderExtras);
  if (process.env.RESULTS && loaded) await run("sound", recipe, "--out", dir, "--seed", SEED, ...variationArgs, ...messageArgs);
  if (loaded) copyFileSync(recipe, join(dir, "recipe.json"));
  const control = Boolean(process.env.RESULTS && loaded && existsSync(`${recipe}.without.json`));
  if (control) copyFileSync(`${recipe}.without.json`, join(dir, "without.json"));
  return {
    id, loaded, control, seed: SEED, variation: VARIATION, light: THEME === "light", intensity: INTENSITY,
    ...(MESSAGE ? { message: MESSAGE, textBitmap: true } : {}),
    ...(interactObj ? { interact: interactObj } : {}),
    sound: Boolean(process.env.RESULTS && loaded), times, frames: readdirSync(dir).filter((f) => f.endsWith(".png")).sort(),
  };
}
// Four at a time, in the order given.
const drawn = [], waiting = recipes.entries();
await Promise.all(Array.from({ length: 4 }, async () => { for (const [i, recipe] of waiting) drawn[i] = await reference(recipe); }));
const jobs = drawn.filter(Boolean);
writeFileSync(join(out, "jobs.json"), JSON.stringify(jobs));

const server = spawn("node", ["--no-warnings=ExperimentalWarning", join(player, "serve.mjs")],
  { env: { ...process.env, PORT: String(port) }, stdio: ["ignore", "pipe", "inherit"] });
const profile = mkdtempSync(join(tmpdir(), "halo-compare-"));
let browser;
try {
  await new Promise((done, fail) => (server.stdout.once("data", done), server.once("exit", fail)));
  browser = spawn(chrome, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${profile}`, "--no-first-run",
    "--enable-unsafe-webgpu", "--use-angle=metal",
    `http://127.0.0.1:${port}/compare/compare.html?backend=${encodeURIComponent(BACKEND)}&limit=${encodeURIComponent(JSON.stringify(LIMIT))}`],
  { stdio: ["ignore", "ignore", "pipe"] });
  const debugPort = await new Promise((done, fail) => {
    let log = "";
    browser.stderr.on("data", (chunk) => {
      const found = /DevTools listening on ws:\/\/127\.0\.0\.1:(\d+)/.exec((log += chunk));
      if (found) done(found[1]);
    });
    browser.once("exit", () => fail(new Error(`Chrome exited: ${log}`)));
  });
  let page;
  while (!page) {
    const targets = await (await fetch(`http://127.0.0.1:${debugPort}/json`)).json();
    page = targets.find((t) => t.type === "page" && t.url.includes("compare.html"));
    if (!page) await new Promise((r) => setTimeout(r, 200));
  }
  const socket = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((done) => (socket.onopen = done));
  let next = 0;
  const call = (method, params) => new Promise((done, fail) => {
    const id = ++next;
    const listen = ({ data }) => {
      const message = JSON.parse(data);
      if (message.id !== id) return;
      socket.removeEventListener("message", listen);
      message.error ? fail(new Error(message.error.message)) : done(message.result);
    };
    socket.addEventListener("message", listen);
    socket.send(JSON.stringify({ id, method, params }));
  });
  const evaluate = async (expression) => {
    const reply = await call("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true });
    if (reply.exceptionDetails) throw new Error(reply.exceptionDetails.exception?.description ?? "page error");
    return reply.result.value;
  };
  while (!(await evaluate("!!window.result"))) await new Promise((r) => setTimeout(r, 200));
  const rows = await evaluate("window.result");
  socket.close();
  if (process.env.RESULTS) writeFileSync(process.env.RESULTS, JSON.stringify({ limit: LIMIT, refused, rows: rows.map(({ picture, ...row }) => row) }));
  let failed = 0;
  if (refused.length) console.log(`refused by iOS, not compared: ${refused.join(", ")}`);
  for (const row of rows) {
    const ok = !row.missing && !row.errors && row.mean <= LIMIT.mean && row.over <= LIMIT.over;
    failed += !ok;
    if (!ok && row.picture) writeFileSync(join(out, row.id, "web-worst.png"), Buffer.from(row.picture.split(",")[1], "base64"));
    console.log(`${ok ? "ok  " : "FAIL"} ${row.id.padEnd(22)} ` + (row.missing ? `not drawn (${row.missing})`
      : `mean ${row.mean.toFixed(3)} at ${row.worstAt} s, over24 ${row.over.toFixed(3)}%${row.errors ? `, ${row.errors} GPU errors` : ""}`));
  }
  console.log(`${rows.length - failed} of ${rows.length} recipes within mean ${LIMIT.mean}, ${LIMIT.over}% over 24`);
  process.exitCode = failed ? 1 : 0;
} finally {
  // Chrome writes to its profile until it has exited.
  if (browser && browser.exitCode === null) await new Promise((done) => (browser.once("exit", done), browser.kill()));
  server.kill();
  // Chrome's helpers can outlive it and write on; a temporary folder left behind must not fail the comparison.
  try { rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }); } catch {}
}
