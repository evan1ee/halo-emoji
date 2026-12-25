// A development server on this machine only: the player's files, with TypeScript types stripped on the way out.
import { readFile } from "node:fs/promises";
import { createServer } from "node:http";
import { stripTypeScriptTypes } from "node:module";
import { extname, join, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL(".", import.meta.url));
const port = Number(process.env.PORT ?? 4173);
const types = { ".html": "text/html", ".ts": "text/javascript", ".wasm": "application/wasm", ".json": "application/json", ".wgsl": "text/plain", ".glsl": "text/plain" };

createServer(async (request, response) => {
  const path = decodeURIComponent(new URL(request.url, "http://localhost").pathname);
  const file = resolve(join(root, path.endsWith("/") ? `${path}index.html` : path));
  try {
    if (!file.startsWith(root.endsWith(sep) ? root : root + sep)) throw new Error("outside");
    let body = await readFile(file);
    if (extname(file) === ".ts") body = stripTypeScriptTypes(body.toString());
    response.writeHead(200, { "content-type": types[extname(file)] ?? "application/octet-stream", "cache-control": "no-store" });
    response.end(body);
  } catch {
    response.writeHead(404).end("not found");
  }
}).listen(port, "127.0.0.1", () => console.log(`http://localhost:${port}/`));
