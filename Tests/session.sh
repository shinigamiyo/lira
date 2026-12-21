#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh
lib="$PWD/.build.noindex/Lira.app/Contents/Frameworks"
xcrun clang -target "$target" -O3 -c speech.c -o "$work/session.o"
compile_swift Models.swift Live.swift Paste.swift Draft.swift Tests/SessionCheck.swift "$work/session.o" -L"$lib" \
  -lsherpa-onnx-c-api -Xlinker -rpath -Xlinker "$lib" -o "$work/check-session"
"$work/check-session"
