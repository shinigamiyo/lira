#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh
lib="$PWD/.build.noindex/Lira.app/Contents/Frameworks"
test -f "$lib/libsherpa-onnx-c-api.dylib" || { echo "Run bash build.sh first" >&2; exit 1; }
xcrun clang -target "$target" -O3 -c speech.c -o "$work/check.o"
compile_swift Models.swift Live.swift Draft.swift Tests/Editor.swift Tests/LibraryCheck.swift "$work/check.o" -L"$lib" \
  -lsherpa-onnx-c-api -Xlinker -rpath -Xlinker "$lib" -o "$work/check"
"$work/check" "$@"
