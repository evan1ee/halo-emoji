#!/usr/bin/env bash
# Builds the engine for WebAssembly into packages/web/player/dist. Needs Docker: the Swift toolchain and its Wasm SDK are
# pinned in a container (created once, see README.md).
set -euo pipefail
cd "$(dirname "$0")/../../.."
container=${HALO_WASM_CONTAINER:-halo-wasm}
sdk=swift-6.2.4-RELEASE_wasm
out=packages/web/player/dist

build=(build -c release --swift-sdk "$sdk" --scratch-path /tmp/halo-build-small --product HaloFXWeb
  -Xswiftc -Xclang-linker -Xswiftc -mexec-model=reactor -Xlinker --strip-all)
wasm=/tmp/halo-build-small/wasm32-unknown-wasip1/release/HaloFXWeb.wasm

mkdir -p "$out"
if [[ -n "${HALO_WASM_NATIVE:-}" ]]; then
  # Already on the pinned toolchain and SDK (CI's Linux container).
  HALO_WASM=1 swift "${build[@]}"
  cp "$wasm" "$out/halo.wasm"
else
  docker start "$container" >/dev/null
  docker exec "$container" rm -rf /work
  docker exec "$container" mkdir -p /work
  COPYFILE_DISABLE=1 tar --no-xattrs -cf - Package.swift packages/ios/Sources packages/ios/Tests packages/web/player/wasm tools/wasm-spike |
    docker exec -i "$container" tar -xf - -C /work
  docker exec -e HALO_WASM=1 -w /work "$container" swift "${build[@]}"
  docker cp "$container:$wasm" "$out/halo.wasm"
fi

mkdir -p "$out/res/CatalogueV5"
cp packages/ios/Sources/HaloFXCore/Resources/recipe.v5.schema.json "$out/res/"
cp packages/ios/Sources/HaloFXLibrary/Resources/CatalogueV5/*.json "$out/res/CatalogueV5/"
(cd "$out/res" && ls recipe.v5.schema.json CatalogueV5/*.json | node -e 'console.log(JSON.stringify(require("fs").readFileSync(0,"utf8").trim().split("\n")))') > "$out/files.tmp"
mv "$out/files.tmp" "$out/res/files.json"
ls -l "$out/halo.wasm"
