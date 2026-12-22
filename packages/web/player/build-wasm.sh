#!/usr/bin/env bash
# Builds the engine for WebAssembly into packages/web/player/dist. Needs Docker: the Swift toolchain and its Wasm SDK are
# pinned in a container (created once, see README.md).
set -euo pipefail
cd "$(dirname "$0")/../../.."
container=${HALO_WASM_CONTAINER:-halo-wasm}
sdk=swift-6.2.4-RELEASE_wasm
out=packages/web/player/dist

docker start "$container" >/dev/null
docker exec "$container" rm -rf /work
docker exec "$container" mkdir -p /work
COPYFILE_DISABLE=1 tar --no-xattrs -cf - Package.swift packages/ios/Sources packages/ios/Tests packages/web/player/wasm tools/wasm-spike |
  docker exec -i "$container" tar -xf - -C /work
docker exec -e HALO_WASM=1 -w /work "$container" swift build -c release --swift-sdk "$sdk" --scratch-path /build-small \
  --product HaloFXWeb -Xswiftc -Xclang-linker -Xswiftc -mexec-model=reactor -Xlinker --strip-all

mkdir -p "$out/res/CatalogueV5"
docker cp "$container:/build-small/wasm32-unknown-wasip1/release/HaloFXWeb.wasm" "$out/halo.wasm"
cp packages/ios/Sources/HaloFXCore/Resources/recipe.v5.schema.json "$out/res/"
cp packages/ios/Sources/HaloFXLibrary/Resources/CatalogueV5/*.json "$out/res/CatalogueV5/"
(cd "$out/res" && ls recipe.v5.schema.json CatalogueV5/*.json | node -e 'console.log(JSON.stringify(require("fs").readFileSync(0,"utf8").trim().split("\n")))') > "$out/files.tmp"
mv "$out/files.tmp" "$out/res/files.json"
ls -l "$out/halo.wasm"
