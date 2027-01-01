#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
rev=82df8aaa266baacd80f54f80459028dd24e55b31
out="$PWD/.build.noindex/tiny"
mkdir -p "$out"
if [[ ! -d "$out/lib/.git" ]]; then
  git init -q "$out/lib"
  git -C "$out/lib" remote add origin https://github.com/dkaraush/tinyasr.git
  git -C "$out/lib" config remote.origin.promisor true
  git -C "$out/lib" config remote.origin.partialclonefilter blob:none
fi
cd "$out/lib"
if ! git cat-file -e "$rev^{commit}" 2>/dev/null; then
  git fetch --depth=1 --filter=blob:none origin "$rev"
fi
if [[ ! -f src/lib.rs ]] || ! git diff --quiet "$rev" -- src include LICENSE Cargo.toml; then
  git checkout "$rev" -- src include LICENSE Cargo.toml
fi
if [[ ! -s "$out/libtinyasr.a" || "$(cat "$out/built" 2>/dev/null || true)" != "$rev" ]]; then
  CARGO_MANIFEST_DIR="$PWD" MACOSX_DEPLOYMENT_TARGET=15.4 rustc --edition 2024 --crate-name tinyasr --crate-type staticlib \
    --cfg 'feature="std"' --cfg 'feature="c-api"' -C opt-level=3 -C codegen-units=1 -C panic=abort \
    src/lib.rs -o "$out/libtinyasr.a"
  echo "$rev" > "$out/built"
fi
