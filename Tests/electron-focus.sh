#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh
lib="$PWD/.build.noindex/Угу.app/Contents/Frameworks"
xcrun clang -target "$target" -fobjc-arc -O2 -I .build.noindex/tiny/lib/include -c TinyASR.m -o "$work/tiny-asr.o"
xcrun clang -target "$target" -c speech.c -o "$work/focus.o"
compile_swift Models.swift Live.swift Paste.swift Draft.swift Tests/ElectronFocusCheck.swift "$work/focus.o" "$work/tiny-asr.o" .build.noindex/tiny/libtinyasr.a -lz -framework AVFAudio -L"$lib" \
  -lsherpa-onnx-c-api -Xlinker -rpath -Xlinker "$lib" -o "$work/check-focus"
"$work/check-focus"
