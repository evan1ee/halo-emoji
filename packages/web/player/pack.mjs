// Writes a copy of the player for another repository to keep (the built engine is neither in git nor published):
//   node packages/web/player/pack.mjs <code folder> <assets folder>
// The code is JavaScript with its types; the assets are the engine (gzip), the recipes and the shaders. Both folders are
// replaced. The assets sit in a folder named after their contents (`digest` in manifest.json), so a browser cannot pair new
// code with an engine it kept from before. Refuses a build that is older than the sources: that is how a host comes to show something iOS does not.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { cpSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { basename, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { gzipSync } from "node:zlib";
import { loadEngine } from "./src/engine.ts";

const player = fileURLToPath(new URL(".", import.meta.url)), root = join(player, "../../..");
const dist = join(player, "dist"), sources = join(root, "packages/ios/Sources");
const allowOld = process.argv.includes("--allow-outdated");
const [code, assets] = process.argv.slice(2).filter((each) => !each.startsWith("--")).map((each) => resolve(each));
if (!code || !assets) throw new Error("usage: pack.mjs <code folder> <assets folder> [--allow-outdated]");
/** A folder is replaced only when it is missing, empty or an earlier pack. */
for (const folder of [code, assets]) {
  if (existsSync(folder) && readdirSync(folder).length && !existsSync(join(folder, "manifest.json"))) {
    throw new Error(`${folder} holds something else`);
  }
}

const outdated = [];
const same = (built, source) => existsSync(built) && readFileSync(built).equals(readFileSync(source));
const catalogue = join(sources, "HaloFXLibrary/Resources/CatalogueV5");
for (const name of readdirSync(catalogue)) {
  if (!same(join(dist, "res/CatalogueV5", name), join(catalogue, name))) outdated.push(`recipe ${name}`);
}
if (!same(join(dist, "res/recipe.v5.schema.json"), join(sources, "HaloFXCore/Resources/recipe.v5.schema.json"))) outdated.push("the recipe schema");
const engine = await loadEngine(pathToFileURL(`${dist}/`), async (url) => new Response(readFileSync(url),
  { headers: { "content-type": url.pathname.endsWith(".wasm") ? "application/wasm" : "application/json" } }));
if (!engine.current) outdated.push("halo.wasm (it ignores the theme, the intensity and long seeds)");
if (outdated.length && !allowOld) {
  throw new Error(`dist is older than the sources: ${outdated.join(", ")}. Run npm run build --workspace packages/web/player`);
}

for (const folder of [code, assets]) {
  rmSync(folder, { recursive: true, force: true });
  mkdirSync(folder, { recursive: true });
}
execFileSync(join(root, "node_modules/.bin/tsc"), ["-p", player, "--noEmit", "false", "--declaration", "--rewriteRelativeImportExtensions",
  "--rootDir", join(player, "src"), "--outDir", code], { stdio: "inherit" });
// The development page is not part of the SDK.
for (const name of readdirSync(code)) if (name.startsWith("player.")) rmSync(join(code, name));
const wasm = readFileSync(join(dist, "halo.wasm"));
const hash = createHash("sha256").update(wasm);
for (const folder of [join(dist, "res"), join(player, "shaders")]) {
  for (const name of readdirSync(folder, { recursive: true }).sort()) {
    if (statSync(join(folder, name)).isFile()) hash.update(name).update(readFileSync(join(folder, name)));
  }
}
const digest = hash.digest("hex").slice(0, 16), into = join(assets, digest);
cpSync(join(dist, "res"), join(into, "res"), { recursive: true });
cpSync(join(player, "shaders"), join(into, "shaders"), { recursive: true });
writeFileSync(join(into, "halo.wasm.gz"), gzipSync(wasm, { level: 9 }));

const git = (...args) => execFileSync("git", args, { cwd: root, encoding: "utf8" }).trim();
const version = /current = "([^"]+)"/.exec(readFileSync(join(sources, "HaloFXCore/EffectRecipeReader.swift"), "utf8"))[1];
const manifest = `${JSON.stringify({
  source: "evan1ee/halo-emoji packages/web/player", version, commit: git("rev-parse", "HEAD"),
  uncommittedChanges: git("status", "--porcelain", "--", "packages") !== "",
  digest, outdated,
}, null, 2)}\n`;
for (const folder of [code, assets]) writeFileSync(join(folder, "manifest.json"), manifest);
console.log(`${basename(root)} ${version}: ${code} and ${assets}${outdated.length ? `\noutdated: ${outdated.join(", ")}` : ""}`);
