#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh
lib="$PWD/.build.noindex/Lira.app/Contents/Frameworks"
xcrun clang -target "$target" -c speech.c -o "$work/focus.o"
compile_swift Models.swift Live.swift Paste.swift Draft.swift Tests/ElectronFocusCheck.swift "$work/focus.o" -L"$lib" \
  -lsherpa-onnx-c-api -Xlinker -rpath -Xlinker "$lib" -o "$work/check-focus"
"$work/check-focus"
