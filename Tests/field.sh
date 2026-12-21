#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh
lib="$PWD/.build.noindex/Lira.app/Contents/Frameworks"
compile_swift -parse-as-library Tests/FieldHost.swift -o "$work/field-host"
xcrun clang -target "$target" -O3 -c speech.c -o "$work/field.o"
compile_swift Models.swift Live.swift Paste.swift Draft.swift Tests/Fixture.swift Tests/FieldCheck.swift "$work/field.o" -L"$lib" \
  -lsherpa-onnx-c-api -Xlinker -rpath -Xlinker "$lib" -o "$work/check-field"
"$work/check-field" "$work/field-host"
